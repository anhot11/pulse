class_name ClipPlayer
extends RefCounted
## Reproductor matemático de animaciones externas (.glb de Mixamo convertidos por Blender CI).
## Resuelve el problema real de Z-up / Armature +90° / T-pose de Mixamo convirtiendo la
## jerarquía completa al marco anatómico canónico (X=izquierda, Y=arriba, Z=frente) antes
## de aplicarla al esqueleto de MakeHuman (A-pose).
##
## Además de las rotaciones, muestrea la pista de posición de la cadera (TYPE_POSITION_3D):
## el desplazamiento respecto al reposo se expresa en el marco anatómico y se normaliza por
## la altura de cadera de la fuente, de modo que el rebote/peso es independiente de la escala
## (Mixamo en cm, Armature 0.01, etc.) y se reescala con la altura de cadera del destino.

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
	"lefttoebase": "ball_l",
	"righttoebase": "ball_r",
}
## Huesos de Mixamo sin equivalente animado en Pulse que sirven de referencia geométrica
## (eje de la mano: muñeca -> nudillo medio).
const REF_BONES := {
	"lefthandmiddle1": "hand_mid_l",
	"righthandmiddle1": "hand_mid_r",
}
## Puntos de apoyo (tobillo y punta) para medir el vuelo real del clip (saltos).
const CONTACT_BONES := ["foot_l", "foot_r", "ball_l", "ball_r"]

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
	var bone_of := {}  # nombre Pulse (o de referencia) -> índice en la fuente
	for i in n:
		var p := sk.get_bone_parent(i)
		parent[i] = p
		var lq := sk.get_bone_rest(i).basis.get_rotation_quaternion().normalized()
		var g_xf := sk.get_bone_global_rest(i)
		rest_lq.append(lq)
		rest_gq.append(g_xf.basis.get_rotation_quaternion().normalized())
		rest_go.append(g_xf.origin)
		var raw := sk.get_bone_name(i)
		var mapped := _map_bone(raw)
		pulse_bone.append(mapped)
		if mapped != "":
			by_pulse[mapped] = g_xf.origin
			bone_of[mapped] = i
		else:
			var ref := str(REF_BONES.get(_strip_prefix(raw), ""))
			if ref != "":
				by_pulse[ref] = g_xf.origin
				bone_of[ref] = i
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

	var hips_idx: int = int(bone_of.get("pelvis", -1))
	var hips_pos_track := -1
	var mapped_tracks := 0
	for ti in anim.get_track_count():
		var ttype := anim.track_get_type(ti)
		if ttype != Animation.TYPE_ROTATION_3D and ttype != Animation.TYPE_POSITION_3D:
			continue
		var tp := anim.track_get_path(ti)
		if tp.get_subname_count() == 0:
			continue
		var src_name := str(tp.get_subname(0))
		var b_idx := sk.find_bone(src_name)
		if b_idx < 0 or b_idx >= n:
			continue
		if ttype == Animation.TYPE_POSITION_3D:
			if b_idx == hips_idx:
				hips_pos_track = ti
			continue
		track_for_bone[b_idx] = ti
		if pulse_bone[b_idx] != "":
			mapped_tracks += 1

	# Marco anatómico de reposo del esqueleto fuente (X=izq, Y=arriba, Z=frente).
	var src_q := Quaternion.IDENTITY
	var m_up := Vector3.UP
	var arm_dirs := {}
	if by_pulse.has("pelvis") and by_pulse.has("head") and by_pulse.has("upperarm_l") and by_pulse.has("upperarm_r"):
		var p_hips: Vector3 = by_pulse["pelvis"]
		var p_head: Vector3 = by_pulse["head"]
		var p_larm: Vector3 = by_pulse["upperarm_l"]
		var p_rarm: Vector3 = by_pulse["upperarm_r"]
		m_up = (p_head - p_hips).normalized()
		var m_left := (p_larm - p_rarm).normalized()
		var m_fwd := m_left.cross(m_up).normalized()
		if m_up.length_squared() > 0.5 and m_fwd.length_squared() > 0.5:
			m_left = m_up.cross(m_fwd).normalized()
			src_q = Basis(m_left, m_up, m_fwd).get_rotation_quaternion().normalized()
	var src_inv := src_q.inverse()
	# Ejes de reposo de cada segmento del brazo (brazo, antebrazo y mano) en el marco
	# anatómico: el destino los alinea en cadena para no torcer el codo ni la muñeca.
	for side: String in ["l", "r"]:
		var chain: Array[String] = ["upperarm_" + side, "lowerarm_" + side, "hand_" + side, "hand_mid_" + side]
		var keys: Array[String] = [side + "_arm_dir", side + "_forearm_dir", side + "_hand_dir"]
		for k in 3:
			var dir := Vector3.ZERO
			if by_pulse.has(chain[k]) and by_pulse.has(chain[k + 1]):
				var seg: Vector3 = (by_pulse[chain[k + 1]] as Vector3) - (by_pulse[chain[k]] as Vector3)
				if seg.length_squared() > 1e-8:
					dir = (src_inv * seg.normalized()).normalized()
			arm_dirs[keys[k]] = dir

	# Suelo de la fuente: el eje principal más cercano al "arriba" anatómico (Mixamo exporta
	# con un eje del esqueleto exactamente vertical; head - hips se inclina unos grados).
	var g_up := _snap_axis(m_up)
	var contacts := PackedInt32Array()
	var contact_rest_h := PackedFloat32Array()
	var lowest_rest := INF
	for cb: String in CONTACT_BONES:
		if bone_of.has(cb):
			var ci: int = int(bone_of[cb])
			contacts.append(ci)
			var h := rest_go[ci].dot(g_up)
			contact_rest_h.append(h)
			lowest_rest = minf(lowest_rest, h)
	var hips_h := 0.0
	if hips_idx >= 0 and lowest_rest < INF:
		hips_h = rest_go[hips_idx].dot(g_up) - lowest_rest
	# Deriva de root motion del bucle (posición final - inicial): se resta linealmente en
	# el plano horizontal para que un clip "en el sitio" no se desplace ni salte al reiniciar.
	var hips_drift := Vector3.ZERO
	var hips_p0 := Vector3.ZERO
	if hips_pos_track >= 0:
		hips_p0 = anim.position_track_interpolate(hips_pos_track, 0.0)
		var p1 := anim.position_track_interpolate(hips_pos_track, anim.length)
		hips_drift = src_inv * (p1 - hips_p0)
		hips_drift.y = 0.0
	if hips_h <= 1e-4:
		hips_pos_track = -1

	var data := {
		"anim": anim,
		"length": maxf(0.1, anim.length),
		"n": n,
		"order": order,
		"parent": parent,
		"rest_lq": rest_lq,
		"rest_gq": rest_gq,
		"rest_go": rest_go,
		"track_for_bone": track_for_bone,
		"pulse_bone": pulse_bone,
		"src_q": src_q,
		"g_up": g_up,
		"hips_idx": hips_idx,
		"hips_track": hips_pos_track,
		"hips_h": hips_h,
		"hips_drift": hips_drift,
		"contacts": contacts,
		"contact_rest_h": contact_rest_h,
		"arm_dirs": arm_dirs,
		"mapped_tracks": mapped_tracks,
	}
	print("PULSE_CLIP_LOAD %s tracks=%d len=%.2f hips_pos=%s" % [path.get_file(), mapped_tracks, anim.length,
		"si" if hips_pos_track >= 0 else "no"])
	inst.free()
	_cache[path] = data
	return data


## Devuelve:
##  "bones": {pulse_bone: t_anat_quat} (giro global respecto al reposo, marco anatómico),
##  "l_arm_dir"/"r_arm_dir", "l_forearm_dir"/"r_forearm_dir", "l_hand_dir"/"r_hand_dir":
##     ejes de reposo de cada segmento del brazo de la fuente (marco anatómico),
##  "hips_delta": desplazamiento de la cadera respecto al reposo (marco anatómico) dividido
##     por la altura de cadera de la fuente (adimensional; deriva horizontal del bucle quitada),
##  "hips_h": altura de cadera de reposo de la fuente (sus unidades),
##  "flight": altura del punto de apoyo más bajo sobre el suelo / hips_h (> 0 en un salto).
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
	var rest_go: Array = data["rest_go"]
	var track_for_bone: PackedInt32Array = data["track_for_bone"]
	var pulse_bone: Array = data["pulse_bone"]
	var src_q: Quaternion = data["src_q"]
	var src_inv := src_q.inverse()
	var hips_idx: int = int(data["hips_idx"])
	var hips_track: int = int(data["hips_track"])
	var hips_h: float = float(data["hips_h"])

	var g_anim: Array[Quaternion] = []
	g_anim.resize(n)
	var t_all: Array[Quaternion] = []
	t_all.resize(n)
	var bones_out := {}
	for idx in order:
		var tr := track_for_bone[idx]
		var q_local: Quaternion = anim.rotation_track_interpolate(tr, tm).normalized() if tr >= 0 else (rest_lq[idx] as Quaternion)
		var p := parent[idx]
		var gq := ((g_anim[p] * q_local) if p >= 0 else q_local).normalized()
		g_anim[idx] = gq
		var t_m := (gq * (rest_gq[idx] as Quaternion).inverse()).normalized()
		t_all[idx] = t_m
		var bn: String = pulse_bone[idx]
		if bn != "":
			bones_out[bn] = (src_inv * t_m * src_q).normalized()

	var hips_delta := Vector3.ZERO
	var flight := 0.0
	if hips_track >= 0 and hips_idx >= 0:
		# Posición animada de la cadera en el espacio del esqueleto fuente.
		var p_loc := anim.position_track_interpolate(hips_track, tm)
		var hp := parent[hips_idx]
		var p_anim := p_loc
		if hp >= 0:
			# Padre (raíz) sin traslación propia: su origen de reposo y su giro animado.
			p_anim = (rest_go[hp] as Vector3) + g_anim[hp] * p_loc
		var d_anat := src_inv * (p_anim - (rest_go[hips_idx] as Vector3))
		var drift: Vector3 = data["hips_drift"]
		d_anat -= drift * (tm / length)
		hips_delta = d_anat / hips_h
		# Vuelo: cinemática directa de posiciones (solo traslación de la cadera) para saber
		# cuánto se separa del suelo el apoyo más bajo (tobillo o punta).
		var pos: Array[Vector3] = []
		pos.resize(n)
		for idx in order:
			var p := parent[idx]
			if idx == hips_idx:
				pos[idx] = p_anim
			elif p < 0:
				pos[idx] = rest_go[idx]
			else:
				pos[idx] = pos[p] + t_all[p] * ((rest_go[idx] as Vector3) - (rest_go[p] as Vector3))
		var g_up: Vector3 = data["g_up"]
		var contacts: PackedInt32Array = data["contacts"]
		var contact_rest_h: PackedFloat32Array = data["contact_rest_h"]
		var lift := INF
		for k in contacts.size():
			lift = minf(lift, pos[contacts[k]].dot(g_up) - contact_rest_h[k])
		if lift < INF:
			flight = lift / hips_h

	var arm_dirs: Dictionary = data["arm_dirs"]
	return {
		"bones": bones_out,
		"l_arm_dir": arm_dirs.get("l_arm_dir", Vector3.ZERO),
		"r_arm_dir": arm_dirs.get("r_arm_dir", Vector3.ZERO),
		"l_forearm_dir": arm_dirs.get("l_forearm_dir", Vector3.ZERO),
		"r_forearm_dir": arm_dirs.get("r_forearm_dir", Vector3.ZERO),
		"l_hand_dir": arm_dirs.get("l_hand_dir", Vector3.ZERO),
		"r_hand_dir": arm_dirs.get("r_hand_dir", Vector3.ZERO),
		"hips_delta": hips_delta,
		"hips_h": hips_h,
		"flight": flight,
	}


## Eje principal (±X, ±Y, ±Z) más cercano a v; si v no está cerca de ninguno, v normalizado.
static func _snap_axis(v: Vector3) -> Vector3:
	var a := v.abs()
	var axis := v.normalized()
	if a.x >= a.y and a.x >= a.z and a.x > 0.9 * v.length():
		axis = Vector3(signf(v.x), 0.0, 0.0)
	elif a.y >= a.z and a.y > 0.9 * v.length():
		axis = Vector3(0.0, signf(v.y), 0.0)
	elif a.z > 0.9 * v.length():
		axis = Vector3(0.0, 0.0, signf(v.z))
	return axis


static func _strip_prefix(raw: String) -> String:
	var k := raw.to_lower()
	if ":" in k:
		k = k.split(":", true, 1)[1]
	if k.begins_with("mixamorig_"):
		k = k.substr(10)
	elif k.begins_with("mixamorig"):
		k = k.substr(9)
	return k


static func _map_bone(raw: String) -> String:
	return str(MIXAMO_TO_PULSE.get(_strip_prefix(raw), ""))


static func _find_node(root: Node, type_name: String) -> Node:
	if root.get_class() == type_name:
		return root
	for ch in root.get_children():
		var hit := _find_node(ch, type_name)
		if hit != null:
			return hit
	return null
