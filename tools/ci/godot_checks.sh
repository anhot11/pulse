#!/usr/bin/env bash
# Importa el proyecto, valida todos los scripts, ejecuta los tests y el autotest
# de escritorio (OpenGL por software en Xvfb).
set -euo pipefail
: "${GODOT:?}"
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
mkdir -p "$ROOT/build"
cd "$ROOT/game"

echo "::group::import"
"$GODOT" --headless --import 2>&1 | tee "$ROOT/build/import.log"
echo "::endgroup::"

echo "::group::scripts"
bad=0
while IFS= read -r f; do
  if ! out="$("$GODOT" --headless --check-only --script "res://$f" 2>&1)" || grep -qE "SCRIPT ERROR|Parse Error|ERROR:" <<<"$out"; then
    echo "::error file=game/$f::$(grep -E 'ERROR|Error' <<<"$out" | head -3 | tr '\n' ' ')"
    echo "$out"
    bad=1
  else
    echo "ok $f"
  fi
done < <(find . -name '*.gd' -not -path './.godot/*' | sed 's|^\./||' | sort)
[ "$bad" = 0 ]
echo "::endgroup::"

echo "::group::tests"
"$GODOT" --headless -s res://tests/test_biosim.gd
echo "::endgroup::"

echo "::group::autotest escritorio"
OUT="$ROOT/build/desktop"
rm -rf "$OUT"; mkdir -p "$OUT"
set +e
timeout 300 xvfb-run -a -s "-screen 0 1280x1400x24" "$GODOT" --rendering-method gl_compatibility --rendering-driver opengl3 \
  --resolution 540x1170 --position 0,0 -- --autotest --label=desktop "--out=$OUT" 2>&1 | tee "$OUT/run.log"
set -e
echo "::endgroup::"
grep -q "PULSE_AUTOTEST_DONE ok=true" "$OUT/run.log"
if grep -E "SCRIPT ERROR|USER SCRIPT ERROR" "$OUT/run.log"; then
  echo "::error::errores de script durante el autotest"
  exit 1
fi
ls -la "$OUT"
