/**
 * Which browser voice speaks a Tiko language.
 *
 * The browser's own answer is `utterance.lang` plus whatever voice it feels
 * like: hand it `mt` and, since no platform ships a Maltese voice, it reads
 * Maltese in the default voice — English. This is the same rule TikoKit's
 * `TikoSpeech.systemVoice(for:)` applies on iOS, kept in one place so the two
 * cannot drift.
 */

/**
 * The language whose voice a language borrows when the device has none of its
 * own.
 *
 * Maltese is the only entry and it is not a guess: it is a Semitic language
 * written in Latin script, so an Arabic voice's vowels and consonants land far
 * closer to it than an English voice's. Armenian gets no entry — nothing on
 * offer sounds like it, and silence the UI can explain beats a wrong language.
 *
 * This is a synthesizer fallback only. Atlas has a real Maltese voice and is
 * still asked in `mt`.
 */
const VOICE_FALLBACK_LANGUAGE: Record<string, string> = { mt: 'ar' }

export interface TikoSpeechVoiceChoice {
  /** The tag to set on the utterance. */
  lang: string
  /** The voice to speak with, when the device turned out to have a matching one. */
  voice?: SpeechSynthesisVoice
  /** Whether this is another language's voice standing in. */
  borrowed: boolean
}

function baseCode(language: string): string {
  return language.trim().toLowerCase().replace(/_/g, '-').split('-')[0]
}

function matchVoice(language: string, voices: readonly SpeechSynthesisVoice[]): SpeechSynthesisVoice | undefined {
  const requested = language.trim().toLowerCase().replace(/_/g, '-')
  const base = baseCode(language)
  return voices.find(voice => voice.lang.toLowerCase().replace(/_/g, '-') === requested)
    // Another region of the same language still speaks it (a Belgian Dutch
    // voice still speaks Dutch).
    ?? voices.find(voice => baseCode(voice.lang) === base)
}

/**
 * The voice to speak `language` with, preferring the device's own voice for it
 * and only then the language it borrows from.
 *
 * An empty `voices` list is normal — Chrome populates it asynchronously — so a
 * language with a fallback still gets the fallback tag, which is closer than
 * letting the browser default to English.
 */
export function selectTikoSpeechVoice(
  language: string,
  voices: readonly SpeechSynthesisVoice[]
): TikoSpeechVoiceChoice {
  const own = matchVoice(language, voices)
  if (own) return { lang: own.lang, voice: own, borrowed: false }

  const fallback = VOICE_FALLBACK_LANGUAGE[baseCode(language)]
  if (!fallback) return { lang: language, borrowed: false }

  const borrowed = matchVoice(fallback, voices)
  return borrowed
    ? { lang: borrowed.lang, voice: borrowed, borrowed: true }
    : { lang: fallback, borrowed: true }
}

/** Speaks `text` with the best voice this device has for `language`. */
export function speakWithTikoBrowserVoice(
  text: string,
  language: string,
  options: { synthesis?: SpeechSynthesis; rate?: number } = {}
): boolean {
  const synth = options.synthesis ?? globalThis.speechSynthesis
  if (!synth || !('SpeechSynthesisUtterance' in globalThis)) return false

  const utterance = new SpeechSynthesisUtterance(text)
  const choice = selectTikoSpeechVoice(language, synth.getVoices?.() ?? [])
  utterance.lang = choice.lang
  if (choice.voice) utterance.voice = choice.voice
  utterance.rate = options.rate ?? 1
  synth.cancel()
  synth.speak(utterance)
  return true
}
