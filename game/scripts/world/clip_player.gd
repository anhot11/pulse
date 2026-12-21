class_name ClipPlayer
extends RefCounted
## Reproductor matemático de animaciones externas (.glb de Mixamo convertidos por Blender CI).
## Resuelve el problema real de Z-up / Armature +90° / T-pose de Mixamo convirtiendo la
## jerarquía completa al marco anatómico canónico (X=izquierda, Y=arriba, Z=frente) antes
## de aplicarla al esqueleto de MakeHuman (A-pose).

const MIXAMO_TO_PULSE := {
	"hips": "pelvis",
	"spine": "spine_01",
	"spine1": "spine_02",
	"spine2": "spine_03",
	"neck": "neck_01",
	"head": "head",
	"leftshoulder": "clavicle_l",
	"rightshoulder": "clavicle_r",
	"leftarm": "upperarm_l",
	"rightarm": "upperarm_r",
	"leftforearm": "lowerarm_l",
	"rightforearm": "lowerarm_r",
	"lefthand": "hand_l",
	"righthand": "hand_r",
	"leftupleg": "thigh_l",
	"rightupleg": "thigh_r",
	"leftleg": "calf_l",
	"rightleg": "calf_r",
	"leftfoot": "foot_l",
	"rightfoot": "foot_r",
}

static var _cache := {}  # res://path -> dict


static func load_clip(path: String) -> Dictionary:
	if _cache.has(path):
		return _cache[path]
	var empty := {}
	if not ResourceLoader.exists(path):
		_cache[path] = empty
		return empty
	var packed := load(path) as PackedScene
	if packed == null:
		_cache[path] = empty
		return empty
	var inst := packed.instantiate()
	var ap := _find_node(inst, "AnimationPlayer") as AnimationPlayer
	var sk := _find_node(inst, "Skeleton3D") as Skeleton3D
	if ap == null or sk == null:
		inst.free()
		_cache[path] = empty
		return empty
	var anim_names := ap.get_animation_list()
	if anim_names.is_empty():
		inst.free()
		_cache[path] = empty
		return empty
	var anim := ap.get_animation(anim_names[0])
	if anim == null:
		inst.free()
		_cache[path] = empty
		return empty

	var n := sk.get_bone_count()
	var parent := PackedInt32Array()
	var depth := PackedInt32Array()
	parent.resize(n)
	depth.resize(n)
	var rest_lq: Array[Quaternion] = []
	var rest_gq: Array[Quaternion] = []
	var rest_go: Array[Vector3] = []
	var pulse_bone: Array[String] = []
	var track_for_bone := PackedInt32Array()
	track_for_bone.resize(n)
	track_for_bone.fill(-1)
	var by_pulse := {}
	for i in n:
		var p := sk.get_bone_parent(i)
		parent[i] = p
		var lq := sk.get_bone_rest(i).basis.get_rotation_quaternion().normalized()
		var g_xf := sk.get_bone_global_rest(i)
		rest_lq.append(lq)
		rest_gq.append(g_xf.basis.get_rotation_quaternion().normalized())
		rest_go.append(g_xf.origin)
		var mapped := _map_bone(sk.get_bone_name(i))
		pulse_bone.append(mapped)
		if mapped != "":
			by_pulse[mapped] = g_xf.origin
	for i in n:
		var d := 0
		var p := parent[i]
		while p >= 0:
			d += 1
			p = parent[p]
		depth[i] = d
	var order_arr := range(n)
	order_arr.sort_custom(func(a: int, b: int) -> bool: return depth[a] < depth[b])
	var order := PackedInt32Array(order_arr)

	var mapped_tracks := 0
	for ti in anim.get_track_count():
		if anim.track_get_type(ti) != Animation.TYPE_ROTATION_3D:
			continue
		var tp := anim.track_get_path(ti)
		if tp.get_subname_count() == 0:
			continue
		var src_name := str(tp.get_subname(0))
		var b_idx := sk.find_bone(src_name)
		if b_idx >= 0 and b_idx < n:
			track_for_bone[b_idx] = ti
			if pulse_bone[b_idx] != "":
				mapped_tracks += 1

	# Marco anatómico de reposo del esqueleto fuente (X=izq, Y=arriba, Z=frente).
	var src_q := Quaternion.IDENTITY
	var l_arm_dir := Vector3.ZERO
	var r_arm_dir := Vector3.ZERO
	if by_pulse.has("pelvis") and by_pulse.has("head") and by_pulse.has("upperarm_l") and by_pulse.has("upperarm_r"):
		var p_hips: Vector3 = by_pulse["pelvis"]
		var p_head: Vector3 = by_pulse["head"]
		var p_larm: Vector3 = by_pulse["upperarm_l"]
		var p_rarm: Vector3 = by_pulse["upperarm_r"]
		var m_up := (p_head - p_hips).normalized()
		var m_left := (p_larm - p_rarm).normalized()
		var m_fwd := m_left.cross(m_up).normalized()
		if m_up.length_squared() > 0.5 and m_fwd.length_squared() > 0.5:
			m_left = m_up.cross(m_fwd).normalized()
			src_q = Basis(m_left, m_up, m_fwd).get_rotation_quaternion().normalized()
			if by_pulse.has("lowerarm_l"):
				var dl: Vector3 = (by_pulse["lowerarm_l"] as Vector3) - p_larm
				if dl.length() > 0.01:
					l_arm_dir = (src_q.inverse() * dl.normalized()).normalized()
			if by_pulse.has("lowerarm_r"):
				var dr: Vector3 = (by_pulse["lowerarm_r"] as Vector3) - p_rarm
				if dr.length() > 0.01:
					r_arm_dir = (src_q.inverse() * dr.normalized()).normalized()

	var data := {
		"anim": anim,
		"length": maxf(0.1, anim.length),
		"n": n,
		"order": order,
		"parent": parent,
		"rest_lq": rest_lq,
		"rest_gq": rest_gq,
		"track_for_bone": track_for_bone,
		"pulse_bone": pulse_bone,
		"src_q": src_q,
		"l_arm_dir": l_arm_dir,
		"r_arm_dir": r_arm_dir,
		"mapped_tracks": mapped_tracks,
	}
	print("PULSE_CLIP_LOAD %s tracks=%d len=%.2f" % [path.get_file(), mapped_tracks, anim.length])
	inst.free()
	_cache[path] = data
	return data


## Devuelve {"bones": {pulse_bone: t_anat_quat}, "l_arm_dir": Vector3, "r_arm_dir": Vector3}.
static func sample(path: String, t: float) -> Dictionary:
	var data := load_clip(path)
	if data.is_empty():
		return {}
	var anim: Animation = data["anim"]
	var length: float = float(data["length"])
	var tm := fmod(maxf(0.0, t), length)
	var n: int = int(data["n"])
	var order: PackedInt32Array = data["order"]
	var parent: PackedInt32Array = data["parent"]
	var rest_lq: Array = data["rest_lq"]
	var rest_gq: Array = data["rest_gq"]
	var track_for_bone: PackedInt32Array = data["track_for_bone"]
	var pulse_bone: Array = data["pulse_bone"]
	var src_q: Quaternion = data["src_q"]
	var src_inv := src_q.inverse()

	var g_anim: Array[Quaternion] = []
	g_anim.resize(n)
	var bones_out := {}
	for idx in order:
		var tr := track_for_bone[idx]
		var q_local: Quaternion = anim.rotation_track_interpolate(tr, tm).normalized() if tr >= 0 else (rest_lq[idx] as Quaternion)
		var p := parent[idx]
		var gq := ((g_anim[p] * q_local) if p >= 0 else q_local).normalized()
		g_anim[idx] = gq
		var bn: String = pulse_bone[idx]
		if bn != "":
			var t_m := (gq * (rest_gq[idx] as Quaternion).inverse()).normalized()
			bones_out[bn] = (src_inv * t_m * src_q).normalized()
	return {
		"bones": bones_out,
		"l_arm_dir": data["l_arm_dir"],
		"r_arm_dir": data["r_arm_dir"],
	}


static func _map_bone(raw: String) -> String:
	var k := raw.to_lower()
	if ":" in k:
		k = k.split(":", true, 1)[1]
	if k.begins_with("mixamorig_"):
		k = k.substr(10)
	elif k.begins_with("mixamorig"):
		k = k.substr(9)
	return str(MIXAMO_TO_PULSE.get(k, ""))


static func _find_node(root: Node, type_name: String) -> Node:
	if root.get_class() == type_name:
		return root
	for ch in root.get_children():
		var hit := _find_node(ch, type_name)
		if hit != null:
			return hit
	return null
