class_name Human
extends Node3D
## Personaje humano: carga el GLB generado con MPFB, sustituye la piel por el shader
## propio y lo anima de forma procedural (sin clips): respiración, balanceo, parpadeo,
## mirada, expresiones por blendshapes y brazos por IK analítica de dos huesos.

signal bite_taken

const SKIN_SHADER := preload("res://shaders/skin.gdshader")
const FACE_MESHES := ["Body", "Eyebrows", "Eyelashes"]

enum Pose { IDLE, EAT, HAPPY, BATH, PLAY, SLEEP }

var character_id := ""
var skeleton: Skeleton3D
var body: MeshInstance3D
var skin_material: ShaderMaterial
var pose: Pose = Pose.IDLE

var mood := 0.5
var look_target := Vector3.ZERO
var has_look_target := false

var _face_meshes: Array[MeshInstance3D] = []
var _bones := {}
var _controlled: Array[int] = []
var _t := 0.0
var _blink_timer := 2.0
var _blink := 0.0
var _chew := 0.0
var _happy := 0.0
var _expr := {}
var _arm_state := {}
var _look_dir := Vector3.FORWARD
var _up := Vector3.UP
var _fwd := Vector3.BACK
var _left := Vector3.RIGHT
var _mannequin: Node3D


func setup(id: String) -> void:
	character_id = id
	var path := "res://assets/characters/%s.glb" % id
	if ResourceLoader.exists(path):
		var scene := load(path) as PackedScene
		var inst := scene.instantiate()
		add_child(inst)
		_bind(inst)
	else:
		push_warning("No existe %s: se usa el maniquí" % path)
		_build_mannequin()


func _bind(root: Node) -> void:
	for n in root.find_children("*", "Skeleton3D", true, false):
		skeleton = n as Skeleton3D
		break
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		var base_name := String(mi.name)
		if base_name.begins_with("Body"):
			body = mi
		for face_name in FACE_MESHES:
			if base_name.begins_with(face_name) and mi.mesh and mi.mesh.get_blend_shape_count() > 0:
				_face_meshes.append(mi)
		_fix_materials(mi, base_name)
	if body:
		_apply_skin(body)
	if skeleton:
		_cache_skeleton()


func _fix_materials(mi: MeshInstance3D, base_name: String) -> void:
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	for s in mi.mesh.get_surface_count():
		var mat := mi.get_active_material(s)
		if not (mat is StandardMaterial3D):
			continue
		var m := (mat as StandardMaterial3D).duplicate() as StandardMaterial3D
		m.roughness = maxf(m.roughness, 0.45)
		m.metallic = 0.0
		if base_name.begins_with("Hair"):
			# Recorte + alpha-to-coverage (MSAA): pelo con volumen, sin problemas de orden
			# y con bordes suaves. El alpha blend lo dejaba ralo y translúcido.
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
			m.alpha_scissor_threshold = 0.3
			# Con alpha-to-coverage Godot no descarta los píxeles transparentes: sin MSAA real
			# (GL de compatibilidad en móvil no siempre lo tiene) el mechón entero sale blanco.
			if _msaa_reliable():
				m.alpha_antialiasing_mode = BaseMaterial3D.ALPHA_ANTIALIASING_ALPHA_TO_COVERAGE_AND_TO_ONE
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
			m.roughness = 0.6
			m.metallic_specular = 0.3
		elif base_name.begins_with("Eyebrows") or base_name.begins_with("Eyelashes"):
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
			m.render_priority = 1
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		elif base_name.begins_with("Eyes"):
			m.roughness = 0.12
			m.metallic_specular = 0.7
			# Esclerótica algo más limpia: la textura base tira a rojiza.
			m.albedo_color = Color(1.0, 1.04, 1.07)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		elif base_name.begins_with("Teeth"):
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		elif m.albedo_texture and m.albedo_texture.has_alpha():
			# Ropa con zonas recortadas (deshilachados): recorte en vez de pintar el fondo.
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
			m.alpha_scissor_threshold = 0.5
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
		mi.set_surface_override_material(s, m)


static func _msaa_reliable() -> bool:
	return RenderingServer.get_current_rendering_method() != "gl_compatibility" or not OS.has_feature("mobile")


func _apply_skin(mi: MeshInstance3D) -> void:
	var src := mi.get_active_material(0) as StandardMaterial3D
	skin_material = ShaderMaterial.new()
	skin_material.shader = SKIN_SHADER
	if src:
		skin_material.set_shader_parameter("albedo_tex", src.albedo_texture)
		skin_material.set_shader_parameter("tint", src.albedo_color)
		if src.normal_enabled and src.normal_texture:
			skin_material.set_shader_parameter("normal_tex", src.normal_texture)
			skin_material.set_shader_parameter("has_normal", true)
	mi.set_surface_override_material(0, skin_material)


func _cache_skeleton() -> void:
	for bone_name in ["pelvis", "spine_01", "spine_02", "spine_03", "neck_01", "head",
			"clavicle_l", "upperarm_l", "lowerarm_l", "hand_l",
			"clavicle_r", "upperarm_r", "lowerarm_r", "hand_r"]:
		var idx := skeleton.find_bone(bone_name)
		if idx >= 0:
			_bones[bone_name] = idx
	for bone_name in ["pelvis", "spine_02", "spine_03", "neck_01", "head",
			"upperarm_l", "lowerarm_l", "upperarm_r", "lowerarm_r"]:
		if _bones.has(bone_name):
			_controlled.append(_bones[bone_name])
	if _bones.has("head") and _bones.has("pelvis") and _bones.has("upperarm_l") and _bones.has("upperarm_r"):
		_up = (_rest_pos("head") - _rest_pos("pelvis")).normalized()
		_left = (_rest_pos("upperarm_l") - _rest_pos("upperarm_r")).normalized()
		_fwd = _left.cross(_up).normalized()
		_left = _up.cross(_fwd).normalized()
	_look_dir = _fwd


func _rest_pos(bone_name: String) -> Vector3:
	return skeleton.get_bone_global_rest(_bones[bone_name]).origin


# --- API pública ---------------------------------------------------------------

func set_pose(p: Pose) -> void:
	pose = p


func set_look(target_global: Vector3) -> void:
	look_target = target_global
	has_look_target = true


func clear_look() -> void:
	has_look_target = false


func chew(duration: float) -> void:
	_chew = duration


func cheer() -> void:
	_happy = 1.0


## Estado biológico visible en la piel (0..1).
func set_skin_state(flush: float, dirt: float, pale: float) -> void:
	if skin_material:
		skin_material.set_shader_parameter("flush", flush)
		skin_material.set_shader_parameter("dirt", dirt)
		skin_material.set_shader_parameter("pale", pale)


func head_global_position() -> Vector3:
	if skeleton and _bones.has("head"):
		var p := skeleton.get_bone_global_pose(_bones["head"]).origin
		return skeleton.global_transform * (p + _up * 0.08)
	return global_transform * Vector3(0, 1.6, 0)


func mouth_global_position() -> Vector3:
	if skeleton and _bones.has("head"):
		var p := skeleton.get_bone_global_pose(_bones["head"]).origin
		return skeleton.global_transform * (p + _fwd * 0.1 + _up * 0.02)
	return global_transform * Vector3(0, 1.5, 0.12)


func chest_global_position() -> Vector3:
	if skeleton and _bones.has("spine_03"):
		return skeleton.global_transform * skeleton.get_bone_global_pose(_bones["spine_03"]).origin
	return global_transform * Vector3(0, 1.25, 0)


# --- Animación procedural ------------------------------------------------------

func _process(delta: float) -> void:
	_t += delta
	_update_face(delta)
	if skeleton:
		_update_skeleton(delta)
	elif _mannequin:
		var breath := sin(_t * TAU / 4.0)
		_mannequin.scale = Vector3(1.0, 1.0 + breath * 0.008, 1.0 + breath * 0.012)


func _update_face(delta: float) -> void:
	# Parpadeo aleatorio y natural (cierre rápido, apertura algo más lenta).
	_blink_timer -= delta
	if _blink_timer <= 0.0:
		_blink = 1.0
		_blink_timer = randf_range(2.2, 5.5)
	_blink = maxf(0.0, _blink - delta * 7.0)
	var blink_w := sin(_blink * PI)
	_chew = maxf(0.0, _chew - delta)
	_happy = maxf(0.0, _happy - delta * 0.6)

	var target := {}
	var m := clampf(mood + _happy, -1.0, 1.0)
	target["smile"] = maxf(0.0, m) * 0.55 + _happy * 0.35
	target["frown"] = maxf(0.0, -m) * 0.45
	target["brows_sad"] = maxf(0.0, -m) * 0.7
	target["brows_up"] = _happy * 0.5
	target["brows_angry"] = 0.0
	target["pucker"] = 0.0
	var mouth := 0.0
	if _chew > 0.0:
		mouth = (sin(_t * 12.0) * 0.5 + 0.5) * 0.45
		target["smile"] = 0.15
	target["mouth_open"] = mouth
	var closed := blink_w
	if pose == Pose.SLEEP:
		closed = 1.0
		target["smile"] = 0.12
		target["frown"] = 0.0
		target["brows_sad"] = 0.0
		target["mouth_open"] = 0.06 + sin(_t * TAU / 5.0) * 0.04
	elif pose == Pose.BATH:
		closed = maxf(closed, 0.55)
		target["smile"] = maxf(target["smile"], 0.4)
	target["blink_L"] = closed
	target["blink_R"] = closed

	var k := clampf(delta * 10.0, 0.0, 1.0)
	for key: String in target:
		var cur: float = _expr.get(key, 0.0)
		var goal: float = target[key]
		# Los párpados no se suavizan: el parpadeo debe ser seco.
		var v: float = goal if key.begins_with("blink") else lerpf(cur, goal, k)
		_expr[key] = v
		for mi in _face_meshes:
			var idx := mi.find_blend_shape_by_name(key)
			if idx >= 0:
				mi.set_blend_shape_value(idx, v)


func _update_skeleton(delta: float) -> void:
	var own := {}
	var breath := sin(_t * TAU / (5.5 if pose == Pose.SLEEP else 3.8))
	var sway := sin(_t * TAU / 7.0)
	if pose != Pose.SLEEP:
		_add(own, "pelvis", Quaternion(_up, sway * 0.025) * Quaternion(_fwd, sway * 0.012))
		_add(own, "spine_02", Quaternion(_left, -breath * 0.012 + (0.06 if pose == Pose.EAT else 0.0)))
	_add(own, "spine_03", Quaternion(_left, -breath * 0.02))

	# Mirada: la cabeza (y algo el cuello) se orienta hacia el objetivo, con límites.
	var want := _fwd
	if has_look_target and pose != Pose.SLEEP:
		var head_pos := skeleton.global_transform * _rest_pos("head")
		var dir_global := (look_target - head_pos).normalized()
		want = (skeleton.global_transform.basis.inverse() * dir_global).normalized()
	elif pose == Pose.SLEEP:
		want = (_fwd + _left * 0.35).normalized()
	else:
		want = (_fwd + _left * sin(_t * 0.37) * 0.12 + _up * sin(_t * 0.23) * 0.05).normalized()
	_look_dir = _look_dir.slerp(want, clampf(delta * 4.0, 0.0, 1.0)).normalized()
	var yaw := clampf(atan2(_look_dir.dot(_left), _look_dir.dot(_fwd)), -0.9, 0.9)
	var pitch := clampf(asin(clampf(_look_dir.dot(_up), -1.0, 1.0)), -0.45, 0.35)
	var head_rot := Quaternion(_up, yaw) * Quaternion(_left, -pitch)
	_add(own, "neck_01", Quaternion().slerp(head_rot, 0.35))
	_add(own, "head", Quaternion().slerp(head_rot, 0.65))

	_update_arms(own, delta)
	_apply(own)


func _add(own: Dictionary, bone_name: String, q: Quaternion) -> void:
	if not _bones.has(bone_name):
		return
	var idx: int = _bones[bone_name]
	own[idx] = q * (own[idx] as Quaternion) if own.has(idx) else q


## Objetivo de la muñeca relativo al hombro, en (hacia fuera, arriba, delante).
func _wrist_goal(side: String) -> Vector3:
	match pose:
		Pose.EAT:
			if side == "r":
				return Vector3(-0.12, 0.0, 0.28)
		Pose.HAPPY:
			if side == "r":
				return Vector3(0.18 + sin(_t * 9.0) * 0.08, 0.45, 0.1)
		Pose.BATH:
			return Vector3(0.24, -0.4, 0.22)
		Pose.PLAY:
			return Vector3(0.14, -0.36, 0.3)
	var swing := sin(_t * TAU / 7.0 + (0.0 if side == "l" else PI)) * 0.015
	return Vector3(0.07, -0.52, 0.06 + swing)


func _update_arms(own: Dictionary, delta: float) -> void:
	for side: String in ["l", "r"]:
		var up_name := "upperarm_" + side
		var lo_name := "lowerarm_" + side
		var hand_name := "hand_" + side
		if not (_bones.has(up_name) and _bones.has(lo_name) and _bones.has(hand_name)):
			continue
		var s := 1.0 if side == "l" else -1.0
		var g := _wrist_goal(side)
		var goal_rel := _left * g.x * s + _up * g.y + _fwd * g.z
		var cur: Vector3 = _arm_state.get(side, goal_rel)
		cur = cur.lerp(goal_rel, clampf(delta * 6.0, 0.0, 1.0))
		_arm_state[side] = cur

		var shoulder := _rest_pos(up_name)
		var elbow_rest := _rest_pos(lo_name)
		var wrist_rest := _rest_pos(hand_name)
		var a := shoulder.distance_to(elbow_rest)
		var b := elbow_rest.distance_to(wrist_rest)
		var target := shoulder + cur
		var to_t := target - shoulder
		var d := clampf(to_t.length(), absf(a - b) + 0.01, a + b - 0.002)
		var dir := to_t.normalized()
		# El codo apunta hacia atrás y hacia fuera.
		var pole := (-_fwd * 0.8 + _left * s * 0.35 - _up * 0.2).normalized()
		pole = (pole - dir * pole.dot(dir)).normalized()
		var cos_a := clampf((a * a + d * d - b * b) / (2.0 * a * d), -1.0, 1.0)
		var elbow := shoulder + dir * a * cos_a + pole * a * sqrt(1.0 - cos_a * cos_a)
		var wrist := shoulder + dir * d

		var up_rest_dir := (elbow_rest - shoulder).normalized()
		var lo_rest_dir := (wrist_rest - elbow_rest).normalized()
		var q_up := Quaternion(up_rest_dir, (elbow - shoulder).normalized())
		# Dirección del antebrazo tras rotar el brazo; se corrige hacia el objetivo.
		var lo_after := q_up * lo_rest_dir
		var q_lo := Quaternion(lo_after, (wrist - elbow).normalized())
		own[_bones[up_name]] = q_up
		own[_bones[lo_name]] = q_lo


## Aplica rotaciones expresadas en espacio del esqueleto y acumuladas por jerarquía.
func _apply(own: Dictionary) -> void:
	var total := {}
	for idx in _controlled:
		var parent_total := _ancestor_total(idx, total)
		var q: Quaternion = own.get(idx, Quaternion.IDENTITY)
		total[idx] = q * parent_total
		var eff := parent_total.inverse() * q * parent_total
		var g := skeleton.get_bone_global_rest(idx).basis.orthonormalized()
		var local_delta := Quaternion((g.inverse() * Basis(eff) * g).orthonormalized())
		var rest_q := skeleton.get_bone_rest(idx).basis.get_rotation_quaternion()
		skeleton.set_bone_pose_rotation(idx, (rest_q * local_delta).normalized())


func _ancestor_total(idx: int, total: Dictionary) -> Quaternion:
	var p := skeleton.get_bone_parent(idx)
	while p >= 0:
		if total.has(p):
			return total[p]
		p = skeleton.get_bone_parent(p)
	return Quaternion.IDENTITY


# --- Maniquí de reserva (si falta el GLB) --------------------------------------

func _build_mannequin() -> void:
	_mannequin = Node3D.new()
	add_child(_mannequin)
	var skin := StandardMaterial3D.new()
	skin.albedo_color = Color("e9b99a")
	skin.roughness = 0.6
	var cloth := StandardMaterial3D.new()
	cloth.albedo_color = Color("3f7cc4")
	var parts := [
		[CapsuleMesh.new(), cloth, Vector3(0, 1.12, 0), Vector3(0.4, 0.35, 0.3)],
		[SphereMesh.new(), skin, Vector3(0, 1.58, 0), Vector3(0.22, 0.26, 0.24)],
		[CapsuleMesh.new(), cloth, Vector3(-0.1, 0.45, 0), Vector3(0.15, 0.4, 0.15)],
		[CapsuleMesh.new(), cloth, Vector3(0.1, 0.45, 0), Vector3(0.15, 0.4, 0.15)],
	]
	for p in parts:
		var mi := MeshInstance3D.new()
		mi.mesh = p[0]
		mi.material_override = p[1]
		mi.position = p[2]
		mi.scale = p[3]
		_mannequin.add_child(mi)
