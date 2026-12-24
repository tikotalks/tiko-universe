# Animal models

The living animals of Tiko Globe: one skinned `.glb` per model, and `models.json`, which says which
animal each model plays.

The models are **not in this repository**. They come from a private store, and this folder ignores
them (`.gitignore`). Without them the app still builds and runs: every animal keeps its picture.

To fill the folder on a machine that has the models:

```sh
tools/globe/sync-animal-models.sh <store folder>     # or set TIKO_ANIMAL_MODELS
```

`models.json` is written by that script from its match table. Its shape:

```json
{ "animals": { "african-savanna-elephant": "elephant", "asian-elephant": "elephant" } }
```

A model must have one mesh of one part, one skin with at most 32 joints, one embedded picture, and a
clip named `idle`. The script leaves out models that do not, and says which.
