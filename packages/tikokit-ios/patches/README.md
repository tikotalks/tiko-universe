# Patches — `mlx-audio-swift`

`mlx-audio-swift-omnivoice.patch` applies to
[`Blaizzy/mlx-audio-swift`](https://github.com/Blaizzy/mlx-audio-swift) at revision
`3506fb93cc3b9e4a642079d5384eaca0373962e6`. MIT licensed. Four changes, all needed before
OmniVoice can be used the way Tiko needs it (see TIKO-062).

```bash
git clone https://github.com/Blaizzy/mlx-audio-swift.git
cd mlx-audio-swift && git checkout 3506fb93cc3b9e4a642079d5384eaca0373962e6
git apply /path/to/mlx-audio-swift-omnivoice.patch
```

## 1. `OmniVoiceModel.fromModelDirectory(_:)`

OmniVoice is the only TTS model in the package with no local-directory loader — the `case
"omnivoice"` in `TTSModel.swift` supplies a `pretrained:` closure and no `local:` one, so
`TTS.loadModel` throws `unsupportedModelType("omnivoice from local directory")`. Loading a voice
pack from R2 or an App Group container is impossible without this.

## 2. `OmniVoiceAudioTokenizer.fromModelDirectory(_:)`

The same, for the codec.

## 3. Quantized checkpoint support

`OmniVoiceConfig` decodes the `quantization` block but nothing ever applied it, so any 4-bit
checkpoint fails with:

```
unhandledKeys(path: ["audio_heads", "0"], modules: ["OmniVoiceModel", "Linear"], keys: ["biases", "scales"])
```

Fixed by calling `quantize(model:)` with a `.scales`-presence predicate before
`update(parameters:)` — exactly what `Qwen3TTS` already does — and skipping the float32 cast that
would destroy packed weights. Without this the only usable checkpoint is the 3.27 GB dense one.

## 4. `boostShortText` on `OmniVoiceGenerateParameters`

**This is the one that makes OmniVoice usable for single words.**

`estimateRuleDurationTokens` inflates any estimate below its 50-token threshold along a cube-root
curve. The intent is to stop brief text being under-estimated; for an isolated word it
over-corrects badly. For the Armenian `շուն` ("dog"):

| stage | tokens | seconds |
| --- | ---: | ---: |
| raw estimate | 7.09 | 0.43 |
| after boost | 26.07 | 1.56 |
| after 1.15 margin | 29 | 1.74 |

The word takes about 0.45 s to say, so the model is asked to fill roughly four times the audio it
has — and the package's own comment notes that over-allocation causes it to "place speech near the
end of a long target window". A native Armenian speaker confirmed sentences are correct while
isolated words are "just sounds", which is exactly this.

`boostShortText: false` skips the boost. Defaults to `true`, so nothing changes for existing
callers. The boost is present in the upstream Python reference too, so this is not a porting bug —
it is a design decision that suits sentence-length input and not word-length input.

Worth offering upstream: 3 and 4 affect anyone doing quantized or word-level OmniVoice TTS.
