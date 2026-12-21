class_name Pbr
extends RefCounted
## Texturas PBR procedurales de la casa (generadas en la CI por tools/gen_textures.gd):
## por cada tipo, albedo neutro + normal + rugosidad de 512 px con compresión VRAM.
## Si faltan (proyecto sin generar), los materiales vuelven al color liso o al shader
## procedural de siempre.

const DIR := "res://assets/gen/tex/"
const KINDS := ["wood", "wall", "tiles", "fabric", "bed", "stone", "cotton", "satin"]
const MAPS := ["albedo", "normal", "rough"]
## El albedo de los materiales estándar se lee en sRGB (gris claro ≈ 0,8 lineal):
## este factor devuelve el color elegido a su tono original.
const STD_GAIN := 1.22

static var _cache := {}


static func tex(kind: String, map: String) -> Texture2D:
	var key := kind + "_" + map
	if not _cache.has(key):
		var path := DIR + key + ".png"
		_cache[key] = load(path) if ResourceLoader.exists(path) else null
	return _cache[key]


static func has(kind: String) -> bool:
	return tex(kind, "albedo") != null and tex(kind, "normal") != null and tex(kind, "rough") != null


## Texturas cargadas (de 24): lo comprueba el autotest.
static func loaded() -> int:
	var n := 0
	for k: String in KINDS:
		for m: String in MAPS:
			if tex(k, m) != null:
				n += 1
	return n


## Normales y rugosidad desde textura salvo en Ultra bajo (solo el albedo).
static func full() -> bool:
	return Graphics.preset != Graphics.ULTRA_LOW


## Materiales de shader de la casa (suelo, pared, azulejos): proyección planar en el
## espacio del mundo; tex_scale = metros que cubre la textura.
static func apply_shader(m: ShaderMaterial, kind: String, tex_scale: float) -> void:
	if not has(kind):
		m.set_shader_parameter("use_maps", false)
		return
	m.set_shader_parameter("use_maps", true)
	m.set_shader_parameter("albedo_tex", tex(kind, "albedo"))
	m.set_shader_parameter("normal_tex", tex(kind, "normal"))
	m.set_shader_parameter("rough_tex", tex(kind, "rough"))
	m.set_shader_parameter("tex_scale", tex_scale)
	m.set_shader_parameter("use_normal", full())


## Material estándar con textura triplanar en el espacio del mundo (muebles y telas,
## sin depender de las UV de las mallas generadas).
static func apply_std(m: StandardMaterial3D, kind: String, tex_scale: float, normal_scale := 1.0) -> void:
	if not has(kind):
		return
	m.set_meta("pbr_kind", kind)
	m.set_meta("pbr_normal", normal_scale)
	if not m.has_meta("pbr_color"):
		m.set_meta("pbr_color", m.albedo_color)
		m.set_meta("pbr_rough", m.roughness)
	var c: Color = m.get_meta("pbr_color")
	m.albedo_color = Color(c.r * STD_GAIN, c.g * STD_GAIN, c.b * STD_GAIN, c.a)
	m.albedo_texture = tex(kind, "albedo")
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3.ONE / tex_scale
	m.uv1_triplanar_sharpness = 4.0
	var f := full()
	m.normal_enabled = f
	m.normal_texture = tex(kind, "normal") if f else null
	m.normal_scale = normal_scale
	m.roughness_texture = tex(kind, "rough") if f else null
	m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	m.roughness = 1.0 if f else float(m.get_meta("pbr_rough"))


## Tras cambiar la calidad gráfica.
static func refresh(mats: Array) -> void:
	for m: Variant in mats:
		if m is ShaderMaterial:
			(m as ShaderMaterial).set_shader_parameter("use_normal", full())
		elif m is StandardMaterial3D and (m as StandardMaterial3D).has_meta("pbr_kind"):
			var sm := m as StandardMaterial3D
			apply_std(sm, sm.get_meta("pbr_kind"), 1.0 / sm.uv1_scale.x, sm.get_meta("pbr_normal"))
