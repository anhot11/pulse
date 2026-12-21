#!/usr/bin/env bash
set -euo pipefail

# Importa y optimiza modelos 3D crudos desde assets_raw/ (o desde un Release de GitHub
# usando gh-anhot11) mediante Blender headless.
# Uso:
#   bash tools/ci/import_raw_assets.sh [RELEASE_TAG]

IN_DIR="${IN_DIR:-assets_raw}"
OUT_DIR="${OUT_DIR:-game/assets/imported}"
TARGET_TRIS="${TARGET_TRIS:-22000}"
MAX_TRIS="${MAX_TRIS:-25000}"
MAX_TEX="${MAX_TEX:-1024}"

mkdir -p "$IN_DIR" "$OUT_DIR"

if [[ $# -ge 1 && -n "$1" ]]; then
  TAG="$1"
  echo "Descargando assets crudos desde GitHub Release: $TAG (cuenta anhot11)"
  gh-anhot11 release download "$TAG" --dir "$IN_DIR" --clobber
fi

if ! command -v blender >/dev/null 2>&1; then
  echo "ERROR: blender no está instalado en esta máquina. Ejecuta tools/ci/setup_blender.sh o corre en CI." >&2
  exit 1
fi

blender --background --python tools/blender/import_raw_assets.py -- \
  --in-dir "$IN_DIR" \
  --out-dir "$OUT_DIR" \
  --target-tris "$TARGET_TRIS" \
  --max-tris "$MAX_TRIS" \
  --max-tex "$MAX_TEX"

echo "Informe generado en: $OUT_DIR/import_report.json"
