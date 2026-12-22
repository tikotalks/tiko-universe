import { describe, expect, it, vi } from 'vitest'
import { selectTikoSpeechVoice, speakWithTikoBrowserVoice } from './speech-voice'

function voice(lang: string, name = lang): SpeechSynthesisVoice {
  return { lang, name, default: false, localService: true, voiceURI: name } as SpeechSynthesisVoice
}

// Apple ships no Maltese voice and never has, so this is the real list.
const appleVoices = [voice('en-US', 'Samantha'), voice('ar-001', 'Majed'), voice('nl-BE', 'Ellen')]

describe('selectTikoSpeechVoice', () => {
  it('speaks Maltese with the Arabic voice instead of the English default', () => {
    const choice = selectTikoSpeechVoice('mt', appleVoices)

    expect(choice.voice?.name).toBe('Majed')
    expect(choice.lang).toBe('ar-001')
    expect(choice.borrowed).toBe(true)
  })

  it('borrows Arabic for Maltese even before the voice list has loaded', () => {
    expect(selectTikoSpeechVoice('mt-MT', [])).toEqual({ lang: 'ar', borrowed: true })
  })

  it('leaves a language with its own voice alone', () => {
    const choice = selectTikoSpeechVoice('en', appleVoices)

    expect(choice.voice?.name).toBe('Samantha')
    expect(choice.borrowed).toBe(false)
  })

  it('accepts another region of the same language before borrowing', () => {
    const choice = selectTikoSpeechVoice('nl-NL', appleVoices)

    expect(choice.voice?.name).toBe('Ellen')
    expect(choice.borrowed).toBe(false)
  })

  it('never invents a voice for a language that named no fallback', () => {
    expect(selectTikoSpeechVoice('hy', appleVoices)).toEqual({ lang: 'hy', borrowed: false })
  })
})

describe('speakWithTikoBrowserVoice', () => {
  // jsdom implements neither half of the Web Speech API, so the utterance the
  // browser would build is stubbed here.
  class StubUtterance {
    lang = ''
    rate = 1
    voice: SpeechSynthesisVoice | null = null
    constructor(public text: string) {}
  }

  it('hands the utterance the borrowed Arabic voice', () => {
    vi.stubGlobal('SpeechSynthesisUtterance', StubUtterance)
    const speak = vi.fn()
    const synthesis = { speak, cancel: vi.fn(), getVoices: () => appleVoices } as unknown as SpeechSynthesis

    expect(speakWithTikoBrowserVoice('Bonġu', 'mt', { synthesis })).toBe(true)
    expect(speak.mock.calls[0][0]).toMatchObject({ lang: 'ar-001', text: 'Bonġu' })
    expect(speak.mock.calls[0][0].voice.name).toBe('Majed')
    vi.unstubAllGlobals()
  })
})
