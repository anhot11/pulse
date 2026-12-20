class_name Room
extends Node3D
## Habitación construida por código: suelo, paredes, ventana, muebles sencillos,
## iluminación de tres puntos y entorno (tonemap filmico + glow).

const FLOOR_SHADER := preload("res://shaders/floor.gdshader")
const WALL_SHADER := preload("res://shaders/wall.gdshader")
const SHADOW_SHADER := preload("res://shaders/contact_shadow.gdshader")

var key_light: DirectionalLight3D
var fill_light: OmniLight3D
var rim_light: DirectionalLight3D
var lamp_light: OmniLight3D
var env: Environment
var window_mat: StandardMaterial3D
var contact_shadow: MeshInstance3D

var _night := 0.0


func _ready() -> void:
	_build_environment()
	_build_lights()
	_build_geometry()
	set_night(0.0)


func _build_environment() -> void:
	env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("fff6ec")
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color("9cc8ff")
	sky_mat.sky_horizon_color = Color("ffe2c6")
	sky_mat.ground_bottom_color = Color("6b4a3a")
	sky_mat.ground_horizon_color = Color("e8c2a4")
	sky.sky_material = sky_mat
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.55
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.05
	env.tonemap_white = 6.0
	env.glow_enabled = true
	env.glow_intensity = 0.35
	env.glow_bloom = 0.04
	env.glow_hdr_threshold = 1.1
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.08
	env.adjustment_contrast = 1.04
	var world_env := WorldEnvironment.new()
	world_env.environment = env
	add_child(world_env)


func _build_lights() -> void:
	# Clave: cálida, desde arriba a la derecha, con sombras suaves.
	key_light = DirectionalLight3D.new()
	key_light.light_color = Color("ffe1c2")
	key_light.light_energy = 1.35
	key_light.shadow_enabled = true
	key_light.shadow_blur = 2.0
	key_light.shadow_bias = 0.03
	key_light.shadow_normal_bias = 1.2
	key_light.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	key_light.directional_shadow_max_distance = 9.0
	key_light.rotation_degrees = Vector3(-42, 32, 0)
	add_child(key_light)
	# Relleno: frío y suave desde la izquierda, sin sombras.
	fill_light = OmniLight3D.new()
	fill_light.light_color = Color("b9d4ff")
	fill_light.light_energy = 0.9
	fill_light.omni_range = 7.0
	fill_light.omni_attenuation = 0.8
	fill_light.position = Vector3(-2.6, 1.7, 2.4)
	add_child(fill_light)
	# Contraluz: recorta la silueta contra la pared.
	rim_light = DirectionalLight3D.new()
	rim_light.light_color = Color("fff1dd")
	rim_light.light_energy = 1.1
	rim_light.rotation_degrees = Vector3(-18, 160, 0)
	add_child(rim_light)
	# Lámpara de noche (solo visible al dormir).
	lamp_light = OmniLight3D.new()
	lamp_light.light_color = Color("ffb36b")
	lamp_light.light_energy = 0.0
	lamp_light.omni_range = 3.5
	lamp_light.position = Vector3(1.55, 1.05, -0.9)
	add_child(lamp_light)


func _build_geometry() -> void:
	var floor_mesh := PlaneMesh.new()
	floor_mesh.size = Vector2(10, 10)
	_add_mesh(floor_mesh, _shader_mat(FLOOR_SHADER), Vector3.ZERO)

	var wall_mat := _shader_mat(WALL_SHADER)
	var back := PlaneMesh.new()
	back.size = Vector2(10, 4)
	back.orientation = PlaneMesh.FACE_Z
	_add_mesh(back, wall_mat, Vector3(0, 2, -1.6))
	var side := PlaneMesh.new()
	side.size = Vector2(6, 4)
	side.orientation = PlaneMesh.FACE_X
	_add_mesh(side, wall_mat, Vector3(-2.6, 2, 1.4))
	var side_r := _add_mesh(side, wall_mat, Vector3(2.6, 2, 1.4))
	side_r.rotation_degrees.y = 180

	# Ventana luminosa en la pared del fondo.
	window_mat = StandardMaterial3D.new()
	window_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	window_mat.albedo_color = Color("cfe8ff")
	var frame := BoxMesh.new()
	frame.size = Vector3(1.25, 1.05, 0.06)
	var frame_mat := StandardMaterial3D.new()
	frame_mat.albedo_color = Color("fffaf3")
	frame_mat.roughness = 0.6
	_add_mesh(frame, frame_mat, Vector3(-1.05, 1.85, -1.58))
	var glass := QuadMesh.new()
	glass.size = Vector2(1.08, 0.9)
	_add_mesh(glass, window_mat, Vector3(-1.05, 1.85, -1.54))
	var bar := BoxMesh.new()
	bar.size = Vector3(0.04, 0.9, 0.03)
	_add_mesh(bar, frame_mat, Vector3(-1.05, 1.85, -1.52))

	# Alfombra redonda.
	var rug := CylinderMesh.new()
	rug.top_radius = 1.05
	rug.bottom_radius = 1.05
	rug.height = 0.012
	rug.radial_segments = 48
	var rug_mat := StandardMaterial3D.new()
	rug_mat.albedo_color = Color("7fc8a9")
	rug_mat.roughness = 1.0
	_add_mesh(rug, rug_mat, Vector3(0, 0.006, 0.15))
	var rug_in := CylinderMesh.new()
	rug_in.top_radius = 0.78
	rug_in.bottom_radius = 0.78
	rug_in.height = 0.014
	rug_in.radial_segments = 48
	var rug_in_mat := StandardMaterial3D.new()
	rug_in_mat.albedo_color = Color("a8dcc5")
	rug_in_mat.roughness = 1.0
	_add_mesh(rug_in, rug_in_mat, Vector3(0, 0.007, 0.15))

	# Mesita con lámpara a la derecha.
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color("c98f63")
	wood.roughness = 0.55
	var table := BoxMesh.new()
	table.size = Vector3(0.55, 0.6, 0.45)
	_add_mesh(table, wood, Vector3(1.55, 0.3, -1.1))
	var shade := CylinderMesh.new()
	shade.top_radius = 0.12
	shade.bottom_radius = 0.2
	shade.height = 0.26
	var shade_mat := StandardMaterial3D.new()
	shade_mat.albedo_color = Color("ffe9c9")
	shade_mat.emission_enabled = true
	shade_mat.emission = Color("ffb36b")
	shade_mat.emission_energy_multiplier = 0.0
	shade_mat.set_meta("lamp", true)
	_add_mesh(shade, shade_mat, Vector3(1.55, 1.0, -1.1))
	var stem := CylinderMesh.new()
	stem.top_radius = 0.02
	stem.bottom_radius = 0.06
	stem.height = 0.3
	_add_mesh(stem, wood, Vector3(1.55, 0.75, -1.1))

	# Planta a la izquierda.
	var pot := CylinderMesh.new()
	pot.top_radius = 0.2
	pot.bottom_radius = 0.15
	pot.height = 0.36
	var pot_mat := StandardMaterial3D.new()
	pot_mat.albedo_color = Color("e07a5f")
	_add_mesh(pot, pot_mat, Vector3(-1.75, 0.18, -1.0))
	var leaf_mat := StandardMaterial3D.new()
	leaf_mat.albedo_color = Color("5bab6b")
	leaf_mat.roughness = 0.7
	for i in 7:
		var leaf := SphereMesh.new()
		leaf.radius = 0.16
		leaf.height = 0.42
		var a := TAU * i / 7.0
		var m := _add_mesh(leaf, leaf_mat, Vector3(-1.75 + cos(a) * 0.12, 0.62 + (i % 3) * 0.08, -1.0 + sin(a) * 0.12))
		m.rotation = Vector3(sin(a) * 0.5, a, cos(a) * 0.5)

	# Sombra de contacto bajo el personaje.
	contact_shadow = MeshInstance3D.new()
	var quad := PlaneMesh.new()
	quad.size = Vector2(0.95, 0.75)
	contact_shadow.mesh = quad
	contact_shadow.material_override = _shader_mat(SHADOW_SHADER)
	contact_shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	contact_shadow.position = Vector3(0, 0.016, 0.02)
	add_child(contact_shadow)


func _shader_mat(shader: Shader) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = shader
	return m


func _add_mesh(mesh: Mesh, mat: Material, pos: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	add_child(mi)
	return mi


## 0 = día, 1 = noche (dormir). Interpolable.
func set_night(t: float) -> void:
	_night = clampf(t, 0.0, 1.0)
	key_light.light_energy = lerpf(1.35, 0.12, _night)
	key_light.light_color = Color("ffe1c2").lerp(Color("8fa8ff"), _night)
	fill_light.light_energy = lerpf(0.9, 0.35, _night)
	fill_light.light_color = Color("b9d4ff").lerp(Color("5a6fd6"), _night)
	rim_light.light_energy = lerpf(1.1, 0.5, _night)
	rim_light.light_color = Color("fff1dd").lerp(Color("7f9cff"), _night)
	lamp_light.light_energy = lerpf(0.0, 1.6, _night)
	env.ambient_light_energy = lerpf(0.55, 0.18, _night)
	env.background_color = Color("fff6ec").lerp(Color("1d2340"), _night)
	window_mat.albedo_color = Color("cfe8ff").lerp(Color("243063"), _night)
	for child in get_children():
		if child is MeshInstance3D:
			var mat := (child as MeshInstance3D).material_override
			if mat is StandardMaterial3D and mat.has_meta("lamp"):
				(mat as StandardMaterial3D).emission_energy_multiplier = lerpf(0.0, 2.5, _night)


func get_night() -> float:
	return _night
