import SwiftUI
import SpriteKit
import TikoKit
import TikoCore

/// A country world, full-bleed, with only the chrome Tiko already uses.
public struct CountryWorldView: View {
    private let countryCode: String
    private let title: String

    @StateObject private var i18n = TikoI18n(app: .globe)
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var scene: CountryWorldScene?
    @State private var problems: [String] = []
    @State private var spoken: String?

    public init(countryCode: String, title: String) {
        self.countryCode = countryCode
        self.title = title
    }

    public var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .top) {
                if let scene {
                    SpriteView(scene: scene, options: [.ignoresSiblingOrder])
                        .accessibilityIdentifier("country-world")
                        .ignoresSafeArea()
                } else {
                    Color.black.opacity(0.9).ignoresSafeArea()
                    if !problems.isEmpty {
                        Text(problems.joined(separator: "\n"))
                            .font(.footnote.monospaced())
                            .foregroundStyle(.white)
                            .padding()
                    }
                }
                chrome
            }
            .onAppear { make(size: proxy.size) }
            .onChange(of: proxy.size) { _, size in scene?.size = size }
        }
    }

    private var chrome: some View {
        HStack(spacing: 12) {
            Button { dismiss() } label: {
                Image(systemName: "chevron.backward")
                    .font(.title3.weight(.semibold))
                    .padding(12)
                    .background(.ultraThinMaterial, in: Circle())
            }
            .accessibilityLabel("Back")

            Text(title)
                .font(.title3.weight(.semibold))
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(.ultraThinMaterial, in: Capsule())

            Spacer(minLength: 0)

            if let spoken {
                Text(spoken)
                    .font(.title3.weight(.semibold))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(.ultraThinMaterial, in: Capsule())
                    .transition(.opacity)
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 12)
        .foregroundStyle(.primary)
    }

    private func make(size: CGSize) {
        guard scene == nil, size.width > 0 else { return }
        let loaded = CountryWorldAssets.loadScene(countryCode: countryCode)
        problems = loaded.problems
        guard let world = loaded.scene else { return }

        let built = CountryWorldScene(
            world: world,
            assets: CountryWorldAssets(countryCode: countryCode),
            size: size
        )
        built.reduceMotion = reduceMotion
        built.onSelect = { element in
            speak(element)
        }
        scene = built
    }

    /// Names and voice belong to Tiko, never to the engine or the artwork.
    ///
    /// An element's `ref` is a geography id, so the same key that names a
    /// landmark on the globe names it here — one translation, two surfaces.
    private func speak(_ element: PlacedElement) {
        let reference = element.ref ?? element.id
        let resolved = [
            "geography.landmarks.\(reference)",
            "geography.animals.\(reference)",
            "geography.objects.\(reference)",
        ]
        .map { (key: $0, value: i18n.t($0)) }
        .first { $0.value != $0.key }?
        .value ?? fallbackName(reference)

        withAnimation(.easeOut(duration: 0.2)) { spoken = resolved }
        Task { await TikoVoiceService.shared.speak(resolved, languageCode: i18n.languageCode) }
    }

    /// Until a key exists, say something a child can still use rather than an
    /// identifier with hyphens in it.
    private func fallbackName(_ reference: String) -> String {
        reference.split(separator: "-").map(\.capitalized).joined(separator: " ")
    }
}
