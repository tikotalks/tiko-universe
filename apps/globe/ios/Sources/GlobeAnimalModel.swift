import Foundation
import simd

/// One animal as the globe draws it: a skinned mesh, its skeleton, its picture
/// and the ways it can move. Read from a binary glTF (`.glb`) file with one
/// mesh, one skin and one embedded image, which is what the animal exporter
/// writes. Nothing here touches Metal, so it can be read and tested anywhere.
struct GlobeAnimalModel: Sendable {
    /// Mirrored exactly by `AnimalVertex` in `GlobeShaders.metal`.
    struct Vertex {
        var x: Float, y: Float, z: Float
        var nx: Float, ny: Float, nz: Float
        var u: Float, v: Float
        var j0: UInt16, j1: UInt16, j2: UInt16, j3: UInt16
        var w0: Float, w1: Float, w2: Float, w3: Float
    }

    struct Joint: Sendable {
        var name: String
        /// Index into `joints`, or nil for a root.
        var parent: Int?
        var translation: SIMD3<Float>
        var rotation: simd_quatf
        var scale: SIMD3<Float>
        var inverseBind: simd_float4x4
    }

    struct Track: Sendable {
        enum Path: Sendable { case translation, rotation, scale }
        var joint: Int
        var path: Path
        var times: [Float]
        /// Three floats a key for translation and scale, four (x, y, z, w) for rotation.
        var values: [Float]
    }

    struct Clip: Sendable {
        var name: String
        var duration: Float
        var tracks: [Track]
    }

    var vertices: [Vertex]
    var indices: [UInt32]
    /// Parents always come before their children.
    var joints: [Joint]
    var clips: [Clip]
    /// The embedded picture, still encoded (PNG or JPEG).
    var image: Data?
    var boundsMin: SIMD3<Float>
    var boundsMax: SIMD3<Float>

    /// The most joints the shader has room for.
    static let maxJoints = 32

    enum LoadError: Error, Equatable {
        case notGLB, malformed(String), tooManyJoints(Int)
    }

    func clip(named name: String) -> Clip? { clips.first { $0.name == name } }

    /// The matrix for each joint that takes a vertex from where it was modelled
    /// to where the pose puts it. `time` wraps around the clip.
    func skinMatrices(clip: Clip?, time: Float) -> [simd_float4x4] {
        var translations = joints.map(\.translation)
        var rotations = joints.map(\.rotation)
        var scales = joints.map(\.scale)
        if let clip, clip.duration > 0 {
            let t = time.truncatingRemainder(dividingBy: clip.duration)
            for track in clip.tracks where joints.indices.contains(track.joint) {
                switch track.path {
                case .translation: translations[track.joint] = GlobeAnimalModel.vector(track, at: t)
                case .scale: scales[track.joint] = GlobeAnimalModel.vector(track, at: t)
                case .rotation: rotations[track.joint] = GlobeAnimalModel.rotation(track, at: t)
                }
            }
        }
        var world = [simd_float4x4](repeating: matrix_identity_float4x4, count: joints.count)
        var result = world
        for index in joints.indices {
            let local = GlobeAnimalModel.matrix(translations[index], rotations[index], scales[index])
            world[index] = joints[index].parent.map { world[$0] * local } ?? local
            result[index] = world[index] * joints[index].inverseBind
        }
        return result
    }

    static func matrix(_ t: SIMD3<Float>, _ r: simd_quatf, _ s: SIMD3<Float>) -> simd_float4x4 {
        var m = simd_float4x4(r)
        m.columns.0 *= s.x
        m.columns.1 *= s.y
        m.columns.2 *= s.z
        m.columns.3 = SIMD4(t, 1)
        return m
    }

    /// The two keys around `time` and how far between them it is.
    private static func span(_ times: [Float], at time: Float) -> (Int, Int, Float) {
        guard times.count > 1, time > times[0] else { return (0, 0, 0) }
        guard time < times[times.count - 1] else { return (times.count - 1, times.count - 1, 0) }
        var low = 0, high = times.count - 1
        while high - low > 1 {
            let middle = (low + high) / 2
            if times[middle] <= time { low = middle } else { high = middle }
        }
        let length = times[high] - times[low]
        return (low, high, length > 0 ? (time - times[low]) / length : 0)
    }

    private static func vector(_ track: Track, at time: Float) -> SIMD3<Float> {
        let (a, b, f) = span(track.times, at: time)
        func key(_ i: Int) -> SIMD3<Float> { SIMD3(track.values[i * 3], track.values[i * 3 + 1], track.values[i * 3 + 2]) }
        return simd_mix(key(a), key(b), SIMD3(repeating: f))
    }

    private static func rotation(_ track: Track, at time: Float) -> simd_quatf {
        let (a, b, f) = span(track.times, at: time)
        func key(_ i: Int) -> simd_quatf {
            simd_quatf(ix: track.values[i * 4], iy: track.values[i * 4 + 1], iz: track.values[i * 4 + 2], r: track.values[i * 4 + 3])
        }
        return a == b ? key(a) : simd_slerp(key(a), key(b), f)
    }
}

// MARK: - Reading a .glb file

extension GlobeAnimalModel {
    init(glb data: Data) throws {
        guard data.count >= 20, data.prefix(4) == Data([0x67, 0x6C, 0x54, 0x46]) else { throw LoadError.notGLB }
        func word(_ offset: Int) -> Int { Int(data.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: offset, as: UInt32.self) }) }
        let jsonLength = word(12)
        guard word(16) == 0x4E4F_534A, data.count >= 20 + jsonLength else { throw LoadError.malformed("no JSON chunk") }
        let jsonData = data.subdata(in: 20 ..< 20 + jsonLength)
        let binStart = 20 + jsonLength + 8
        guard data.count >= binStart, word(20 + jsonLength + 4) == 0x004E_4942 else { throw LoadError.malformed("no binary chunk") }
        let bin = data.subdata(in: binStart ..< min(data.count, binStart + word(20 + jsonLength)))
        guard let root = try JSONSerialization.jsonObject(with: jsonData) as? [String: Any] else { throw LoadError.malformed("JSON") }

        let accessors = root["accessors"] as? [[String: Any]] ?? []
        let views = root["bufferViews"] as? [[String: Any]] ?? []
        let nodes = root["nodes"] as? [[String: Any]] ?? []

        /// Every component of an accessor, as floats.
        func floats(_ index: Int?) throws -> (values: [Float], width: Int) {
            guard let index, accessors.indices.contains(index) else { throw LoadError.malformed("accessor") }
            let accessor = accessors[index]
            guard let viewIndex = accessor["bufferView"] as? Int, views.indices.contains(viewIndex),
                  let count = accessor["count"] as? Int, let type = accessor["type"] as? String,
                  let component = accessor["componentType"] as? Int
            else { throw LoadError.malformed("accessor \(index)") }
            let width = ["SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16][type] ?? 0
            let size = [5120: 1, 5121: 1, 5122: 2, 5123: 2, 5125: 4, 5126: 4][component] ?? 0
            guard width > 0, size > 0 else { throw LoadError.malformed("accessor type") }
            let view = views[viewIndex]
            let start = (view["byteOffset"] as? Int ?? 0) + (accessor["byteOffset"] as? Int ?? 0)
            let stride = view["byteStride"] as? Int ?? size * width
            guard count == 0 || start + stride * (count - 1) + size * width <= bin.count else { throw LoadError.malformed("accessor out of range") }
            var values = [Float](repeating: 0, count: count * width)
            bin.withUnsafeBytes { raw in
                for i in 0 ..< count {
                    for c in 0 ..< width {
                        let offset = start + i * stride + c * size
                        switch component {
                        case 5126: values[i * width + c] = raw.loadUnaligned(fromByteOffset: offset, as: Float.self)
                        case 5125: values[i * width + c] = Float(raw.loadUnaligned(fromByteOffset: offset, as: UInt32.self))
                        case 5123: values[i * width + c] = Float(raw.loadUnaligned(fromByteOffset: offset, as: UInt16.self))
                        case 5122: values[i * width + c] = Float(raw.loadUnaligned(fromByteOffset: offset, as: Int16.self))
                        case 5121: values[i * width + c] = Float(raw.load(fromByteOffset: offset, as: UInt8.self))
                        default: values[i * width + c] = Float(raw.load(fromByteOffset: offset, as: Int8.self))
                        }
                    }
                }
            }
            return (values, width)
        }

        guard let mesh = (root["meshes"] as? [[String: Any]])?.first,
              let primitive = (mesh["primitives"] as? [[String: Any]])?.first,
              let attributes = primitive["attributes"] as? [String: Int]
        else { throw LoadError.malformed("no mesh") }
        let positions = try floats(attributes["POSITION"]).values
        let count = positions.count / 3
        func optional(_ name: String, width: Int, fill: [Float]) throws -> [Float] {
            if let accessor = attributes[name] { return try floats(accessor).values }
            var values = [Float]()
            values.reserveCapacity(count * width)
            for _ in 0 ..< count { values.append(contentsOf: fill) }
            return values
        }
        let normals: [Float] = try optional("NORMAL", width: 3, fill: [0, 1, 0])
        let uvs: [Float] = try optional("TEXCOORD_0", width: 2, fill: [0, 0])
        let jointIndices: [Float] = try optional("JOINTS_0", width: 4, fill: [0, 0, 0, 0])
        let weights: [Float] = try optional("WEIGHTS_0", width: 4, fill: [1, 0, 0, 0])
        guard normals.count == count * 3, uvs.count == count * 2, jointIndices.count == count * 4, weights.count == count * 4
        else { throw LoadError.malformed("attribute sizes") }

        var low = SIMD3<Float>(repeating: .greatestFiniteMagnitude)
        var high = SIMD3<Float>(repeating: -.greatestFiniteMagnitude)
        var built = [Vertex]()
        built.reserveCapacity(count)
        for i in 0 ..< count {
            let p = SIMD3<Float>(positions[i * 3], positions[i * 3 + 1], positions[i * 3 + 2])
            low = simd_min(low, p)
            high = simd_max(high, p)
            let w = SIMD4<Float>(weights[i * 4], weights[i * 4 + 1], weights[i * 4 + 2], weights[i * 4 + 3])
            let total: Float = max(w.x + w.y + w.z + w.w, 1e-6)
            let n = SIMD3<Float>(normals[i * 3], normals[i * 3 + 1], normals[i * 3 + 2])
            built.append(Vertex(
                x: p.x, y: p.y, z: p.z,
                nx: n.x, ny: n.y, nz: n.z,
                u: uvs[i * 2], v: uvs[i * 2 + 1],
                j0: UInt16(jointIndices[i * 4]), j1: UInt16(jointIndices[i * 4 + 1]),
                j2: UInt16(jointIndices[i * 4 + 2]), j3: UInt16(jointIndices[i * 4 + 3]),
                w0: w.x / total, w1: w.y / total, w2: w.z / total, w3: w.w / total
            ))
        }
        vertices = built
        boundsMin = count > 0 ? low : .zero
        boundsMax = count > 0 ? high : .zero
        if let indexAccessor = primitive["indices"] as? Int {
            indices = try floats(indexAccessor).values.map { UInt32($0) }
        } else {
            indices = (0 ..< count).map { UInt32($0) }
        }
        guard indices.allSatisfy({ Int($0) < count }) else { throw LoadError.malformed("index out of range") }

        // The skeleton, reordered so a parent always comes before its children.
        let skin = (root["skins"] as? [[String: Any]])?.first
        let skinJoints = skin?["joints"] as? [Int] ?? []
        guard skinJoints.count <= GlobeAnimalModel.maxJoints else { throw LoadError.tooManyJoints(skinJoints.count) }
        guard skinJoints.allSatisfy({ nodes.indices.contains($0) }) else { throw LoadError.malformed("joint node") }
        let inverseBinds = try (skin?["inverseBindMatrices"] as? Int).map { try floats($0).values } ?? []
        var parentOfNode = [Int: Int]()
        for (index, node) in nodes.enumerated() {
            for child in node["children"] as? [Int] ?? [] { parentOfNode[child] = index }
        }
        let slotOfNode = Dictionary(uniqueKeysWithValues: skinJoints.enumerated().map { ($1, $0) })
        func depth(_ node: Int) -> Int {
            var d = 0, current = node
            while let parent = parentOfNode[current], d < nodes.count { d += 1; current = parent }
            return d
        }
        let order = skinJoints.indices.sorted { depth(skinJoints[$0]) < depth(skinJoints[$1]) }
        var newIndexOfSlot = [Int](repeating: 0, count: skinJoints.count)
        for (new, slot) in order.enumerated() { newIndexOfSlot[slot] = new }
        func numbers(_ value: Any?, _ fallback: [Float]) -> [Float] {
            guard let list = value as? [NSNumber], list.count == fallback.count else { return fallback }
            return list.map(\.floatValue)
        }
        var ordered = [Joint]()
        for slot in order {
            let node = nodes[skinJoints[slot]]
            let t = numbers(node["translation"], [0, 0, 0])
            let r = numbers(node["rotation"], [0, 0, 0, 1])
            let s = numbers(node["scale"], [1, 1, 1])
            var bind = matrix_identity_float4x4
            if inverseBinds.count >= (slot + 1) * 16 {
                let m = Array(inverseBinds[slot * 16 ..< slot * 16 + 16])
                bind.columns.0 = SIMD4<Float>(m[0], m[1], m[2], m[3])
                bind.columns.1 = SIMD4<Float>(m[4], m[5], m[6], m[7])
                bind.columns.2 = SIMD4<Float>(m[8], m[9], m[10], m[11])
                bind.columns.3 = SIMD4<Float>(m[12], m[13], m[14], m[15])
            }
            var parent: Int?
            if let parentNode = parentOfNode[skinJoints[slot]], let parentSlot = slotOfNode[parentNode] {
                parent = newIndexOfSlot[parentSlot]
            }
            ordered.append(Joint(
                name: node["name"] as? String ?? "",
                parent: parent,
                translation: SIMD3<Float>(t[0], t[1], t[2]),
                rotation: simd_quatf(ix: r[0], iy: r[1], iz: r[2], r: r[3]),
                scale: SIMD3<Float>(s[0], s[1], s[2]),
                inverseBind: bind
            ))
        }
        joints = ordered
        if !skinJoints.isEmpty {
            for i in vertices.indices {
                func remap(_ j: UInt16) -> UInt16 { Int(j) < newIndexOfSlot.count ? UInt16(newIndexOfSlot[Int(j)]) : 0 }
                vertices[i].j0 = remap(vertices[i].j0)
                vertices[i].j1 = remap(vertices[i].j1)
                vertices[i].j2 = remap(vertices[i].j2)
                vertices[i].j3 = remap(vertices[i].j3)
            }
        }

        clips = try (root["animations"] as? [[String: Any]] ?? []).map { animation in
            let samplers = animation["samplers"] as? [[String: Any]] ?? []
            var duration: Float = 0
            var tracks = [Track]()
            for channel in animation["channels"] as? [[String: Any]] ?? [] {
                guard let target = channel["target"] as? [String: Any], let node = target["node"] as? Int,
                      let slot = slotOfNode[node], let samplerIndex = channel["sampler"] as? Int,
                      samplers.indices.contains(samplerIndex)
                else { continue }
                let path: Track.Path
                switch target["path"] as? String {
                case "translation": path = .translation
                case "rotation": path = .rotation
                case "scale": path = .scale
                default: continue
                }
                let times = try floats(samplers[samplerIndex]["input"] as? Int).values
                let output = try floats(samplers[samplerIndex]["output"] as? Int)
                guard !times.isEmpty, output.values.count == times.count * (path == .rotation ? 4 : 3) else {
                    throw LoadError.malformed("animation keys")
                }
                duration = max(duration, times[times.count - 1])
                tracks.append(Track(joint: newIndexOfSlot[slot], path: path, times: times, values: output.values))
            }
            return Clip(name: animation["name"] as? String ?? "", duration: duration, tracks: tracks)
        }

        if let imageInfo = (root["images"] as? [[String: Any]])?.first, let viewIndex = imageInfo["bufferView"] as? Int,
           views.indices.contains(viewIndex), let length = views[viewIndex]["byteLength"] as? Int {
            let start = views[viewIndex]["byteOffset"] as? Int ?? 0
            guard start + length <= bin.count else { throw LoadError.malformed("image out of range") }
            image = bin.subdata(in: start ..< start + length)
        } else {
            image = nil
        }
    }
}
