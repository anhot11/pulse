class_name House
extends Node3D
## Casa low-poly construida por código: cuatro cuartos en fila (Baño | Dormitorio |
## Sala | Cocina) separados por tabiques con puerta. El personaje va de uno a otro
## andando por el pasillo z = 0 y las puertas se abren al acercarse.

const FLOOR_SHADER := preload("res://shaders/floor.gdshader")
const WALL_SHADER := preload("res://shaders/wall.gdshader")
const TILE_SHADER := preload("res://shaders/tiles.gdshader")
const SHADOW_SHADER := preload("res://shaders/contact_shadow.gdshader")
const SKY_SHADER := preload("res://shaders/window_sky.gdshader")
const GRASS_SHADER := preload("res://shaders/grass.gdshader")

const ROOMS := ["bath", "bedroom", "living", "kitchen", "patio"]
const ROOM_NAMES := {"bath": "Baño", "bedroom": "Dormitorio", "living": "Sala", "kitchen": "Cocina", "patio": "Patio"}
const CENTER := {"bath": -9.0, "bedroom": -4.5, "living": 0.0, "kitchen": 4.5, "patio": 9.0}
const HALF := 2.25
const BACK_Z := -1.8
const WALL_H := 4.4  # alto: en pantallas cortas la cámara se aleja y no debe verse el fondo
const DOOR_HALF := 0.55
const DOOR_H := 2.15
## Cama del dormitorio (centro, cabeza hacia -X).
const BED_DX := -0.2
const BED_Z := -1.1
const BED_LEN := 2.0
const BED_W := 0.95
const MATTRESS_TOP := 0.5
## Mostrador de la cocina (delante del personaje).
const COUNTER_Z := 0.5
const COUNTER_H := 0.9
const ENTRY_X := 6.75
const PORCH_W := 3.2
const MAILBOX := Vector3(8.15, 1.08, -0.7)

## Materiales con texturas PBR (se actualizan al cambiar la calidad).
var pbr_materials: Array[Material] = []
var key_light: DirectionalLight3D
var fill_light: OmniLight3D
var rim_light: DirectionalLight3D
var lamp_light: OmniLight3D
var env: Environment
var contact_shadow: MeshInstance3D
var bed: Node3D
var blanket: Node3D
var plate: Node3D
var shower_head: Node3D
var closet_doors: Array[Node3D] = []
var watch: Node3D  # el personaje: las puertas se abren cuando se acerca
var front_door: Node3D
var mailbox_lid: Node3D
var key: Node3D
var _front_open := 0.0

var _night := 0.0
var _rain := 0.0  # 0 despejado … 1 lloviendo (transición lenta)
var _rain_goal := 0.0
var _storm := 0.0  # 0 … 1 tormenta: cielo más oscuro y relámpagos
var _storm_goal := 0.0
var _hail := 0.0  # 0 … 1 granizo en vez de lluvia (solo se ve fuera)
var _hail_goal := 0.0
var _dusk := 0.0  # 0 día … 1 atardecer (luz anaranjada)
var _sleep_dim := 0.0  # 1 = durmiendo: apaga lámparas y oscurece el dormitorio
var _flash := 0.0  # destello del relámpago, se apaga en décimas de segundo
var _weather := "clear"
## Relámpagos vistos (lo comprueba el autotest).
var flash_count := 0
var _window_lights: Array[SpotLight3D] = []
var _tv_mat: StandardMaterial3D
var _pc_mat: StandardMaterial3D
var _dance_lights: Array[OmniLight3D] = []
var _doors: Array[Dictionary] = []
var _rain_fx: CPUParticles3D
var _hail_fx: CPUParticles3D
var _planters: Array[Node3D] = []
var _puddles: Array[Dictionary] = []
var _puddle_mat: StandardMaterial3D
const MAX_PUDDLES := 18
var _stars_root: Node3D
var _cat_pet: Node3D
var _fire_light: OmniLight3D
var _patrol_car: Node3D
var _patrol_x := 0.0
var _patrol_active := false
var _patrol_t := 22.0
var _siren_red: OmniLight3D
var _siren_blue: OmniLight3D
var patrol_count := 0
var _star_mats: Array[StandardMaterial3D] = []
var _sky_events: Array[Dictionary] = []
var _sky_event_t := 4.0
var last_sky_event := ""
var sky_event_count := 0
## Vidrio de cada ventana: muestra el cielo exterior (shader window_sky).
var _windows: Array[ShaderMaterial] = []
## Todo lo que muestra el exterior: ventanas y fondo del porche.
var _skies: Array[ShaderMaterial] = []
var _grass_mat: ShaderMaterial
## Cielo del entorno (luz ambiental y reflejos): se oscurece de noche y al dormir.
var _sky_mat: ProceduralSkyMaterial
var _lamp_mats: Array[StandardMaterial3D] = []
var _cover := 0.0
var _blanket_x0 := -0.45
var _blanket_fold: Node3D
var _closet_open := 0.0
var _closet_goal := 0.0


func _ready() -> void:
	_build_environment()
	_build_lights()
	for id: String in ROOMS:
		_build_room_shell(id)
	_build_partitions()
	_build_bath(CENTER["bath"])
	_build_bedroom(CENTER["bedroom"])
	_build_living(CENTER["living"])
	_build_kitchen(CENTER["kitchen"])
	_build_patio(CENTER["patio"])
	contact_shadow = MeshInstance3D.new()
	var quad := PlaneMesh.new()
	quad.size = Vector2(0.95, 0.75)
	contact_shadow.mesh = quad
	contact_shadow.material_override = _shader_mat(SHADOW_SHADER)
	contact_shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	contact_shadow.position = Vector3(0, 0.016, 0.02)
	add_child(contact_shadow)
	_build_window_lights()
	set_night(0.0)
	refresh_quality()


# --- Consultas -----------------------------------------------------------------------

static func room_x(id: String) -> float:
	return float(CENTER.get(id, 0.0))


static func spot(id: String) -> Vector3:
	return Vector3(room_x(id), 0.0, 0.0)


static func room_at(x: float) -> String:
	var best := "living"
	var d := 1e9
	for id: String in ROOMS:
		var e := absf(x - room_x(id))
		if e < d:
			d = e
			best = id
	return best


func bed_center() -> Vector3:
	return Vector3(room_x("bedroom") + BED_DX, 0.0, BED_Z)


## Origen del personaje tumbado (pies hacia +X) y punto donde se acerca a la cama.
func lying_origin() -> Vector3:
	return bed_center() + Vector3(0.81, MATTRESS_TOP + 0.13, 0.0)


func bed_approach() -> Vector3:
	return bed_center() + Vector3(0.35, 0.0, 0.62)


## Superficie superior del plato (donde se apoya la comida).
func plate_global() -> Vector3:
	return plate.global_position + Vector3(0, 0.021, 0) if plate else Vector3(room_x("kitchen"), COUNTER_H + 0.026, 0.35)


func shower_global() -> Vector3:
	return shower_head.global_position if shower_head else Vector3(room_x("bath"), 2.0, -0.1)


## Aplica el perfil gráfico: Ultra Bajo sin sombras dinámicas ni reflejos (solo la
## sombra de contacto), Bajo/Medio intermedios y Alto con sombras suaves, luz cálida de
## las ventanas, brillos especulares y tonemapping ACES.
func refresh_quality() -> void:
	Pbr.refresh(pbr_materials)
	var q := Graphics.q()
	var sh := int(q["shadow"])
	key_light.shadow_enabled = sh > 0
	key_light.shadow_blur = [1.0, 1.6, 2.6][clampi(int(q["soft_shadow"]), 0, 2)]
	# Sin sombras dinámicas ("blob"), la sombra de contacto hace todo el trabajo.
	(contact_shadow.material_override as ShaderMaterial).set_shader_parameter("strength", 0.55 if sh > 0 else 0.8)
	contact_shadow.scale = Vector3.ONE if sh > 0 else Vector3(1.15, 1.0, 1.15)
	env.tonemap_mode = [Environment.TONE_MAPPER_LINEAR, Environment.TONE_MAPPER_FILMIC,
		Environment.TONE_MAPPER_ACES][clampi(int(q["tonemap"]), 0, 2)]
	env.tonemap_exposure = float(q["exposure"])
	env.adjustment_contrast = float(q["contrast"])
	env.glow_enabled = bool(q["glow"])
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY if bool(q["reflections"]) \
			else Environment.REFLECTION_SOURCE_DISABLED
	# Brillo especular de suelos y azulejos (y de la pantalla de la tele).
	var spec := float(q["spec"])
	for m in pbr_materials:
		if m is ShaderMaterial:
			(m as ShaderMaterial).set_shader_parameter("spec_k", spec)
	if _tv_mat:
		_tv_mat.roughness = lerpf(0.5, 0.06, spec)
		_tv_mat.metallic_specular = lerpf(0.2, 0.95, spec)
	if _pc_mat:
		_pc_mat.roughness = lerpf(0.45, 0.08, spec)
		_pc_mat.metallic_specular = lerpf(0.25, 0.95, spec)
	_apply_light()


# --- Entorno y luces ---------------------------------------------------------------

const SKY_ENV_TOP := Color("9cc8ff")
const SKY_ENV_HORIZON := Color("ffe2c6")
const SKY_ENV_GROUND_BOTTOM := Color("6b4a3a")
const SKY_ENV_GROUND_HORIZON := Color("e8c2a4")
const MIDNIGHT_DEEP := Color("060918")
const MIDNIGHT_HORIZON := Color("0a0f24")


func _build_environment() -> void:
	env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("fff6ec")
	var sky := Sky.new()
	_sky_mat = ProceduralSkyMaterial.new()
	_sky_mat.sky_top_color = SKY_ENV_TOP
	_sky_mat.sky_horizon_color = SKY_ENV_HORIZON
	_sky_mat.ground_bottom_color = SKY_ENV_GROUND_BOTTOM
	_sky_mat.ground_horizon_color = SKY_ENV_GROUND_HORIZON
	sky.sky_material = _sky_mat
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.2
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.05
	env.tonemap_white = 6.0
	env.glow_enabled = true
	env.glow_intensity = 0.3
	env.glow_bloom = 0.03
	env.glow_hdr_threshold = 1.1
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.16
	env.adjustment_contrast = 1.04
	var world_env := WorldEnvironment.new()
	world_env.environment = env
	add_child(world_env)


func _build_lights() -> void:
	key_light = DirectionalLight3D.new()
	key_light.light_color = Color("ffd8ad")
	key_light.light_energy = 0.76
	key_light.shadow_enabled = true
	key_light.shadow_blur = 2.0
	key_light.shadow_bias = 0.12
	key_light.shadow_normal_bias = 2.6
	key_light.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	key_light.directional_shadow_max_distance = 10.0
	key_light.rotation_degrees = Vector3(-42, 32, 0)
	add_child(key_light)
	fill_light = OmniLight3D.new()
	fill_light.light_color = Color("9cbfff")
	fill_light.light_energy = 0.22
	fill_light.omni_range = 7.0
	fill_light.omni_attenuation = 0.8
	fill_light.position = Vector3(-2.0, 1.7, 2.4)
	add_child(fill_light)
	rim_light = DirectionalLight3D.new()
	rim_light.light_color = Color("fff1dd")
	rim_light.light_energy = 0.22
	rim_light.rotation_degrees = Vector3(-18, 160, 0)
	add_child(rim_light)
	lamp_light = OmniLight3D.new()
	lamp_light.light_color = Color("ffb36b")
	lamp_light.light_energy = 0.0
	lamp_light.omni_range = 3.5
	add_child(lamp_light)


## La luz de relleno acompaña a la cámara de cuarto en cuarto.
func follow(x: float) -> void:
	fill_light.position.x = x - 2.0


func _process(delta: float) -> void:
	if _rain != _rain_goal or _storm != _storm_goal or _hail != _hail_goal or _flash > 0.0:
		_rain = move_toward(_rain, _rain_goal, delta * 0.2)
		_storm = move_toward(_storm, _storm_goal, delta * 0.25)
		_hail = move_toward(_hail, _hail_goal, delta * 0.5)
		_flash = maxf(0.0, _flash - delta * 3.2)
		_apply_light()
	if watch:
		var hx := watch.global_position.x
		for d in _doors:
			var near := absf(hx - float(d["x"])) < 1.35 and absf(watch.global_position.z) < 1.0
			var goal := 1.0 if near else 0.0
			d["open"] = move_toward(float(d["open"]), goal, delta * 2.2)
			var k := smoothstep(0.0, 1.0, float(d["open"]))
			(d["node"] as Node3D).rotation.y = k * deg_to_rad(100.0) * float(d["dir"])
	if absf(_closet_open - _closet_goal) > 0.001:
		_closet_open = move_toward(_closet_open, _closet_goal, delta * 2.5)
		var k := smoothstep(0.0, 1.0, _closet_open)
		for i in closet_doors.size():
			closet_doors[i].rotation.y = (-1.0 if i == 0 else 1.0) * k * deg_to_rad(105.0)
	_update_puddles(delta)
	_update_sky_events(delta)


func open_closet(on: bool) -> void:
	_closet_goal = 1.0 if on else 0.0


# --- Utilidades de geometría ------------------------------------------------------------

func _shader_mat(shader: Shader, params := {}) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = shader
	for k: String in params:
		m.set_shader_parameter(k, params[k])
	# Texturas PBR: tarima (4 tablas por repetición), yeso y azulejos (2×2 por repetición).
	match shader:
		FLOOR_SHADER:
			Pbr.apply_shader(m, "wood", 1.0)
		WALL_SHADER:
			Pbr.apply_shader(m, "wall", 1.3)
		TILE_SHADER:
			Pbr.apply_shader(m, "tiles", float(params.get("tile_size", 0.2)) * 2.0)
	if shader != SHADOW_SHADER:
		pbr_materials.append(m)
	return m


## Material estándar con textura PBR triplanar (telas, ropa de cama, encimera).
func _pbr_mat(c: Color, kind: String, rough: float, tex_scale: float, normal_scale := 1.0) -> StandardMaterial3D:
	var m := _mat(c, rough)
	Pbr.apply_std(m, kind, tex_scale, normal_scale)
	pbr_materials.append(m)
	return m


func _mat(c: Color, rough := 0.7, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metal
	return m


func _add(mesh: Mesh, mat: Material, pos: Vector3, parent: Node = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	(parent if parent else self).add_child(mi)
	return mi


func _box(size: Vector3, mat: Material, pos: Vector3, parent: Node = null) -> MeshInstance3D:
	var b := BoxMesh.new()
	b.size = size
	return _add(b, mat, pos, parent)


func _cyl(r_top: float, r_bot: float, h: float, mat: Material, pos: Vector3, parent: Node = null, seg := 20) -> MeshInstance3D:
	var c := CylinderMesh.new()
	c.top_radius = r_top
	c.bottom_radius = r_bot
	c.height = h
	c.radial_segments = seg
	c.rings = 1
	return _add(c, mat, pos, parent)


func _sphere(r: float, mat: Material, pos: Vector3, scale_v := Vector3.ONE, parent: Node = null) -> MeshInstance3D:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0
	s.radial_segments = 16
	s.rings = 8
	var mi := _add(s, mat, pos, parent)
	mi.scale = scale_v
	return mi


## Carga un modelo .glb opcional de game/assets/props/, lo autoescala a `target_h` metros
## y apoya su base exactamente en `pos.y` (seguro si el archivo no existe).
func _place_prop(path: String, pos: Vector3, target_h: float, yaw_deg := 0.0, parent: Node = null) -> Node3D:
	if not ResourceLoader.exists(path):
		return null
	var packed := load(path) as PackedScene
	if packed == null:
		return null
	var holder := Node3D.new()
	holder.position = pos
	holder.rotation_degrees.y = yaw_deg
	(parent if parent else self).add_child(holder)
	var inst := packed.instantiate() as Node3D
	if inst == null:
		holder.queue_free()
		return null
	holder.add_child(inst)
	var aabb := _calc_aabb(inst)
	if aabb.size.y > 0.001:
		var k := target_h / aabb.size.y
		inst.scale = Vector3.ONE * k
		var c := aabb.get_center() * k
		inst.position = Vector3(-c.x, -aabb.position.y * k, -c.z)
	return holder


func _calc_aabb(root: Node, parent_xf := Transform3D.IDENTITY) -> AABB:
	var has_box := false
	var total := AABB()
	var xf := parent_xf * ((root as Node3D).transform if root is Node3D else Transform3D.IDENTITY)
	if root is MeshInstance3D:
		var mi := root as MeshInstance3D
		if mi.mesh != null:
			var b := xf * mi.mesh.get_aabb()
			total = b if not has_box else total.merge(b)
			has_box = true
	for ch in root.get_children():
		var cb := _calc_aabb(ch, xf)
		if cb.size != Vector3.ZERO:
			total = cb if not has_box else total.merge(cb)
			has_box = true
	return total if has_box else AABB(Vector3.ZERO, Vector3.ZERO)


func _disable_shadows(root: Node) -> void:
	if root is GeometryInstance3D:
		(root as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for ch in root.get_children():
		_disable_shadows(ch)


func _window(x: float, y: float, w: float, h: float) -> void:
	var frame_mat := _mat(Color("fffaf3"), 0.6)
	_box(Vector3(w + 0.15, h + 0.15, 0.06), frame_mat, Vector3(x, y, BACK_Z + 0.02))
	var glass_mat := ShaderMaterial.new()
	glass_mat.shader = SKY_SHADER
	glass_mat.set_shader_parameter("sky_bottom", y - h * 0.55)
	glass_mat.set_shader_parameter("sky_top", y + h * 0.55)
	_windows.append(glass_mat)
	_skies.append(glass_mat)
	glass_mat.set_meta("light_at", Vector3(x, y, BACK_Z))
	var glass := QuadMesh.new()
	glass.size = Vector2(w, h)
	_add(glass, glass_mat, Vector3(x, y, BACK_Z + 0.06))
	_box(Vector3(0.04, h, 0.03), frame_mat, Vector3(x, y, BACK_Z + 0.08))
	_box(Vector3(w, 0.04, 0.03), frame_mat, Vector3(x, y, BACK_Z + 0.08))


# --- Estructura ----------------------------------------------------------------------

func _build_room_shell(id: String) -> void:
	var cx := room_x(id)
	var floor_mesh := PlaneMesh.new()
	floor_mesh.size = Vector2(HALF * 2.0, 7.0)
	var floor_mat: Material
	var wall_mat: Material
	match id:
		"bath":
			floor_mat = _shader_mat(TILE_SHADER, {"tile_a": Color("dfe7ea"), "tile_b": Color("cfd9de"), "tile_size": 0.3})
			wall_mat = _shader_mat(TILE_SHADER, {"tile_a": Color("78b3c9"), "tile_b": Color("639eb5"),
				"grout": Color("d6e2e8"), "tile_size": 0.18})
		"bedroom":
			floor_mat = _shader_mat(FLOOR_SHADER)
			wall_mat = _shader_mat(WALL_SHADER, {"top_color": Color("b0a6cf"), "bottom_color": Color("7d729f"),
				"trim_color": Color("4e4268"), "corner_shade": 0.26})
		"living":
			floor_mat = _shader_mat(FLOOR_SHADER)
			# Crema-avena arriba, arrimadero arena-terracota con moldura y zócalo de nogal.
			wall_mat = _shader_mat(WALL_SHADER, {"top_color": Color("dcd0be"), "bottom_color": Color("bd9d88"),
				"trim_color": Color("5d4030"), "trim_height": 0.14, "wainscot_height": 0.95,
				"wainscot_color": Color("b39380"), "rail_color": Color("5d4030"), "corner_shade": 0.24})
		"patio":
			# El patio se construye aparte con césped, baldosas y cielo abierto.
			return
		_:
			floor_mat = _shader_mat(TILE_SHADER, {"tile_a": Color("f3ead8"), "tile_b": Color("e6d9c0"), "tile_size": 0.35, "rough": 0.5})
			wall_mat = _shader_mat(WALL_SHADER, {"top_color": Color("b7cfbe"), "bottom_color": Color("81a58d"),
				"trim_color": Color("5d4030"), "corner_shade": 0.2})
	_add(floor_mesh, floor_mat, Vector3(cx, 0, BACK_Z + 3.5))
	var back := PlaneMesh.new()
	back.size = Vector2(HALF * 2.0, WALL_H)
	back.orientation = PlaneMesh.FACE_Z
	_add(back, wall_mat, Vector3(cx, WALL_H * 0.5, BACK_Z))


func _build_partitions() -> void:
	var wall_mat := _shader_mat(WALL_SHADER, {"top_color": Color("fbf2ea"), "bottom_color": Color("eadbd0")})
	var trim := _mat(Color("fffaf3"), 0.5)
	var door_mat := _mat(Color("d9a77c"), 0.55)
	var front := 1.0
	var t := 0.12
	# Tabiques con puerta entre cuartos.
	for x: float in [-6.75, -2.25, 2.25]:
		var back_len := (-DOOR_HALF) - BACK_Z
		_box(Vector3(t, WALL_H, back_len), wall_mat, Vector3(x, WALL_H * 0.5, BACK_Z + back_len * 0.5))
		var front_len := front - DOOR_HALF
		_box(Vector3(t, WALL_H, front_len), wall_mat, Vector3(x, WALL_H * 0.5, DOOR_HALF + front_len * 0.5))
		_box(Vector3(t, WALL_H - DOOR_H, DOOR_HALF * 2.0), wall_mat, Vector3(x, (WALL_H + DOOR_H) * 0.5, 0.0))
		# Marco.
		_box(Vector3(t + 0.04, 0.08, DOOR_HALF * 2.0 + 0.16), trim, Vector3(x, DOOR_H + 0.04, 0.0))
		for s: float in [-1.0, 1.0]:
			_box(Vector3(t + 0.04, DOOR_H, 0.08), trim, Vector3(x, DOOR_H * 0.5, s * (DOOR_HALF + 0.04)))
		# Hoja de la puerta (bisagra en el lado del fondo); se abre hacia el cuarto de la derecha.
		var hinge := Node3D.new()
		hinge.position = Vector3(x, 0.0, -DOOR_HALF)
		add_child(hinge)
		_box(Vector3(0.045, DOOR_H - 0.04, DOOR_HALF * 2.0 - 0.02), door_mat, Vector3(0, (DOOR_H - 0.04) * 0.5, DOOR_HALF), hinge)
		for s: float in [-1.0, 1.0]:
			_sphere(0.03, _mat(Color("c9b27a"), 0.3, 0.8), Vector3(s * 0.05, 1.0, DOOR_HALF * 2.0 - 0.12), Vector3.ONE, hinge)
		_doors.append({"node": hinge, "x": x, "open": 0.0, "dir": 1.0})
	# Pared ciega del extremo del baño; en el de la cocina va la puerta de entrada.
	_box(Vector3(t, WALL_H, front - BACK_Z), wall_mat, Vector3(-11.25, WALL_H * 0.5, (BACK_Z + front) * 0.5))
	_build_entrance(wall_mat, trim, t, front)


# --- Entrada y porche ------------------------------------------------------------------

## Fachada de la cocina con la puerta de la calle (bisagra al fondo, abre hacia dentro),
## y fuera un porche: tarima, felpudo, buzón con la llave, farol y seto.
func _build_entrance(wall_mat: Material, trim: Material, t: float, front: float) -> void:
	var x := ENTRY_X
	var facade := _mat(Color("d9c7b0"), 0.85)
	var back_len := (-DOOR_HALF) - BACK_Z
	var front_len := front - DOOR_HALF
	_box(Vector3(t, WALL_H, back_len), wall_mat, Vector3(x, WALL_H * 0.5, BACK_Z + back_len * 0.5))
	_box(Vector3(t, WALL_H, front_len), wall_mat, Vector3(x, WALL_H * 0.5, DOOR_HALF + front_len * 0.5))
	_box(Vector3(t, WALL_H - DOOR_H, DOOR_HALF * 2.0), wall_mat, Vector3(x, (WALL_H + DOOR_H) * 0.5, 0.0))
	# Revestimiento exterior (otro color, para que se lea como fachada).
	var ox := x + t * 0.5 + 0.01
	_box(Vector3(0.02, WALL_H, back_len), facade, Vector3(ox, WALL_H * 0.5, BACK_Z + back_len * 0.5))
	_box(Vector3(0.02, WALL_H, front_len), facade, Vector3(ox, WALL_H * 0.5, DOOR_HALF + front_len * 0.5))
	_box(Vector3(0.02, WALL_H - DOOR_H, DOOR_HALF * 2.0), facade, Vector3(ox, (WALL_H + DOOR_H) * 0.5, 0.0))
	_box(Vector3(t + 0.08, 0.1, DOOR_HALF * 2.0 + 0.2), trim, Vector3(x, DOOR_H + 0.05, 0.0))
	for s: float in [-1.0, 1.0]:
		_box(Vector3(t + 0.08, DOOR_H, 0.1), trim, Vector3(x, DOOR_H * 0.5, s * (DOOR_HALF + 0.05)))
	var hinge := Node3D.new()
	hinge.position = Vector3(x, 0.0, -DOOR_HALF)
	add_child(hinge)
	var door_mat := _mat(Color("3f6e8c"), 0.5)
	_box(Vector3(0.05, DOOR_H - 0.03, DOOR_HALF * 2.0 - 0.02), door_mat, Vector3(0, (DOOR_H - 0.03) * 0.5, DOOR_HALF), hinge)
	# Cuarterones en relieve por fuera.
	for i in 2:
		_box(Vector3(0.012, 0.7, 0.36), _mat(Color("356079"), 0.55), Vector3(0.03, 0.6 + i * 0.85, DOOR_HALF - 0.02), hinge)
	var brass := _mat(Color("c9a64a"), 0.3, 0.85)
	for s: float in [-1.0, 1.0]:
		_sphere(0.032, brass, Vector3(s * 0.055, 1.0, DOOR_HALF * 2.0 - 0.12), Vector3.ONE, hinge)
	# Bombín de la cerradura (por fuera, bajo el pomo).
	_cyl(0.022, 0.022, 0.02, brass, Vector3(0.035, 0.9, DOOR_HALF * 2.0 - 0.12), hinge).rotation.z = PI * 0.5
	front_door = hinge
	_doors.append({"node": hinge, "x": x, "open": 0.0, "dir": -1.0})
	# Felpudo exterior junto a la puerta.
	_box(Vector3(0.6, 0.012, 0.85), _mat(Color("8c5a3c"), 1.0), Vector3(x + 0.42, 0.008, 0.0))
	# Buzón sobre un poste; la tapa se abre para sacar la llave.
	var post := _mat(Color("6b4a3a"), 0.7)
	_box(Vector3(0.07, 1.0, 0.07), post, Vector3(MAILBOX.x, 0.5, MAILBOX.z - 0.02))
	var box_mat := _mat(Color("d4483b"), 0.45)
	_box(Vector3(0.24, 0.2, 0.34), box_mat, Vector3(MAILBOX.x, MAILBOX.y - 0.02, MAILBOX.z))
	mailbox_lid = Node3D.new()
	mailbox_lid.position = Vector3(MAILBOX.x, MAILBOX.y + 0.08, MAILBOX.z + 0.17)
	add_child(mailbox_lid)
	_box(Vector3(0.25, 0.2, 0.02), box_mat, Vector3(0, -0.1, 0.0), mailbox_lid)
	# Farol junto a la puerta (se enciende de noche).
	var glow := _mat(Color("fff1c9"), 0.6)
	glow.emission_enabled = true
	glow.emission = Color("ffc070")
	glow.emission_energy_multiplier = 0.0
	_lamp_mats.append(glow)
	_box(Vector3(0.06, 0.06, 0.06), _mat(Color("2c2c30"), 0.5), Vector3(ox + 0.03, 2.25, DOOR_HALF + 0.35))
	_box(Vector3(0.12, 0.2, 0.12), glow, Vector3(ox + 0.1, 2.15, DOOR_HALF + 0.35))
	# Llave dentro del buzón.
	key = make_key()
	key.position = MAILBOX + Vector3(0.0, -0.06, 0.06)
	key.rotation = Vector3(0, 0.3, PI * 0.5)
	add_child(key)


## Llave de latón (anilla, caña y dientes).
func make_key() -> Node3D:
	var k := Node3D.new()
	var brass := _mat(Color("d8b24c"), 0.28, 0.9)
	var ring := TorusMesh.new()
	ring.inner_radius = 0.009
	ring.outer_radius = 0.017
	ring.rings = 12
	ring.ring_segments = 6
	var rm := _add(ring, brass, Vector3(0, 0, 0), k)
	rm.rotation.x = PI * 0.5
	_box(Vector3(0.005, 0.052, 0.005), brass, Vector3(0, -0.042, 0), k)
	_box(Vector3(0.005, 0.009, 0.012), brass, Vector3(0, -0.06, 0.006), k)
	_box(Vector3(0.005, 0.007, 0.009), brass, Vector3(0, -0.048, 0.005), k)
	return k


## Abre (1) o cierra (0) la puerta de la calle, hacia dentro de la cocina.
func set_front_door(k: float) -> void:
	_front_open = clampf(k, 0.0, 1.0)
	if front_door:
		front_door.rotation.y = -smoothstep(0.0, 1.0, _front_open) * deg_to_rad(95.0)


func front_door_amount() -> float:
	return _front_open


## Bombín de la cerradura por fuera (global, con la puerta cerrada).
func lock_global() -> Vector3:
	return Vector3(ENTRY_X + 0.1, 0.9, DOOR_HALF - 0.12)


func set_mailbox(k: float) -> void:
	if mailbox_lid:
		mailbox_lid.rotation.x = -k * 1.9


# --- Baño ------------------------------------------------------------------------------

func _build_bath(cx: float) -> void:
	var white := _mat(Color("f7f9fa"), 0.25)
	var chrome := _mat(Color("d5dde2"), 0.18, 0.9)
	var tiles := _shader_mat(TILE_SHADER, {"tile_a": Color("9fd3e6"), "tile_b": Color("8cc6dc"), "tile_size": 0.15})
	# Hornacina de la ducha: pared alicatada detrás del personaje y plato de ducha.
	_box(Vector3(1.6, 2.3, 0.1), tiles, Vector3(cx, 1.15, -0.62))
	_box(Vector3(1.1, 0.012, 1.0), white, Vector3(cx, 0.006, -0.08))
	# Reflejo estático único del baño (UPDATE_ONCE: cero coste por frame en móvil).
	var bath_probe := ReflectionProbe.new()
	bath_probe.position = Vector3(cx, 1.25, 0.2)
	bath_probe.size = Vector3(3.6, 3.0, 3.2)
	bath_probe.update_mode = ReflectionProbe.UPDATE_ONCE
	bath_probe.intensity = 0.7
	add_child(bath_probe)
	for s: float in [-1.0, 1.0]:
		_box(Vector3(0.05, 0.05, 1.0), white, Vector3(cx + s * 0.55, 0.025, -0.08))
	_box(Vector3(1.1, 0.05, 0.05), white, Vector3(cx, 0.025, 0.42))
	_cyl(0.035, 0.035, 0.012, chrome, Vector3(cx, 0.014, -0.08))
	# Mampara lateral de cristal.
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.85, 0.95, 1.0, 0.18)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.roughness = 0.05
	glass.cull_mode = BaseMaterial3D.CULL_DISABLED
	_box(Vector3(0.02, 2.0, 0.95), glass, Vector3(cx - 0.8, 1.02, -0.1))
	_box(Vector3(0.03, 2.0, 0.03), chrome, Vector3(cx - 0.8, 1.02, 0.37))
	# Columna de ducha: barra vertical, brazo y rociador con agujeros.
	_cyl(0.014, 0.014, 2.05, chrome, Vector3(cx + 0.42, 1.03, -0.55))
	_cyl(0.03, 0.03, 0.12, chrome, Vector3(cx + 0.42, 1.0, -0.53))
	var arm := _cyl(0.012, 0.012, 0.6, chrome, Vector3(cx + 0.21, 2.06, -0.38))
	arm.rotation = Vector3(0, -atan2(0.42, 0.34), PI * 0.5)
	shower_head = Node3D.new()
	shower_head.position = Vector3(cx, 2.02, -0.2)
	add_child(shower_head)
	_cyl(0.11, 0.08, 0.035, chrome, Vector3.ZERO, shower_head, 24)
	var face := _cyl(0.098, 0.098, 0.004, _mat(Color("8a959c"), 0.4, 0.6), Vector3(0, -0.019, 0), shower_head, 24)
	face.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Lavabo con espejo y grifo.
	var sx := cx + 1.2
	_box(Vector3(0.7, 0.75, 0.45), _mat(Color("c6a27f"), 0.6), Vector3(sx, 0.375, BACK_Z + 0.25))
	_box(Vector3(0.62, 0.06, 0.42), white, Vector3(sx, 0.78, BACK_Z + 0.25))
	_sphere(0.2, white, Vector3(sx, 0.8, BACK_Z + 0.28), Vector3(1.0, 0.35, 0.8))
	_cyl(0.012, 0.012, 0.16, chrome, Vector3(sx, 0.88, BACK_Z + 0.1))
	var spout := _cyl(0.01, 0.01, 0.1, chrome, Vector3(sx, 0.95, BACK_Z + 0.15))
	spout.rotation.x = PI * 0.5
	var mirror := StandardMaterial3D.new()
	mirror.albedo_color = Color("dfe9ef")
	mirror.metallic = 1.0
	mirror.roughness = 0.04
	_box(Vector3(0.62, 0.8, 0.02), _mat(Color("fffaf3"), 0.5), Vector3(sx, 1.5, BACK_Z + 0.012))
	_box(Vector3(0.56, 0.74, 0.02), mirror, Vector3(sx, 1.5, BACK_Z + 0.03))
	# Toallero con toalla.
	_cyl(0.01, 0.01, 0.5, chrome, Vector3(cx - 1.35, 1.35, BACK_Z + 0.08)).rotation.z = PI * 0.5
	_box(Vector3(0.42, 0.55, 0.03), _mat(Color("ff9e8a"), 0.95), Vector3(cx - 1.35, 1.1, BACK_Z + 0.1))
	# Planta y alfombrilla.
	_box(Vector3(0.6, 0.012, 0.4), _mat(Color("7fc8a9"), 1.0), Vector3(cx + 0.95, 0.006, 0.55))
	# Modelos 3D optimizados de Sketchfab (inodoro y pack de detergente).
	_place_prop("res://assets/props/toilet.glb", Vector3(cx - 1.52, 0.0, BACK_Z + 0.52), 0.78, 0.0)
	_place_prop("res://assets/props/detergent.glb", Vector3(cx + 1.66, 0.0, BACK_Z + 0.52), 0.28, -22.0)


# --- Dormitorio ------------------------------------------------------------------------

func _build_bedroom(cx: float) -> void:
	_window(cx + 0.1, 1.85, 1.0, 0.9)
	var wood := _mat(Color("c98f63"), 0.55)
	var dark := _mat(Color("9c6a48"), 0.6)
	var sheet := _pbr_mat(Color("f4f1ff"), "bed", 0.9, 0.6, 0.6)
	bed = Node3D.new()
	bed.position = bed_center()
	add_child(bed)
	# Somier, patas, cabecero y colchón con volumen (cantos redondeados).
	_box(Vector3(BED_LEN + 0.08, 0.16, BED_W + 0.08), wood, Vector3(0, 0.26, 0), bed)
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			_box(Vector3(0.07, 0.2, 0.07), dark, Vector3(sx * BED_LEN * 0.48, 0.1, sz * BED_W * 0.46), bed)
	_box(Vector3(0.08, 0.95, BED_W + 0.12), wood, Vector3(-BED_LEN * 0.5 - 0.04, 0.6, 0), bed)
	_box(Vector3(0.08, 0.5, BED_W + 0.12), wood, Vector3(BED_LEN * 0.5 + 0.04, 0.4, 0), bed)
	var mattress := MeshInstance3D.new()
	mattress.mesh = _rounded_box(Vector3(BED_LEN, 0.16, BED_W), 0.05)
	mattress.material_override = sheet
	mattress.position = Vector3(0, MATTRESS_TOP - 0.08, 0)
	bed.add_child(mattress)
	var pillow := MeshInstance3D.new()
	pillow.mesh = _pillow_mesh(Vector3(0.42, 0.13, 0.62))
	pillow.material_override = sheet
	pillow.position = Vector3(-BED_LEN * 0.5 + 0.27, MATTRESS_TOP + 0.05, 0)
	bed.add_child(pillow)
	# Manta: se recoge a los pies y se estira hasta el pecho al taparse.
	blanket = Node3D.new()
	blanket.position = Vector3(BLANKET_X1, 0, 0)
	bed.add_child(blanket)
	_rebuild_blanket()
	# Mesita de noche con lámpara.
	var nx := cx + BED_DX - BED_LEN * 0.5 - 0.35
	_box(Vector3(0.45, 0.55, 0.4), wood, Vector3(nx, 0.275, BED_Z - 0.2))
	_box(Vector3(0.4, 0.02, 0.36), dark, Vector3(nx, 0.3, BED_Z + 0.0))
	_cyl(0.02, 0.06, 0.3, wood, Vector3(nx, 0.7, BED_Z - 0.2))
	var shade := _mat(Color("ffe9c9"), 0.8)
	shade.emission_enabled = true
	shade.emission = Color("ffb36b")
	shade.emission_energy_multiplier = 0.0
	_lamp_mats.append(shade)
	_cyl(0.12, 0.19, 0.26, shade, Vector3(nx, 0.95, BED_Z - 0.2))
	lamp_light.position = Vector3(nx + 0.1, 1.0, BED_Z + 0.2)
	# Armario de dos puertas (se abre al vestirse).
	var ax := cx + 1.45
	_box(Vector3(1.1, 2.1, 0.55), wood, Vector3(ax, 1.05, BACK_Z + 0.3))
	_box(Vector3(1.14, 0.06, 0.6), dark, Vector3(ax, 2.13, BACK_Z + 0.3))
	_box(Vector3(1.0, 1.9, 0.02), _mat(Color("5a4a40"), 0.9), Vector3(ax, 1.08, BACK_Z + 0.56))
	for i in 2:
		var s := -1.0 if i == 0 else 1.0
		var hinge := Node3D.new()
		hinge.position = Vector3(ax + s * 0.53, 0.0, BACK_Z + 0.58)
		add_child(hinge)
		_box(Vector3(0.52, 1.96, 0.03), _mat(Color("d9a77c"), 0.5), Vector3(-s * 0.265, 1.06, 0), hinge)
		_cyl(0.012, 0.012, 0.22, _mat(Color("c9b27a"), 0.3, 0.8), Vector3(-s * 0.48, 1.1, 0.03), hinge)
		closet_doors.append(hinge)
	# Ropa colgada dentro (se ve al abrir).
	for i in 5:
		var c: Color = [Color("ff8a7a"), Color("7fb8ff"), Color("ffd36b"), Color("8fd3a8"), Color("c49cff")][i]
		_box(Vector3(0.14, 0.75, 0.38), _mat(c, 0.9), Vector3(ax - 0.36 + i * 0.18, 1.45, BACK_Z + 0.3))
	# Alfombra suave y cálida bajo los pies (dos tonos de arena).
	var rug := _cyl(0.9, 0.9, 0.012, _pbr_mat(Color("d8b79c"), "fabric", 1.0, 0.3, 1.4), Vector3(cx + 0.2, 0.006, 0.25), null, 40)
	rug.scale = Vector3(1.3, 1, 0.75)
	var rug_in := _cyl(0.72, 0.72, 0.004, _pbr_mat(Color("ecd9c3"), "fabric", 1.0, 0.3, 1.4), Vector3(cx + 0.2, 0.0135, 0.25), null, 40)
	rug_in.scale = Vector3(1.3, 1, 0.75)
	# Cuadro nocturno sobre el cabecero (a la izquierda de la ventana, sin taparla).
	_wall_art(_art_tex("night"), Vector3(cx - 0.85, 1.95, BACK_Z), Vector2(0.3, 0.375), _mat(Color("4b3426"), 0.5))


const BLANKET_X1 := 0.97


func _blanket_height(x: float, z: float) -> float:
	# x relativo al centro de la cama (cabeza en -X). Volumen del cuerpo tumbado.
	var top := lerpf(0.33, 0.27, smoothstep(-0.2, 0.4, x))
	top += 0.12 * exp(-pow((x - 0.77) / 0.09, 2.0))
	var d := absf(z)
	var f := 1.0 - smoothstep(0.1, 0.47, d)
	var y := lerpf(0.01, top, f)
	var fx := smoothstep(0.87, BLANKET_X1, x)
	return MATTRESS_TOP + lerpf(y, 0.0, fx)


func _rebuild_blanket() -> void:
	for c in blanket.get_children():
		c.queue_free()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var nx := 36
	var nz := 20
	for i in nx + 1:
		var x := lerpf(_blanket_x0, BLANKET_X1, float(i) / nx)
		for j in nz + 3:
			var z: float
			var y: float
			if j == 0 or j == nz + 2:
				z = (0.53 if j > 0 else -0.53)
				y = MATTRESS_TOP - 0.13
			else:
				z = lerpf(-0.5, 0.5, float(j - 1) / nz)
				y = _blanket_height(x, z)
			# Arrugas suaves.
			y += sin(x * 17.0 + z * 5.0) * 0.006
			st.set_uv(Vector2(float(i) / nx, float(j) / (nz + 2)))
			st.add_vertex(Vector3(x - BLANKET_X1, y, z))
	var row := nz + 3
	for i in nx:
		for j in row - 1:
			var a := i * row + j
			st.add_index(a)
			st.add_index(a + row)
			st.add_index(a + 1)
			st.add_index(a + 1)
			st.add_index(a + row)
			st.add_index(a + row + 1)
	st.generate_normals()
	var mat := _pbr_mat(Color("8d9bff"), "bed", 0.95, 0.7)
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	blanket.add_child(mi)
	# Embozo: la sábana doblada en el borde superior.
	var edge: Array[Vector3] = []
	for j in 25:
		var z := lerpf(-0.53, 0.53, j / 24.0)
		var y := MATTRESS_TOP - 0.13 if j == 0 or j == 24 else _blanket_height(_blanket_x0, z)
		edge.append(Vector3(_blanket_x0 - BLANKET_X1, y + 0.012, z))
	_blanket_fold = MeshInstance3D.new()
	(_blanket_fold as MeshInstance3D).mesh = _tube(edge, 0.04)
	(_blanket_fold as MeshInstance3D).material_override = _pbr_mat(Color("f4f1ff"), "bed", 0.9, 0.6, 0.6)
	blanket.add_child(_blanket_fold)
	set_cover(_cover)


## Coloca el borde de la manta según dónde queda la cabeza (x relativo a la cama).
func fit_bed(head_x_rel: float) -> void:
	_blanket_x0 = head_x_rel + 0.2
	_rebuild_blanket()


## 0 = manta recogida a los pies, 1 = tapado hasta el pecho.
func set_cover(k: float) -> void:
	_cover = clampf(k, 0.0, 1.0)
	var full := BLANKET_X1 - _blanket_x0
	var s := lerpf(0.28 / full, 1.0, smoothstep(0.0, 1.0, _cover))
	blanket.scale = Vector3(s, 1.0, 1.0)


func cover() -> float:
	return _cover


func _tube(points: Array[Vector3], radius: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sides := 8
	for i in points.size():
		var t := (points[mini(i + 1, points.size() - 1)] - points[maxi(i - 1, 0)]).normalized()
		var n := t.cross(Vector3.RIGHT).normalized()
		var b := t.cross(n)
		for k in sides + 1:
			var a := TAU * k / sides
			st.add_vertex(points[i] + (n * cos(a) + b * sin(a)) * radius)
	var row := sides + 1
	for i in points.size() - 1:
		for k in sides:
			var v := i * row + k
			st.add_index(v)
			st.add_index(v + row)
			st.add_index(v + 1)
			st.add_index(v + 1)
			st.add_index(v + row)
			st.add_index(v + row + 1)
	st.generate_normals()
	return st.commit()


## Caja con cantos redondeados (superelipsoide), para colchón y cojines.
func _rounded_box(size: Vector3, r: float) -> ArrayMesh:
	var s := SphereMesh.new()
	s.radial_segments = 24
	s.rings = 12
	var arr := s.get_mesh_arrays()
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var half := size * 0.5
	for i in v.size():
		var p := v[i] / 0.5
		var q := Vector3(signf(p.x) * pow(absf(p.x), 0.18), signf(p.y) * pow(absf(p.y), 0.35), signf(p.z) * pow(absf(p.z), 0.18))
		v[i] = q * half
	return _rebuild(v, arr[Mesh.ARRAY_INDEX], r)


## Almohada con relieve: forma mullida y hundida en el centro donde apoya la cabeza.
func _pillow_mesh(size: Vector3) -> ArrayMesh:
	var s := SphereMesh.new()
	s.radial_segments = 28
	s.rings = 14
	var arr := s.get_mesh_arrays()
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var half := size * 0.5
	for i in v.size():
		var p := v[i] / 0.5
		var q := Vector3(signf(p.x) * pow(absf(p.x), 0.45), p.y, signf(p.z) * pow(absf(p.z), 0.45))
		# Más alta en el centro (relleno) y con las esquinas aplastadas.
		var edge := maxf(absf(q.x), absf(q.z))
		q.y *= lerpf(1.0, 0.35, pow(edge, 3.0))
		# Hueco de la cabeza y costura.
		if q.y > 0.0:
			q.y -= 0.32 * exp(-(q.x * q.x * 3.0 + q.z * q.z * 2.2)) * q.y
		v[i] = q * half
	return _rebuild(v, arr[Mesh.ARRAY_INDEX], 0.0)


func _rebuild(v: PackedVector3Array, idx: PackedInt32Array, _r: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for p in v:
		st.add_vertex(p)
	for i in idx:
		st.add_index(i)
	st.generate_normals()
	return st.commit()


# --- Sala de Computadora / TV --------------------------------------------------------

func _build_living(cx: float) -> void:
	var walnut := _mat(Color("4b3426"), 0.5)
	var shelf_wood := _mat(Color("634431"), 0.55)
	var legs := _mat(Color("3e2a1f"), 0.45)
	var brass := _mat(Color("c9a64a"), 0.3, 0.85)
	# Ventana con alféizar de madera, barra de nogal y cortinas de lino a los lados.
	var wx := cx - 1.05
	_window(wx, 1.85, 1.1, 0.9)
	_box(Vector3(1.34, 0.04, 0.14), walnut, Vector3(wx, 1.305, BACK_Z + 0.07))
	var rod := _cyl(0.014, 0.014, 1.42, walnut, Vector3(cx - 1.15, 2.42, BACK_Z + 0.13), null, 8)
	rod.rotation.z = PI * 0.5
	for ex: float in [cx - 1.86, cx - 0.44]:
		_sphere(0.026, walnut, Vector3(ex, 2.42, BACK_Z + 0.13))
	var linen := _pbr_mat(Color("efe4d2"), "fabric", 0.95, 0.3)
	for px: float in [wx - 0.66, wx + 0.53]:
		for k in 4:
			var fold := _cyl(0.026, 0.031, 1.28, linen, Vector3(px + (float(k) - 1.5) * 0.038, 1.76, BACK_Z + 0.12 + float(k % 2) * 0.016), null, 10)
			fold.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Moldura de techo oscura sobre la pared del fondo.
	var crown := _mat(Color("543929"), 0.55)
	_box(Vector3(HALF * 2.0, 0.09, 0.05), crown, Vector3(cx, 3.25, BACK_Z + 0.025))
	_box(Vector3(HALF * 2.0, 0.025, 0.08), crown, Vector3(cx, 3.19, BACK_Z + 0.04))
	# Dos cuadros mid-century sobre el sofá y reloj de latón a la derecha.
	_wall_art(_art_tex("arcs"), Vector3(cx - 0.18, 2.48, BACK_Z), Vector2(0.28, 0.35), walnut)
	_wall_art(_art_tex("shapes"), Vector3(cx + 0.56, 2.48, BACK_Z), Vector2(0.28, 0.35), walnut)
	_wall_clock(Vector3(cx + 1.04, 2.45, BACK_Z))
	# Lámpara colgante cálida (solo emisiva: ninguna luz dinámica extra).
	var lx := cx + 0.15
	var lz := BACK_Z + 0.78
	var pendant: Array[MeshInstance3D] = []
	pendant.append(_cyl(0.006, 0.006, 1.3, _mat(Color("2b2420"), 0.6), Vector3(lx, 3.77, lz), null, 6))
	pendant.append(_cyl(0.034, 0.034, 0.05, brass, Vector3(lx, 3.13, lz), null, 12))
	pendant.append(_cyl(0.05, 0.2, 0.2, _mat(Color("c76d52"), 0.75), Vector3(lx, 3.02, lz), null, 24))
	var glow := _mat(Color("fff1d6"), 0.5)
	glow.emission_enabled = true
	glow.emission = Color("ffc98a")
	glow.emission_energy_multiplier = 1.2
	pendant.append(_cyl(0.186, 0.186, 0.006, glow, Vector3(lx, 2.914, lz), null, 24))
	pendant.append(_sphere(0.05, glow, Vector3(lx, 2.93, lz)))
	for pm in pendant:
		pm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Sofá moderno caramelo-terracota: base, dos cojines de asiento con separación,
	# respaldo en dos piezas, brazos y patas cónicas de nogal. Asiento a 0.46 m.
	var sofa := _pbr_mat(Color("c76d52"), "fabric", 0.9, 0.35)
	var sofa_d := _pbr_mat(Color("9e4e38"), "fabric", 0.9, 0.35)
	var sofa_n := Node3D.new()
	sofa_n.position = Vector3(cx + 0.15, 0, BACK_Z + 0.5)
	add_child(sofa_n)
	var parts: Array[Array] = [
		[Vector3(1.4, 0.16, 0.78), Vector3(0, 0.2, 0.04), sofa_d],
		[Vector3(1.4, 0.5, 0.14), Vector3(0, 0.5, -0.33), sofa_d],
		[Vector3(0.49, 0.18, 0.66), Vector3(-0.25, 0.37, 0.1), sofa],
		[Vector3(0.49, 0.18, 0.66), Vector3(0.25, 0.37, 0.1), sofa],
		[Vector3(0.49, 0.42, 0.18), Vector3(-0.25, 0.66, -0.22), sofa],
		[Vector3(0.49, 0.42, 0.18), Vector3(0.25, 0.66, -0.22), sofa],
		[Vector3(0.2, 0.36, 0.78), Vector3(-0.6, 0.44, 0.04), sofa],
		[Vector3(0.2, 0.36, 0.78), Vector3(0.6, 0.44, 0.04), sofa],
	]
	for part in parts:
		var mi := MeshInstance3D.new()
		mi.mesh = _rounded_box(part[0] as Vector3, 0.05)
		mi.material_override = part[2] as Material
		mi.position = part[1] as Vector3
		sofa_n.add_child(mi)
		# Respaldo ligeramente reclinado.
		if (part[1] as Vector3).y > 0.6:
			mi.rotation.x = -0.12
	for lgx: float in [-0.62, 0.62]:
		for lgz: float in [-0.3, 0.38]:
			_cyl(0.026, 0.014, 0.13, legs, Vector3(lgx, 0.065, lgz), sofa_n, 10)
	for pair: Array in [[Color("e5b84b"), Vector3(-0.36, 0.62, -0.08), 0.3], [Color("6d9b83"), Vector3(0.38, 0.6, -0.08), -0.3]]:
		var cushion := MeshInstance3D.new()
		cushion.mesh = _pillow_mesh(Vector3(0.34, 0.12, 0.34))
		cushion.material_override = _pbr_mat(pair[0] as Color, "fabric", 0.9, 0.25)
		cushion.position = pair[1] as Vector3
		cushion.rotation = Vector3(-1.2, float(pair[2]), 0)
		sofa_n.add_child(cushion)
	# Alfombra tejida geométrica (crema con borde y rombos terracota / azul pizarra).
	var rug := PlaneMesh.new()
	rug.size = Vector2(2.0, 1.3)
	var rug_mat := _mat(Color.WHITE, 1.0)
	rug_mat.albedo_texture = _art_tex("rug")
	_add(rug, rug_mat, Vector3(cx + 0.12, 0.009, BACK_Z + 1.45))
	# Estantería flotante de nogal con libros en tonos curados y suculenta colgante.
	var shx := cx + 0.15
	var shelf_top := 1.5725
	_box(Vector3(1.0, 0.045, 0.24), shelf_wood, Vector3(shx, 1.55, BACK_Z + 0.13))
	for bs: float in [-0.38, 0.38]:
		_box(Vector3(0.03, 0.1, 0.18), shelf_wood, Vector3(shx + bs, 1.48, BACK_Z + 0.1))
	var book_cols: Array[Color] = [Color("7a2e3a"), Color("c8902f"), Color("7f9f86"), Color("4f6d8a"),
		Color("e9dcc0"), Color("a34a3c"), Color("5f7f6a"), Color("d9b98a")]
	var book_w: Array[float] = [0.05, 0.065, 0.045, 0.06, 0.07, 0.05, 0.055, 0.045]
	var book_h: Array[float] = [0.22, 0.25, 0.19, 0.24, 0.2, 0.23, 0.18, 0.21]
	var bx := shx - 0.44
	for i in book_cols.size():
		var bw: float = book_w[i]
		var bh: float = book_h[i]
		_box(Vector3(bw, bh, 0.17), _mat(book_cols[i], 0.8), Vector3(bx + bw * 0.5, shelf_top + bh * 0.5, BACK_Z + 0.13))
		bx += bw + 0.004
	var lean := _box(Vector3(0.045, 0.2, 0.16), _mat(Color("4f6d8a"), 0.8), Vector3(bx + 0.05, shelf_top + 0.097, BACK_Z + 0.13))
	lean.rotation.z = -0.32
	_box(Vector3(0.2, 0.035, 0.15), _mat(Color("7a2e3a"), 0.8), Vector3(shx + 0.2, shelf_top + 0.0175, BACK_Z + 0.13))
	_box(Vector3(0.18, 0.03, 0.14), _mat(Color("e9dcc0"), 0.8), Vector3(shx + 0.2, shelf_top + 0.05, BACK_Z + 0.13))
	var terra := _mat(Color("c4673f"), 0.8)
	var leaf := _mat(Color("6d9b83"), 0.7)
	var leaf_l := _mat(Color("8fae8b"), 0.7)
	var pot_x := shx + 0.4
	_cyl(0.055, 0.042, 0.085, terra, Vector3(pot_x, shelf_top + 0.0425, BACK_Z + 0.14), null, 14)
	for j in 5:
		var a := TAU * float(j) / 5.0
		_sphere(0.03, leaf if j % 2 == 0 else leaf_l, Vector3(pot_x + cos(a) * 0.028, shelf_top + 0.1, BACK_Z + 0.14 + sin(a) * 0.028), Vector3(1.0, 0.55, 1.0))
	# Tallo colgante que cae por el canto de la balda.
	for j in 5:
		_sphere(0.022, leaf if j % 2 == 0 else leaf_l, Vector3(pot_x + 0.05 + sin(float(j) * 1.3) * 0.015, shelf_top + 0.05 - float(j) * 0.055, BACK_Z + 0.26), Vector3(1.0, 0.7, 0.6))
	# Tele sobre mueble bajo de nogal (con cajones y patas cónicas), bajo la ventana.
	var tv_x := cx - 1.12
	var tv_frame := _mat(Color("24262c"), 0.42)
	_box(Vector3(0.96, 0.34, 0.36), shelf_wood, Vector3(tv_x, 0.27, BACK_Z + 0.2))
	for s: float in [-1.0, 1.0]:
		_box(Vector3(0.44, 0.24, 0.012), _mat(Color("7a5640"), 0.5), Vector3(tv_x + s * 0.235, 0.27, BACK_Z + 0.384))
		_sphere(0.014, brass, Vector3(tv_x + s * 0.06, 0.27, BACK_Z + 0.395))
		for lgz: float in [BACK_Z + 0.06, BACK_Z + 0.34]:
			_cyl(0.02, 0.012, 0.1, legs, Vector3(tv_x + s * 0.42, 0.05, lgz), null, 8)
	_box(Vector3(0.24, 0.04, 0.14), tv_frame, Vector3(tv_x, 0.46, BACK_Z + 0.18))
	_box(Vector3(0.94, 0.56, 0.04), tv_frame, Vector3(tv_x, 0.76, BACK_Z + 0.16))
	# Pantallas vivas: textura del menú de la Smart TV y escritorio XP en el monitor.
	var tv_tex := _art_tex("tv")
	_tv_mat = _mat(Color(0.5, 0.5, 0.56), 0.08)
	_tv_mat.metallic_specular = 0.9
	_tv_mat.albedo_texture = tv_tex
	_tv_mat.emission_enabled = true
	_tv_mat.emission = Color.WHITE
	_tv_mat.emission_texture = tv_tex
	_tv_mat.emission_energy_multiplier = 0.55
	var screen := QuadMesh.new()
	screen.size = Vector2(0.86, 0.48)
	_add(screen, _tv_mat, Vector3(tv_x, 0.76, BACK_Z + 0.182))
	# Escritorio con computadora (monitor, teclado, ratón y silla) a la derecha.
	var dx := cx + 1.48
	var wood := _mat(Color("a77b58"), 0.55)
	var dark := _mat(Color("2f333b"), 0.4)
	_box(Vector3(0.98, 0.045, 0.54), wood, Vector3(dx, 0.74, BACK_Z + 0.32))
	for sx: float in [-0.42, 0.42]:
		_box(Vector3(0.05, 0.74, 0.05), dark, Vector3(dx + sx, 0.37, BACK_Z + 0.12))
		_box(Vector3(0.05, 0.74, 0.05), dark, Vector3(dx + sx, 0.37, BACK_Z + 0.52))
	# Monitor de PC con pantalla brillante.
	_box(Vector3(0.18, 0.02, 0.14), dark, Vector3(dx, 0.77, BACK_Z + 0.22))
	_box(Vector3(0.05, 0.16, 0.04), dark, Vector3(dx, 0.85, BACK_Z + 0.2))
	_box(Vector3(0.62, 0.38, 0.03), dark, Vector3(dx, 1.04, BACK_Z + 0.21))
	var pc_tex := _art_tex("pc")
	_pc_mat = _mat(Color(0.5, 0.5, 0.55), 0.12)
	_pc_mat.albedo_texture = pc_tex
	_pc_mat.emission_enabled = true
	_pc_mat.emission = Color.WHITE
	_pc_mat.emission_texture = pc_tex
	_pc_mat.emission_energy_multiplier = 0.7
	var pc_q := QuadMesh.new()
	pc_q.size = Vector2(0.56, 0.32)
	_add(pc_q, _pc_mat, Vector3(dx, 1.04, BACK_Z + 0.228))
	# Teclado y ratón.
	_box(Vector3(0.36, 0.018, 0.13), _mat(Color("e8ecf0"), 0.5), Vector3(dx - 0.04, 0.772, BACK_Z + 0.42))
	_box(Vector3(0.05, 0.022, 0.08), _mat(Color("3a404a"), 0.35), Vector3(dx + 0.24, 0.774, BACK_Z + 0.42))
	# Silla de escritorio.
	_cyl(0.22, 0.22, 0.05, _mat(Color("52658f"), 0.7), Vector3(dx, 0.46, BACK_Z + 0.86))
	_cyl(0.03, 0.03, 0.44, dark, Vector3(dx, 0.22, BACK_Z + 0.86))
	_box(Vector3(0.42, 0.38, 0.05), _mat(Color("52658f"), 0.7), Vector3(dx, 0.72, BACK_Z + 1.05))
	# Props 3D reales DENTRO del encuadre vertical: monstera a la izquierda del sofá,
	# planta en maceta a su derecha (adelantada: entre brazo y escritorio solo hay 12 cm)
	# y altavoz delante del mueble de la tele (detrás se atravesaría con él).
	_place_prop("res://assets/props/monstera.glb", Vector3(cx - 0.88, 0.0, BACK_Z + 0.62), 0.85, 0.0)
	_place_prop("res://assets/props/potted_plant.glb", Vector3(cx + 0.94, 0.0, BACK_Z + 1.16), 0.58, 0.0)
	_place_prop("res://assets/props/speaker.glb", Vector3(cx - 1.48, 0.0, BACK_Z + 0.62), 0.68, 18.0)
	# Luces suaves de baile (apagadas normalmente; en Ultra Bajo no se encienden).
	_dance_lights.clear()
	for pair: Array in [[Vector3(cx - 1.1, 2.35, 0.35), Color("ff7eb6")], [Vector3(cx + 1.1, 2.35, 0.35), Color("7cb8ff")]]:
		var dl := OmniLight3D.new()
		dl.position = pair[0]
		dl.light_color = pair[1]
		dl.light_energy = 0.0
		dl.omni_range = 4.5
		dl.visible = false
		add_child(dl)
		_dance_lights.append(dl)


## Cuadro enmarcado colgado en la pared del fondo (`center.z` = plano del muro): marco
## de cuatro listones con relieve, paspartú crema y lámina con textura procedural.
func _wall_art(tex: Texture2D, center: Vector3, art: Vector2, frame_mat: Material, border := 0.035, mat_w := 0.03) -> void:
	var inner := art + Vector2(mat_w, mat_w) * 2.0
	var outer := inner + Vector2(border, border) * 2.0
	var depth := 0.04
	var fz := center.z + depth * 0.5
	for s: float in [-1.0, 1.0]:
		_box(Vector3(outer.x, border, depth), frame_mat, Vector3(center.x, center.y + s * (inner.y + border) * 0.5, fz))
		_box(Vector3(border, inner.y, depth), frame_mat, Vector3(center.x + s * (inner.x + border) * 0.5, center.y, fz))
	_box(Vector3(inner.x, inner.y, 0.012), _mat(Color("f3ecdf"), 0.85), Vector3(center.x, center.y, center.z + 0.006))
	var q := QuadMesh.new()
	q.size = art
	var m := _mat(Color.WHITE, 0.8)
	m.albedo_texture = tex
	_add(q, m, Vector3(center.x, center.y, center.z + 0.0135))


## Reloj de pared: aro de latón, esfera crema, marcas y agujas oscuras a la hora real.
func _wall_clock(pos: Vector3) -> void:
	var brass := _mat(Color("c9a64a"), 0.3, 0.85)
	var ink := _mat(Color("2b2420"), 0.5)
	var rim := _cyl(0.16, 0.16, 0.035, brass, pos + Vector3(0, 0, 0.018), null, 32)
	rim.rotation.x = PI * 0.5
	var face := _cyl(0.14, 0.14, 0.01, _mat(Color("f4ecd8"), 0.6), pos + Vector3(0, 0, 0.038), null, 32)
	face.rotation.x = PI * 0.5
	for i in 12:
		var a := TAU * float(i) / 12.0
		var major: bool = i % 3 == 0
		var tick := _box(Vector3(0.008, 0.03 if major else 0.016, 0.004), ink, pos + Vector3(sin(a) * 0.112, cos(a) * 0.112, 0.045))
		tick.rotation.z = -a
	var now := Time.get_time_dict_from_system()
	var mins: float = float(now.get("minute", 10))
	var hours: float = float(int(now.get("hour", 10)) % 12) + mins / 60.0
	for hand: Array in [[hours / 12.0, 0.07, 0.012], [mins / 60.0, 0.105, 0.008]]:
		var pivot := Node3D.new()
		pivot.position = pos + Vector3(0, 0, 0.05)
		pivot.rotation.z = -TAU * float(hand[0])
		add_child(pivot)
		var hl: float = float(hand[1])
		_box(Vector3(float(hand[2]), hl, 0.004), ink, Vector3(0, hl * 0.5 - 0.015, 0), pivot)
	_sphere(0.012, brass, pos + Vector3(0, 0, 0.054))


# --- Texturas procedurales (cuadros, alfombra y pantallas) --------------------------------

## Se generan una sola vez por ejecución (pequeñas, con mipmaps) y se comparten.
static var _art_cache: Dictionary = {}


func _art_tex(kind: String) -> ImageTexture:
	if _art_cache.has(kind):
		return _art_cache[kind] as ImageTexture
	var img: Image
	match kind:
		"arcs":
			img = _paint_arcs()
		"shapes":
			img = _paint_shapes()
		"night":
			img = _paint_night()
		"botanic":
			img = _paint_botanic()
		"rug":
			img = _paint_rug()
		"tv":
			img = _paint_tv()
		_:
			img = _paint_pc()
	img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)
	_art_cache[kind] = tex
	return tex


func _img_vgrad(img: Image, c0: Color, c1: Color, y0: int, y1: int) -> void:
	var w := img.get_width()
	for y in range(y0, y1):
		var t := float(y - y0) / float(maxi(y1 - y0 - 1, 1))
		img.fill_rect(Rect2i(0, y, w, 1), c0.lerp(c1, t))


## Disco o anillo con borde suavizado (solo recorre su caja); `upper`: medio arco.
func _img_ring(img: Image, cx: float, cy: float, r_out: float, r_in: float, col: Color, upper := false) -> void:
	var w := img.get_width()
	var h := img.get_height()
	var x0 := maxi(int(cx - r_out) - 1, 0)
	var x1 := mini(int(cx + r_out) + 2, w)
	var y0 := maxi(int(cy - r_out) - 1, 0)
	var y1 := mini(int(cy + r_out) + 2, h)
	if upper:
		y1 = mini(y1, int(ceilf(cy)))
	for y in range(y0, y1):
		for x in range(x0, x1):
			var d := Vector2(float(x) + 0.5 - cx, float(y) + 0.5 - cy).length()
			var a := clampf(r_out - d + 0.5, 0.0, 1.0)
			if r_in > 0.0:
				a *= clampf(d - r_in + 0.5, 0.0, 1.0)
			a *= col.a
			if a > 0.0:
				var base := img.get_pixel(x, y)
				img.set_pixel(x, y, Color(lerpf(base.r, col.r, a), lerpf(base.g, col.g, a), lerpf(base.b, col.b, a)))


## Arcos concéntricos mid-century (terracota, mostaza, salvia, azul marino) y sol.
func _paint_arcs() -> Image:
	var img := Image.create_empty(128, 160, false, Image.FORMAT_RGB8)
	img.fill(Color("efe4cf"))
	img.fill_rect(Rect2i(0, 118, 128, 42), Color("e2c9a8"))
	var bands: Array[Color] = [Color("c4673f"), Color("e0a83a"), Color("8fae8b"), Color("2f3e5c")]
	for i in bands.size():
		var r := 54.0 - float(i) * 11.0
		_img_ring(img, 64.0, 118.0, r, r - 9.0, bands[i], true)
	_img_ring(img, 98.0, 30.0, 13.0, 0.0, Color("d9824f"))
	_img_ring(img, 26.0, 136.0, 9.0, 0.0, Color("2f3e5c"))
	img.fill_rect(Rect2i(14, 150, 100, 2), Color("c4673f"))
	return img


## Bloques geométricos: horizonte azul marino, semicírculo terracota, sol mostaza.
func _paint_shapes() -> Image:
	var img := Image.create_empty(128, 160, false, Image.FORMAT_RGB8)
	img.fill(Color("e9dcc4"))
	img.fill_rect(Rect2i(0, 92, 128, 68), Color("2f3e5c"))
	_img_ring(img, 44.0, 92.0, 34.0, 0.0, Color("c4673f"), true)
	_img_ring(img, 94.0, 44.0, 18.0, 0.0, Color("e0a83a"))
	_img_ring(img, 128.0, 160.0, 46.0, 0.0, Color("8fae8b"))
	_img_ring(img, 44.0, 160.0, 30.0, 25.0, Color("efe4cf"), true)
	_img_ring(img, 102.0, 132.0, 7.0, 0.0, Color("c4673f"))
	img.fill_rect(Rect2i(16, 20, 40, 3), Color("2f3e5c"))
	img.fill_rect(Rect2i(16, 28, 26, 3), Color("8fae8b"))
	return img


## Paisaje nocturno para el dormitorio: luna, estrellas y colinas con una ventanita.
func _paint_night() -> Image:
	var img := Image.create_empty(96, 120, false, Image.FORMAT_RGB8)
	_img_vgrad(img, Color("141a3a"), Color("4a3f7a"), 0, 120)
	_img_ring(img, 64.0, 32.0, 21.0, 0.0, Color(0.95, 0.9, 0.77, 0.16))
	_img_ring(img, 64.0, 32.0, 12.0, 0.0, Color("f3e6c4"))
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in 26:
		var sx := rng.randi_range(2, 93)
		var sy := rng.randi_range(2, 70)
		img.set_pixel(sx, sy, Color("fff6dc") if i % 3 == 0 else Color("b9b6e8"))
	_img_ring(img, 18.0, 150.0, 62.0, 0.0, Color("2a3556"))
	_img_ring(img, 86.0, 162.0, 66.0, 0.0, Color("1c2440"))
	img.fill_rect(Rect2i(70, 100, 4, 4), Color("ffcf7a"))
	return img


## Lámina botánica para la cocina: pilea en maceta de barro sobre papel crema.
func _paint_botanic() -> Image:
	var img := Image.create_empty(96, 120, false, Image.FORMAT_RGB8)
	img.fill(Color("efe6d2"))
	img.fill_rect(Rect2i(47, 30, 2, 60), Color("4f7a5a"))
	var leaves: Array[Vector3] = [Vector3(48, 24, 8), Vector3(38, 40, 9), Vector3(58, 48, 10),
		Vector3(37, 62, 10), Vector3(59, 72, 9)]
	var greens: Array[Color] = [Color("8fae8b"), Color("6d9b83"), Color("5f8a6c"), Color("7f9f86"), Color("6d9b83")]
	for i in leaves.size():
		_img_ring(img, leaves[i].x, leaves[i].y, leaves[i].z, 0.0, greens[i])
	img.fill_rect(Rect2i(36, 92, 24, 18), Color("c4673f"))
	img.fill_rect(Rect2i(33, 88, 30, 6), Color("a9543a"))
	img.fill_rect(Rect2i(30, 112, 36, 2), Color("8a7a66"))
	return img


## Alfombra tejida: borde terracota, filete azul pizarra y rombos alternos con trama.
func _paint_rug() -> Image:
	var img := Image.create_empty(128, 128, false, Image.FORMAT_RGB8)
	var cream := Color("efe3cc")
	var terra := Color("b9603f")
	var slate := Color("4f6d8a")
	var mustard := Color("d9a441")
	for y in 128:
		var v := (float(y) + 0.5) / 128.0
		for x in 128:
			var u := (float(x) + 0.5) / 128.0
			var d := minf(minf(u, 1.0 - u), minf(v, 1.0 - v))
			var c := cream
			if d < 0.045:
				c = terra
			elif d < 0.07:
				c = cream
			elif d < 0.085:
				c = slate
			else:
				var gu := u * 6.0
				var gv := v * 6.0
				var m := absf(fposmod(gu, 1.0) - 0.5) + absf(fposmod(gv, 1.0) - 0.5)
				var cell := int(floorf(gu)) + int(floorf(gv))
				if m < 0.12:
					c = mustard
				elif m > 0.3 and m < 0.4:
					c = terra if cell % 2 == 0 else slate
			var weave := 0.92 + 0.08 * float((x + y) % 2)
			img.set_pixel(x, y, Color(c.r * weave, c.g * weave, c.b * weave))
	return img


## Menú de la Smart TV: degradado nocturno acogedor, luna y fila de apps de colores.
func _paint_tv() -> Image:
	var img := Image.create_empty(128, 72, false, Image.FORMAT_RGB8)
	_img_vgrad(img, Color("161a3a"), Color("4a2f5e"), 0, 44)
	_img_vgrad(img, Color("4a2f5e"), Color("b4605a"), 44, 72)
	_img_ring(img, 102.0, 18.0, 15.0, 0.0, Color(1.0, 0.85, 0.65, 0.18))
	_img_ring(img, 102.0, 18.0, 8.0, 0.0, Color("ffe3b0"))
	img.fill_rect(Rect2i(8, 8, 34, 4), Color("ece8f6"))
	img.fill_rect(Rect2i(8, 15, 22, 2), Color("a9a3c9"))
	img.fill_rect(Rect2i(8, 20, 14, 5), Color("e5b84b"))
	var apps: Array[Color] = [Color("e5484d"), Color("3fb6a8"), Color("e5b84b"), Color("8a6be0"), Color("5fbf6a")]
	for i in apps.size():
		var ax := 7 + i * 24
		if i == 0:
			img.fill_rect(Rect2i(ax - 1, 43, 22, 18), Color("ffffff"))
		img.fill_rect(Rect2i(ax, 44, 20, 16), apps[i])
		img.fill_rect(Rect2i(ax, 44, 20, 2), apps[i].lightened(0.3))
		img.fill_rect(Rect2i(ax + 7, 49, 6, 6), apps[i].lightened(0.55))
	img.fill_rect(Rect2i(110, 4, 12, 2), Color("ece8f6"))
	return img


## Escritorio de PC clásico: cielo azul, colina verde, nubes, iconos y barra de tareas.
func _paint_pc() -> Image:
	var img := Image.create_empty(128, 72, false, Image.FORMAT_RGB8)
	_img_vgrad(img, Color("2f6fd6"), Color("a6d0f5"), 0, 46)
	for x in 128:
		var top := int(40.0 + 6.0 * sin(float(x) * 0.045 + 0.6) - 3.0 * sin(float(x) * 0.11))
		for y in range(top, 64):
			var t := float(y - top) / float(maxi(64 - top, 1))
			img.set_pixel(x, y, Color("86c84a").lerp(Color("2f7d1f"), t))
	for cl: Vector3 in [Vector3(30, 14, 7), Vector3(38, 11, 9), Vector3(47, 15, 6), Vector3(92, 21, 6), Vector3(100, 18, 8)]:
		_img_ring(img, cl.x, cl.y, cl.z, 0.0, Color(1.0, 1.0, 1.0, 0.85))
	var icons: Array[Color] = [Color("f3d36b"), Color("e8e8e8"), Color("5aa0ff")]
	for i in icons.size():
		img.fill_rect(Rect2i(4, 4 + i * 12, 7, 7), icons[i])
		img.fill_rect(Rect2i(3, 12 + i * 12, 9, 1), Color("f4f8ff"))
	_img_vgrad(img, Color("3a7bea"), Color("1f4fc4"), 64, 72)
	img.fill_rect(Rect2i(0, 64, 20, 8), Color("3c9a3c"))
	img.fill_rect(Rect2i(0, 64, 20, 1), Color("6cc66c"))
	img.fill_rect(Rect2i(3, 66, 4, 4), Color("f4f8ff"))
	img.fill_rect(Rect2i(104, 64, 24, 8), Color("1590e0"))
	img.fill_rect(Rect2i(110, 67, 12, 2), Color("f4f8ff"))
	img.fill_rect(Rect2i(24, 65, 26, 6), Color("4f8ef2"))
	return img


# --- Cocina ----------------------------------------------------------------------------

func _build_kitchen(cx: float) -> void:
	_window(cx - 0.9, 1.9, 0.9, 0.7)
	var front_mat := _mat(Color("8fd3a8"), 0.55)
	var top_mat := _pbr_mat(Color("f5f1ea"), "stone", 0.3, 0.8)
	var steel := _mat(Color("cfd6da"), 0.25, 0.85)
	# Encimera del fondo con fogones, fregadero, armarios altos y nevera.
	_box(Vector3(3.4, 0.86, 0.6), front_mat, Vector3(cx + 0.2, 0.43, BACK_Z + 0.3))
	_box(Vector3(3.44, 0.04, 0.64), top_mat, Vector3(cx + 0.2, 0.88, BACK_Z + 0.31))
	_box(Vector3(3.4, 0.5, 0.012), _shader_mat(TILE_SHADER, {"tile_a": Color("ffffff"), "tile_b": Color("eef4f2"), "tile_size": 0.12}), Vector3(cx + 0.2, 1.15, BACK_Z + 0.006))
	_box(Vector3(1.6, 0.6, 0.35), front_mat, Vector3(cx + 0.9, 2.05, BACK_Z + 0.18))
	for i in 4:
		_cyl(0.09, 0.09, 0.012, _mat(Color("333333"), 0.5), Vector3(cx + 0.6 + (i % 2) * 0.25, 0.906, BACK_Z + 0.2 + (i / 2) * 0.22))
	_box(Vector3(0.5, 0.02, 0.36), steel, Vector3(cx - 0.4, 0.9, BACK_Z + 0.3))
	_box(Vector3(0.7, 1.9, 0.65), _mat(Color("f2f4f5"), 0.3), Vector3(cx + 1.75, 0.95, BACK_Z + 0.33))
	_box(Vector3(0.03, 0.5, 0.03), steel, Vector3(cx + 1.45, 1.2, BACK_Z + 0.68))
	# Isla delante del personaje con el plato.
	_box(Vector3(1.4, COUNTER_H - 0.04, 0.5), _mat(Color("c98f63"), 0.55), Vector3(cx, (COUNTER_H - 0.04) * 0.5, COUNTER_Z))
	_box(Vector3(1.5, 0.04, 0.58), top_mat, Vector3(cx, COUNTER_H - 0.02, COUNTER_Z))
	plate = Node3D.new()
	plate.position = Vector3(cx - 0.14, COUNTER_H + 0.005, COUNTER_Z - 0.12)
	add_child(plate)
	var plate_mat := _mat(Color("ffffff"), 0.2)
	_cyl(0.13, 0.09, 0.018, plate_mat, Vector3(0, 0.009, 0), plate, 32)
	_cyl(0.1, 0.1, 0.004, _mat(Color("f3f3f8"), 0.25), Vector3(0, 0.019, 0), plate, 32)
	# Vaso y frutero de decoración.
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.85, 0.95, 1.0, 0.35)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.roughness = 0.05
	_cyl(0.035, 0.03, 0.12, glass, Vector3(cx + 0.25, COUNTER_H + 0.06, COUNTER_Z - 0.1))
	_cyl(0.14, 0.09, 0.07, _mat(Color("e07a5f"), 0.6), Vector3(cx + 0.55, COUNTER_H + 0.035, COUNTER_Z + 0.05))
	for i in 3:
		_sphere(0.045, _mat([Color("ff5a4a"), Color("ffd34a"), Color("8fd34a")][i], 0.5), Vector3(cx + 0.5 + i * 0.05, COUNTER_H + 0.09, COUNTER_Z + 0.03 + (i % 2) * 0.04))
	# Alimentos y despensa 3D optimizados (Poly Haven CC0).
	_place_prop("res://assets/props/apple_prop.glb", Vector3(cx + 0.38, COUNTER_H, COUNTER_Z + 0.08), 0.095, 25.0)
	_place_prop("res://assets/props/bananas_prop.glb", Vector3(cx + 0.52, COUNTER_H, COUNTER_Z - 0.1), 0.11, -35.0)
	_place_prop("res://assets/props/pantry_box.glb", Vector3(cx - 0.85, 0.9, BACK_Z + 0.32), 0.24, 10.0)
	# Lámina botánica entre la ventana y los armarios altos.
	var walnut := _mat(Color("4b3426"), 0.5)
	_wall_art(_art_tex("botanic"), Vector3(cx - 0.14, 1.98, BACK_Z), Vector2(0.22, 0.275), walnut, 0.025, 0.02)
	# Repisa de nogal sobre la ventana con frascos de despensa y un potus.
	var shelf_y := 2.47
	_box(Vector3(0.86, 0.035, 0.18), walnut, Vector3(cx - 0.9, shelf_y, BACK_Z + 0.09))
	for bs: float in [-0.34, 0.34]:
		_box(Vector3(0.025, 0.08, 0.14), walnut, Vector3(cx - 0.9 + bs, shelf_y - 0.055, BACK_Z + 0.07))
	var jar_top := shelf_y + 0.0175
	var lid := _mat(Color("c9a64a"), 0.35, 0.8)
	var jars: Array[Color] = [Color("e8a33d"), Color("f1e3c0"), Color("6b4a32"), Color("c4673f")]
	for i in jars.size():
		var jh: float = [0.13, 0.1, 0.12, 0.09][i]
		var jx := cx - 1.22 + float(i) * 0.15
		_cyl(0.045, 0.045, jh, _mat(jars[i], 0.45), Vector3(jx, jar_top + jh * 0.5, BACK_Z + 0.09), null, 14)
		_cyl(0.048, 0.048, 0.02, lid, Vector3(jx, jar_top + jh + 0.01, BACK_Z + 0.09), null, 14)
	_cyl(0.045, 0.036, 0.07, _mat(Color("c4673f"), 0.8), Vector3(cx - 0.6, jar_top + 0.035, BACK_Z + 0.09), null, 12)
	var ivy: Array[StandardMaterial3D] = [_mat(Color("6d9b83"), 0.7), _mat(Color("8fae8b"), 0.7)]
	for j in 6:
		_sphere(0.026, ivy[j % 2],
			Vector3(cx - 0.6 + sin(float(j) * 1.7) * 0.03, jar_top + 0.08 - float(j) * 0.045, BACK_Z + 0.12 + float(j) * 0.01), Vector3(1.0, 0.7, 0.7))


# --- Patio exterior: juegos, macetas y clima real ---------------------------------

func _build_patio(cx: float) -> void:
	# Suelo exterior: césped procedural en espacio del mundo (cero mosaico repetitivo).
	var grass := PlaneMesh.new()
	grass.size = Vector2(HALF * 2.0 + 0.8, 7.2)
	_grass_mat = ShaderMaterial.new()
	_grass_mat.shader = GRASS_SHADER
	_add(grass, _grass_mat, Vector3(cx, 0.0, BACK_Z + 3.5))
	var stone := _pbr_mat(Color("c9c0b2"), "stone", 0.88, 1.4, 1.1)
	for i in 4:
		_box(Vector3(0.55, 0.018, 0.5), stone, Vector3(cx - 1.6 + i * 0.72, 0.009, 0.0))
	# Cielo exterior alto (cubre TODO al mirar arriba en modo estrellas, sin hueco azul).
	var sky := PlaneMesh.new()
	sky.size = Vector2(HALF * 2.0 + 10.0, 20.0)
	sky.orientation = PlaneMesh.FACE_Z
	var sky_mat := ShaderMaterial.new()
	sky_mat.shader = SKY_SHADER
	sky_mat.set_shader_parameter("sky_bottom", 0.0)
	sky_mat.set_shader_parameter("sky_top", 12.0)
	_skies.append(sky_mat)
	_add(sky, sky_mat, Vector3(cx, 9.5, BACK_Z - 4.4))
	# Fondo escénico lejano sin repetición: colinas mate DETRÁS de la arboleda (no tapan troncos).
	_sphere(3.0, _mat(Color("4c7f47"), 0.96), Vector3(cx - 2.2, -1.35, BACK_Z - 4.15), Vector3(1.5, 0.72, 0.22))
	_sphere(2.7, _mat(Color("5b8e53"), 0.96), Vector3(cx + 2.3, -1.25, BACK_Z - 4.2), Vector3(1.45, 0.74, 0.22))
	_sphere(4.0, _mat(Color("5a8a74"), 0.97), Vector3(cx + 0.15, -1.2, BACK_Z - 4.3), Vector3(1.65, 0.78, 0.2))
	# Árboles lejanos delante de las colinas (z = -2.55..-3.15): ciprés, roble y arbolito.
	var trunk_m := _mat(Color("6c4c34"), 0.94)
	# Ciprés alto a la izquierda-atrás.
	var c1 := Vector3(cx - 2.55, 0.0, BACK_Z - 2.65)
	_cyl(0.06, 0.1, 1.2, trunk_m, c1 + Vector3(0, 0.6, 0))
	_cyl(0.18, 0.58, 1.5, _mat(Color("2f6038"), 0.95), c1 + Vector3(0, 1.85, 0), null, 10)
	_cyl(0.04, 0.42, 1.4, _mat(Color("3b7444"), 0.95), c1 + Vector3(0, 2.95, 0), null, 10)
	# Roble irregular al centro-atrás, tronco firme en el suelo.
	var o1 := Vector3(cx - 0.85, 0.0, BACK_Z - 3.1)
	_cyl(0.09, 0.13, 1.9, trunk_m, o1 + Vector3(0, 0.95, 0))
	_sphere(0.62, _mat(Color("3c7640"), 0.94), o1 + Vector3(0.0, 2.25, 0.0), Vector3(1.25, 0.85, 0.9))
	_sphere(0.42, _mat(Color("4e8f4b"), 0.94), o1 + Vector3(0.48, 2.0, 0.18), Vector3(1.05, 0.8, 0.88))
	_sphere(0.4, _mat(Color("36693a"), 0.94), o1 + Vector3(-0.45, 2.08, -0.08), Vector3(1.08, 0.78, 0.85))
	# Arbolito lejano con copa cohesiva a la derecha-atrás (sin puntos sueltos).
	var s1 := Vector3(cx + 1.15, 0.0, BACK_Z - 2.95)
	_cyl(0.06, 0.09, 1.45, trunk_m, s1 + Vector3(0, 0.72, 0))
	_sphere(0.48, _mat(Color("5d9a54"), 0.93), s1 + Vector3(0.0, 1.72, 0.0), Vector3(1.05, 0.92, 0.92))
	_sphere(0.32, _mat(Color("6eb062"), 0.93), s1 + Vector3(0.24, 1.92, 0.08), Vector3(0.95, 0.85, 0.88))
	# Pino / ciprés lejano extremo derecho.
	var c2 := Vector3(cx + 2.7, 0.0, BACK_Z - 2.75)
	_cyl(0.07, 0.11, 1.3, trunk_m, c2 + Vector3(0, 0.65, 0))
	_cyl(0.14, 0.56, 1.65, _mat(Color("33633c"), 0.95), c2 + Vector3(0, 2.0, 0), null, 10)
	_cyl(0.04, 0.38, 1.25, _mat(Color("41794a"), 0.95), c2 + Vector3(0, 3.05, 0), null, 10)
	# Valla de madera con textura PBR real y seto variado al fondo.
	var fence_mat := _pbr_mat(Color("9d6f45"), "wood", 0.86, 1.6, 1.25)
	_box(Vector3(HALF * 2.0, 0.08, 0.06), fence_mat, Vector3(cx, 0.45, BACK_Z + 0.02))
	_box(Vector3(HALF * 2.0, 0.08, 0.06), fence_mat, Vector3(cx, 1.0, BACK_Z + 0.02))
	for i in 12:
		_box(Vector3(0.28, 1.15, 0.045), fence_mat, Vector3(cx - 1.98 + i * 0.36, 0.58, BACK_Z + 0.05))
	var hedge_m := _mat(Color("437c3f"), 0.95)
	var hedge_hi := _mat(Color("59954d"), 0.93)
	for i in 7:
		var hs := 0.27 + (i % 3) * 0.05
		_sphere(hs, hedge_m if i % 2 == 0 else hedge_hi, Vector3(cx - 1.6 + i * 0.54, hs + 0.06, BACK_Z + 0.25), Vector3(1.18, 0.96, 0.78))
		_sphere(hs * 0.58, hedge_hi, Vector3(cx - 1.48 + i * 0.54, hs * 1.65, BACK_Z + 0.3), Vector3(1.2, 0.82, 0.78))
	# Tres macetas donde el jugador puede plantar y regar.
	_planters.clear()
	var pot_mat := _mat(Color("c96b45"), 0.75)
	var soil_mat := _mat(Color("5a4030"), 0.98)
	for idx in 3:
		var px := cx - 1.1 + idx * 1.1
		var p_root := Node3D.new()
		p_root.position = Vector3(px, 0.0, -1.05)
		add_child(p_root)
		_cyl(0.24, 0.18, 0.34, pot_mat, Vector3(0, 0.17, 0), p_root)
		_cyl(0.21, 0.21, 0.03, soil_mat, Vector3(0, 0.33, 0), p_root)
		var plant := Node3D.new()
		plant.name = "Plant"
		plant.position = Vector3(0, 0.34, 0)
		p_root.add_child(plant)
		_planters.append(plant)
	# Partículas de lluvia y granizo SOLO en el patio (nunca dentro de la casa).
	_rain_fx = _build_precip_fx(cx, false)
	_hail_fx = _build_precip_fx(cx, true)
	# Rincón de gym exterior (barra, mancuernas y esterilla).
	_build_patio_gym(cx + 1.48)
	# Manta para acostarse a mirar estrellas (con cielo nocturno y eventos raros).
	_build_patio_stargaze(cx - 0.85)
	_build_patio_firepit(cx + 0.32)
	_build_patrol_car()
	_cat_pet = _place_prop("res://assets/props/cat_pet.glb", Vector3(cx - 0.08, 0.0, 0.86), 0.3, -25.0)
	if _cat_pet:
		# Quita sombras propias que provocan rayas sobre el pelaje del gato en móvil.
		_disable_shadows(_cat_pet)
	_place_prop("res://assets/props/cat_statue.glb", Vector3(cx - 1.72, 0.0, 0.42), 0.42, 32.0)
	# Matas de hierba estilizadas suaves (sin el GLB negro/espinoso).
	var tuft_m := _pbr_mat(Color("4c8f47"), "stone", 0.95, 1.8, 0.25)
	for gp: Array in [
		[Vector3(cx - 1.85, 0.04, -0.55), 0.14],
		[Vector3(cx - 1.55, 0.04, -1.35), 0.16],
		[Vector3(cx - 0.55, 0.04, -1.38), 0.13],
		[Vector3(cx + 0.55, 0.04, -1.38), 0.15],
		[Vector3(cx + 1.68, 0.04, -1.35), 0.16],
		[Vector3(cx - 1.75, 0.04, 1.35), 0.14],
		[Vector3(cx + 0.35, 0.04, 1.38), 0.13],
		[Vector3(cx + 1.92, 0.04, 1.15), 0.14],
	]:
		_sphere(float(gp[1]), tuft_m, gp[0], Vector3(1.4, 0.55, 1.1))
	_build_sky_fx(cx)


func _build_patio_gym(gx: float) -> void:
	var steel := _mat(Color("343b45"), 0.28, 0.82)
	var chrome := _mat(Color("cfd6de"), 0.2, 0.9)
	var rubber := _pbr_mat(Color("26292e"), "stone", 0.88, 2.2, 0.25)
	var accent := _mat(Color("e06a4a"), 0.45, 0.25)
	var mat_c := _pbr_mat(Color("4d86b8"), "stone", 0.9, 2.0, 0.18)
	# Suelo modular de caucho negro para todo el rincón de gym.
	_box(Vector3(1.38, 0.025, 1.85), rubber, Vector3(gx, 0.012, 0.35))
	# Esterilla de yoga/estiramientos encima.
	_box(Vector3(0.62, 0.018, 1.25), mat_c, Vector3(gx + 0.28, 0.028, 0.62))
	# Jaula / rack de potencia con barra olímpica y discos.
	for sx: float in [-0.48, 0.48]:
		for sz: float in [-0.55, 0.05]:
			_box(Vector3(0.06, 2.08, 0.06), steel, Vector3(gx + sx, 1.04, sz))
		_box(Vector3(0.06, 0.06, 0.66), steel, Vector3(gx + sx, 2.06, -0.25))
		_box(Vector3(0.14, 0.04, 0.78), rubber, Vector3(gx + sx, 0.03, -0.25))
	_cyl(0.022, 0.022, 1.02, chrome, Vector3(gx, 2.06, 0.05)).rotation.z = PI * 0.5
	_cyl(0.02, 0.02, 1.02, steel, Vector3(gx, 2.06, -0.55)).rotation.z = PI * 0.5
	# Barra olímpica cargada con discos de color.
	_cyl(0.016, 0.016, 1.42, chrome, Vector3(gx, 1.24, 0.08)).rotation.z = PI * 0.5
	for sx: float in [-0.56, 0.56]:
		_cyl(0.19, 0.19, 0.04, rubber, Vector3(gx + sx, 1.24, 0.08)).rotation.z = PI * 0.5
		_cyl(0.14, 0.14, 0.035, accent, Vector3(gx + sx * 1.08, 1.24, 0.08)).rotation.z = PI * 0.5
	# Banco de press desplazado a un lado para no atravesar al personaje al entrenar.
	_box(Vector3(0.32, 0.065, 0.78), _mat(Color("2b2d34"), 0.58), Vector3(gx - 0.48, 0.44, -0.05))
	_box(Vector3(0.32, 0.065, 0.42), _mat(Color("2b2d34"), 0.58), Vector3(gx - 0.48, 0.58, -0.42)).rotation.x = 0.65
	_box(Vector3(0.06, 0.42, 0.06), steel, Vector3(gx - 0.48, 0.21, -0.28))
	_box(Vector3(0.06, 0.42, 0.06), steel, Vector3(gx - 0.48, 0.21, 0.22))
	# Saco de boxeo colgante a un lado del rack.
	_cyl(0.012, 0.012, 0.45, chrome, Vector3(gx + 0.58, 1.8, -0.25))
	_cyl(0.14, 0.14, 0.82, _mat(Color("b83834"), 0.52), Vector3(gx + 0.58, 1.18, -0.25))
	_box(Vector3(0.34, 0.05, 0.06), steel, Vector3(gx + 0.46, 2.02, -0.25))
	# Rack compacto con par de mancuernas.
	_box(Vector3(0.46, 0.04, 0.26), steel, Vector3(gx - 0.44, 0.28, 1.04))
	for sx: float in [-0.2, 0.2]:
		_box(Vector3(0.04, 0.28, 0.22), steel, Vector3(gx - 0.44 + sx, 0.14, 1.04))
	for ox: float in [-0.12, 0.12]:
		_cyl(0.014, 0.014, 0.2, chrome, Vector3(gx - 0.44 + ox, 0.34, 1.04)).rotation.x = PI * 0.5
		for ez: float in [-0.09, 0.09]:
			_cyl(0.05, 0.05, 0.045, accent, Vector3(gx - 0.44 + ox, 0.34, 1.04 + ez)).rotation.x = PI * 0.5


func _build_patio_stargaze(bx: float) -> void:
	# Manta acolchada + almohada para acostarse a mirar las estrellas.
	_box(Vector3(1.15, 0.028, 1.6), _pbr_mat(Color("d98ea4"), "fabric", 0.95, 0.4), Vector3(bx, 0.014, 0.85))
	_box(Vector3(0.95, 0.032, 1.4), _pbr_mat(Color("f4dce4"), "cotton", 0.95, 0.45), Vector3(bx, 0.016, 0.85))
	var pillow := MeshInstance3D.new()
	pillow.mesh = _pillow_mesh(Vector3(0.5, 0.12, 0.3))
	pillow.material_override = _pbr_mat(Color("fff8f2"), "cotton", 0.92, 0.3)
	pillow.position = Vector3(bx, 0.075, 0.22)
	add_child(pillow)


func _build_patio_firepit(fx: float) -> void:
	# Hoguera pequeña de piedra con sprite animado de fuego (BlenderKit, 10 KB).
	var stone := _pbr_mat(Color("7d7873"), "stone", 0.92, 1.6, 1.2)
	for i in 9:
		var a := TAU * i / 9.0
		_sphere(0.08, stone, Vector3(fx + cos(a) * 0.23, 0.055, 1.25 + sin(a) * 0.23), Vector3(1.2, 0.75, 1.0))
	_cyl(0.21, 0.21, 0.03, _pbr_mat(Color("3b2c26"), "stone", 0.98, 2.0), Vector3(fx, 0.015, 1.25))
	var fire := Node3D.new()
	fire.position = Vector3(fx, 0.04, 1.25)
	add_child(fire)
	var log_m := _pbr_mat(Color("5c3a21"), "wood", 0.92, 1.4, 1.1)
	for la in [0.45, -0.45, 1.35]:
		var lg := _cyl(0.028, 0.032, 0.34, log_m, Vector3(0.0, 0.035, 0.0), fire)
		lg.rotation = Vector3(PI * 0.5, la, 0.22)
	# Brasas brillantes en la base.
	var ember := StandardMaterial3D.new()
	ember.albedo_color = Color("ff4818")
	ember.emission_enabled = true
	ember.emission = Color("ff5818")
	ember.emission_energy_multiplier = 1.4
	_sphere(0.11, ember, Vector3(0.0, 0.02, 0.0), Vector3(1.1, 0.35, 1.1), fire)
	for fp in [
		[Color("ff6a1a"), 0.09, 0.24, Vector3(0.0, 0.14, 0.0)],
		[Color("ffaa22"), 0.065, 0.18, Vector3(0.02, 0.15, 0.01)],
		[Color("ffe066"), 0.04, 0.12, Vector3(-0.015, 0.13, 0.02)],
	]:
		var fm := StandardMaterial3D.new()
		fm.albedo_color = fp[0]
		fm.emission_enabled = true
		fm.emission = fp[0]
		fm.emission_energy_multiplier = 1.6
		fm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		fm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		fm.albedo_color.a = 0.85
		var cone := CylinderMesh.new()
		cone.top_radius = 0.005
		cone.bottom_radius = float(fp[1])
		cone.height = float(fp[2])
		cone.radial_segments = 10
		var fmi := _add(cone, fm, fp[3], fire)
		fmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_fire_light = OmniLight3D.new()
	_fire_light.position = Vector3(fx, 0.38, 1.25)
	_fire_light.light_color = Color("ff9f4d")
	_fire_light.light_energy = 0.0
	_fire_light.omni_range = 3.2
	add_child(_fire_light)


func _build_patrol_car() -> void:
	# Patrulla estilizada low-poly (ligera, sin inflar el APK).
	_patrol_car = Node3D.new()
	_patrol_car.position = Vector3(room_x("patio") - 7.0, 0.0, BACK_Z - 1.25)
	add_child(_patrol_car)
	var navy := _mat(Color("1e2c44"), 0.35, 0.4)
	var white := _mat(Color("f0f3f7"), 0.3, 0.2)
	var glass := _mat(Color("6c91b5"), 0.15, 0.7)
	var tire := _mat(Color("1e1f22"), 0.9)
	_box(Vector3(3.1, 0.56, 1.42), navy, Vector3(0, 0.48, 0), _patrol_car)
	_box(Vector3(1.15, 0.58, 1.44), white, Vector3(-0.05, 0.48, 0), _patrol_car)
	_box(Vector3(1.55, 0.5, 1.26), white, Vector3(-0.1, 0.98, 0), _patrol_car)
	_box(Vector3(1.4, 0.34, 1.28), glass, Vector3(-0.1, 0.99, 0), _patrol_car)
	for wx: float in [-0.95, 0.95]:
		for wz: float in [-0.72, 0.72]:
			_cyl(0.28, 0.28, 0.2, tire, Vector3(wx, 0.28, wz), _patrol_car).rotation.x = PI * 0.5
	var red_b := _mat(Color("ff2e3a"), 0.3)
	red_b.emission_enabled = true
	red_b.emission = Color("ff2e3a")
	red_b.emission_energy_multiplier = 2.0
	var blue_b := _mat(Color("2e7dff"), 0.3)
	blue_b.emission_enabled = true
	blue_b.emission = Color("2e7dff")
	blue_b.emission_energy_multiplier = 2.0
	_box(Vector3(0.22, 0.1, 0.28), red_b, Vector3(-0.1, 1.28, -0.22), _patrol_car)
	_box(Vector3(0.22, 0.1, 0.28), blue_b, Vector3(-0.1, 1.28, 0.22), _patrol_car)
	_patrol_car.visible = false
	_siren_red = OmniLight3D.new()
	_siren_red.position = Vector3(-0.22, 1.55, 0.0)
	_siren_red.light_color = Color("ff2e3a")
	_siren_red.omni_range = 5.5
	_siren_red.light_energy = 0.0
	_patrol_car.add_child(_siren_red)
	_siren_blue = OmniLight3D.new()
	_siren_blue.position = Vector3(0.22, 1.55, 0.0)
	_siren_blue.light_color = Color("2e7dff")
	_siren_blue.omni_range = 5.5
	_siren_blue.light_energy = 0.0
	_patrol_car.add_child(_siren_blue)


## Hace pasar la patrulla detrás de la valla del patio con luces roja/azul.
func trigger_patrol_car() -> void:
	if _patrol_car == null:
		return
	_patrol_active = true
	_patrol_x = room_x("patio") - 6.5
	_patrol_car.position.x = _patrol_x
	_patrol_car.visible = true
	patrol_count += 1


func _build_sky_fx(cx: float) -> void:
	_stars_root = Node3D.new()
	_stars_root.name = "PatioStars"
	add_child(_stars_root)
	_star_mats.clear()
	# Estrellas parpadeantes sobre el patio (solo visibles de noche): puntos redondos
	# brillantes con caída suave, nunca cuadrados.
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261229
	var star_tex := Fx.radial_texture(32, 2.5)
	for i in 42:
		var sm := StandardMaterial3D.new()
		sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		sm.albedo_texture = star_tex
		sm.albedo_color = Color(1.0, 0.97, 0.88, rng.randf_range(0.55, 1.0))
		sm.set_meta("phase", rng.randf_range(0.0, TAU))
		sm.set_meta("spd", rng.randf_range(1.2, 3.4))
		var r := rng.randf_range(0.014, 0.032)
		var q := QuadMesh.new()
		# Más grande que el núcleo visible: la caída radial deja un punto redondo con halo.
		q.size = Vector2(r * 3.2, r * 3.2)
		var mi := _add(q, sm, Vector3(cx + rng.randf_range(-2.6, 2.6), rng.randf_range(2.2, 4.9), BACK_Z - 0.24), _stars_root)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_star_mats.append(sm)
	_stars_root.visible = false


## Lanza un evento celeste en el cielo del patio: "shooting_star", "rocket" o "missile".
func trigger_sky_event(kind: String) -> void:
	var cx := room_x("patio")
	var node := Node3D.new()
	add_child(node)
	var body_mat := StandardMaterial3D.new()
	body_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	body_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var tail_mat := body_mat.duplicate() as StandardMaterial3D
	var start := Vector3.ZERO
	var vel := Vector3.ZERO
	var life := 1.4
	if kind == "rocket":
		# Cohete espacial esbelto con nariz cónica, aletas y llama cónica a la derecha.
		var red_mat := body_mat.duplicate() as StandardMaterial3D
		red_mat.albedo_color = Color("e84a3c")
		body_mat.albedo_color = Color("f4f6f8")
		tail_mat.albedo_color = Color(1.0, 0.68, 0.28, 0.85)
		_cyl(0.002, 0.036, 0.1, red_mat, Vector3(0, 0.16, 0), node)
		_cyl(0.036, 0.042, 0.22, body_mat, Vector3.ZERO, node)
		_box(Vector3(0.14, 0.06, 0.012), red_mat, Vector3(0, -0.08, 0), node)
		_cyl(0.03, 0.004, 0.42, tail_mat, Vector3(0, -0.32, 0), node)
		start = Vector3(cx + randf_range(0.55, 1.2), 1.85, BACK_Z - 0.2)
		vel = Vector3(randf_range(-0.12, 0.12), 1.15, 0.0)
		life = 3.2
	elif kind == "missile":
		# Misil lejano esbelto arriba a la izquierda (sin cruzarse con el cohete).
		body_mat.albedo_color = Color("cfd4da")
		tail_mat.albedo_color = Color(0.95, 0.45, 0.22, 0.8)
		var b := _cyl(0.014, 0.022, 0.26, body_mat, Vector3.ZERO, node)
		b.rotation.z = -PI * 0.5 + 0.18
		var fin := _box(Vector3(0.05, 0.06, 0.012), body_mat, Vector3(-0.11, -0.02, 0), node)
		fin.rotation.z = 0.18
		var tr := _cyl(0.004, 0.018, 0.48, tail_mat, Vector3(-0.36, -0.065, 0), node)
		tr.rotation.z = -PI * 0.5 + 0.18
		start = Vector3(cx - 2.25, 3.15, BACK_Z - 0.2)
		vel = Vector3(2.9, 0.48, 0.0)
		life = 2.0
	else:
		# Estrella fugaz: destello fino cruzando el cielo en diagonal.
		kind = "shooting_star"
		body_mat.albedo_color = Color(1.0, 0.98, 0.86, 1.0)
		tail_mat.albedo_color = Color(0.85, 0.93, 1.0, 0.65)
		_sphere(0.036, body_mat, Vector3.ZERO, Vector3.ONE, node)
		var trail := _box(Vector3(0.75, 0.02, 0.02), tail_mat, Vector3(-0.36, 0.12, 0), node)
		trail.rotation.z = -0.32
		start = Vector3(cx - 2.1, randf_range(3.6, 4.7), BACK_Z - 0.21)
		vel = Vector3(3.4, -1.15, 0.0)
		life = 1.6
	node.position = start
	_sky_events.append({"node": node, "vel": vel, "life": life, "max_life": life, "body": body_mat, "tail": tail_mat, "kind": kind})
	last_sky_event = kind
	sky_event_count += 1


func _update_sky_events(delta: float) -> void:
	var now := Time.get_ticks_msec() * 0.001
	if _cat_pet:
		# El gato camina suavemente por el patio, gira y respira (no queda estático).
		var base_x := room_x("patio") - 0.25
		var walk_u := sin(now * 0.42)
		var prev_x := _cat_pet.position.x
		var next_x := base_x + walk_u * 0.65
		_cat_pet.position.x = next_x
		_cat_pet.position.z = 0.86 + cos(now * 0.28) * 0.22
		_cat_pet.position.y = absf(sin(now * 6.0)) * 0.014 if absf(cos(now * 0.42)) > 0.2 else 0.0
		var dir_x := next_x - prev_x
		if absf(dir_x) > 0.0002:
			_cat_pet.rotation.y = lerpf(_cat_pet.rotation.y, 1.35 if dir_x > 0.0 else -1.35, minf(1.0, delta * 3.0))
		var br := 1.0 + sin(now * 2.6) * 0.03
		_cat_pet.scale = Vector3(1.0, br, 1.0)
	if _fire_light:
		var use_fl := int(Graphics.q()["shadow"]) > 0
		_fire_light.visible = use_fl
		if use_fl:
			var flicker := 0.82 + 0.18 * sin(now * 11.0) + 0.08 * cos(now * 17.0)
			_fire_light.light_energy = lerpf(0.25, 1.1, _night) * flicker
	# Patrulla de policía ocasional detrás de la valla del patio.
	if _patrol_car:
		if not _patrol_active:
			_patrol_t -= delta
			if _patrol_t <= 0.0:
				if randf() < 0.04:
					trigger_patrol_car()
				_patrol_t = randf_range(28.0, 55.0)
		else:
			_patrol_x += delta * 2.8
			_patrol_car.position.x = _patrol_x
			var flash_on := fmod(now * 5.0, 1.0) < 0.5
			var use_siren := int(Graphics.q()["shadow"]) > 0
			if _siren_red:
				_siren_red.visible = use_siren
				_siren_red.light_energy = 2.2 if flash_on else 0.05
			if _siren_blue:
				_siren_blue.visible = use_siren
				_siren_blue.light_energy = 0.05 if flash_on else 2.2
			if _patrol_x > room_x("patio") + 7.0:
				_patrol_active = false
				_patrol_car.visible = false
	if _cat_pet:
		# El gato se resguarda adentro cuando llueve o graniza.
		_cat_pet.visible = _rain < 0.15
	var night_vis := _night > 0.35
	if _stars_root:
		_stars_root.visible = night_vis
		if night_vis:
			var sky_fade := clampf((_night - 0.35) / 0.45, 0.0, 1.0) * (1.0 - 0.7 * _rain)
			for sm in _star_mats:
				var tw := 0.55 + 0.45 * sin(now * float(sm.get_meta("spd")) + float(sm.get_meta("phase")))
				sm.albedo_color.a = sky_fade * tw
	if night_vis and _rain < 0.3:
		_sky_event_t -= delta
		if _sky_event_t <= 0.0:
			var r := randf()
			# Probabilidades: misil 2%, cohete 4%, estrella fugaz 94%.
			if r < 0.02:
				trigger_sky_event("missile")
			elif r < 0.06:
				trigger_sky_event("rocket")
			else:
				trigger_sky_event("shooting_star")
			_sky_event_t = randf_range(4.5, 9.0)
	for i in range(_sky_events.size() - 1, -1, -1):
		var ev: Dictionary = _sky_events[i]
		ev["life"] = float(ev["life"]) - delta
		var k := clampf(float(ev["life"]) / float(ev["max_life"]), 0.0, 1.0)
		if k <= 0.0 or not is_instance_valid(ev["node"]):
			if is_instance_valid(ev["node"]):
				(ev["node"] as Node).queue_free()
			_sky_events.remove_at(i)
		else:
			var n: Node3D = ev["node"]
			n.position += (ev["vel"] as Vector3) * delta
			if ev["kind"] == "missile":
				var v: Vector3 = ev["vel"]
				v.y -= delta * 0.45
				ev["vel"] = v
			(ev["body"] as StandardMaterial3D).albedo_color.a = minf(1.0, k * 2.2)
			(ev["tail"] as StandardMaterial3D).albedo_color.a = minf(0.85, k * 1.6)


func _build_precip_fx(cx: float, is_hail: bool) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.position = Vector3(cx, 3.8, 0.1)
	p.amount = 200 if not is_hail else 75
	p.lifetime = 0.58 if not is_hail else 0.55
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(2.4, 0.2, 2.2)
	p.direction = Vector3(-0.1, -1.0, 0.0).normalized()
	p.spread = 3.0
	p.initial_velocity_min = 7.2 if not is_hail else 8.0
	p.initial_velocity_max = 9.0 if not is_hail else 9.8
	p.gravity = Vector3(0, -4.0, 0)
	if not is_hail:
		# Hilos finos translúcidos (en vez de bloques cuadrados).
		var qm := QuadMesh.new()
		qm.size = Vector2(0.0055, 0.36)
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.84, 0.92, 1.0, 0.48)
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
		qm.material = mat
		p.mesh = qm
	else:
		var sm := SphereMesh.new()
		sm.radius = 0.018
		sm.height = 0.036
		sm.radial_segments = 6
		sm.rings = 4
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.95, 0.98, 1.0, 0.9)
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		sm.material = mat
		p.mesh = sm
	p.emitting = false
	add_child(p)
	return p


## Raycast rápido en la Sala para tocar directamente la PC o la TV en 3D.
func living_hit(origin: Vector3, dir: Vector3) -> String:
	var cx := room_x("living")
	var plane := Plane(Vector3.BACK, BACK_Z + 0.23)
	var hit: Variant = plane.intersects_ray(origin, dir)
	if hit == null:
		return ""
	var p: Vector3 = hit
	var dx := cx + 1.48
	if absf(p.x - dx) < 0.56 and p.y > 0.55 and p.y < 1.45:
		return "pc"
	var tv_x := cx - 1.12
	if absf(p.x - tv_x) < 0.62 and p.y > 0.35 and p.y < 1.25:
		return "tv"
	return ""


## Raycast rápido en el Patio para detectar si el usuario tocó una maceta (0..2).
func planter_hit(origin: Vector3, dir: Vector3) -> int:
	var cx := room_x("patio")
	var plane := Plane(Vector3.BACK, -1.05)
	var hit: Variant = plane.intersects_ray(origin, dir)
	if hit == null:
		return -1
	var p: Vector3 = hit
	if p.y < 0.0 or p.y > 0.85:
		return -1
	for idx in 3:
		var px := cx - 1.1 + idx * 1.1
		if absf(p.x - px) < 0.38:
			return idx
	return -1


## Punto global sobre la planta de la maceta `slot` (destellos de la cosecha).
func planter_top(slot: int) -> Vector3:
	if slot < 0 or slot >= _planters.size():
		return Vector3(room_x("patio"), 0.6, -1.05)
	return _planters[slot].global_position + Vector3(0.0, 0.3, 0.0)


## Actualiza visualmente las 3 macetas del patio según el estado de cada planta.
func set_plants(plants: Array) -> void:
	for i in mini(plants.size(), _planters.size()):
		var plant_node := _planters[i]
		for ch in plant_node.get_children():
			ch.queue_free()
		var d: Dictionary = plants[i]
		var stage := int(d.get("stage", 0))
		if stage <= 0:
			continue
		var ptype := str(d.get("type", "daisy"))
		var stem_mat := _mat(Color("58a85c"), 0.8)
		var flower_col := Color("fff0a6")
		if ptype == "tulip":
			flower_col = Color("ff6f8c")
		elif ptype == "herb":
			flower_col = Color("76d18a")
		if stage == 1:
			_sphere(0.03, _mat(Color("8c6340"), 0.9), Vector3(0, 0.02, 0), Vector3(1.2, 0.7, 1.2), plant_node)
		elif stage == 2:
			_cyl(0.012, 0.016, 0.16, stem_mat, Vector3(0, 0.08, 0), plant_node)
			_sphere(0.055, stem_mat, Vector3(-0.04, 0.14, 0), Vector3(1.4, 0.6, 0.8), plant_node)
			_sphere(0.055, stem_mat, Vector3(0.04, 0.16, 0), Vector3(1.4, 0.6, 0.8), plant_node)
		else:
			_cyl(0.015, 0.02, 0.28, stem_mat, Vector3(0, 0.14, 0), plant_node)
			for k in 3:
				var a := TAU * k / 3.0
				_sphere(0.065, stem_mat, Vector3(cos(a) * 0.06, 0.16, sin(a) * 0.06), Vector3(1.3, 0.6, 0.9), plant_node)
			_sphere(0.075, _mat(flower_col, 0.55), Vector3(0, 0.3, 0), Vector3(1.1, 0.85, 1.1), plant_node)
			# Madura: halo emisivo suave sobre la flor que indica "lista para cosechar".
			var glow := StandardMaterial3D.new()
			glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			glow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			glow.albedo_color = Color(1.0, 0.93, 0.55, 0.22)
			var halo := _sphere(0.13, glow, Vector3(0, 0.3, 0), Vector3.ONE, plant_node)
			halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			# El tween va ligado al halo: muere con él al cosechar o redibujar la maceta.
			var tw := halo.create_tween().set_loops()
			tw.tween_property(halo, "scale", Vector3.ONE * 1.18, 0.9).set_trans(Tween.TRANS_SINE)
			tw.tween_property(halo, "scale", Vector3.ONE, 0.9).set_trans(Tween.TRANS_SINE)


## Deja una pequeña marca/charco de agua suave en el suelo interior al entrar mojado.
func spawn_puddle(pos: Vector3) -> void:
	if _puddle_mat == null:
		_puddle_mat = StandardMaterial3D.new()
		_puddle_mat.albedo_color = Color(0.7, 0.86, 0.96, 0.42)
		_puddle_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_puddle_mat.roughness = 0.08
		_puddle_mat.metallic_specular = 0.9
	while _puddles.size() >= MAX_PUDDLES:
		var old: Dictionary = _puddles.pop_front()
		if is_instance_valid(old["node"]):
			(old["node"] as Node).queue_free()
	var mi := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = randf_range(0.09, 0.14)
	c.bottom_radius = c.top_radius
	c.height = 0.004
	c.radial_segments = 16
	mi.mesh = c
	var mat := _puddle_mat.duplicate() as StandardMaterial3D
	mi.material_override = mat
	mi.position = Vector3(pos.x, 0.012, pos.z)
	mi.scale = Vector3(randf_range(0.9, 1.3), 1.0, randf_range(0.8, 1.1))
	add_child(mi)
	_puddles.append({"node": mi, "mat": mat, "life": 10.0, "max_life": 10.0})


func puddle_count() -> int:
	return _puddles.size()


func _update_puddles(delta: float) -> void:
	for i in range(_puddles.size() - 1, -1, -1):
		var d: Dictionary = _puddles[i]
		d["life"] = float(d["life"]) - delta
		var k := clampf(float(d["life"]) / float(d["max_life"]), 0.0, 1.0)
		if k <= 0.0 or not is_instance_valid(d["node"]):
			if is_instance_valid(d["node"]):
				(d["node"] as Node).queue_free()
			_puddles.remove_at(i)
		else:
			(d["mat"] as StandardMaterial3D).albedo_color.a = 0.42 * k


# --- Día / noche -------------------------------------------------------------------------

## Luz que entra por cada ventana (solo en Alto): foco sin sombras, cálido de día,
## anaranjado al atardecer/amanecer, apagado de noche y gris con lluvia.
func _build_window_lights() -> void:
	for w in _windows:
		var at: Vector3 = w.get_meta("light_at")
		var l := SpotLight3D.new()
		l.position = Vector3(at.x, at.y + 0.25, BACK_Z + 0.3)
		l.basis = Basis.looking_at(Vector3(0.12, -0.62, 1.0).normalized(), Vector3.UP)
		l.spot_range = 4.2
		l.spot_angle = 44.0
		l.spot_attenuation = 1.3
		l.spot_angle_attenuation = 0.85
		l.light_specular = 0.7
		l.shadow_enabled = false
		add_child(l)
		_window_lights.append(l)


## Compatibilidad con la Fase 1: lluvia sí o no.
func set_rain(on: bool) -> void:
	set_weather("rain" if on else "clear")


## Precipitación exterior: "clear", "rain", "storm" o "hail". Nunca llueve dentro:
## solo cambian el cielo de las ventanas y el porche y la luz natural que entra.
func set_weather(precip: String) -> void:
	_weather = precip if precip in ["clear", "rain", "storm", "hail"] else "clear"
	_rain_goal = 0.0 if _weather == "clear" else 1.0
	_storm_goal = 1.0 if _weather == "storm" else (0.4 if _weather == "hail" else 0.0)
	_hail_goal = 1.0 if _weather == "hail" else 0.0


func get_weather() -> String:
	return _weather


## Cantidad actual de cielo cubierto (0 … 1), para el autotest.
func get_rain() -> float:
	return _rain


func set_night(t: float) -> void:
	_night = clampf(t, 0.0, 1.0)
	_apply_light()


func set_sleep_dim(t: float) -> void:
	_sleep_dim = clampf(t, 0.0, 1.0)
	_apply_light()


## Atardecer (0 … 1): luz cálida y baja, cielo anaranjado.
func set_dusk(t: float) -> void:
	_dusk = clampf(t, 0.0, 1.0)
	_apply_light()


func get_dusk() -> float:
	return _dusk


## Registra un cielo exterior ajeno a la casa (ventana del hospital; en la Fase 3, el
## patio) para que siga la hora del día, el clima y los relámpagos.
func add_sky(m: ShaderMaterial) -> void:
	if m and not _skies.has(m):
		_skies.append(m)
		_apply_light()


func remove_sky(m: ShaderMaterial) -> void:
	_skies.erase(m)


## Relámpago: destello en las ventanas y en la luz natural, sincronizados.
func flash(strength := 1.0) -> void:
	_flash = maxf(_flash, clampf(strength, 0.0, 1.0))
	flash_count += 1
	_apply_light()


func get_flash() -> float:
	return _flash


func _apply_light() -> void:
	var wet := _rain
	var dark := _storm
	var dusk := _dusk * (1.0 - _night)
	var fl := _flash
	var overcast := (1.0 - 0.3 * wet) * (1.0 - 0.3 * dark)
	key_light.light_energy = lerpf(lerpf(0.76, 0.1, _night) * overcast * (1.0 - 0.25 * dusk), 0.0, _sleep_dim) + fl * 1.4
	key_light.light_color = Color("ffd8ad").lerp(Color("ff9a5a"), dusk * 0.75).lerp(Color("c9d3e6"), wet * 0.6) \
			.lerp(Color("8fa8ff"), _night).lerp(Color("eef2ff"), fl)
	fill_light.light_energy = lerpf(lerpf(0.22, 0.22, _night) * (1.0 - 0.15 * dark), 0.05, _sleep_dim)
	fill_light.light_color = Color("9cbfff").lerp(Color("ffc7a8"), dusk * 0.5).lerp(Color("5a6fd6"), _night)
	rim_light.light_energy = lerpf(lerpf(0.22, 0.28, _night), 0.03, _sleep_dim)
	rim_light.light_color = Color("fff1dd").lerp(Color("ffb27a"), dusk * 0.6).lerp(Color("7f9cff"), _night)
	# Las lámparas se encienden de noche, pero al DORMIR se apagan (solo lamparita tenue).
	var lamps := maxf(_night, maxf(dusk * 0.45, dark * 0.35))
	lamp_light.light_energy = lerpf(lerpf(0.0, 1.3, lamps), 0.16, _sleep_dim)
	env.ambient_light_energy = lerpf(lerpf(0.2, 0.15, _night) * (1.0 - 0.15 * dark), 0.03, _sleep_dim) + fl * 0.25
	# Penumbra nocturna acogedora al dormir: oscuro, pero la cara y la manta se leen suaves.
	env.adjustment_brightness = lerpf(1.0, 0.50, _sleep_dim)
	# El cielo del entorno (luz ambiental y reflejos) baja a medianoche profunda: sin
	# esto el cuarto seguía iluminado como de día aunque las luces estuvieran apagadas.
	if _sky_mat:
		var midnight := maxf(_night, _sleep_dim)
		_sky_mat.sky_top_color = SKY_ENV_TOP.lerp(MIDNIGHT_DEEP, midnight)
		_sky_mat.sky_horizon_color = SKY_ENV_HORIZON.lerp(MIDNIGHT_HORIZON, midnight)
		_sky_mat.ground_horizon_color = SKY_ENV_GROUND_HORIZON.lerp(MIDNIGHT_HORIZON, midnight)
		_sky_mat.ground_bottom_color = SKY_ENV_GROUND_BOTTOM.lerp(MIDNIGHT_DEEP, midnight)
	env.background_color = Color("fff6ec").lerp(Color("ffe0c8"), dusk * 0.5).lerp(Color("1d2340"), _night).lerp(Color("070a16"), _sleep_dim)
	# Cielo exterior: día → atardecer → nublado → tormenta → noche.
	var top := Color("4b94ee").lerp(Color("8f86d6"), dusk).lerp(Color("8d9aab"), wet * 0.85) \
			.lerp(Color("4c5566"), dark).lerp(Color("0f1736"), _night)
	var bottom := Color("b2dbff").lerp(Color("ffb07a"), dusk).lerp(Color("c3ccd6"), wet * 0.85) \
			.lerp(Color("7b8494"), dark).lerp(Color("2a3a6e"), _night)
	for m in _skies:
		m.set_shader_parameter("top_color", top)
		m.set_shader_parameter("bottom_color", bottom)
		m.set_shader_parameter("rain", wet * (1.0 - _hail))
		m.set_shader_parameter("hail", _hail * wet)
		m.set_shader_parameter("flash", fl)
	if _grass_mat:
		_grass_mat.set_shader_parameter("wet", wet)
	var on := bool(Graphics.q()["window_light"])
	var warm := maxf(smoothstep(0.0, 0.55, _night), dusk)
	var c := Color("ffdcab").lerp(Color("ff9a5a"), warm).lerp(Color("b8c4d6"), wet * 0.7).lerp(Color("dfe6ff"), fl)
	var e := 0.38 * (1.0 - smoothstep(0.45, 0.95, _night)) * (1.0 - 0.55 * wet) * (1.0 - 0.4 * dark) + fl * 2.0
	# Al dormir, los focos de ventana también se apagan.
	e *= 1.0 - _sleep_dim
	for l in _window_lights:
		l.light_color = c
		l.light_energy = e
		l.visible = on and e > 0.01
	for m in _lamp_mats:
		m.emission_energy_multiplier = lerpf(0.0, 2.5, lamps)
	# Lluvia y granizo físicos: solo en el patio exterior.
	if _rain_fx:
		_rain_fx.emitting = _weather in ["rain", "storm"]
	if _hail_fx:
		_hail_fx.emitting = _weather == "hail"


func get_night() -> float:
	return _night


## Luces rítmicas de la Sala durante el modo Baile (ligeras; apagadas en Ultra Bajo).
func set_dance_mode(on: bool, beat_t := 0.0) -> void:
	var use_lights := on and int(Graphics.q()["shadow"]) > 0
	var pulse := 0.55 + 0.45 * absf(sin(beat_t * TAU * 2.0))
	for i in _dance_lights.size():
		var dl := _dance_lights[i]
		dl.visible = use_lights
		if use_lights:
			dl.light_energy = (0.75 if i == 0 else 0.65) * (pulse if i == 0 else (1.15 - pulse * 0.5))
	if _pc_mat:
		_pc_mat.emission_energy_multiplier = lerpf(0.7, 1.15, pulse if on else 0.0)
	if _tv_mat:
		_tv_mat.emission_energy_multiplier = lerpf(0.55, 1.0, pulse if on else 0.0)
