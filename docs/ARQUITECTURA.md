# Arquitectura de Pulse

Pulse es un juego de mascota virtual para Android cuyo protagonista es un humano 3D: lo alimentas, juegas con él, lo bañas y lo mandas a dormir. Este documento resume las decisiones técnicas tomadas a partir de las dos investigaciones del proyecto (la extensa en PDF y la corta en texto) y lo que se verificó al arrancar (2026-12-20).

## Decisión de stack

| Pieza | Elección | Motivo |
|---|---|---|
| Motor | **Godot 4.7.2-stable** | Recomendación de la investigación extensa. Todo es texto plano (`.tscn`, `.gd`, `.gdshader`), se exporta por CLI sin editor y trae de serie animación, esqueletos, UI, partículas y física, que un juego de minijuegos necesita. La investigación corta proponía Filament, pero reconoce que Godot gana cuando el juego prioriza minijuegos e interacción. 4.7.2 es el parche maduro de la rama 4.7 (ya existe 4.8, salió el 2026-12-10). |
| Renderizador | **Mobile (Vulkan)** con **fallback automático a Compatibility (OpenGL ES 3.0)** | Calidad en móviles modernos sin romper en GPUs viejas ni en el emulador de CI (render por software). Todos los shaders propios deben funcionar en ambos. |
| Lógica de simulación | **GDScript ahora → Rust (GDExtension, gdext 0.5.x) después** | El núcleo biológico (`Biosim`) es código puro, sin nodos, con una API pequeña, para portarlo a Rust tal cual cuando el rendimiento lo pida. Empezar en GDScript acelera el primer prototipo jugable. |
| Personaje | **MPFB 2.0.18 en Blender 5.2.6 headless**, assets `makehuman_system_assets` **CC0** | Malla humana paramétrica de dominio público, rig `game_engine` de 53 huesos, blendshapes faciales. MB-Lab descartado por AGPL. El código de MPFB (GPLv3) solo se ejecuta en CI y nunca entra en el APK: al APK solo llega el `.glb` generado (CC0). |
| Build y pruebas | **GitHub Actions**: export con plantilla precompilada + **emulador Android** con capturas en varias resoluciones | La VPS de desarrollo no tiene recursos para Godot ni Blender. |

Descartado, tal como concluyen las dos investigaciones: WebView (Three.js/Babylon.js), motor propio Vulkan/GLES y Rust+wgpu puro.

### PhoriaSandbox (lucsss86/PhoriaSandbox)

Referencia de arquitectura, **no de código**: es GPL-3.0, así que no se copia nada. Se adoptan sus ideas:

- Godot 4.7.2 + CI que descarga editor y plantilla Android precompilados.
- Cómputo pesado en nativo (Rust) cuando haga falta; GDScript para escenas y UI.
- Disciplina gráfica móvil: compresión ETC2/ASTC, sombras direccionales acotadas, sin efectos de pantalla caros.

## Estrategias para que se vea bien

1. **Shader de piel propio** (`skin.gdshader`): difuso con *wrap lighting* por canal (aproximación analítica del *pre-integrated skin*: la luz roja "sangra" en la zona de penumbra), especular suave y brillo de borde. Funciona en Mobile y Compatibility.
2. **Iluminación de tres puntos** (clave cálida con sombras suaves, relleno frío, contraluz), cielo procedural para la luz ambiente, tonemapping filmico y glow suave.
3. **Sombra de contacto falsa** bajo los pies (quad con degradado), porque Mobile y Compatibility no tienen SSAO.
4. **Animación procedural**: respiración, balanceo, parpadeo, mirada que sigue al dedo, expresiones por blendshapes según el estado de ánimo.
5. **Cámara con encuadres por acción** (cuerpo completo en reposo, primer plano al comer) con transiciones suaves.
6. **UI vectorial** (iconos SVG, fuente Nunito OFL) adaptable a cualquier relación de aspecto.
8. **Texturas PBR procedurales** (`game/tools/gen_textures.gd`, generadas en la CI): madera, yeso, azulejos, tela, ropa de cama y piedra, de 512 px, con albedo, normal y rugosidad sin costuras. Se importan con compresión VRAM (ETC2/ASTC en Android) y mipmaps. El suelo, las paredes y los azulejos las proyectan en espacio del mundo (`pbr.gdshaderinc`); las telas y la encimera usan triplanar. En Ultra bajo solo se usa el albedo.
9. **Sonido sintetizado en la CI** (`tools/gen/synth_sfx.py` → `oggenc`): pasos, llave, puerta, ducha, frotar, secado, masticar, pelota, clics, risas y ambiente de día y de noche (17 `.ogg`). Hay dos buses (Efectos y Ambiente) con volumen y opción de silenciar en Ajustes.
10. **Física secundaria sutil** (`jiggle.gdshaderinc` y `Human._update_secondary`): unos muelles amortiguados, movidos por la aceleración del cuerpo, desplazan unos milímetros el pecho y los glúteos y unos centímetros el vuelo de las faldas y el pelo. Piel y ropa comparten las mismas máscaras corporales, así que la ropa acompaña a la piel sin atravesarla. En Ultra bajo se simula a 30 Hz y solo el tronco.
11. **Verificación visual en CI**: el juego tiene un modo `autotest` que recorre todas las acciones y guarda capturas; el emulador lo ejecuta en tres tamaños de pantalla (teléfono grande, teléfono pequeño, tableta) y sube las capturas como artefacto.

## Contenido

El personaje siempre va vestido (como mínimo con ropa interior en el futuro sistema de capas). No hay contenido sexual: el aseo (ducha, afeitado, vello) se trata de forma realista pero no explícita.

## Fases

- **F1 – Prototipo jugable (en curso):** personaje MPFB, habitación, necesidades (hambre, energía, higiene, diversión), comer, jugar (minijuego de pelota), bañar, dormir, guardado con simulación *offline*, CI con emulador.
- **F2 – Núcleo en Rust:** `biosim_core` vía gdext, morph de peso/músculo según la dieta, más blendshapes faciales.
- **F3 – Realismo:** mapa de estado biológico (sudor, suciedad, rubor, ojeras) en el shader de piel, crecimiento y afeitado de barba (shell texturing + máscara UV), ropa por capas con máscaras de ocultación.
- **F4 – Contenido:** más habitaciones, minijuegos, tienda, ropa, notificaciones locales.
