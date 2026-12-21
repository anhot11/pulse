class_name Fx
extends Node3D
## Efectos ligeros compatibles con gl_compatibility: chorro fino de la ducha (hilos
## semitransparentes con regueros), salpicaduras, destellos, "zzz" y toalla.

const WATER_SHADER := """
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled, specular_schlick_ggx;
uniform float speed = 3.2;
uniform float seed = 0.0;
uniform float strength = 1.0;
void fragment() {
	// Hilos de agua: transparentes, con gotas/regueros que bajan (UV.y crece hacia abajo).
	float s = sin((UV.y * 26.0 - TIME * speed * 6.0) + seed * 7.0) * 0.5 + 0.5;
	float s2 = sin((UV.y * 61.0 - TIME * speed * 11.0) + seed * 3.0) * 0.5 + 0.5;
	float edge = 1.0 - abs(UV.x - 0.5) * 2.0;
	ALBEDO = vec3(0.82, 0.93, 1.0);
	ROUGHNESS = 0.05;
	SPECULAR = 0.9;
	ALPHA = (0.18 + 0.32 * s * s2) * smoothstep(0.0, 0.6, edge) * strength * smoothstep(0.0, 0.08, UV.y);
	EMISSION = vec3(0.2, 0.28, 0.33) * s2 * strength;
}
"""

var sparkles: CPUParticles3D
var splash: CPUParticles3D
var steam: CPUParticles3D
var zzz: Label3D
var towel: MeshInstance3D
var water: Node3D

var _zzz_t := 0.0
var _streams: Array[MeshInstance3D] = []
var _water_mats: Array[ShaderMaterial] = []
var _water_on := 0.0
var _water_goal := 0.0


func _ready() -> void:
	sparkles = _make_sparkles()
	splash = _make_splash()
	steam = _make_steam()
	zzz = Label3D.new()
	zzz.text = "z Z z"
	zzz.font = load("res://fonts/Nunito.ttf")
	zzz.font_size = 72
	zzz.outline_size = 10
	zzz.modulate = Color("ffffff")
	zzz.outline_modulate = Color("8f8fd8")
	zzz.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	zzz.pixel_size = 0.0011
	zzz.visible = false
	add_child(zzz)
	# Toalla compacta doblada, de algodón terracota-coral (contrasta con la piel).
	towel = MeshInstance3D.new()
	var tm := BoxMesh.new()
	tm.size = Vector3(0.26, 0.095, 0.04)
	towel.mesh = tm
	var tmat := StandardMaterial3D.new()
	tmat.albedo_color = Color("b85648")
	tmat.roughness = 0.94
	Pbr.apply_std(tmat, "cotton", 0.18, 0.6)
	# La toalla se mueve con las manos: textura anclada al objeto, no al mundo.
	tmat.uv1_world_triplanar = false
	tmat.roughness = 0.94
	towel.material_override = tmat
	towel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	towel.visible = false
	add_child(towel)
	_build_water()
	refresh_quality()


func refresh_quality() -> void:
	var k := float(Graphics.q()["particles"])
	sparkles.amount = maxi(6, int(24 * k))
	splash.amount = maxi(8, int(40 * k))


func _build_water() -> void:
	water = Node3D.new()
	add_child(water)
	var shader := Shader.new()
	shader.code = WATER_SHADER
	# Varios hilos finos que salen del rociador en un cono estrecho.
	for i in 9:
		var a := TAU * i / 9.0
		var r := 0.03 + (i % 3) * 0.022
		var mi := MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = Vector2(0.006 + (i % 2) * 0.003, 1.0)
		mi.mesh = q
		var m := ShaderMaterial.new()
		m.shader = shader
		m.set_shader_parameter("seed", float(i) * 1.37)
		m.set_shader_parameter("speed", 2.6 + (i % 4) * 0.35)
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.set_meta("off", Vector2(cos(a) * r, sin(a) * r))
		water.add_child(mi)
		_streams.append(mi)
		_water_mats.append(m)
	water.visible = false


## Coloca el chorro desde el rociador hasta lo alto de la cabeza (no atraviesa el cuerpo).
func set_water(from: Vector3, to_y: float, on: bool) -> void:
	_water_goal = 1.0 if on else 0.0
	water.position = from
	var length := maxf(0.1, from.y - to_y)
	for mi in _streams:
		var off: Vector2 = mi.get_meta("off")
		# El cono se abre ligeramente al caer.
		mi.position = Vector3(off.x * 1.6, -length * 0.5 - 0.02, off.y * 1.6)
		mi.scale = Vector3(1, length, 1)
		mi.rotation = Vector3(-off.y * 0.6 / length, 0, off.x * 0.6 / length)
	splash.global_position = Vector3(from.x, to_y + 0.02, from.z)
	splash.emitting = on
	if steam:
		steam.global_position = Vector3(from.x, maxf(0.9, to_y - 0.35), from.z)
		if on:
			steam.visible = true
			steam.emitting = true
		else:
			clear_steam()


## Corta el vapor al instante y borra las partículas que quedaban (sin halo al secarse).
func clear_steam() -> void:
	if steam == null or not steam.emitting:
		return
	steam.restart()
	steam.emitting = false
	steam.visible = false


func water_level() -> float:
	return _water_on


func _process(delta: float) -> void:
	if zzz.visible:
		_zzz_t += delta
		zzz.modulate.a = 0.55 + 0.45 * sin(_zzz_t * 2.0)
		zzz.position.y = zzz.get_meta("base_y", zzz.position.y) + sin(_zzz_t * 1.3) * 0.04
	if absf(_water_on - _water_goal) > 0.001:
		_water_on = move_toward(_water_on, _water_goal, delta * 3.0)
		water.visible = _water_on > 0.01
		for m in _water_mats:
			m.set_shader_parameter("strength", _water_on)
	# Los hilos siempre de cara a la cámara (billboard en Y).
	var cam := get_viewport().get_camera_3d()
	if water.visible and cam:
		for mi in _streams:
			var to_cam := cam.global_position - mi.global_position
			mi.global_rotation.y = atan2(to_cam.x, to_cam.z)


func show_zzz(at: Vector3, on: bool) -> void:
	zzz.visible = on
	zzz.position = at
	zzz.set_meta("base_y", at.y)


## Toalla doblada sostenida entre ambas manos frente al pecho (nunca tapa el rostro).
func set_towel(on: bool, a := Vector3.ZERO, b := Vector3.ZERO) -> void:
	towel.visible = on
	if not on:
		return
	var mid := (a + b) * 0.5
	var x := (b - a)
	if x.length() < 0.01:
		x = Vector3.RIGHT
	# Justo entre ambas manos (a la altura del pecho), por delante del bañador sin hundirse.
	towel.global_position = mid + Vector3(0.0, 0.0, 0.055)
	var xn := x.normalized()
	var up := Vector3.UP - xn * Vector3.UP.dot(xn)
	if up.length() < 0.01:
		up = Vector3.UP
	towel.global_basis = Basis(xn, up.normalized(), xn.cross(up.normalized())) * Basis.from_scale(Vector3(clampf(x.length() / 0.26, 0.75, 1.2), 1.0, 1.0))


func _make_splash() -> CPUParticles3D:
	var p := CPUParticles3D.new()
	var mesh := QuadMesh.new()
	mesh.size = Vector2(0.012, 0.02)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(0.85, 0.95, 1.0, 0.45)
	mesh.material = m
	p.mesh = mesh
	p.amount = 40
	p.lifetime = 0.45
	p.emitting = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.06
	p.direction = Vector3.UP
	p.spread = 75.0
	p.gravity = Vector3(0, -6.0, 0)
	p.initial_velocity_min = 0.4
	p.initial_velocity_max = 0.9
	add_child(p)
	return p


func _make_sparkles() -> CPUParticles3D:
	var p := CPUParticles3D.new()
	var mesh := QuadMesh.new()
	mesh.size = Vector2(0.05, 0.05)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_texture = load("res://ui/icons/star.svg")
	m.vertex_color_use_as_albedo = true
	mesh.material = m
	p.mesh = mesh
	p.amount = 24
	p.lifetime = 1.0
	p.one_shot = true
	p.explosiveness = 0.9
	p.emitting = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.1
	p.direction = Vector3.UP
	p.spread = 80.0
	p.gravity = Vector3(0, -1.5, 0)
	p.initial_velocity_min = 0.6
	p.initial_velocity_max = 1.3
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.4
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1, 0.95, 0.6, 1))
	ramp.set_color(1, Color(1, 0.7, 1.0, 0))
	p.color_ramp = ramp
	add_child(p)
	return p


func burst_sparkles(at: Vector3) -> void:
	sparkles.global_position = at
	sparkles.restart()
	sparkles.emitting = true


## Anillo rápido de impacto cómico (nalgada) con chispas según humor.
func burst_impact(at: Vector3, angry := false) -> void:
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.04
	torus.outer_radius = 0.065
	torus.rings = 16
	torus.ring_segments = 8
	ring.mesh = torus
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color("ff4d4d") if angry else Color("ff94c2")
	mat.albedo_color.a = 0.9
	ring.material_override = mat
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ring)
	ring.global_position = at
	ring.scale = Vector3.ONE * 0.4
	var cam := get_viewport().get_camera_3d()
	if cam:
		ring.look_at(cam.global_position, Vector3.UP)
		ring.rotate_object_local(Vector3.RIGHT, PI * 0.5)
	var tw := create_tween()
	tw.tween_property(ring, "scale", Vector3.ONE * 2.6, 0.36).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(mat, "albedo_color:a", 0.0, 0.42)
	tw.tween_callback(ring.queue_free)
	burst_sparkles(at)


func _make_steam() -> CPUParticles3D:
	var p := CPUParticles3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(0.36, 0.36)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	# Bocanada radial suave: sin textura el quad se veía como un cuadrado gris.
	m.albedo_texture = radial_texture(32, 2.2)
	m.albedo_color = Color(0.96, 0.98, 1.0, 0.11)
	q.material = m
	p.mesh = q
	p.amount = 10
	p.lifetime = 2.0
	p.emitting = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(0.28, 0.15, 0.25)
	p.direction = Vector3.UP
	p.spread = 22.0
	p.gravity = Vector3(0, 0.25, 0)
	p.initial_velocity_min = 0.22
	p.initial_velocity_max = 0.45
	add_child(p)
	return p


## Textura blanca con caída radial (alpha = (1 - r)^power): vapor y estrellas redondas.
static func radial_texture(px: int, power: float) -> ImageTexture:
	var img := Image.create_empty(px, px, false, Image.FORMAT_RGBA8)
	var half := float(px) * 0.5
	for y in px:
		for x in px:
			var r := Vector2(float(x) + 0.5 - half, float(y) + 0.5 - half).length() / half
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, pow(clampf(1.0 - r, 0.0, 1.0), power)))
	return ImageTexture.create_from_image(img)
