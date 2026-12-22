import Foundation
import SwiftUI

/// Asks for a country world to open.
///
/// A shared router rather than a binding threaded down through the globe: the
/// detail card is several views below whoever presents the world, and this way
/// the globe's own hierarchy needs no knowledge of country worlds at all.
@MainActor
final class CountryWorldRouter: ObservableObject {
    static let shared = CountryWorldRouter()

    @Published var request: CountryWorldRequest?

    /// Asked for, but not yet presentable.
    ///
    /// The way in is a button on the country card, and on a phone that card is
    /// itself a sheet. SwiftUI will not raise a full-screen cover from a view
    /// that already has a sheet up — it silently does nothing — so the request
    /// waits here until whoever is presenting says the card has gone.
    private var pending: CountryWorldRequest?

    private init() {}

    func open(countryCode: String, title: String) {
        guard CountryWorldRouter.hasWorld(countryCode: countryCode) else { return }
        pending = CountryWorldRequest(countryCode: countryCode, title: title)
    }

    /// Promote a waiting request now that nothing else is presented.
    ///
    /// Idempotent, because both the phone's sheet dismissal and the iPad's
    /// selection change call it and only one of them is ever real.
    func presentPending() {
        guard let pending else { return }
        self.pending = nil
        request = pending
    }

    /// Whether a country has an authored world yet.
    ///
    /// Most do not, and will not for a long time, so the entry point only
    /// appears where there is somewhere to go — a button that opens nothing is
    /// worse than no button, especially for a child.
    static func hasWorld(countryCode: String) -> Bool {
        guard let content = CountryWorldAssets.contentDirectory(in: .main) else { return false }
        let scene = content
            .appendingPathComponent("country-worlds", isDirectory: true)
            .appendingPathComponent("\(countryCode).json")
        return FileManager.default.fileExists(atPath: scene.path)
    }
}
