class_name IntroOrigin
extends Node3D
## Secuencia cinematográfica de inicio (2 escenas) antes del nacimiento:
## 1) Carrera biológica estilizada y serena hacia una esfera cálida (~2.5 s) con destello suave.
## 2) Mapa mundi clásico sobre mesa de madera con 3 marcas "X" en tinta (Florida, Cuba, Etiopía).
## Al tocar una "X", la cámara hace zoom suave (~0.85 s), muestra un sello en tinta y emite
## country_chosen(country_id).

signal country_chosen(country_id: String)

const MAP_TEX_PATH := "res://assets/ui/world_map_vintage.png"
const MAP_SIZE := Vector2(3.6, 1.8)
const MAP_Y := 0.0
const MARKER_Y := 0.012
const MARKER_COLLIDER_RADIUS := 0.088
const MARKER_LAYER := 1 << 19

const RACE_DURATION := 2.5
const ZOOM_DURATION := 0.85
const STAMP_HOLD := 0.55

const RACE_CAM_POS := Vector3(0.0, -0.35, 3.6)
const RACE_CAM_TARGET := Vector3(0.0, -0.20, 0.0)
const RACE_CAM_FOV := 48.0
const SWIMMER_START := Vector3(-0.68, -1.55, 0.12)
const EGG_POS := Vector3(0.0, 0.36, 0.0)
const TAIL_SEGMENTS := 5

const MAP_CAM_POS := Vector3(-0.23, 3.45, 0.76)
const MAP_CAM_TARGET := Vector3(-0.23, 0.0, -0.04)
const MAP_CAM_FOV := 52.0
const ZOOM_CAM_FOV := 40.0

const LABEL_OFFSETS := {
	"florida": Vector3(0.04, 0.022, -0.11),
	"cuba": Vector3(0.02, 0.022, 0.11),
	"ethiopia": Vector3(0.0, 0.022, 0.11),
}

const SHORT_LABELS := {
	"florida": "Florida",
	"cuba": "Cuba",
	"ethiopia": "Etiopía",
}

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

# Escena 1: carrera biológica estilizada
var _race_root: Node3D
var _egg_core: MeshInstance3D
var _egg_halo: MeshInstance3D
var _swimmer: Node3D
var _tail_parts: Array[MeshInstance3D] = []

# Escena 2: mapa clásico sobre escritorio de madera
var _map_root: Node3D
var _markers: Dictionary = {}  # id -> Dictionary{pivot, area, halo, bar_a, bar_b, label, base_pos}

# Capa visual mínima (destello + sello en tinta)
var _fx_layer: CanvasLayer
var _flash: ColorRect
var _stamp_panel: PanelContainer
var _stamp_title: Label
var _stamp_sub: Label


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
	_update_swimmer(0.0)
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
	_race_root.visible = false
	_map_root.visible = true
	_reset_markers()
	camera.fov = MAP_CAM_FOV
	camera.position = MAP_CAM_POS
	_look_at_local(MAP_CAM_TARGET)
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


## Raycast limpio contra los 3 Area3D de las marcas "X".
func tap_screen(screen_pos: Vector2) -> bool:
	if not visible or phase != "map" or camera == null:
		return false
	var world: World3D = get_world_3d()
	if world == null:
		return false
	var space: PhysicsDirectSpaceState3D = world.direct_space_state
	if space == null:
		return false
	var from: Vector3 = camera.project_ray_origin(screen_pos)
	var dir: Vector3 = camera.project_ray_normal(screen_pos)
	var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(from, from + dir * 20.0, MARKER_LAYER)
	query.collide_with_areas = true
	query.collide_with_bodies = false
	var hit: Dictionary = space.intersect_ray(query)
	if hit.is_empty():
		return false
	var collider: Variant = hit.get("collider")
	if collider is Node:
		var col_node: Node = collider as Node
		if col_node.has_meta("country_id"):
			var cid: String = str(col_node.get_meta("country_id"))
			if _markers.has(cid):
				_begin_zoom(cid)
				return true
	return false


## Posición en mundo del centro del marcador "X" de un país.
func marker_world_pos(id: String) -> Vector3:
	_ensure_built()
	var norm_id: String = CountriesConfig.normalize_id(id)
	if not _markers.has(norm_id):
		return global_position
	var entry: Dictionary = _markers[norm_id]
	var area: Area3D = entry["area"]
	return area.global_position


## Posición proyectada en pantalla del marcador "X" de un país.
func marker_screen_pos(id: String) -> Vector2:
	_ensure_built()
	if camera == null:
		return Vector2(-1.0, -1.0)
	return camera.unproject_position(marker_world_pos(id))


func _unhandled_input(event: InputEvent) -> void:
	if not visible or phase != "map":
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
	_time += delta
	if phase == "race":
		_process_race(delta)
	elif phase == "map":
		_process_map_pulse()
	elif phase == "zoom":
		_process_zoom_pulse()


func _process_race(delta: float) -> void:
	if _transitioning:
		return
	_race_t += delta
	var progress: float = clampf(_race_t / RACE_DURATION, 0.0, 1.0)
	_update_swimmer(progress)
	# Respiración cálida de la esfera destino
	var pulse: float = 1.0 + sin(_time * 3.4) * 0.055
	_egg_halo.scale = Vector3.ONE * pulse
	_egg_core.scale = Vector3.ONE * (1.0 + sin(_time * 3.4 + 0.6) * 0.025)
	# Seguimiento suave de cámara hacia el encuentro
	var focus: Vector3 = RACE_CAM_TARGET.lerp(EGG_POS, progress * 0.42)
	var cam_target_pos: Vector3 = RACE_CAM_POS.lerp(Vector3(0.0, 0.05, 2.75), progress * 0.5)
	camera.position = cam_target_pos
	_look_at_local(focus)
	if progress >= 1.0:
		_trigger_race_flash()


func _update_swimmer(progress: float) -> void:
	# Aceleración orgánica suave hacia la esfera luminosa
	var eased: float = pow(progress, 1.75)
	var arc_x: float = sin(progress * PI) * 0.24
	var pos: Vector3 = SWIMMER_START.lerp(EGG_POS, eased) + Vector3(arc_x, 0.0, 0.0)
	var next_p: float = clampf(progress + 0.02, 0.0, 1.0)
	var next_e: float = pow(next_p, 1.75)
	var next_arc: float = sin(next_p * PI) * 0.24
	var next_pos: Vector3 = SWIMMER_START.lerp(EGG_POS, next_e) + Vector3(next_arc, 0.0, 0.0)
	var dir: Vector3 = next_pos - pos
	_swimmer.position = pos
	if dir.length_squared() > 0.00001:
		var angle_z: float = atan2(dir.y, dir.x) - PI * 0.5
		_swimmer.rotation = Vector3(0.0, 0.0, angle_z)
	# Ondulación sinusoidal fluida de la cola segmentada
	var freq: float = lerpf(11.0, 21.0, progress)
	var count: int = _tail_parts.size()
	var y_acc: float = -0.105
	for i in range(count):
		var seg: MeshInstance3D = _tail_parts[i]
		var phase_i: float = _time * freq - float(i) * 0.85
		var amp: float = 0.016 + float(i) * 0.013
		var sway_x: float = sin(phase_i) * amp
		var sway_z: float = cos(phase_i * 0.5) * amp * 0.22
		y_acc -= 0.068
		seg.position = Vector3(sway_x, y_acc, sway_z)
		var tilt: float = cos(phase_i) * (0.28 + float(i) * 0.08)
		seg.rotation = Vector3(0.0, 0.0, -tilt)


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
	_map_root.visible = true
	phase = "map"
	_transitioning = false
	_reset_markers()
	camera.fov = MAP_CAM_FOV
	camera.position = MAP_CAM_POS
	_look_at_local(MAP_CAM_TARGET)
	camera.current = true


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
	var start_look: Vector3 = MAP_CAM_TARGET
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

	# Esfera destino cálida y luminosa + halo suave
	_egg_core = MeshInstance3D.new()
	var egg_mesh := SphereMesh.new()
	egg_mesh.radius = 0.23
	egg_mesh.height = 0.46
	egg_mesh.radial_segments = 18
	egg_mesh.rings = 12
	_egg_core.mesh = egg_mesh
	var egg_mat := StandardMaterial3D.new()
	egg_mat.albedo_color = Color("fff0cf")
	egg_mat.roughness = 0.42
	egg_mat.emission_enabled = true
	egg_mat.emission = Color("ffd28a")
	egg_mat.emission_energy_multiplier = 1.25
	_egg_core.material_override = egg_mat
	_egg_core.position = EGG_POS
	_egg_core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_race_root.add_child(_egg_core)

	_egg_halo = MeshInstance3D.new()
	var halo_mesh := SphereMesh.new()
	halo_mesh.radius = 0.39
	halo_mesh.height = 0.78
	halo_mesh.radial_segments = 16
	halo_mesh.rings = 10
	_egg_halo.mesh = halo_mesh
	var halo_mat := StandardMaterial3D.new()
	halo_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	halo_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	halo_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	halo_mat.albedo_color = Color(1.0, 0.82, 0.54, 0.22)
	_egg_halo.material_override = halo_mat
	_egg_halo.position = EGG_POS
	_egg_halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_race_root.add_child(_egg_halo)

	# Nadador estilizado y limpio (cabeza elipsoidal luminosa + cola segmentada)
	_swimmer = Node3D.new()
	_swimmer.name = "Swimmer"
	_race_root.add_child(_swimmer)

	var head := MeshInstance3D.new()
	var head_mesh := SphereMesh.new()
	head_mesh.radius = 0.068
	head_mesh.height = 0.136
	head_mesh.radial_segments = 12
	head_mesh.rings = 8
	head.mesh = head_mesh
	head.scale = Vector3(0.95, 1.38, 0.82)
	var head_mat := StandardMaterial3D.new()
	head_mat.albedo_color = Color("f2f8ff")
	head_mat.roughness = 0.28
	head_mat.emission_enabled = true
	head_mat.emission = Color("b9e1ff")
	head_mat.emission_energy_multiplier = 0.95
	head.material_override = head_mat
	head.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_swimmer.add_child(head)

	var neck := MeshInstance3D.new()
	var neck_mesh := CapsuleMesh.new()
	neck_mesh.radius = 0.022
	neck_mesh.height = 0.08
	neck_mesh.radial_segments = 8
	neck_mesh.rings = 2
	neck.mesh = neck_mesh
	var tail_mat := StandardMaterial3D.new()
	tail_mat.albedo_color = Color(0.84, 0.93, 1.0, 0.9)
	tail_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	tail_mat.emission_enabled = true
	tail_mat.emission = Color("99d4ff")
	tail_mat.emission_energy_multiplier = 0.65
	neck.material_override = tail_mat
	neck.position = Vector3(0.0, -0.095, 0.0)
	neck.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_swimmer.add_child(neck)

	_tail_parts.clear()
	for i in range(TAIL_SEGMENTS):
		var t: float = float(i) / float(maxi(1, TAIL_SEGMENTS - 1))
		var seg := MeshInstance3D.new()
		var seg_mesh := CapsuleMesh.new()
		seg_mesh.radius = lerpf(0.017, 0.006, t)
		seg_mesh.height = 0.082
		seg_mesh.radial_segments = 6
		seg_mesh.rings = 1
		seg.mesh = seg_mesh
		seg.material_override = tail_mat
		seg.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_swimmer.add_child(seg)
		_tail_parts.append(seg)

	# Partículas perladas suaves flotantes
	var parts := CPUParticles3D.new()
	parts.amount = 24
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
	p_mesh.radius = 0.016
	p_mesh.height = 0.032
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
	var offset_raw: Variant = cfg.get("marker_offset", Vector2.ZERO)
	var uv_offset: Vector2 = offset_raw as Vector2 if offset_raw is Vector2 else Vector2.ZERO

	var true_pos: Vector3 = _uv_to_local(map_uv)
	var mark_pos: Vector3 = _uv_to_local(map_uv + uv_offset)

	# Línea conectora fina y puntito si la X está desplazada (Florida y Cuba)
	var delta_v: Vector3 = mark_pos - true_pos
	var flat_len: float = Vector2(delta_v.x, delta_v.z).length()
	if flat_len > 0.008:
		var ink_line_mat := StandardMaterial3D.new()
		ink_line_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		ink_line_mat.albedo_color = Color(0.28, 0.12, 0.09, 0.9)

		var leader := MeshInstance3D.new()
		var line_mesh := BoxMesh.new()
		line_mesh.size = Vector3(flat_len, 0.004, 0.0065)
		leader.mesh = line_mesh
		leader.material_override = ink_line_mat
		leader.position = Vector3((true_pos.x + mark_pos.x) * 0.5, MAP_Y + 0.006, (true_pos.z + mark_pos.z) * 0.5)
		leader.rotation = Vector3(0.0, -atan2(delta_v.z, delta_v.x), 0.0)
		leader.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_map_root.add_child(leader)

		var dot := MeshInstance3D.new()
		var dot_mesh := CylinderMesh.new()
		dot_mesh.top_radius = 0.013
		dot_mesh.bottom_radius = 0.013
		dot_mesh.height = 0.006
		dot_mesh.radial_segments = 10
		dot.mesh = dot_mesh
		dot.material_override = ink_line_mat
		dot.position = Vector3(true_pos.x, MAP_Y + 0.007, true_pos.z)
		dot.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_map_root.add_child(dot)

	var pivot := Node3D.new()
	pivot.name = "Marker_" + country_id
	pivot.position = Vector3(mark_pos.x, MARKER_Y, mark_pos.z)
	_map_root.add_child(pivot)

	# Halo circular sutil en tinta (pulso continuo)
	var halo := MeshInstance3D.new()
	var halo_mesh := TorusMesh.new()
	halo_mesh.inner_radius = 0.056
	halo_mesh.outer_radius = 0.068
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
	bar_mesh.size = Vector3(0.112, 0.008, 0.020)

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

	# Collider táctil dedicado (sin solape entre Florida y Cuba)
	var area := Area3D.new()
	area.name = "Hit_" + country_id
	area.collision_layer = MARKER_LAYER
	area.collision_mask = 0
	area.input_ray_pickable = false
	area.monitoring = false
	area.monitorable = true
	area.position = Vector3(mark_pos.x, MARKER_Y, mark_pos.z)
	area.set_meta("country_id", country_id)
	_map_root.add_child(area)

	var col := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = MARKER_COLLIDER_RADIUS
	col.shape = sphere
	area.add_child(col)

	_markers[country_id] = {
		"pivot": pivot,
		"area": area,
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
