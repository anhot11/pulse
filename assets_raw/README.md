# Assets 3D crudos (`assets_raw/`)

MediaFire, Workupload y Pixeldrain suelen devolver páginas HTML o protecciones en vez de una
descarga directa desde GitHub Actions. Por eso, el pipeline reproducible lee los archivos
**ya descargados** desde esta carpeta o desde un **GitHub Release** privado/público del repo
(`anhot11/pulse`).

> Los archivos binarios grandes dentro de `assets_raw/` están ignorados en `.gitignore` para no
> inflar el repositorio Git.

## Slots esperados

| Nombre sugerido | Descripción | Origen proporcionado |
|---|---|---|
| `blender_kit43.*` | Kit de escena/objetos Blender | MediaFire |
| `personaje_femenina.*` | Modelo base femenino | Workupload |
| `movimientos_cara.zip` | Blendshapes / expresiones faciales | Catbox |
| `movimiento_ropa.*` | Rig/simulación o prendas | Pixeldrain |
| `genesis.*` | Malla base Génesis | MediaFire |
| `lily.*` | Modelo Lily | Pixeldrain |
| `sodako.*` | Modelo Sodako (complexión robusta) | Pixeldrain |

## Uso

1. Descarga manualmente los archivos en `assets_raw/` (o súbelos a un release, p. ej. `raw-assets-v1` con `gh-anhot11`).
2. Ejecuta:

```bash
# Desde archivos locales en assets_raw/:
bash tools/ci/import_raw_assets.sh

# O descargando antes desde un release de anhot11/pulse:
bash tools/ci/import_raw_assets.sh raw-assets-v1
```

3. El script `tools/blender/import_raw_assets.py`:
   - Convierte `.blend`, `.fbx`, `.glb`, `.gltf`, `.obj`, `.dae` y `.zip` a `.glb` en `game/assets/imported/`.
   - Aplica decimación controlada hacia **18k–25k triángulos** (preservando mallas con *shape keys* faciales).
   - Reduce texturas embebidas a **512–1024 px** (listas para compresión móvil ETC2/ASTC en Godot).
   - Valida que exista el esqueleto/armature y genera `game/assets/imported/import_report.json` con peso en MB y advertencias del presupuesto del APK.
