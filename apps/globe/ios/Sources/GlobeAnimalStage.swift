import CoreGraphics
import Foundation

/// Which animals have a model to stand in for their picture, and where each of
/// them stands this frame. Plain data in, plain data out: the markers the
/// controller already chose go in, the actors the renderer draws come out.
struct GlobeAnimalStage {
    /// The folder in the bundle that holds the models and their index.
    static let folder = "AnimalModels"

    /// Animal id → the model that plays it. Several animals can share one: a
    /// subspecies is drawn by its species' model.
    private(set) var modelForEntity: [String: String]
    private var clock: Double = 0

    init(modelForEntity: [String: String] = [:]) {
        self.modelForEntity = modelForEntity
    }

    /// Reads `AnimalModels/models.json`. An app built without the models has no
    /// such file, and then every animal simply keeps its picture.
    static func bundled(in bundle: Bundle = .main) -> GlobeAnimalStage {
        guard let url = bundle.url(forResource: "models", withExtension: "json", subdirectory: folder),
              let data = try? Data(contentsOf: url),
              let index = try? JSONDecoder().decode(Index.self, from: data)
        else { return GlobeAnimalStage() }
        return GlobeAnimalStage(modelForEntity: index.animals)
    }

    struct Index: Codable, Equatable {
        /// Animal id → model file name, without `.glb`.
        var animals: [String: String]
    }

    static func modelURL(_ model: String, in bundle: Bundle = .main) -> URL? {
        bundle.url(forResource: model, withExtension: "glb", subdirectory: folder)
    }

    mutating func advance(by seconds: Double) {
        clock += seconds
    }

    /// The models the markers on screen ask for, whether or not they are loaded.
    func modelsWanted(by markers: [GlobePlacedMarker]) -> Set<String> {
        Set(markers.compactMap { $0.entity.kind == .animal ? modelForEntity[$0.entity.id] : nil })
    }

    /// One actor for each marker whose model is ready, nearest the front of the
    /// list first and never more than `limit`.
    func actors(
        for markers: [GlobePlacedMarker],
        loaded: Set<String>,
        markerSize: Double,
        degreesPerPoint: Double,
        limit: Int = GlobeAnimalRenderer.maxActors
    ) -> [GlobeAnimalActor] {
        var result = [GlobeAnimalActor]()
        for placed in markers where placed.entity.kind == .animal {
            guard result.count < limit, let model = modelForEntity[placed.entity.id], loaded.contains(model) else { continue }
            // The same ease the pictures use, so a model lands the way they do.
            let eased = 1 - pow(1 - placed.presence, 3)
            let points = markerSize * (0.4 + 0.6 * eased) * 0.8
            let seed = GlobeAnimalStage.seed(placed.id)
            result.append(GlobeAnimalActor(
                model: model,
                latitude: placed.occurrence.point.lat,
                longitude: placed.occurrence.point.lon,
                // Mostly side-on, so the animal reads as its silhouette, with
                // the nose a little towards the child; half of them face left.
                turn: (seed.isMultiple(of: 2) ? 1 : -1) * (22 + Double(seed % 17)),
                size: Float(points * degreesPerPoint * .pi / 180),
                clip: "idle",
                time: Float(clock + Double(seed % 600) / 100)
            ))
        }
        return result
    }

    /// Animals whose picture the 3D model replaces this frame.
    func animatedEntities(in markers: [GlobePlacedMarker], loaded: Set<String>, limit: Int = GlobeAnimalRenderer.maxActors) -> Set<String> {
        var ids = Set<String>()
        var count = 0
        for placed in markers where placed.entity.kind == .animal {
            guard count < limit, let model = modelForEntity[placed.entity.id], loaded.contains(model) else { continue }
            ids.insert(placed.id)
            count += 1
        }
        return ids
    }

    /// A number that is the same for the same marker on every launch; `hashValue` is not.
    static func seed(_ id: String) -> Int {
        Int(id.utf8.reduce(UInt32(2_166_136_261)) { ($0 ^ UInt32($1)) &* 16_777_619 } % 100_000)
    }
}
