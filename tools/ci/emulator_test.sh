#!/usr/bin/env bash
# Instala el APK en el emulador y ejecuta el autotest en varias pantallas.
# Cada perfil: etiqueta:anchoxalto:densidad:personaje
set -uo pipefail
PKG=com.anhot11.pulse
# APK con OpenGL forzado (preset "Android CI"); ver export_android.sh.
APK="${APK:-build/pulse-ci.apk}"
OUT="${OUT:-build/emulator}"
PROFILES=("phone:1080x2400:420:lia" "small:720x1280:320:nico" "tablet:1200x1920:240:maya")
mkdir -p "$OUT"
fail=0

adb wait-for-device
adb shell getprop ro.build.version.release
adb shell input keyevent 82 || true
adb shell svc power stayon true || true
adb install -r -g "$APK" || { echo "::error::no se pudo instalar el APK"; exit 1; }

for prof in "${PROFILES[@]}"; do
  IFS=: read -r label size dpi character <<<"$prof"
  dir="$OUT/$label"
  mkdir -p "$dir"
  echo "::group::autotest $label ($size @ ${dpi}dpi, $character)"
  adb shell am force-stop "$PKG"
  adb shell wm size "$size"
  adb shell wm density "$dpi"
  sleep 2
  # El render por software (ANGLE + SwiftShader) va a 1-3 fps y el recorrido completo
  # (4 cuartos, baño, armario, presets) tarda 13-35 min por pantalla según el runner: margen amplio (~50 min).
  printf '{"label":"%s","character":"%s","timeout":3000}' "$label" "$character" |
    adb shell "run-as $PKG sh -c 'mkdir -p files; rm -rf files/autotest/$label; cat > files/autotest.json; cat files/autotest.json'"
  echo
  adb logcat -c
  adb shell am start -W -n "$PKG/com.godot.game.GodotAppLauncher" >/dev/null
  status="timeout"
  for i in $(seq 1 1600); do
    sleep 2
    if adb logcat -d -s godot:V | grep -q "PULSE_AUTOTEST_DONE"; then status="done"; break; fi
    if [ "$i" -gt 10 ] && ! adb shell pidof "$PKG" >/dev/null; then status="crash"; break; fi
    if [ "$i" = 8 ]; then adb exec-out screencap -p > "$dir/screencap_arranque.png" || true; fi
  done
  adb logcat -d > "$dir/logcat.txt"
  grep -E "PULSE|ERROR|SCRIPT ERROR|FATAL|AndroidRuntime" "$dir/logcat.txt" | grep -v "^--" | head -60
  adb exec-out run-as "$PKG" tar -c -C files/autotest "$label" | tar -x -C "$OUT" || echo "::warning::no se pudieron extraer capturas de $label"
  ls -la "$dir"
  links=$(grep -c "Program linking failed" "$dir/logcat.txt" || true)
  if [ "${links:-0}" -gt 0 ]; then
    echo "::warning::$label: $links shaders no enlazaron ($(grep -o '[A-Za-z]*ShaderGLES3' "$dir/logcat.txt" | sort -u | tr '\n' ' '))"
  fi
  if [ "$status" != "done" ] || ! grep -q "PULSE_AUTOTEST_DONE ok=true" "$dir/logcat.txt"; then
    echo "::error::autotest $label: $status"
    fail=1
  fi
  echo "::endgroup::"
done

adb shell run-as "$PKG" rm -f files/autotest.json || true
adb shell wm size reset
adb shell wm density reset
exit $fail
