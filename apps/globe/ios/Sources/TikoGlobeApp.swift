import SwiftUI
import TikoKit

@main
struct TikoGlobeApp: App {
    init() {
        if CommandLine.arguments.contains("--uitest-reset") {
            let defaults = UserDefaults.standard
            for key in defaults.dictionaryRepresentation().keys where key.hasPrefix("tiko.globe.") {
                defaults.removeObject(forKey: key)
            }
        }

        TikoDeviceDefaults.register()
        TikoI18n.translationsBaseURL = "https://translations.tikoapi.org"
        TikoIdentityClient.identityBaseURL = "https://identity.tikoapi.org/v1"
        TikoVoiceService.appName = "globe"
    }

    var body: some Scene {
        WindowGroup {
            CountryWorldHost(initialCountry: TikoGlobeApp.requestedCountryWorld)
        }
    }

    /// `--select-country MLT`, or nil. Opens a country's card without opening
    /// its world, so a test can reach the button that does.
    static var requestedSelection: String? { argument(after: "--select-country") }

    /// `--country-world MLT`, or nil.
    static var requestedCountryWorld: String? {
        argument(after: "--country-world")
    }

    private static func argument(after flag: String) -> String? {
        let arguments = CommandLine.arguments
        guard let index = arguments.firstIndex(of: flag),
              arguments.indices.contains(index + 1) else { return nil }
        return arguments[index + 1]
    }
}
