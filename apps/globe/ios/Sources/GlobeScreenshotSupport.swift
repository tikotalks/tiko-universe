import Foundation
import TikoKit

/// The scenes App Store capture can ask Globe for, via
/// `--screenshot-mode --screenshot <id>`. Scene ids are defined alongside these
/// in `apps/globe/release/ios.json`.
///
/// A globe is a poor subject for a blind screenshot: launched cold it shows
/// whatever side of the Earth the default camera happens to face, which is the
/// Atlantic. Every scene here says which mode to be in and where to look, so a
/// capture run produces the same picture every time.
enum GlobeScreenshotScene: String {
    /// The whole Earth, countries, Europe and Africa facing the camera.
    case home
    /// Animals, over Africa — the densest, most recognisable set.
    case animals
    /// Landmarks, over Europe, where they stand shoulder to shoulder.
    case landmarks
    /// People, over the middle of the world so several are in frame.
    case people
    /// Cities, zoomed enough that the round markers and their names read.
    case cities
    /// A country card open, so the detail panel is in the picture.
    case country

    /// Which mode the globe should be in for this scene.
    var mode: GlobeMode {
        switch self {
        case .home, .country: .countries
        case .animals: .animals
        case .landmarks: .landmarks
        case .people: .people
        case .cities: .capitals
        }
    }

    /// Where to point the camera, and how far back to stand.
    ///
    /// Chosen so the subject fills the frame rather than sitting on the limb of
    /// the sphere, where the curve squashes it to nothing.
    var camera: (lat: Double, lon: Double, distance: Double) {
        switch self {
        case .home: (18, 12, GlobeCamera.earthDistance)
        case .animals: (2, 22, 1.9)
        case .landmarks: (47, 9, 1.5)
        case .people: (14, 20, 2.4)
        case .cities: (48, 6, 1.45)
        case .country: (42, 12, 1.6)
        }
    }

    /// The country whose card should be open, if any.
    var selectedCountry: String? {
        self == .country ? "ITA" : nil
    }

    /// The scene the capture run asked for, or nil in normal use.
    static var requested: GlobeScreenshotScene? {
        guard TikoScreenshotMode.isActive, let scene = TikoScreenshotMode.scene else { return nil }
        return GlobeScreenshotScene(rawValue: scene)
    }
}
