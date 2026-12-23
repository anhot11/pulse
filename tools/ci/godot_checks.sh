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

run_autotest() {
  local label="$1"; shift
  local out="$ROOT/build/$label"
  rm -rf "$out"; mkdir -p "$out"
  echo "::group::autotest $label"
  set +e
  timeout 540 xvfb-run -a -s "-screen 0 1280x1400x24" "$GODOT" --rendering-method gl_compatibility --rendering-driver opengl3 \
    --resolution "${AUTOTEST_SIZE:-540x1170}" --position 0,0 -- --autotest "--label=$label" "--out=$out" "$@" 2>&1 | tee "$out/run.log"
  set -e
  echo "::endgroup::"
  if ! grep -q "PULSE_AUTOTEST_DONE ok=true" "$out/run.log"; then
    echo "::error::autotest $label falló: $(grep -E 'PULSE_AUTOTEST_DONE|PULSE_CHECK_FAIL' "$out/run.log" | head -5 | tr '\n' ' ')"
    return 1
  fi
  if grep -E "SCRIPT ERROR|USER SCRIPT ERROR|SHADER ERROR" "$out/run.log"; then
    echo "::error::errores de script o shader durante el autotest $label"
    return 1
  fi
  ls -la "$out"
}

status=0
run_autotest desktop --character=lia || status=1
run_autotest desktop_nico --character=nico || status=1
run_autotest desktop_maya --character=maya || status=1
AUTOTEST_SIZE=1170x540 run_autotest desktop_horizontal --character=lia --only=landscape || status=1
exit $status
