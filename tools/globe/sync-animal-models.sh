#!/bin/bash
# Fills apps/globe/ios/AnimalModels from the private model store.
#
#   tools/globe/sync-animal-models.sh [store folder]
#
# The store (default $TIKO_ANIMAL_MODELS) holds models/<id>.glb and globe-match.csv, a table with the
# columns "globe id" and "morrow id" that says which model plays which animal. Only models the table
# names are copied. The models stay out of git: this repository is public and they are not.
set -euo pipefail
STORE="${1:-${TIKO_ANIMAL_MODELS:-}}"
[ -n "$STORE" ] || { echo "error: give the store folder, or set TIKO_ANIMAL_MODELS" >&2; exit 1; }
DEST="$(cd "$(dirname "$0")/../.." && pwd)/apps/globe/ios/AnimalModels"
[ -f "$STORE/globe-match.csv" ] || { echo "error: no globe-match.csv in $STORE" >&2; exit 1; }
python3 - "$STORE" "$DEST" <<'PY'
import csv, json, pathlib, shutil, struct, sys
store, dest = map(pathlib.Path, sys.argv[1:3])

def drawable(path):
    """What the app can draw: one mesh of one part, a skin of at most 32 joints, a picture, an idle clip."""
    data = path.read_bytes()
    doc = json.loads(data[20:20 + struct.unpack("<I", data[12:16])[0]])
    meshes, skins = doc.get("meshes", []), doc.get("skins", [])
    return (len(meshes) == 1 and len(meshes[0]["primitives"]) == 1 and len(skins) == 1
            and len(skins[0]["joints"]) <= 32 and len(doc.get("images", [])) == 1
            and any(clip.get("name") == "idle" for clip in doc.get("animations", [])))

usable, skipped = {}, set()
animals = {}
for row in csv.DictReader(open(store / "globe-match.csv")):
    model = row.get("morrow id", "").strip()
    if not model or not (store / "models" / f"{model}.glb").exists():
        continue
    if model not in usable:
        usable[model] = drawable(store / "models" / f"{model}.glb")
    if not usable[model]:
        skipped.add(model)
        continue
    if True:
        # The app knows an animal by its id without the kind in front of it.
        animals[row["globe id"].removeprefix("animal.")] = model
for old in dest.glob("*.glb"):
    old.unlink()
for model in sorted(set(animals.values())):
    shutil.copyfile(store / "models" / f"{model}.glb", dest / f"{model}.glb")
(dest / "models.json").write_text(json.dumps({"animals": dict(sorted(animals.items()))}, indent=1) + "\n")
print(f"{len(animals)} animals, {len(set(animals.values()))} models")
if skipped:
    print("skipped, not drawable yet (their animals keep a picture):", " ".join(sorted(skipped)))
PY
du -sh "$DEST" | cut -f1
