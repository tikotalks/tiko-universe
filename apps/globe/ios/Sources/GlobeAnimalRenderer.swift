import Foundation
import Metal
import MetalKit
import simd

/// One animal on the globe this frame. A plain value: the controller decides
/// where every animal is and what it is doing, the renderer only draws it.
struct GlobeAnimalActor: Equatable, Sendable {
    /// Which model, by the id it was loaded under.
    var model: String
    var latitude: Double
    var longitude: Double
    /// How far the nose is turned towards the viewer, in degrees, from fully
    /// side-on. Negative faces left on screen, positive faces right.
    var turn: Double
    /// The animal's longest side, in globe radii.
    var size: Float
    var clip: String
    /// Seconds into the clip.
    var time: Float
}

/// Draws skinned animals in the globe's own render pass, after the land, so
/// the depth buffer and the horizon hide them exactly as they hide a country.
final class GlobeAnimalRenderer {
    private struct Loaded {
        var model: GlobeAnimalModel
        var vertices: MTLBuffer
        var indices: MTLBuffer
        var texture: MTLTexture?
    }

    /// The most animals drawn in one frame. The instance buffer is this big.
    static let maxActors = 16
    private static let instanceStride = MemoryLayout<simd_float4x4>.stride * (1 + GlobeAnimalModel.maxJoints) + MemoryLayout<SIMD4<Float>>.stride

    private let device: MTLDevice
    private let pipeline: MTLRenderPipelineState
    private let instances: MTLBuffer
    private let fallbackTexture: MTLTexture?
    private var models = [String: Loaded]()

    /// Set from the main thread between frames.
    var actors = [GlobeAnimalActor]()

    init?(device: MTLDevice, library: MTLLibrary, sampleCount: Int) {
        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.vertexFunction = library.makeFunction(name: "animal_vertex")
        descriptor.fragmentFunction = library.makeFunction(name: "animal_fragment")
        descriptor.colorAttachments[0].pixelFormat = .bgra8Unorm
        descriptor.depthAttachmentPixelFormat = .depth32Float
        descriptor.rasterSampleCount = sampleCount
        guard let pipeline = try? device.makeRenderPipelineState(descriptor: descriptor),
              let instances = device.makeBuffer(length: Self.instanceStride * Self.maxActors, options: .storageModeShared)
        else { return nil }
        self.device = device
        self.pipeline = pipeline
        self.instances = instances
        let white = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm, width: 1, height: 1, mipmapped: false)
        fallbackTexture = device.makeTexture(descriptor: white)
        var pixel: [UInt8] = [200, 200, 200, 255]
        fallbackTexture?.replace(region: MTLRegionMake2D(0, 0, 1, 1), mipmapLevel: 0, withBytes: &pixel, bytesPerRow: 4)
    }

    var loadedModels: Set<String> { Set(models.keys) }

    /// Reads a model and puts its mesh and picture on the GPU. Returns false,
    /// and draws nothing for that id, when the file cannot be read.
    @discardableResult
    func load(_ id: String, glb: Data) -> Bool {
        guard let model = try? GlobeAnimalModel(glb: glb), !model.vertices.isEmpty, !model.indices.isEmpty,
              let vertices = model.vertices.withUnsafeBytes({ device.makeBuffer(bytes: $0.baseAddress!, length: $0.count, options: .storageModeShared) }),
              let indices = model.indices.withUnsafeBytes({ device.makeBuffer(bytes: $0.baseAddress!, length: $0.count, options: .storageModeShared) })
        else { return false }
        var texture: MTLTexture?
        if let image = model.image {
            texture = try? MTKTextureLoader(device: device).newTexture(data: image, options: [
                .SRGB: false, .generateMipmaps: true, .origin: MTKTextureLoader.Origin.topLeft,
            ])
        }
        models[id] = Loaded(model: model, vertices: vertices, indices: indices, texture: texture)
        return true
    }

    /// Which way the viewer is looking, in globe space.
    struct Viewer {
        var right: SIMD3<Float>
        var up: SIMD3<Float>
        var towards: SIMD3<Float>

        init(_ camera: GlobeCamera) {
            let inverse = camera.rotation.transpose
            right = inverse * SIMD3<Float>(1, 0, 0)
            up = inverse * SIMD3<Float>(0, 1, 0)
            towards = inverse * SIMD3<Float>(0, 0, 1)
        }
    }

    /// Where an animal stands: feet on its spot, upright for the viewer the way
    /// a toy figure on a globe is, rather than for the ground under it. The
    /// camera always looks straight down at the planet, so an animal standing
    /// true to the ground in the middle of the screen would show only its back.
    static func placement(for actor: GlobeAnimalActor, model: GlobeAnimalModel, viewer: Viewer, surfaceRadius: Float) -> simd_float4x4 {
        let ground = GlobeMath.unitVector(lat: actor.latitude, lon: actor.longitude)
        // Mostly the screen's up, leaning a little with the ground so animals
        // near the rim fan out around the planet.
        let up = simd_normalize(viewer.up + ground * 0.35)
        let angle = Float(abs(actor.turn) * .pi / 180)
        let across = actor.turn < 0 ? -viewer.right : viewer.right
        let nose = across * cos(angle) + viewer.towards * sin(angle)
        let side = simd_normalize(simd_cross(nose, up))
        let forward = simd_cross(up, side)
        let extent = model.boundsMax - model.boundsMin
        let scale = actor.size / max(extent.x, extent.y, 1e-5)
        // Clear of the land behind it: it stands in front of its spot, not in it.
        let lift = 0.5 * max(extent.x, extent.z) * scale
        let origin = ground * surfaceRadius + viewer.towards * lift
        // The models face +X with +Y up; their feet are at the lowest y.
        let centre = SIMD3<Float>((model.boundsMin.x + model.boundsMax.x) / 2, model.boundsMin.y, (model.boundsMin.z + model.boundsMax.z) / 2)
        let rotation = simd_float4x4(SIMD4(forward * scale, 0), SIMD4(up * scale, 0), SIMD4(side * scale, 0), SIMD4(origin, 1))
        var recentre = matrix_identity_float4x4
        recentre.columns.3 = SIMD4(-centre, 1)
        return rotation * recentre
    }

    func draw(encoder: MTLRenderCommandEncoder, uniforms: inout GlobeUniforms, viewer: Viewer, surfaceRadius: Float) {
        guard !actors.isEmpty, !models.isEmpty else { return }
        encoder.setRenderPipelineState(pipeline)
        encoder.setCullMode(.none)
        encoder.setVertexBytes(&uniforms, length: MemoryLayout<GlobeUniforms>.stride, index: 1)
        encoder.setFragmentBytes(&uniforms, length: MemoryLayout<GlobeUniforms>.stride, index: 1)
        let matrixStride = MemoryLayout<simd_float4x4>.stride
        var slot = 0
        for actor in actors where slot < Self.maxActors {
            guard let loaded = models[actor.model] else { continue }
            let offset = slot * Self.instanceStride
            let pointer = instances.contents().advanced(by: offset)
            var placement = Self.placement(for: actor, model: loaded.model, viewer: viewer, surfaceRadius: surfaceRadius)
            memcpy(pointer, &placement, matrixStride)
            var ground = SIMD4<Float>(GlobeMath.unitVector(lat: actor.latitude, lon: actor.longitude), 0)
            memcpy(pointer.advanced(by: matrixStride), &ground, MemoryLayout<SIMD4<Float>>.stride)
            let poseOffset = matrixStride + MemoryLayout<SIMD4<Float>>.stride
            var pose = loaded.model.skinMatrices(clip: loaded.model.clip(named: actor.clip), time: actor.time)
            if pose.isEmpty { pose = [matrix_identity_float4x4] }
            pose.withUnsafeBytes { raw in
                _ = memcpy(pointer.advanced(by: poseOffset), raw.baseAddress!, min(raw.count, matrixStride * GlobeAnimalModel.maxJoints))
            }
            encoder.setVertexBuffer(loaded.vertices, offset: 0, index: 0)
            encoder.setVertexBuffer(instances, offset: offset, index: 2)
            encoder.setFragmentTexture(loaded.texture ?? fallbackTexture, index: 0)
            encoder.drawIndexedPrimitives(
                type: .triangle, indexCount: loaded.model.indices.count, indexType: .uint32,
                indexBuffer: loaded.indices, indexBufferOffset: 0
            )
            slot += 1
        }
    }
}
