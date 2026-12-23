class_name IntroOrigin
extends Node3D
## Secuencia cinematográfica de inicio (2 escenas) antes del nacimiento:
## 1) Carrera biológica tipo documental hacia el óvulo (~6 s, se salta con un toque) con
##    destello suave.
## 2) Mapa mundi clásico sobre mesa de madera con 3 marcas "X" en tinta (Florida, Cuba, Etiopía).
## Al tocar una "X", la cámara hace zoom suave (~0.85 s), muestra un sello en tinta y emite
## country_chosen(country_id).

signal country_chosen(country_id: String)

const MAP_TEX_PATH := "res://assets/ui/world_map_vintage.png"
const MAP_SIZE := Vector2(3.6, 1.8)
const MAP_Y := 0.0
const MARKER_Y := 0.012
## Zona táctil de cada marca: el toque va a la "X" (o rótulo) más cercana dentro de este radio,
## así las zonas nunca se solapan. dp aproximados: el lado corto de un móvil mide unos 360.
const TOUCH_RADIUS_DP := 48.0
const SHORT_SIDE_DP := 360.0

const RACE_DURATION := 6.0
const RACE_SKIP_GUARD := 0.3  # ignora el toque que abrió la partida nueva
const ZOOM_DURATION := 0.85
const STAMP_HOLD := 0.55
## Paso máximo por fotograma: un tirón o volver de segundo plano no se come la carrera.
const MAX_DT := 0.05

const RACE_CAM_POS := Vector3(0.22, -1.15, 2.1)
const RACE_CAM_TARGET := Vector3(0.0, -0.9, 0.0)
const RACE_CAM_POS_END := Vector3(0.0, 0.2, 2.6)
const RACE_CAM_TARGET_END := Vector3(0.0, 0.42, 0.0)
const RACE_CAM_FOV := 48.0
const EGG_POS := Vector3(0.0, 0.75, 0.0)
const EGG_RADIUS := 0.3
const SWIMMERS := 14
const SWIMMERS_LITE := 7
const SWIMMER_SCALE := 0.62
const CORONA_CELLS := 34

const MAP_CAM_FOV := 52.0
const ZOOM_CAM_FOV := 40.0
## Encuadre del mapa: franja con las 3 marcas (metros sobre la mesa) según el aspecto.
const MAP_VIEW_DIR := Vector3(0.0, 0.974, 0.226)
const MAP_CENTER_X := -0.2125
const MAP_HALF_W := 0.735
const MAP_HALF_H := 0.70
const MAP_CENTER_Z := Vector2(-0.02, -0.34)  # vertical, horizontal
const MAP_GLIDE := 1.6  # acercamiento desde la vista de la mesa
const MAP_TAP_GUARD := 0.3  # el toque que salta la carrera no elige país

const LABEL_OFFSETS := {
	"florida": Vector3(0.24, 0.022, 0.0),
	"cuba": Vector3(0.06, 0.022, 0.105),
	"ethiopia": Vector3(-0.06, 0.022, 0.105),
}

const SHORT_LABELS := {
	"florida": "Florida",
	"cuba": "Cuba",
	"ethiopia": "Etiopía",
}

## Nadadores en un solo MultiMesh: el flagelo ondula en el vértice (UV.y = 0 cabeza, 1 punta).
## INSTANCE_CUSTOM: x fase, y frecuencia, z brillo.
const SWIMMER_SHADER := "shader_type spatial;
render_mode unshaded, cull_disabled;
uniform float clock = 0.0;
varying float v_lum;
varying float v_along;

void vertex() {
	float s = UV.y;
	float ph = clock * INSTANCE_CUSTOM.y + INSTANCE_CUSTOM.x - s * 7.5;
	float amp = 0.085 * s * (0.35 + 0.65 * s);
	VERTEX.x += sin(ph) * amp;
	VERTEX.z += cos(ph) * amp * 0.28;
	v_lum = INSTANCE_CUSTOM.z;
	v_along = s;
}

void fragment() {
	float facing = clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0);
	float rim = 1.0 - facing;
	vec3 col = mix(vec3(0.30, 0.50, 0.68), vec3(0.88, 0.96, 1.0), rim * rim);
	ALBEDO = col * v_lum * mix(1.0, 0.7, v_along);
}
"

const INK_COLOR := Color("3b1d14")
const CRIMSON_INK := Color("8a1f1c")
const PARCHMENT_BG := Color(0.955, 0.905, 0.795, 0.96)
const PARCHMENT_OUTLINE := Color("f0e0c0")

var phase := "race"
var camera: Camera3D

var _built := false
var _time := 0.0
var _race_t := 0.0
var _transitioning := false
var _chosen_id := ""
var _tween: Tween

# Escena 1: carrera biológica
var _race_root: Node3D
var _egg: Node3D
var _egg_core: MeshInstance3D
var _egg_halo: MeshInstance3D
var _swim_mm: MultiMesh
var _swim_mat: ShaderMaterial
var _swim_n := 0
var _swim_from := PackedVector3Array()
var _swim_to := PackedVector3Array()
var _swim_pow := PackedFloat32Array()
var _swim_phase := PackedFloat32Array()
var _swim_freq := PackedFloat32Array()

# Escena 2: mapa clásico sobre escritorio de madera
var _map_root: Node3D
var _markers: Dictionary = {}  # id -> Dictionary{pivot, halo, bar_a, bar_b, label, base_pos}
var _map_t := 0.0
var _map_vp := Vector2.ZERO  # tamaño de pantalla ya encuadrado (cambia al rotar)
var _map_dist := 3.2
var _map_look := Vector3.ZERO

# Capa visual mínima (destello + sello en tinta)
var _fx_layer: CanvasLayer
var _flash: ColorRect
var _stamp_panel: PanelContainer
var _stamp_title: Label
var _stamp_sub: Label
var _caption: VBoxContainer


func _ready() -> void:
	_ensure_built()


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and not visible:
		_deactivate_visuals()


func _exit_tree() -> void:
	_kill_tween()
	_deactivate_visuals()


func get_camera() -> Camera3D:
	_ensure_built()
	return camera


## Inicia la secuencia completa desde la carrera biológica estilizada.
func start() -> void:
	_ensure_built()
	_kill_tween()
	visible = true
	phase = "race"
	_race_t = 0.0
	_time = 0.0
	_transitioning = false
	_chosen_id = ""
	_fx_layer.visible = true
	_flash.color = Color(1.0, 0.95, 0.84, 0.0)
	_flash.visible = true
	_stamp_panel.visible = false
	_race_root.visible = true
	_map_root.visible = false
	_reset_markers()
	_caption.modulate.a = 0.0
	_caption.visible = true
	_update_swimmers(0.0)
	camera.fov = RACE_CAM_FOV
	camera.position = RACE_CAM_POS
	_look_at_local(RACE_CAM_TARGET)
	camera.current = true


## Salta directamente al mapa interactivo (útil para pruebas deterministas).
func skip_to_map() -> void:
	_ensure_built()
	_kill_tween()
	visible = true
	phase = "map"
	_transitioning = false
	_chosen_id = ""
	_fx_layer.visible = true
	_flash.color = Color(1.0, 0.95, 0.84, 0.0)
	_flash.visible = false
	_stamp_panel.visible = false
	_caption.visible = false
	_race_root.visible = false
	_map_root.visible = true
	_reset_markers()
	_map_t = MAP_GLIDE
	_frame_map()
	camera.current = true


## Selecciona un país directamente con animación de zoom + sello en tinta.
func select_country_direct(id: String) -> void:
	_ensure_built()
	var norm_id: String = CountriesConfig.normalize_id(id)
	if not _markers.has(norm_id):
		return
	if phase == "done" or phase == "zoom":
		return
	if phase == "race":
		skip_to_map()
	_begin_zoom(norm_id)


## Toque en pantalla: en la carrera la salta; en el mapa elige la marca de su zona.
func tap_screen(screen_pos: Vector2) -> bool:
	if not visible or camera == null:
		return false
	if phase == "race":
		return skip_race()
	if phase != "map" or _map_t < MAP_TAP_GUARD:
		return false
	var cid: String = country_at_screen(screen_pos)
	if cid.is_empty():
		return false
	_begin_zoom(cid)
	return true


## Corta la carrera con el mismo destello suave del final.
func skip_race() -> bool:
	if phase != "race" or _transitioning or _race_t < RACE_SKIP_GUARD:
		return false
	_trigger_race_flash()
	return true


## País cuya "X" o rótulo queda más cerca del punto, o "" si cae fuera de las 3 zonas.
func country_at_screen(screen_pos: Vector2) -> String:
	var vp: Vector2 = _viewport_size()
	var best_d: float = TOUCH_RADIUS_DP * minf(vp.x, vp.y) / SHORT_SIDE_DP
	var best := ""
	for cid: String in _markers:
		var entry: Dictionary = _markers[cid]
		var base_pos: Vector3 = entry["base_pos"]
		var label: Label3D = entry["label"]
		var d: float = minf(camera.unproject_position(to_global(base_pos)).distance_to(screen_pos),
			camera.unproject_position(label.global_position).distance_to(screen_pos))
		if d <= best_d:
			best_d = d
			best = cid
	return best


## Posición en mundo del centro del marcador "X" de un país.
func marker_world_pos(id: String) -> Vector3:
	_ensure_built()
	var norm_id: String = CountriesConfig.normalize_id(id)
	if not _markers.has(norm_id):
		return global_position
	var entry: Dictionary = _markers[norm_id]
	var base_pos: Vector3 = entry["base_pos"]
	return to_global(base_pos)


## Posición proyectada en pantalla del marcador "X" de un país.
func marker_screen_pos(id: String) -> Vector2:
	_ensure_built()
	if camera == null:
		return Vector2(-1.0, -1.0)
	return camera.unproject_position(marker_world_pos(id))


func _unhandled_input(event: InputEvent) -> void:
	if not visible or (phase != "map" and phase != "race"):
		return
	if event is InputEventScreenTouch:
		var touch: InputEventScreenTouch = event as InputEventScreenTouch
		if touch.pressed:
			if tap_screen(touch.position):
				get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT and not mb.is_echo():
			if tap_screen(mb.position):
				get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if not visible or not _built:
		return
	var dt: float = minf(delta, MAX_DT)
	_time += dt
	if phase == "race":
		_process_race(dt)
	elif phase == "map":
		_map_t += dt
		if _map_t < MAP_GLIDE + MAX_DT * 2.0 or _map_vp != _viewport_size():
			_frame_map()
		_process_map_pulse()
	elif phase == "zoom":
		_process_zoom_pulse()


func _process_race(dt: float) -> void:
	# Durante el destello los nadadores siguen vivos, pero ya sin avanzar.
	if not _transitioning:
		_race_t += dt
	var progress: float = clampf(_race_t / RACE_DURATION, 0.0, 1.0)
	_update_swimmers(progress)
	# El óvulo respira y gira muy despacio
	var pulse: float = 1.0 + sin(_time * 2.2) * 0.03
	_egg_halo.scale = Vector3.ONE * pulse
	_egg_core.scale = Vector3.ONE * (1.0 + sin(_time * 2.2 + 0.6) * 0.015)
	_egg.rotation.y = _time * 0.12
	# La cámara acompaña al grupo y descubre el óvulo
	var e: float = smoothstep(0.0, 1.0, progress)
	camera.position = RACE_CAM_POS.lerp(RACE_CAM_POS_END, e)
	_look_at_local(RACE_CAM_TARGET.lerp(RACE_CAM_TARGET_END, e))
	_caption.modulate.a = smoothstep(0.5, 1.3, _race_t) * (1.0 - smoothstep(RACE_DURATION - 1.0, RACE_DURATION - 0.3, _race_t))
	if progress >= 1.0 and not _transitioning:
		_trigger_race_flash()


## El primero (0) sale algo retrasado, adelanta al final y toca el óvulo; el resto llega cerca.
func _swimmer_pos(i: int, p: float) -> Vector3:
	var pos: Vector3 = _swim_from[i].lerp(_swim_to[i], pow(maxf(p, 0.0), _swim_pow[i]))
	pos.x += sin(p * 7.0 + _swim_phase[i]) * 0.045 * (1.0 - p)
	return pos


func _update_swimmers(progress: float) -> void:
	_swim_mat.set_shader_parameter(&"clock", _time)
	for i in _swim_n:
		var dir: Vector3 = _swimmer_pos(i, progress + 0.01) - _swimmer_pos(i, progress - 0.01)
		var beat: float = _time * _swim_freq[i] + _swim_phase[i]
		var yaw: float = sin(beat) * 0.07
		if dir.length_squared() > 1e-8:
			yaw += atan2(dir.y, dir.x) - PI * 0.5
		var b: Basis = Basis(Vector3.BACK, yaw) * Basis(Vector3.UP, sin(beat * 0.21) * 0.6)
		_swim_mm.set_instance_transform(i, Transform3D(b.scaled(Vector3.ONE * SWIMMER_SCALE), _swimmer_pos(i, progress)))


func _trigger_race_flash() -> void:
	_transitioning = true
	_kill_tween()
	_flash.visible = true
	_flash.color = Color(1.0, 0.96, 0.86, 0.0)
	_tween = create_tween()
	_tween.tween_property(_flash, "color:a", 0.96, 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_tween.tween_callback(_swap_race_to_map)
	_tween.tween_property(_flash, "color:a", 0.0, 0.56).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	_tween.tween_callback(func() -> void:
		_flash.visible = false
	)


func _swap_race_to_map() -> void:
	_race_root.visible = false
	_caption.visible = false
	_map_root.visible = true
	phase = "map"
	_transitioning = false
	_reset_markers()
	_map_t = 0.0
	_frame_map()
	camera.current = true


func _viewport_size() -> Vector2:
	var vp: Viewport = get_viewport()
	return vp.get_visible_rect().size if vp != null else Vector2(720.0, 1280.0)


## Encuadra las 3 marcas a cualquier aspecto: en vertical manda el ancho y en horizontal se
## acerca para separar Florida y Cuba. Empieza algo más lejos para que se vea la mesa.
func _frame_map() -> void:
	_map_vp = _viewport_size()
	var aspect: float = _map_vp.x / maxf(_map_vp.y, 1.0)
	var wide: float = clampf((aspect - 1.05) / 0.75, 0.0, 1.0)
	var t: float = tan(deg_to_rad(MAP_CAM_FOV * 0.5))
	_map_dist = maxf(MAP_HALF_W / (t * maxf(aspect, 0.3)), MAP_HALF_H / t)
	_map_look = Vector3(MAP_CENTER_X, MAP_Y, lerpf(MAP_CENTER_Z.x, MAP_CENTER_Z.y, wide))
	var far_dist: float = maxf(_map_dist * 1.12, 2.3)
	var d: float = lerpf(far_dist, _map_dist, smoothstep(0.0, 1.0, _map_t / MAP_GLIDE))
	camera.fov = MAP_CAM_FOV
	camera.position = _map_look + MAP_VIEW_DIR * d
	_look_at_local(_map_look)


func _process_map_pulse() -> void:
	var idx: int = 0
	for cid: String in CountriesConfig.IDS:
		if not _markers.has(cid):
			continue
		var entry: Dictionary = _markers[cid]
		var wave: float = sin(_time * 2.8 + float(idx) * 1.1)
		var s: float = 1.0 + wave * 0.08
		var pivot: Node3D = entry["pivot"]
		var halo: MeshInstance3D = entry["halo"]
		pivot.scale = Vector3(s, 1.0, s)
		var hs: float = 1.0 + wave * 0.16
		halo.scale = Vector3(hs, 1.0, hs)
		var hmat: StandardMaterial3D = halo.material_override as StandardMaterial3D
		if hmat != null:
			hmat.albedo_color.a = 0.28 + (wave * 0.5 + 0.5) * 0.22
		idx += 1


func _process_zoom_pulse() -> void:
	if not _markers.has(_chosen_id):
		return
	var entry: Dictionary = _markers[_chosen_id]
	var halo: MeshInstance3D = entry["halo"]
	var hs: float = 1.15 + sin(_time * 6.0) * 0.12
	halo.scale = Vector3(hs, 1.0, hs)


func _begin_zoom(country_id: String) -> void:
	if phase == "zoom" or phase == "done":
		return
	phase = "zoom"
	_chosen_id = country_id
	_kill_tween()
	var entry: Dictionary = _markers[country_id]
	var target_local: Vector3 = entry["base_pos"]
	var zoom_cam_pos: Vector3 = Vector3(target_local.x, 1.08, target_local.z + 0.24)
	var zoom_look: Vector3 = Vector3(target_local.x, MAP_Y + 0.01, target_local.z)
	var start_pos: Vector3 = camera.position
	var start_look: Vector3 = _map_look
	var start_fov: float = camera.fov

	# Prepara el sello en tinta con los datos del país
	var cfg: Dictionary = CountriesConfig.get_country(country_id)
	var country_name: String = str(cfg.get("name", country_id)).to_upper()
	var subtitle: String = str(cfg.get("subtitle", ""))
	_stamp_title.text = country_name
	_stamp_sub.text = subtitle
	_stamp_sub.visible = not subtitle.is_empty()
	_stamp_panel.visible = true
	_stamp_panel.modulate = Color(1.0, 1.0, 1.0, 0.0)
	_stamp_panel.scale = Vector2(1.18, 1.18)

	# Resalta la X elegida y atenúa suavemente las otras
	for other_id: String in _markers.keys():
		var m_entry: Dictionary = _markers[other_id]
		var m_pivot: Node3D = m_entry["pivot"]
		var m_label: Label3D = m_entry["label"]
		if other_id == country_id:
			m_pivot.scale = Vector3(1.18, 1.0, 1.18)
		else:
			m_pivot.scale = Vector3(0.75, 1.0, 0.75)
			m_label.modulate = Color(INK_COLOR.r, INK_COLOR.g, INK_COLOR.b, 0.32)

	_tween = create_tween()
	_tween.set_parallel(true)
	_tween.tween_method(func(t: float) -> void:
		var e: float = t * t * (3.0 - 2.0 * t)
		camera.position = start_pos.lerp(zoom_cam_pos, e)
		camera.fov = lerpf(start_fov, ZOOM_CAM_FOV, e)
		_look_at_local(start_look.lerp(zoom_look, e))
	, 0.0, 1.0, ZOOM_DURATION)
	_tween.tween_property(_stamp_panel, "modulate:a", 1.0, 0.28).set_delay(0.32).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_tween.tween_property(_stamp_panel, "scale", Vector2.ONE, 0.32).set_delay(0.32).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_tween.chain().tween_interval(STAMP_HOLD)
	_tween.chain().tween_callback(func() -> void:
		phase = "done"
		var chosen: String = _chosen_id
		_deactivate_visuals()
		country_chosen.emit(chosen)
	)


func _reset_markers() -> void:
	for cid: String in _markers.keys():
		var entry: Dictionary = _markers[cid]
		var pivot: Node3D = entry["pivot"]
		var halo: MeshInstance3D = entry["halo"]
		var label: Label3D = entry["label"]
		pivot.scale = Vector3.ONE
		halo.scale = Vector3.ONE
		label.modulate = INK_COLOR


func _look_at_local(target_local: Vector3) -> void:
	if camera != null and camera.is_inside_tree():
		camera.look_at(to_global(target_local), Vector3.UP)


func _deactivate_visuals() -> void:
	if camera != null:
		camera.current = false
	if _fx_layer != null:
		_fx_layer.visible = false
	if _stamp_panel != null:
		_stamp_panel.visible = false
	if _flash != null:
		_flash.visible = false


func _kill_tween() -> void:
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_tween = null


func _ensure_built() -> void:
	if _built:
		return
	_built = true
	camera = Camera3D.new()
	camera.name = "IntroCamera"
	camera.fov = RACE_CAM_FOV
	camera.near = 0.05
	camera.far = 40.0
	camera.current = false
	add_child(camera)

	_build_race_scene()
	_build_map_scene()
	_build_fx_layer()

	_race_root.visible = false
	_map_root.visible = false
	_fx_layer.visible = false


func _build_race_scene() -> void:
	_race_root = Node3D.new()
	_race_root.name = "RaceScene"
	add_child(_race_root)

	# Fondo sereno azulado profundo (esfera invertida unshaded, ligera para Mali)
	var dome := MeshInstance3D.new()
	var dome_mesh := SphereMesh.new()
	dome_mesh.radius = 12.0
	dome_mesh.height = 24.0
	dome_mesh.radial_segments = 16
	dome_mesh.rings = 10
	dome.mesh = dome_mesh
	var dome_mat := StandardMaterial3D.new()
	dome_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dome_mat.cull_mode = BaseMaterial3D.CULL_FRONT
	dome_mat.albedo_color = Color("0e2236")
	dome.material_override = dome_mat
	dome.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_race_root.add_child(dome)

	# Luz cálida suave junto a la esfera luminosa
	var light := OmniLight3D.new()
	light.position = EGG_POS + Vector3(0.15, 0.25, 0.85)
	light.light_color = Color("ffe6bd")
	light.light_energy = 1.6
	light.omni_range = 6.0
	light.shadow_enabled = false
	_race_root.add_child(light)

	# Óvulo cálido: núcleo, zona pelúcida translúcida y corona de células alrededor
	_egg = Node3D.new()
	_egg.name = "Egg"
	_egg.position = EGG_POS
	_race_root.add_child(_egg)
	_egg_core = MeshInstance3D.new()
	var egg_mesh := SphereMesh.new()
	egg_mesh.radius = EGG_RADIUS
	egg_mesh.height = EGG_RADIUS * 2.0
	egg_mesh.radial_segments = 24
	egg_mesh.rings = 14
	_egg_core.mesh = egg_mesh
	var egg_mat := StandardMaterial3D.new()
	egg_mat.albedo_color = Color("fff0cf")
	egg_mat.roughness = 0.42
	egg_mat.emission_enabled = true
	egg_mat.emission = Color("ffd28a")
	egg_mat.emission_energy_multiplier = 0.7
	_egg_core.material_override = egg_mat
	_egg_core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_egg.add_child(_egg_core)

	_egg_halo = MeshInstance3D.new()
	var halo_mesh := SphereMesh.new()
	halo_mesh.radius = EGG_RADIUS * 1.22
	halo_mesh.height = EGG_RADIUS * 2.44
	halo_mesh.radial_segments = 20
	halo_mesh.rings = 12
	_egg_halo.mesh = halo_mesh
	var halo_mat := StandardMaterial3D.new()
	halo_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	halo_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	halo_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	halo_mat.albedo_color = Color(1.0, 0.82, 0.54, 0.2)
	_egg_halo.material_override = halo_mat
	_egg_halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_egg.add_child(_egg_halo)

	var cell := SphereMesh.new()
	cell.radius = 0.034
	cell.height = 0.068
	cell.radial_segments = 8
	cell.rings = 5
	var cell_mat := StandardMaterial3D.new()
	cell_mat.albedo_color = Color("e9b27c")
	cell_mat.roughness = 0.6
	cell.material = cell_mat
	var corona := MultiMesh.new()
	corona.transform_format = MultiMesh.TRANSFORM_3D
	corona.mesh = cell
	corona.instance_count = CORONA_CELLS
	for i in CORONA_CELLS:
		var y: float = 1.0 - 2.0 * (float(i) + 0.5) / float(CORONA_CELLS)
		var r: float = sqrt(maxf(1.0 - y * y, 0.0))
		var a: float = float(i) * 2.39996
		var k: float = 0.8 + 0.4 * fmod(float(i) * 0.618, 1.0)
		corona.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ONE * k),
			Vector3(cos(a) * r, y, sin(a) * r) * EGG_RADIUS * 1.24))
	var corona_mi := MultiMeshInstance3D.new()
	corona_mi.multimesh = corona
	corona_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_egg.add_child(corona_mi)

	_build_swimmers()

	# Partículas perladas suaves flotantes
	var parts := CPUParticles3D.new()
	parts.amount = maxi(8, int(24.0 * float(Graphics.q()["particles"])))
	parts.lifetime = 3.6
	parts.preprocess = 2.0
	parts.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	parts.emission_box_extents = Vector3(1.6, 2.2, 1.0)
	parts.direction = Vector3(0.0, 1.0, 0.0)
	parts.spread = 55.0
	parts.gravity = Vector3.ZERO
	parts.initial_velocity_min = 0.04
	parts.initial_velocity_max = 0.14
	var p_mesh := SphereMesh.new()
	p_mesh.radius = 0.012
	p_mesh.height = 0.024
	p_mesh.radial_segments = 6
	p_mesh.rings = 4
	var p_mat := StandardMaterial3D.new()
	p_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	p_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	p_mat.albedo_color = Color(0.76, 0.90, 1.0, 0.36)
	p_mesh.material = p_mat
	parts.mesh = p_mesh
	parts.position = Vector3(0.0, -0.35, -0.25)
	_race_root.add_child(parts)


func _build_swimmers() -> void:
	_swim_n = SWIMMERS_LITE if float(Graphics.q()["particles"]) < 0.9 else SWIMMERS
	_swim_from.clear()
	_swim_to.clear()
	_swim_pow.clear()
	_swim_phase.clear()
	_swim_freq.clear()
	var shader := Shader.new()
	shader.code = SWIMMER_SHADER
	_swim_mat = ShaderMaterial.new()
	_swim_mat.shader = shader
	_swim_mm = MultiMesh.new()
	_swim_mm.transform_format = MultiMesh.TRANSFORM_3D
	_swim_mm.use_custom_data = true
	_swim_mm.mesh = _swimmer_mesh()
	_swim_mm.instance_count = _swim_n
	for i in _swim_n:
		# Reparto determinista (razón áurea): siempre la misma carrera
		var u: float = fmod(float(i) * 0.618034 + 0.5, 1.0)
		var v: float = fmod(float(i) * 0.754878 + 0.3, 1.0)
		if i == 0:
			_swim_from.append(Vector3(-0.08, -1.72, 0.18))
			_swim_to.append(EGG_POS + Vector3(0.03, -EGG_RADIUS - 0.045, 0.06))
			_swim_pow.append(1.35)
		else:
			_swim_from.append(Vector3(lerpf(-0.42, 0.42, u), lerpf(-1.95, -1.15, v), lerpf(-0.45, 0.1, fmod(u + v, 1.0))))
			_swim_to.append(Vector3(lerpf(-0.5, 0.5, u), lerpf(-0.35, 0.12, v), lerpf(-0.35, 0.1, u)))
			_swim_pow.append(lerpf(0.85, 1.1, v))
		_swim_phase.append(float(i) * 1.7)
		_swim_freq.append(lerpf(11.0, 15.0, v))
		_swim_mm.set_instance_custom_data(i, Color(_swim_phase[i], _swim_freq[i], 1.0 if i == 0 else lerpf(0.45, 0.7, v), 0.0))
	var mi := MultiMeshInstance3D.new()
	mi.name = "Swimmers"
	mi.multimesh = _swim_mm
	mi.material_override = _swim_mat
	mi.custom_aabb = AABB(Vector3(-3.0, -3.0, -3.0), Vector3(6.0, 6.0, 6.0))
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_race_root.add_child(mi)


## Célula alargada sobre +Y: cabeza ovalada y algo plana, cuello y flagelo que se afina.
func _swimmer_mesh() -> ArrayMesh:
	const SIDES := 7
	const HEAD := 7
	const TAIL := 16
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in HEAD + TAIL:
		var y: float
		var rad: Vector2
		var s := 0.0
		if k < HEAD:
			var a: float = PI * 0.9 * float(k) / float(HEAD - 1)
			y = cos(a) * 0.08
			rad = Vector2(0.05, 0.034) * sin(a)
		else:
			s = float(k - HEAD + 1) / float(TAIL)
			y = -0.076 - s * 0.52
			rad = Vector2.ONE * lerpf(0.0135, 0.003, s)
		for j in SIDES + 1:
			var b: float = TAU * float(j) / float(SIDES)
			st.set_normal(Vector3(cos(b), clampf(y * 8.0, -0.6, 1.0) if k < HEAD else 0.0, sin(b)).normalized())
			st.set_uv(Vector2(float(j) / float(SIDES), s))
			st.add_vertex(Vector3(cos(b) * rad.x, y, sin(b) * rad.y))
	for k in HEAD + TAIL - 1:
		for j in SIDES:
			var i0: int = k * (SIDES + 1) + j
			var i1: int = i0 + SIDES + 1
			for idx: int in [i0, i1, i0 + 1, i0 + 1, i1, i1 + 1]:
				st.add_index(idx)
	return st.commit()


func _build_map_scene() -> void:
	_map_root = Node3D.new()
	_map_root.name = "MapScene"
	add_child(_map_root)

	# Mesa de madera cálida (nogal) con textura PBR si existe
	var desk := MeshInstance3D.new()
	var desk_mesh := BoxMesh.new()
	desk_mesh.size = Vector3(6.2, 0.16, 5.2)
	desk.mesh = desk_mesh
	var desk_mat := StandardMaterial3D.new()
	desk_mat.albedo_color = Color("5a3824")
	desk_mat.roughness = 0.68
	if Pbr.has("wood"):
		Pbr.apply_std(desk_mat, "wood", 0.9, 0.7)
	desk.material_override = desk_mat
	desk.position = Vector3(0.0, -0.09, 0.0)
	desk.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_map_root.add_child(desk)

	# Sombra suave y discreta bajo los bordes del mapa
	var shadow_mi := MeshInstance3D.new()
	var shadow_plane := PlaneMesh.new()
	shadow_plane.size = Vector2(MAP_SIZE.x + 0.09, MAP_SIZE.y + 0.09)
	shadow_mi.mesh = shadow_plane
	var shadow_mat := StandardMaterial3D.new()
	shadow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	shadow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	shadow_mat.albedo_color = Color(0.08, 0.04, 0.02, 0.48)
	shadow_mi.material_override = shadow_mat
	shadow_mi.position = Vector3(0.02, -0.006, 0.025)
	shadow_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_map_root.add_child(shadow_mi)

	# Mapa mundi clásico extendido
	var map_mi := MeshInstance3D.new()
	var map_plane := PlaneMesh.new()
	map_plane.size = MAP_SIZE
	map_mi.mesh = map_plane
	var map_mat := StandardMaterial3D.new()
	map_mat.roughness = 0.9
	map_mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	var map_tex: Texture2D = _load_map_texture()
	if map_tex != null:
		map_mat.albedo_texture = map_tex
	else:
		map_mat.albedo_color = Color("d8c39b")
	map_mi.material_override = map_mat
	map_mi.position = Vector3(0.0, MAP_Y, 0.0)
	map_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_map_root.add_child(map_mi)

	# Iluminación cálida local tipo lámpara de escritorio (sin sombras ni fuga global)
	var lamp := OmniLight3D.new()
	lamp.position = Vector3(-0.35, 2.25, 0.55)
	lamp.light_color = Color("ffd9a3")
	lamp.light_energy = 2.4
	lamp.omni_range = 9.0
	lamp.omni_attenuation = 0.65
	lamp.shadow_enabled = false
	_map_root.add_child(lamp)

	var fill := OmniLight3D.new()
	fill.position = Vector3(0.85, 2.9, -0.55)
	fill.light_color = Color("fff0d8")
	fill.light_energy = 0.9
	fill.omni_range = 10.0
	fill.omni_attenuation = 0.8
	fill.shadow_enabled = false
	_map_root.add_child(fill)

	# Marcas "X" cartográficas en tinta oscuro/carmesí
	_markers.clear()
	for cid: String in CountriesConfig.IDS:
		_build_marker(cid)


func _build_marker(country_id: String) -> void:
	var cfg: Dictionary = CountriesConfig.get_country(country_id)
	var map_uv_raw: Variant = cfg.get("map_uv", Vector2(0.5, 0.5))
	var map_uv: Vector2 = map_uv_raw as Vector2 if map_uv_raw is Vector2 else Vector2(0.5, 0.5)
	var mark_pos: Vector3 = _uv_to_local(map_uv)

	var pivot := Node3D.new()
	pivot.name = "Marker_" + country_id
	pivot.position = Vector3(mark_pos.x, MARKER_Y, mark_pos.z)
	_map_root.add_child(pivot)

	# Halo circular sutil en tinta (pulso continuo)
	var halo := MeshInstance3D.new()
	var halo_mesh := TorusMesh.new()
	halo_mesh.inner_radius = 0.044
	halo_mesh.outer_radius = 0.052
	halo_mesh.rings = 20
	halo_mesh.ring_segments = 6
	halo.mesh = halo_mesh
	var halo_mat := StandardMaterial3D.new()
	halo_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	halo_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	halo_mat.albedo_color = Color(CRIMSON_INK.r, CRIMSON_INK.g, CRIMSON_INK.b, 0.35)
	halo.material_override = halo_mat
	halo.position = Vector3(0.0, -0.002, 0.0)
	halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pivot.add_child(halo)

	# Dos finas barras cruzadas en tinta carmesí oscura
	var bar_mat := StandardMaterial3D.new()
	bar_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bar_mat.albedo_color = CRIMSON_INK

	var bar_mesh := BoxMesh.new()
	bar_mesh.size = Vector3(0.098, 0.008, 0.017)

	var bar_a := MeshInstance3D.new()
	bar_a.mesh = bar_mesh
	bar_a.material_override = bar_mat
	bar_a.rotation_degrees = Vector3(0.0, 45.0, 0.0)
	bar_a.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pivot.add_child(bar_a)

	var bar_b := MeshInstance3D.new()
	bar_b.mesh = bar_mesh
	bar_b.material_override = bar_mat
	bar_b.rotation_degrees = Vector3(0.0, -45.0, 0.0)
	bar_b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pivot.add_child(bar_b)

	# Etiqueta cartográfica discreta en tinta sobre el pergamino
	var label := Label3D.new()
	var short_text: String = str(SHORT_LABELS.get(country_id, cfg.get("name", country_id)))
	label.text = short_text
	label.font = UiKit.font()
	label.font_size = 36
	label.pixel_size = 0.0027
	label.modulate = INK_COLOR
	label.outline_size = 6
	label.outline_modulate = PARCHMENT_OUTLINE
	label.shaded = false
	label.double_sided = false
	label.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	var lbl_off_raw: Variant = LABEL_OFFSETS.get(country_id, Vector3(0.0, 0.022, 0.11))
	var lbl_off: Vector3 = lbl_off_raw as Vector3 if lbl_off_raw is Vector3 else Vector3(0.0, 0.022, 0.11)
	label.position = Vector3(mark_pos.x, MAP_Y, mark_pos.z) + lbl_off
	_map_root.add_child(label)

	_markers[country_id] = {
		"pivot": pivot,
		"halo": halo,
		"bar_a": bar_a,
		"bar_b": bar_b,
		"label": label,
		"base_pos": Vector3(mark_pos.x, MARKER_Y, mark_pos.z),
	}


func _build_fx_layer() -> void:
	_fx_layer = CanvasLayer.new()
	_fx_layer.name = "IntroFxLayer"
	_fx_layer.layer = 40
	add_child(_fx_layer)

	_flash = ColorRect.new()
	_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flash.color = Color(1.0, 0.96, 0.86, 0.0)
	_fx_layer.add_child(_flash)

	# Rótulo de documental bajo la carrera (sin botones)
	_caption = VBoxContainer.new()
	_caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_caption.anchor_right = 1.0
	_caption.anchor_top = 0.86
	_caption.anchor_bottom = 0.86
	_caption.grow_vertical = Control.GROW_DIRECTION_BOTH
	_caption.visible = false
	_fx_layer.add_child(_caption)
	for row: Array in [["El comienzo de una vida", 32, 0.95], ["Toca para saltar", 22, 0.6]]:
		var l := Label.new()
		l.text = str(row[0])
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		l.add_theme_font_override("font", UiKit.font())
		l.add_theme_font_size_override("font_size", int(row[1]))
		l.add_theme_color_override("font_color", Color(0.94, 0.97, 1.0, float(row[2])))
		_caption.add_child(l)

	_stamp_panel = PanelContainer.new()
	_stamp_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stamp_panel.anchor_left = 0.5
	_stamp_panel.anchor_right = 0.5
	_stamp_panel.anchor_top = 0.72
	_stamp_panel.anchor_bottom = 0.72
	_stamp_panel.offset_left = -265.0
	_stamp_panel.offset_right = 265.0
	_stamp_panel.offset_top = -62.0
	_stamp_panel.offset_bottom = 62.0
	_stamp_panel.pivot_offset = Vector2(265.0, 62.0)
	_stamp_panel.rotation_degrees = -2.2
	var sb := StyleBoxFlat.new()
	sb.bg_color = PARCHMENT_BG
	sb.border_color = CRIMSON_INK
	sb.set_border_width_all(3)
	sb.set_corner_radius_all(6)
	sb.content_margin_left = 22.0
	sb.content_margin_right = 22.0
	sb.content_margin_top = 16.0
	sb.content_margin_bottom = 16.0
	sb.shadow_color = Color(0.16, 0.07, 0.04, 0.28)
	sb.shadow_size = 10
	sb.shadow_offset = Vector2(0, 4)
	_stamp_panel.add_theme_stylebox_override("panel", sb)
	_fx_layer.add_child(_stamp_panel)

	var vbox := VBoxContainer.new()
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override("separation", 4)
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stamp_panel.add_child(vbox)

	_stamp_title = Label.new()
	_stamp_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_stamp_title.add_theme_font_override("font", UiKit.font())
	_stamp_title.add_theme_font_size_override("font_size", 32)
	_stamp_title.add_theme_color_override("font_color", CRIMSON_INK)
	vbox.add_child(_stamp_title)

	_stamp_sub = Label.new()
	_stamp_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_stamp_sub.add_theme_font_override("font", UiKit.font())
	_stamp_sub.add_theme_font_size_override("font_size", 20)
	_stamp_sub.add_theme_color_override("font_color", INK_COLOR)
	vbox.add_child(_stamp_sub)


func _uv_to_local(uv: Vector2) -> Vector3:
	return Vector3(
		(uv.x - 0.5) * MAP_SIZE.x,
		MAP_Y,
		(uv.y - 0.5) * MAP_SIZE.y
	)


static func _load_map_texture() -> Texture2D:
	if ResourceLoader.exists(MAP_TEX_PATH):
		var res: Variant = load(MAP_TEX_PATH)
		if res is Texture2D:
			return res as Texture2D
	var f: FileAccess = FileAccess.open(MAP_TEX_PATH, FileAccess.READ)
	if f != null:
		var bytes: PackedByteArray = f.get_buffer(f.get_length())
		var img := Image.new()
		if img.load_png_from_buffer(bytes) == OK:
			return ImageTexture.create_from_image(img)
	return null
