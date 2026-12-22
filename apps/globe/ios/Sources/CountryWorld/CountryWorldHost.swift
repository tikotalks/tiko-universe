import SwiftUI

/// The globe, with a country world presented over it.
///
/// Presenting rather than replacing is what gives Back somewhere to return to,
/// and it is the shape the eventual globe → country transition needs anyway:
/// the globe stays alive underneath while the world is open.
struct CountryWorldHost: View {
    /// `--country-world MLT` opens straight into a world, so a scene can be
    /// reviewed without flying the globe there by hand. Nil in normal use.
    let initialCountry: String?

    @ObservedObject private var router = CountryWorldRouter.shared

    var body: some View {
        GlobeView()
            .fullScreenCover(item: $router.request) { request in
                CountryWorldView(countryCode: request.countryCode, title: request.title)
            }
            .onAppear {
                if let initialCountry, router.request == nil {
                    router.open(countryCode: initialCountry, title: initialCountry)
                    // Nothing is presented yet, so there is nothing to wait for.
                    router.presentPending()
                }
            }
    }
}

/// The entry point a globe tap will eventually call.
struct CountryWorldRequest: Identifiable, Equatable {
    let countryCode: String
    let title: String
    var id: String { countryCode }
}
