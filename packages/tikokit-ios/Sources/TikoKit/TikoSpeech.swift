import AVFoundation
import Foundation

public enum TikoSpeech {
    public static func configurePlaybackSession() {
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
            try session.setActive(true)
        } catch {
            // Speech should still attempt playback if the system refuses session changes.
        }
    }

    /// The locale Tiko speaks `appLanguageCode` in.
    ///
    /// A regional code is normalised and kept (`pt_br` -> `pt-BR`). A bare
    /// language Tiko ships gets its canonical tag from `TikoSpeechLanguage`.
    /// Anything else is returned as itself — never silently rewritten to
    /// `en-US`, which is what made Armenian speak English.
    public static func languageCode(for appLanguageCode: String) -> String {
        let parts = appLanguageCode
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "_", with: "-")
            .split(separator: "-")
            .map(String.init)
        guard let base = parts.first?.lowercased(), !base.isEmpty else {
            return TikoSpeechLanguage.en.locale
        }
        if parts.count >= 2 {
            return "\(base)-\(parts[1].uppercased())"
        }
        return TikoSpeechLanguage(rawValue: base)?.locale ?? base
    }

    /// The best `AVSpeechSynthesizer` voice this device has for a language, or
    /// `nil` when it has none.
    ///
    /// `nil` is a real answer, not an edge case: Apple has never shipped an
    /// Armenian voice, so on-device synthesis cannot speak it. Callers must
    /// surface that rather than let the synthesizer read the text in whatever
    /// voice it defaults to.
    ///
    /// A language may name one other language whose voice it borrows once the
    /// device turns out to have none of its own — Maltese borrows Arabic. That
    /// is the only way this crosses a language boundary; it never falls through
    /// to the synthesizer's default.
    public static func systemVoice(for appLanguageCode: String) -> AVSpeechSynthesisVoice? {
        let installed = AVSpeechSynthesisVoice.speechVoices()
        for group in voiceCandidateGroups(for: appLanguageCode) {
            for locale in group.locales {
                if let match = installed.first(where: { $0.language.caseInsensitiveCompare(locale) == .orderedSame }) {
                    return match
                }
            }
            // Another region of the same language still speaks it (a Belgian
            // Dutch voice still speaks Dutch).
            if let base = group.base,
               let match = installed.first(where: { $0.language.lowercased().hasPrefix("\(base)-") }) {
                return match
            }
        }
        return nil
    }

    /// Whether this device can speak the language on its own, with no network
    /// — including through a borrowed voice, as Maltese does with Arabic.
    public static func hasSystemVoice(for appLanguageCode: String) -> Bool {
        systemVoice(for: appLanguageCode) != nil
    }

    /// The languages to look a voice up in, best first: everything the
    /// requested language is published as, then — only if the device has none
    /// of those — everything its `voiceFallback` is published as.
    static func voiceCandidateGroups(for appLanguageCode: String) -> [(base: String?, locales: [String])] {
        let requested = languageCode(for: appLanguageCode)
        let base = TikoSpeechLanguage.baseCode(of: appLanguageCode)
        guard let language = TikoSpeechLanguage.resolve(appLanguageCode) else {
            return [(base, [requested])]
        }
        // A caller that asked for a specific region gets it tried first.
        let locales = language.localeCandidates.contains(requested)
            ? language.localeCandidates
            : [requested] + language.localeCandidates
        var groups: [(base: String?, locales: [String])] = [(base, locales)]
        if let fallback = language.voiceFallback {
            groups.append((fallback.rawValue, fallback.localeCandidates))
        }
        return groups
    }
}

@MainActor
public enum TikoSpeechPlaybackState {
    case idle
    case generating
    case playing
    /// Nothing on this device can speak the requested language and no audio
    /// could be fetched — the UI must say so rather than stay silent.
    case unsupportedLanguage
}
