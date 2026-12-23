#!/usr/bin/env bash
# Descarga el editor de Godot y las plantillas de exportación (con caché).
set -euo pipefail
: "${GODOT_VERSION:?}"
CACHE="${HOME}/.cache/pulse-godot"
mkdir -p "$CACHE"
BASE="https://github.com/godotengine/godot/releases/download/${GODOT_VERSION}-stable"
EDITOR_ZIP="Godot_v${GODOT_VERSION}-stable_linux.x86_64.zip"
TPZ="Godot_v${GODOT_VERSION}-stable_export_templates.tpz"
[ -f "$CACHE/$EDITOR_ZIP" ] || curl -fsSL --retry 3 -o "$CACHE/$EDITOR_ZIP" "$BASE/$EDITOR_ZIP"
if [ "${WITH_TEMPLATES:-1}" = 1 ]; then
  [ -f "$CACHE/$TPZ" ] || curl -fsSL --retry 3 -o "$CACHE/$TPZ" "$BASE/$TPZ"
  TDIR="$HOME/.local/share/godot/export_templates/${GODOT_VERSION}.stable"
  mkdir -p "$TDIR"
  unzip -q -o -j "$CACHE/$TPZ" 'templates/android_*' 'templates/version.txt' -d "$TDIR"
  ls -la "$TDIR"
fi
mkdir -p /tmp/godot
if command -v unzip >/dev/null; then
  unzip -q -o "$CACHE/$EDITOR_ZIP" -d /tmp/godot
else
  python3 -m zipfile -e "$CACHE/$EDITOR_ZIP" /tmp/godot
fi
GODOT="/tmp/godot/Godot_v${GODOT_VERSION}-stable_linux.x86_64"
chmod +x "$GODOT"
"$GODOT" --version
echo "GODOT=$GODOT" >> "${GITHUB_ENV:-/dev/null}"
