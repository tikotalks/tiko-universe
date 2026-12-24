import simd
import XCTest
@testable import TikoGlobe

final class GlobeAnimalModelTests: XCTestCase {
    /// A one-triangle model with two joints, the second a child of the first,
    /// listed child first so the loader has to reorder them, and one clip that
    /// slides the child along x.
    private func sample() throws -> Data {
        var bin = Data()
        func append<T>(_ values: [T]) -> (offset: Int, length: Int) {
            let offset = bin.count
            values.withUnsafeBytes { bin.append(contentsOf: $0) }
            while bin.count % 4 != 0 { bin.append(0) }
            return (offset, bin.count - offset)
        }
        let positions = append([Float](arrayLiteral: 0, 0, 0, 1, 0, 0, 0, 2, 0))
        let joints = append([UInt16](arrayLiteral: 0, 0, 0, 0, 0, 0, 0, 0, 1, 0, 0, 0))
        let weights = append([Float](arrayLiteral: 2, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0))
        let indices = append([UInt32](arrayLiteral: 0, 1, 2))
        let identity: [Float] = [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1]
        let binds = append(identity + identity)
        let times = append([Float](arrayLiteral: 0, 2))
        let moves = append([Float](arrayLiteral: 0, 0, 0, 4, 0, 0))
        let views = [positions, joints, weights, indices, binds, times, moves]
        let json: [String: Any] = [
            "asset": ["version": "2.0"],
            "buffers": [["byteLength": bin.count]],
            "bufferViews": views.map { ["buffer": 0, "byteOffset": $0.offset, "byteLength": $0.length] },
            "accessors": [
                ["bufferView": 0, "componentType": 5126, "count": 3, "type": "VEC3"],
                ["bufferView": 1, "componentType": 5123, "count": 3, "type": "VEC4"],
                ["bufferView": 2, "componentType": 5126, "count": 3, "type": "VEC4"],
                ["bufferView": 3, "componentType": 5125, "count": 3, "type": "SCALAR"],
                ["bufferView": 4, "componentType": 5126, "count": 2, "type": "MAT4"],
                ["bufferView": 5, "componentType": 5126, "count": 2, "type": "SCALAR"],
                ["bufferView": 6, "componentType": 5126, "count": 2, "type": "VEC3"],
            ],
            "meshes": [["primitives": [["attributes": ["POSITION": 0, "JOINTS_0": 1, "WEIGHTS_0": 2], "indices": 3]]]],
            // Node 1 is the child, node 2 its parent; the skin lists the child first.
            "nodes": [["mesh": 0, "skin": 0], ["name": "tip"], ["name": "root", "children": [1], "translation": [0, 1, 0]]],
            "skins": [["joints": [1, 2], "inverseBindMatrices": 4]],
            "animations": [[
                "name": "slide",
                "samplers": [["input": 5, "output": 6, "interpolation": "LINEAR"]],
                "channels": [["sampler": 0, "target": ["node": 1, "path": "translation"]]],
            ]],
        ]
        var jsonData = try JSONSerialization.data(withJSONObject: json)
        while jsonData.count % 4 != 0 { jsonData.append(0x20) }
        var glb = Data()
        func word(_ value: Int) { withUnsafeBytes(of: UInt32(value)) { glb.append(contentsOf: $0) } }
        glb.append(contentsOf: [0x67, 0x6C, 0x54, 0x46])
        word(2)
        word(12 + 8 + jsonData.count + 8 + bin.count)
        word(jsonData.count)
        word(0x4E4F_534A)
        glb.append(jsonData)
        word(bin.count)
        word(0x004E_4942)
        glb.append(bin)
        return glb
    }

    func testReadsTheMeshAndPutsParentsBeforeChildren() throws {
        let model = try GlobeAnimalModel(glb: sample())
        XCTAssertEqual(model.vertices.count, 3)
        XCTAssertEqual(model.indices, [0, 1, 2])
        XCTAssertEqual(model.joints.map(\.name), ["root", "tip"])
        XCTAssertNil(model.joints[0].parent)
        XCTAssertEqual(model.joints[1].parent, 0)
        // The first two vertices were on the skin's first joint, the tip, which is now joint 1.
        XCTAssertEqual(model.vertices[0].j0, 1)
        XCTAssertEqual(model.vertices[2].j0, 0)
        // Weights are brought to a sum of one.
        XCTAssertEqual(model.vertices[0].w0, 1, accuracy: 1e-6)
        XCTAssertEqual(model.boundsMax, SIMD3<Float>(1, 2, 0))
    }

    func testAClipMovesAJointAndItsTimeWrapsAround() throws {
        let model = try GlobeAnimalModel(glb: sample())
        let clip = try XCTUnwrap(model.clip(named: "slide"))
        XCTAssertEqual(clip.duration, 2)
        // Halfway through, the tip has slid 2 along x on top of its parent's lift of 1.
        let halfway = model.skinMatrices(clip: clip, time: 1)
        XCTAssertEqual(halfway[1].columns.3.x, 2, accuracy: 1e-5)
        XCTAssertEqual(halfway[1].columns.3.y, 1, accuracy: 1e-5)
        XCTAssertEqual(halfway[0].columns.3.x, 0, accuracy: 1e-5)
        let wrapped = model.skinMatrices(clip: clip, time: 3)
        XCTAssertEqual(wrapped[1].columns.3.x, 2, accuracy: 1e-5)
        // Without a clip the joints stay where the file put them.
        XCTAssertEqual(model.skinMatrices(clip: nil, time: 5)[1].columns.3.x, 0, accuracy: 1e-5)
    }

    func testRejectsWhatIsNotAModel() {
        XCTAssertThrowsError(try GlobeAnimalModel(glb: Data("not a model at all, just text".utf8))) { error in
            XCTAssertEqual(error as? GlobeAnimalModel.LoadError, .notGLB)
        }
    }

    func testAnAnimalStandsOnItsSpotUprightForTheViewer() throws {
        let model = try GlobeAnimalModel(glb: sample())
        let viewer = GlobeAnimalRenderer.Viewer(GlobeCamera())
        let actor = GlobeAnimalActor(model: "m", latitude: 10, longitude: 20, turn: 30, size: 0.1, clip: "idle", time: 0)
        let placement = GlobeAnimalRenderer.placement(for: actor, model: model, viewer: viewer, surfaceRadius: 1)
        // Its longest side, 2 tall, becomes 0.1.
        XCTAssertEqual(simd_length(placement.columns.1.xyz), 0.05, accuracy: 1e-5)
        // Up on screen, and nose to the right and a little towards the viewer.
        XCTAssertGreaterThan(simd_dot(simd_normalize(placement.columns.1.xyz), viewer.up), 0.9)
        XCTAssertGreaterThan(simd_dot(placement.columns.0.xyz, viewer.right), 0)
        XCTAssertGreaterThan(simd_dot(placement.columns.0.xyz, viewer.towards), 0)
        // The feet (bottom centre of the model) are on the spot, a little towards the viewer.
        let feet = (placement * SIMD4<Float>(0.5, 0, 0, 1)).xyz
        let ground = GlobeMath.unitVector(lat: 10, lon: 20)
        XCTAssertEqual(simd_length(feet - ground - viewer.towards * simd_dot(feet - ground, viewer.towards)), 0, accuracy: 1e-5)
    }

    func testTheStageOnlyAnimatesAnimalsWithALoadedModel() {
        func marker(_ id: String, kind: GlobeEntity.Kind = .animal) -> GlobePlacedMarker {
            GlobePlacedMarker(
                occurrence: GlobeOccurrence(
                    id: id, entityID: id, point: GeoPoint(lat: 1, lon: 2), importance: 1, countryID: nil,
                    countryIDs: [], region: nil, note: nil, isWithinCountry: false
                ),
                entity: GlobeEntity(id: id, kind: kind, fallbackName: id, glyph: "", imageName: nil, isReviewed: true),
                point: .zero, presence: 1
            )
        }
        let stage = GlobeAnimalStage(modelForEntity: ["lion": "lion", "asiatic-lion": "lion", "zebra": "zebra"])
        let markers = [marker("lion"), marker("asiatic-lion"), marker("zebra"), marker("okapi"), marker("lion-gate", kind: .landmark)]
        XCTAssertEqual(stage.modelsWanted(by: markers), ["lion", "zebra"])
        let actors = stage.actors(for: markers, loaded: ["lion"], markerSize: 100, degreesPerPoint: 0.1)
        XCTAssertEqual(actors.map(\.model), ["lion", "lion"])
        XCTAssertEqual(stage.animatedEntities(in: markers, loaded: ["lion"]), ["lion", "asiatic-lion"])
        XCTAssertEqual(stage.actors(for: markers, loaded: ["lion", "zebra"], markerSize: 100, degreesPerPoint: 0.1, limit: 2).count, 2)
        // The same marker always faces the same way.
        XCTAssertEqual(actors[0].turn, stage.actors(for: markers, loaded: ["lion"], markerSize: 100, degreesPerPoint: 0.1)[0].turn)
    }
}

private extension SIMD4<Float> {
    var xyz: SIMD3<Float> { SIMD3(x, y, z) }
}
