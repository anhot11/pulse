# Pulse

Juego de simulación de vida 3D para Android (Godot **4.7.2**, `gl_compatibility`, ARM64). Cuida a tu personaje (**Lía**, **Maya** o **Nico**), elige en qué lugar del mundo nace, camina de forma continua entre los 5 espacios de la casa y el patio, viste conjuntos personalizables, decora a tu gusto, usa la PC estilo Windows XP y progresa en habilidades y objetivos.

<p>
  <img src="docs/img/lia_preview_face.png" width="220" alt="Lía">
  <img src="docs/img/nico_preview_face.png" width="220" alt="Nico">
</p>

## Reglas para continuar en PC

Consulta **[PROJECT_RULES.md](PROJECT_RULES.md)** antes de hacer cambios o subir releases (convenciones de GDScript 4.7, shaders seguros para Mali, presupuesto `< 150 MB`, flujo de CI y checklist).

## Características principales (v0.18.0)

- **Inicio cinematográfico y 3 países reales (`countries_config.gd`):** carrera biológica → mapa mundi clásico sobre mesa de madera (**Florida**, **Cuba**, **Etiopía**) → 3 escenas de nacimiento distintas. Cada país regula ingresos, raciones, catálogo, clima, apps y cortes eléctricos.
- **Casa continua y Patio exterior:** 5 espacios unidos (**Baño**, **Dormitorio**, **Sala**, **Cocina**, **Patio**), caminata continua entre cuartos con `< >` o manteniendo los bordes laterales (`≥ 0.28 s`), carrera, animación biomecánica `Idle ↔ Walk ↔ Run` y **46 sonidos procedurales** (pisadas reales por superficie: madera, baldosa, césped y húmedo).
- **Dirección de arte realista y luz nocturna:** **ACES** equilibrado, nubes **FBM** en 3 capas con *silver lining*, córnea húmeda, AO de contacto, iluminación cálida `2700K–3000K` con **interruptores 3D por cuarto** (dormir apaga solo el dormitorio), luces/sondas por cuarto activo y precalentamiento de shaders en pantalla de carga.
- **Interactividad 3D directa:** toca **PC**, **TV** (5 canales), **corneta** (bailar), **sofá** (descansar / ver TV), **espejo del baño**, **interruptores**, **pelota**, **macetas**, **manta de estrellas** y **gym del patio** (solo visible cuando se compra: mancuernas en mano, sentadillas, dominadas y saco oscilante).
- **Objetivos, Habilidades y Decoración:** panel **Objetivos & Habilidades** (diarias + metas + `Trabajo`, `Cocina`, `Físico`, `Jardinería`) y **Catálogo de Decoración** para mantener la casa limpia y colocar los objetos que quieras.
- **PC Windows XP (`Bliss`) y Celular Pulse:** 10 iconos nuevos, **Store** para instalar apps opcionales (`WallpaperEngine`, `Antivirus`, `Media Player`, `Tragaperras Web`), **Antivirus**, **Notepad** con enlaces web clicables, navegador **Internet XP** con webs (`autos-pulse.xp`, `celulares.xp`, `tienda.xp`, `casino-xp.xp` embebida sin flotar, `noticias.xp`, `juegos.xp`, `salud.xp`) y **Celular Pulse** con `ComidaYa` y `Salud & Gym`.
- **Armario minimalista y ropa:** conjuntos completos, ropa interior separable (`CONJUNTO · ARRIBA · ABAJO`), zapatos sin hueco (`shoe_poke_count() == 0`) y suela alineada en `y = 0.0`.
- **Orientación vertical y horizontal (`SENSOR`):** cámara y HUD adaptativos.

## Estructura

| Ruta | Contenido |
|---|---|
| `game/` | Proyecto Godot 4.7.2 (`scripts/`, `shaders/`, `ui/icons/`, `assets/`) |
| `tools/blender/` | Pipeline Blender headless (`build_human.py`, `characters/`, importadores) |
| `tools/gen/synth_sfx.py` | Generador procedural determinista de los 46 sonidos |
| `tools/ci/` | Validación local (`check_local.sh`), CI (`godot_checks.sh`, `gen_assets.sh`), exportación (`export_android.sh`) y emulador (`emulator_test.sh`) |
| `tools/device/` | CLI `pulse-device` (sin secretos) para probar APKs en teléfono Android real ([README](tools/device/README.md)) |
| `.github/workflows/` | `android.yml` (build/autotest/APK/release) y `assets.yml` (personajes) |
| `docs/` | Arquitectura técnica (`ARQUITECTURA.md`) y vistas previas |

## Cómo probar en tu PC

Con **Godot 4.7.2** instalado:

```sh
# 1. Generar texturas PBR y sonidos (requiere python3 y oggenc)
tools/ci/gen_assets.sh

# 2. Validar todos los scripts y tests unitarios
GODOT=/ruta/a/godot tools/ci/check_local.sh

# 3. Correr autotest visual completo con capturas
cd game
/ruta/a/godot --rendering-method gl_compatibility --rendering-driver opengl3 -- --autotest --out=/tmp/pulse-shots
```

Para pruebas en un teléfono Android real a través de túnel autenticado, revisa [`tools/device/README.md`](tools/device/README.md) (copia `config.example.json` a `~/.config/om-device/config.json` con tus credenciales locales).

## Licencias de contenido

- Personajes: assets `makehuman_system_assets` (CC0). El código de MPFB solo se ejecuta en CI y no se incluye en el juego.
- Fuente Nunito: SIL Open Font License (`game/fonts/OFL.txt`).
- Icono del celular (`game/assets/ui/icons/phone.png`): [Flaticon n.º 3715415](https://www.flaticon.com/free-icon/_3715415), licencia gratuita con atribución.
- Tacones rojos de la tragaperras (`sym_heels.png`): *Red High Heel Pumps*, de Almighty1 en Wikipedia, dominio público.
- Iconos de la darkweb (`game/ui/icons/dw_*.svg`): [game-icons.net](https://game-icons.net), de Lorc y Delapouite, CC BY 3.0 (sin fondo). Icono `darkweb.png`: [Flaticon n.º 6876149](https://www.flaticon.com/free-icon/_6876149), licencia gratuita con atribución.
- Logotipo de Tor (`xp_icons/tor.png`): The Tor Project, CC BY-SA 3.0 US. Marca registrada de The Tor Project; el juego no tiene relación con ellos.
- Las webs, agencias y emblemas de la darkweb del juego son ficción.
- Logotipos de Windows y de Google Play (`game/assets/ui/os/`): marcas de Microsoft y de Google, usadas como parodia; el juego no tiene relación con ellas. Revisar antes de publicar en una tienda de apps.
