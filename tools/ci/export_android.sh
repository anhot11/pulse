#!/usr/bin/env bash
# Exporta el APK de depuración con la plantilla precompilada (sin Gradle).
set -euo pipefail
: "${GODOT:?}" "${GODOT_VERSION:?}"
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
SDK="${ANDROID_SDK_ROOT:-${ANDROID_HOME:-/usr/local/lib/android/sdk}}"
JAVA="${JAVA_HOME_17_X64:-${JAVA_HOME:-}}"
# Firma: clave fija del proyecto (secretos PULSE_KEYSTORE_B64 / PULSE_KEYSTORE_PASS)
# para que cada versión pueda instalarse encima de la anterior. Sin secretos (forks)
# se genera una clave de un solo uso.
KS="$HOME/.cache/pulse-signing.keystore"
mkdir -p "$(dirname "$KS")"
if [ -n "${PULSE_KEYSTORE_B64:-}" ] && [ -n "${PULSE_KEYSTORE_PASS:-}" ]; then
  printf %s "$PULSE_KEYSTORE_B64" | base64 -d > "$KS"
  KS_USER=pulse
  KS_PASS="$(printf %s "$PULSE_KEYSTORE_PASS" | tr -d '\r\n')"
  echo "Firma: clave fija del proyecto"
else
  KS_USER=androiddebugkey
  KS_PASS=android
  [ -f "$KS" ] || keytool -genkeypair -v -keystore "$KS" -storepass android -keypass android \
    -alias androiddebugkey -keyalg RSA -keysize 2048 -validity 10000 \
    -dname "CN=Android Debug,O=Android,C=US" >/dev/null
  echo "::warning::Sin PULSE_KEYSTORE_*: APK con clave temporal (no actualiza versiones previas)"
fi
export GODOT_ANDROID_KEYSTORE_DEBUG_PATH="$KS"
export GODOT_ANDROID_KEYSTORE_DEBUG_USER="$KS_USER"
export GODOT_ANDROID_KEYSTORE_DEBUG_PASSWORD="$KS_PASS"

# Rutas del SDK y Java para el editor (el nombre del archivo cambia entre versiones).
mkdir -p "$HOME/.config/godot"
MINOR="$(echo "$GODOT_VERSION" | cut -d. -f1-2)"
for f in "editor_settings-4.tres" "editor_settings-${MINOR}.tres"; do
  cat > "$HOME/.config/godot/$f" <<EOT
[gd_resource type="EditorSettings" format=3]

[resource]
export/android/android_sdk_path = "$SDK"
export/android/java_sdk_path = "$JAVA"
export/android/debug_keystore = "$KS"
export/android/debug_keystore_user = "$KS_USER"
export/android/debug_keystore_pass = "$KS_PASS"
EOT
done

mkdir -p "$ROOT/build"
cd "$ROOT/game"
"$GODOT" --headless --export-debug "Android" "$ROOT/build/pulse.apk" 2>&1 | tee "$ROOT/build/export.log"
# Variante solo para el emulador de CI: SwiftShader Vulkan se cae, así que arranca
# directamente en OpenGL ES (Compatibility). Los intents no pasan argumentos a Godot.
"$GODOT" --headless --export-debug "Android CI" "$ROOT/build/pulse-ci.apk" 2>&1 | tee -a "$ROOT/build/export.log"
test -s "$ROOT/build/pulse.apk"
test -s "$ROOT/build/pulse-ci.apk"
rm -f "$KS"
ls -la "$ROOT/build/"*.apk
BT="$(ls -d "$SDK"/build-tools/* | sort -V | tail -1)"
"$BT/aapt" dump badging "$ROOT/build/pulse.apk" 2>/dev/null | head -5 || true
# Huella del certificado: debe ser la misma en todas las versiones publicadas.
"$BT/apksigner" verify --print-certs "$ROOT/build/pulse.apk" | grep -i "SHA-256" | tee "$ROOT/build/cert.txt"
