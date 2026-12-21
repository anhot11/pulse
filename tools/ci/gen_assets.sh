#!/usr/bin/env bash
# Genera los recursos procedurales antes de importar el proyecto:
#  - texturas PBR de la casa (albedo, normal, rugosidad; 512 px, compresión VRAM),
#  - efectos y ambientes de sonido (síntesis en Python -> Ogg Vorbis con oggenc).
# Todo sale de código: nada de esto se versiona (game/assets/gen está en .gitignore).
set -euo pipefail
: "${GODOT:?}"
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
OGGENC="${OGGENC:-oggenc}"
GEN="$ROOT/game/assets/gen"
WAV="$(mktemp -d)"
trap 'rm -rf "$WAV"' EXIT

echo "::group::texturas PBR"
cd "$ROOT/game"
"$GODOT" --headless -s res://tools/gen_textures.gd 2>&1 | tee "$ROOT/build/gen_textures.log"
grep -q "PULSE_TEXTURES ok=8" "$ROOT/build/gen_textures.log"
echo "::endgroup::"

echo "::group::sonidos"
python3 "$ROOT/tools/gen/synth_sfx.py" "$WAV"
mkdir -p "$GEN/sfx"
for f in "$WAV"/*.wav; do
  "$OGGENC" -Q -q 3 -o "$GEN/sfx/$(basename "${f%.wav}").ogg" "$f"
done
ls -la "$GEN/sfx"
n=$(ls "$GEN/sfx"/*.ogg | wc -l)
[ "$n" -ge 18 ] || { echo "::error::solo $n sonidos generados"; exit 1; }
echo "::endgroup::"
