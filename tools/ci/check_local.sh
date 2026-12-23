#!/usr/bin/env bash
# Validación local rápida de Pulse (sin Xvfb): valida todos los scripts GDScript
# y ejecuta las pruebas unitarias de Biosim/Catalog usando Godot 4.7.2.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
GODOT="${GODOT:-/tmp/godot/Godot_v4.7.2-stable_linux.x86_64}"
# /tmp se vacía al reiniciar: se acepta también una copia persistente.
[ -x "$GODOT" ] || GODOT="$HOME/.local/bin/godot-4.7.2"

if [ ! -x "$GODOT" ]; then
  echo "Godot no encontrado en $GODOT. Define GODOT=/ruta/al/binario o usa tools/ci/setup_godot.sh." >&2
  exit 1
fi

cd "$ROOT/game"
"$GODOT" --headless --import >/tmp/pulse_local_import.log 2>&1 || true

fail=0
count=0
while IFS= read -r f; do
  count=$((count + 1))
  if ! out="$("$GODOT" --headless --check-only --script "res://$f" 2>&1)" || grep -qE "SCRIPT ERROR|Parse Error|ERROR:" <<<"$out"; then
    echo "FAIL: $f"
    echo "$out"
    fail=1
  fi
done < <(find scripts tests -name '*.gd' | sort)

echo "Checked $count scripts, fail=$fail"
"$GODOT" --headless -s res://tests/test_biosim.gd
exit "$fail"
