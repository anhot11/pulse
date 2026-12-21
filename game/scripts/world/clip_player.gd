class_name ClipPlayer
extends RefCounted
## Reproductor ligero de animaciones externas (.glb de Mixamo convertidos por Blender CI).
## Retargetea rotaciones relativas al reposo desde nombres Mixamo (`mixamorig:Hips`, etc.)
## a los huesos de Pulse (`pelvis`, `spine_01..03`, `upperarm_l/r`, `thigh_l/r`…).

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

static var _cache := {}  # res://path -> {anim, tracks, length}


## Carga y cachea los tracks retargeteables de un .glb de animación.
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
	var tracks: Array[Dictionary] = []
	for ti in anim.get_track_count():
		if anim.track_get_type(ti) != Animation.TYPE_ROTATION_3D:
			continue
		var tp := anim.track_get_path(ti)
		if tp.get_subname_count() == 0:
			continue
		var src_name := str(tp.get_subname(0))
		var pulse_bone := _map_bone(src_name)
		if pulse_bone == "":
			continue
		var b_idx := sk.find_bone(src_name)
		if b_idx < 0:
			continue
		var rest_q := sk.get_bone_rest(b_idx).basis.get_rotation_quaternion().normalized()
		tracks.append({"bone": pulse_bone, "track": ti, "rest_inv": rest_q.inverse()})
	var data := {"anim": anim, "tracks": tracks, "length": maxf(0.1, anim.length)}
	print("PULSE_CLIP_LOAD %s tracks=%d len=%.2f" % [path.get_file(), tracks.size(), anim.length])
	inst.free()
	_cache[path] = data
	return data


## Devuelve diccionario bone_name -> delta Quaternion (espacio local del hueso) en el instante `t`.
static func sample(path: String, t: float) -> Dictionary:
	var data := load_clip(path)
	if data.is_empty():
		return {}
	var anim: Animation = data["anim"]
	var length: float = data["length"]
	var tm := fmod(maxf(0.0, t), length)
	var out := {}
	for tr: Dictionary in data["tracks"]:
		var q := anim.rotation_track_interpolate(int(tr["track"]), tm).normalized()
		var rest_inv: Quaternion = tr["rest_inv"]
		out[str(tr["bone"])] = (rest_inv * q).normalized()
	return out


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
