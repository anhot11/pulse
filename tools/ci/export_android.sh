#!/usr/bin/env bash
# Exporta el APK de depuración con la plantilla precompilada (sin Gradle).
set -euo pipefail
: "${GODOT:?}" "${GODOT_VERSION:?}"
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
SDK="${ANDROID_SDK_ROOT:-${ANDROID_HOME:-/usr/local/lib/android/sdk}}"
JAVA="${JAVA_HOME_17_X64:-${JAVA_HOME:-}}"
KS="$HOME/.cache/pulse-debug.keystore"
if [ ! -f "$KS" ]; then
  keytool -genkeypair -v -keystore "$KS" -storepass android -keypass android \
    -alias androiddebugkey -keyalg RSA -keysize 2048 -validity 10000 \
    -dname "CN=Android Debug,O=Android,C=US" >/dev/null
fi
export GODOT_ANDROID_KEYSTORE_DEBUG_PATH="$KS"
export GODOT_ANDROID_KEYSTORE_DEBUG_USER=androiddebugkey
export GODOT_ANDROID_KEYSTORE_DEBUG_PASSWORD=android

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
export/android/debug_keystore_user = "androiddebugkey"
export/android/debug_keystore_pass = "android"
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
ls -la "$ROOT/build/"*.apk
BT="$(ls -d "$SDK"/build-tools/* | sort -V | tail -1)"
"$BT/aapt" dump badging "$ROOT/build/pulse.apk" 2>/dev/null | head -5 || true
