import SpriteKit
import TikoCore

/// Finds and holds a country world's images.
///
/// Scene files name assets, not paths. A country's own art lives beside its
/// scene; anything it reuses from the shared media library — an animal, a
/// landmark — is found there instead, which is what stops a country world
/// duplicating artwork that already exists.
final class CountryWorldAssets {
    private let countryDirectory: URL?
    private let mediaDirectory: URL?
    private var cache: [String: SKTexture] = [:]

    init(countryCode: String, bundle: Bundle = .main) {
        let content = Self.contentDirectory(in: bundle)
        countryDirectory = content?
            .appendingPathComponent("country-worlds", isDirectory: true)
            .appendingPathComponent(countryCode, isDirectory: true)
        mediaDirectory = content?.appendingPathComponent("images", isDirectory: true)
    }

    /// The bundled copy of `packages/geography/content`. XcodeGen carries the
    /// folder across under its own name, so this looks for the folder rather
    /// than assuming what the build phase called it.
    static func contentDirectory(in bundle: Bundle) -> URL? {
        for name in ["content", "GeographyContent"] {
            if let url = bundle.url(forResource: name, withExtension: nil),
               FileManager.default.fileExists(atPath: url.appendingPathComponent("images").path) {
                return url
            }
        }
        return nil
    }

    func texture(named name: String) -> SKTexture? {
        if let cached = cache[name] { return cached }
        guard let url = url(for: name), let image = image(at: url) else { return nil }
        let texture = SKTexture(image: image)
        texture.filteringMode = .linear
        cache[name] = texture
        return texture
    }

    private func url(for name: String) -> URL? {
        for directory in [countryDirectory, mediaDirectory].compactMap({ $0 }) {
            let candidate = directory.appendingPathComponent("\(name).png")
            if FileManager.default.fileExists(atPath: candidate.path) { return candidate }
        }
        return nil
    }

    #if canImport(UIKit)
    private func image(at url: URL) -> UIImage? { UIImage(contentsOfFile: url.path) }
    #else
    private func image(at url: URL) -> NSImage? { NSImage(contentsOfFile: url.path) }
    #endif

    /// Load and validate a country's scene. Returns nil with the reasons when
    /// the scene is not fit to show.
    static func loadScene(countryCode: String, bundle: Bundle = .main) -> (scene: Scene?, problems: [String]) {
        guard
            let content = contentDirectory(in: bundle),
            let text = try? String(
                contentsOf: content
                    .appendingPathComponent("country-worlds", isDirectory: true)
                    .appendingPathComponent("\(countryCode).json"),
                encoding: .utf8
            )
        else {
            return (nil, ["no scene authored for \(countryCode)"])
        }
        guard let scene = SceneCodec.shared.decodeOrNull(text: text) else {
            return (nil, ["the scene for \(countryCode) could not be read"])
        }
        let problems = SceneCodec.shared.problems(scene: scene)
        return (problems.isEmpty ? scene : nil, problems)
    }
}
