# Pulse

Juego de mascota virtual para Android cuyo protagonista es un humano 3D: lo alimentas, juegas con él, lo bañas y lo mandas a dormir.

<p>
  <img src="docs/img/lia_preview_face.png" width="220" alt="Lía">
  <img src="docs/img/nico_preview_face.png" width="220" alt="Nico">
</p>

## Qué hay ahora (F1, prototipo)

- **Personajes**: Lía y Nico, generados con MPFB en Blender a partir de assets CC0. Tienen esqueleto de 53 huesos y blendshapes faciales: parpadeo, sonrisa, boca, cejas…
- **Necesidades**: hambre, energía, higiene y diversión. Siguen avanzando con la app cerrada (hasta 72 h).
- **Acciones**:
  - **Comer**: una bandeja con 7 comidas que se pagan con monedas.
  - **Jugar**: un minijuego de toques con la pelota que da monedas.
  - **Bañar**: frotas con el dedo para enjabonar y luego aclaras.
  - **Dormir**: se acuesta, la habitación se hace de noche y se despierta solo.
  - **Cosquillas**: al tocar al personaje.
- **Sonido**: efectos y ambiente sintetizados en la CI, con volumen de Efectos y Ambiente y opción de silenciar en Ajustes.
- **Aspecto visual**: shader de piel propio, luz de tres puntos, sombra de contacto, animación procedural (respiración, mirada, expresiones según el ánimo) y cámara que cambia de encuadre según la acción, texturas PBR procedurales y física secundaria sutil (pelo, faldas y tronco). Detalles en [docs/ARQUITECTURA.md](docs/ARQUITECTURA.md).

## Estructura

| Ruta | Contenido |
|---|---|
| `game/` | Proyecto Godot 4.7 (`scripts/`, `shaders/`, `ui/icons/`, `assets/characters/`) |
| `tools/blender/` | Generador de personajes (`build_human.py`, presets en `characters/`) |
| `tools/ci/` | Scripts de CI: instalar Godot y Blender, validar, exportar el APK y ejecutar el emulador |
| `.github/workflows/` | `android.yml` (APK y emulador) y `assets.yml` (personajes) |

## CI

- **Android**:
  1. Genera las texturas PBR y los sonidos (`tools/ci/gen_assets.sh`), valida todos los scripts y ejecuta los tests headless.
  2. Corre el autotest de escritorio con capturas.
  3. Exporta el APK de depuración (arm64-v8a y x86_64).
  4. Lo prueba en el emulador (API 30, OpenGL ES sobre ANGLE) en tres pantallas: teléfono grande, teléfono pequeño y tableta. Si alguna captura sale en blanco, la prueba falla.

  Las capturas se publican como artefactos (`capturas-escritorio`, `capturas-emulador`).
- **Releases**: al subir una etiqueta `v*`, se publica el APK en [Releases](https://github.com/anhot11/pulse/releases), solo si pasó el emulador.
- **Personajes**: regenera `lia.glb` y `nico.glb` y sus vistas previas cuando cambia `tools/blender/`.

Pruebas locales, con Godot 4.7.2:

```sh
tools/ci/gen_assets.sh   # texturas y sonidos (requiere oggenc)
cd game
godot --headless --import
godot --headless -s res://tests/test_biosim.gd
godot -- --autotest --out=/tmp/pulse-shots
```

## Licencias de contenido

- Personajes: assets `makehuman_system_assets` (CC0). El código de MPFB solo se ejecuta en CI y no se incluye en el juego.
- Fuente Nunito: SIL Open Font License (`game/fonts/OFL.txt`).
