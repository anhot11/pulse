# Reglas del proyecto Pulse

Guía de convenciones, arquitectura y flujo de trabajo para continuar desarrollando **Pulse** en tu PC o con agentes de IA.

## 1. Git y GitHub
- Repositorio oficial: `https://github.com/anhot11/pulse` (cuenta **`anhot11`**).
- Autor de commits: `hot11 <328625378+anhot11@users.noreply.github.com>`.
- **No subir secretos ni credenciales:** nunca incluir `config.json` reales, tokens de GitHub, `relay_secret`, keystores privados ni `CLAUDE.local.md` (con rutas locales de VPS).
- **Archivos de Godot:** versionar los `*.uid` de scripts/shaders y los `*.import` de iconos y fuentes junto a su archivo de origen (así lo recomienda Godot); nunca commitear `.godot/`, `game/assets/gen/` ni los `*.import` y texturas extraídas dentro de `game/assets/` (ya están en `.gitignore`).
- **Releases limpias:** al empujar una etiqueta `v*` junto con `main`, se lanzan dos workflows; cancela el run duplicado de `main` para ahorrar minutos de CI y publica el APK solo tras validar el autotest.

## 2. Reglas técnicas obligatorias (Godot 4.7.2 + Android)
- **Motor y render:** Godot **4.7.2**, `gl_compatibility` (OpenGL ES 3), **ARM64-only**, tamaño final del APK **`< 150 MB`**.
- **Rendimiento móvil:** mantener **≥ 30 FPS** en `Ultra Bajo` (`scale = 0.62`, sin sombras dinámicas, nubes simplificadas, luces/sondas dinámicas solo en el cuarto activo).
- **Shaders seguros para Mali:**
  - Evitar `fract(sin(...))` para hashes (usar hash aritmético periódico `hash12`).
  - Proteger `atan(y, x)` contra `(0, 0)`, `pow(base, exp)` con `max(base, 1e-5)` e `inversesqrt(max(dot(v, v), 1e-8))`.
  - Cero `NaN` o `Inf`.
- **GDScript 4.7 estricto:**
  - **Prohibido** `:=` sobre accesos sin tipo a `Array`/`Dictionary` (ej. `d["k"]`, `d.get(...)`); usar tipos explícitos o `as`.
  - **Prohibido** heredar una clase interna de otra clase interna (`class A extends B` dentro del mismo `.gd`) — provoca fuga de refcounts en Godot 4.7.2 (`resources still in use at exit`). Extender clases base (`Button`, `Control`, etc.) y usar helpers estáticos.
  - Usar siempre **tabuladores** para indentación.
  - Usar `var saved_sim: Dictionary = data.get("sim", {}) if data.get("sim", null) is Dictionary else {}` — nunca `data.get("k", {}) is Dictionary and data["k"]` (falla cuando la clave no existe en partida nueva).
- **Preservar compatibilidad de partidas:** `Biosim.from_dict()` y `main._boot()` deben aceptar partidas antiguas sin claves nuevas (`skills`, `goals_done`, `country_id`, `owned_decor`, `placed_decor`, `room_lights`, `installed_apps`).
- **No borrar trabajo previo:** nunca eliminar ropa/conjuntos existentes, assets del proyecto ni mejoras de versiones anteriores (`v0.8.0`–`v0.18.0`); los objetos decorativos opcionales se controlan desde el Catálogo de Decoración (`_decor_nodes`).

## 3. Reglas de contenido y diseño
- Mantener el juego apto (**PG-13**) y respetuoso culturalmente (los 3 destinos reales: Florida, Cuba y Etiopía reflejan economía/clima/infraestructura sin estereotipos ofensivos).
- **Sin UI estilo HTML flotante** para el juego principal: barra inferior transparente con los 5 iconos RGBA + `Vestir`, interacciones directas 3D con los objetos del escenario (PC, TV, corneta, sofá, espejo, interruptores, pelota, macetas, manta, gym cuando se compra), caminar entre cuartos con `< >` o manteniendo los bordes (`≥ 0.28 s`).
- **Objetos no comprados invisibles:** si el gym u otro elemento de tienda no está comprado, no debe renderizarse ni mostrar carteles de bloqueo.
- **Zapatos:** mantener la suela apoyada en `y = 0.0` (`shoe_ground_offset()`) y verificar `shoe_poke_count() == 0` sin huecos en el tobillo.

## 4. Estructura y herramientas de prueba
- `game/` — Proyecto Godot 4.7.2 (`scripts/core`, `scripts/world`, `scripts/ui`, `shaders`, `assets`, `tests`).
- `tools/blender/` — Pipeline reproducible de Blender headless (`build_human.py`, presets de `lia`, `maya`, `nico`, `import_raw_assets.py`, `import_animations.py`).
- `tools/gen/synth_sfx.py` — Sintetizador procedural determinista de los **46 sonidos** (incluyendo pisadas reales por superficie, lluvias y bucles musicales).
- `tools/ci/` — Scripts de CI y validación local:
  - `gen_assets.sh`: genera texturas PBR y sonidos.
  - `check_local.sh`: valida todos los scripts GDScript (`--check-only`) y ejecuta `tests/test_biosim.gd` en tu PC.
  - `godot_checks.sh`: validación completa + autotest de escritorio para los 3 personajes (`Lía`, `Nico`, `Maya`).
  - `export_android.sh`: exporta APK Android ARM64.
- `tools/device/` — CLI `pulse-device` en Python (sin dependencias externas) para instalar y probar en un teléfono Android real; ver [tools/device/README.md](tools/device/README.md) y `config.example.json`.

## 5. Checklist antes de cada release
1. Ejecutar `tools/ci/check_local.sh` (`fail=0` y `test_biosim.gd: OK`).
2. Ejecutar `python3 -m py_compile tools/gen/synth_sfx.py` y `git diff --check`.
3. Verificar que `game/export_presets.cfg` incrementa `version/code` y `version/name` en ambos presets Android, y que `config/version` de `game/project.godot` coincide.
4. Revisar en las capturas de CI (`capturas-escritorio`) que `report.json` tenga `ok: true`, `errors: 0`, `sound: 46` y cero artefactos visuales en los 3 personajes.
5. Instalar y probar el APK en Android real (`tools/device/pulse-device`) antes de publicar la etiqueta/release.
