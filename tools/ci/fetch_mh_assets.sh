#!/usr/bin/env bash
# Descarga el paquete CC0 makehuman_system_assets (con espejo de respaldo).
set -euo pipefail
dest="${1:?ruta de destino del zip}"
[[ -s "$dest" ]] && { echo "assets ya en caché: $dest"; exit 0; }
mkdir -p "$(dirname "$dest")"
for host in files files2; do
  if curl -fL --retry 3 -o "$dest.part" "https://${host}.makehumancommunity.org/asset_packs/makehuman_system_assets/makehuman_system_assets_cc0.zip"; then
    mv "$dest.part" "$dest"; ls -lh "$dest"; exit 0
  fi
done
echo "no se pudo descargar makehuman_system_assets" >&2; exit 1
