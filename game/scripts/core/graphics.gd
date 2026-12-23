class_name Graphics
extends Node
## Perfiles gráficos para gl_compatibility (de Ultra Bajo a Alto), límite de FPS y
## contador. El perfil activo se consulta desde cualquier sitio con Graphics.q().

signal changed

const ULTRA_LOW := "ultra_low"
const LOW := "low"
const MEDIUM := "medium"
const HIGH := "high"
const ORDER := [ULTRA_LOW, LOW, MEDIUM, HIGH]

## fps: límite por defecto; scale: resolución 3D; msaa: 0/2/4; shadow: tamaño del atlas
## (0 = solo sombra de contacto); skin: "lite"/"full"; particles: fracción; mip_bias:
## sesgo de mipmaps (1.0 ≈ texturas a la mitad); wet_normal: agua escurriendo con mapa
## de normales; physics_hz: frecuencia de Euphoria Lite; physics_full: también brazos.
## Luz y acabado: soft_shadow 0 duras / 1 PCF suave / 2 PCF muy suave; tonemap 0 lineal /
## 1 filmic / 2 ACES; white: blanco de la curva; exposure, contrast y saturation van
## calibrados con ella (ACES ya da contraste y satura: 1.0 y 0.96); reflections: reflejos
## del cielo en superficies; spec: brillo especular de suelos, azulejos y tele (0..1);
## wet_spec: brillo extra de la piel mojada; window_light: luz cálida de las ventanas;
## cloud_detail: capas de nubes procedurales (0.0 una capa, 0.5 dos, 1.0 tres FBM).
const PRESETS := {
	ULTRA_LOW: {"name": "Ultra Bajo", "fps": 30, "scale": 0.62, "msaa": 0, "shadow": 0, "skin": "lite",
		"particles": 0.3, "mip_bias": 1.0, "wet_normal": false, "physics_hz": 30.0, "physics_full": false,
		"glow": false, "soft_shadow": 0, "tonemap": 0, "white": 6.0, "exposure": 0.92, "contrast": 1.0, "saturation": 1.0,
		"reflections": false, "spec": 0.25, "wet_spec": 0.15, "window_light": false, "cloud_detail": 0.0},
	LOW: {"name": "Bajo", "fps": 30, "scale": 0.78, "msaa": 0, "shadow": 1024, "skin": "lite",
		"particles": 0.6, "mip_bias": 0.5, "wet_normal": true, "physics_hz": 60.0, "physics_full": true,
		"glow": false, "soft_shadow": 0, "tonemap": 1, "white": 6.0, "exposure": 0.85, "contrast": 1.06, "saturation": 1.0,
		"reflections": false, "spec": 0.55, "wet_spec": 0.35, "window_light": false, "cloud_detail": 0.5},
	MEDIUM: {"name": "Medio", "fps": 60, "scale": 0.90, "msaa": 0, "shadow": 1024, "skin": "full",
		"particles": 1.0, "mip_bias": 0.0, "wet_normal": true, "physics_hz": 60.0, "physics_full": true,
		"glow": true, "soft_shadow": 1, "tonemap": 2, "white": 16.0, "exposure": 0.86, "contrast": 1.0, "saturation": 0.96,
		"reflections": true, "spec": 0.75, "wet_spec": 0.5, "window_light": false, "cloud_detail": 1.0},
	HIGH: {"name": "Alto", "fps": 60, "scale": 1.0, "msaa": 0, "shadow": 2048, "skin": "full",
		"particles": 1.0, "mip_bias": 0.0, "wet_normal": true, "physics_hz": 60.0, "physics_full": true,
		"glow": false, "soft_shadow": 1, "tonemap": 2, "white": 16.0, "exposure": 0.86, "contrast": 1.0, "saturation": 0.96,
		"reflections": true, "spec": 0.9, "wet_spec": 0.85, "window_light": true, "cloud_detail": 1.0},
}
const FPS_CHOICES := [30, 45, 60]

static var preset := MEDIUM
static var max_fps := 60
static var show_fps := false
static var _instance: Graphics


static func q() -> Dictionary:
	return PRESETS[preset]


static func instance() -> Graphics:
	return _instance


func _enter_tree() -> void:
	_instance = self


func _exit_tree() -> void:
	if _instance == self:
		_instance = null


## Perfil recomendado para el dispositivo: Bajo en Android, Ultra Bajo con poca RAM
## o GPU de gama baja; Medio en escritorio.
static func detect() -> String:
	if not OS.has_feature("mobile"):
		return MEDIUM
	var ram := float(OS.get_memory_info().get("physical", 0))
	var gpu := RenderingServer.get_video_adapter_name().to_lower()
	var weak := false
	for k in ["mali-4", "mali-t", "mali-g31", "mali-g51", "mali-g52", "adreno (tm) 3", "adreno (tm) 4",
			"adreno (tm) 50", "adreno (tm) 51", "adreno (tm) 60", "powervr", "swiftshader", "llvmpipe"]:
		if gpu.contains(k):
			weak = true
	if (ram > 0.0 and ram < 3.2e9) or weak:
		return ULTRA_LOW
	return LOW


func load_settings(s: Dictionary) -> void:
	preset = str(s.get("preset", detect()))
	if not PRESETS.has(preset):
		preset = detect()
	max_fps = int(s.get("max_fps", q()["fps"]))
	show_fps = bool(s.get("show_fps", false))


func to_dict() -> Dictionary:
	return {"preset": preset, "max_fps": max_fps, "show_fps": show_fps}


func set_preset(p: String) -> void:
	if not PRESETS.has(p):
		return
	preset = p
	max_fps = int(q()["fps"])
	apply()


func set_max_fps(f: int) -> void:
	max_fps = f
	apply()


func set_show_fps(on: bool) -> void:
	show_fps = on
	changed.emit()


func apply() -> void:
	var d := q()
	Engine.max_fps = max_fps
	var vp := get_viewport()
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	vp.scaling_3d_scale = float(d["scale"])
	var m: int = d["msaa"]
	vp.msaa_3d = Viewport.MSAA_2X if m == 2 else (Viewport.MSAA_4X if m == 4 else Viewport.MSAA_DISABLED)
	vp.texture_mipmap_bias = float(d["mip_bias"])
	var sh: int = d["shadow"]
	if sh > 0:
		# En Alto (2048) usar profundidad de 24 bits (is_16bits = false) evita cuantización
		# y parpadeo de sombras bajo superficies horizontales cercanas al suelo (cama).
		RenderingServer.directional_shadow_atlas_set_size(sh, sh < 2048)
		var soft: int = d["soft_shadow"]
		RenderingServer.directional_soft_shadow_filter_set_quality(
			RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM if soft >= 2
			else (RenderingServer.SHADOW_QUALITY_SOFT_LOW if soft == 1 else RenderingServer.SHADOW_QUALITY_HARD))
	changed.emit()
