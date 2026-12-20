#!/usr/bin/env bash
# Instala Blender (headless) y la extensión MPFB. Exporta BLENDER al entorno de GitHub.
set -euo pipefail
: "${BLENDER_VERSION:?}" "${MPFB_VERSION:?}"
cache="$HOME/.cache/pulse-blender"
mkdir -p "$cache"
series="${BLENDER_VERSION%.*}"
tarball="blender-${BLENDER_VERSION}-linux-x64.tar.xz"
if [[ ! -s "$cache/$tarball" ]]; then
  curl -fL --retry 4 -o "$cache/$tarball" "https://download.blender.org/release/Blender${series}/${tarball}"
fi
mkdir -p /tmp/blender
tar -xf "$cache/$tarball" -C /tmp/blender --strip-components=1
BLENDER=/tmp/blender/blender
"$BLENDER" --version | head -1

rm -rf /tmp/mpfb2
git clone --quiet --depth 1 --branch "v${MPFB_VERSION}" https://github.com/makehumancommunity/mpfb2 /tmp/mpfb2
(cd /tmp/mpfb2/src/mpfb && rm -f /tmp/mpfb.zip && zip -qr /tmp/mpfb.zip .)
"$BLENDER" -b --factory-startup --command extension install-file --repo user_default --enable /tmp/mpfb.zip

if [[ -n "${GITHUB_ENV:-}" ]]; then echo "BLENDER=$BLENDER" >> "$GITHUB_ENV"; fi
