class_name DanceLibrary
extends RefCounted
## Catálogo de bailes y ejercicios disponibles. Incluye coreografías procedurales listas
## para usar y descubre automáticamente clips externos convertidos desde .fbx en
## res://assets/animations/dance/dance_manifest.json (generado por Blender CI).

const MANIFEST_PATH := "res://assets/animations/dance/dance_manifest.json"
const BUILTIN := [
	{"id": "pop", "name": "Pop", "kind": "proc", "category": "dance", "bpm": 120.0},
	{"id": "hiphop", "name": "Hip-Hop", "kind": "proc", "category": "dance", "bpm": 108.0},
	{"id": "salsa", "name": "Salsa", "kind": "proc", "category": "dance", "bpm": 128.0},
	{"id": "wave", "name": "Onda", "kind": "proc", "category": "dance", "bpm": 100.0},
]
const BUILTIN_GYM := [
	{"id": "workout", "name": "Rutina", "kind": "proc", "category": "gym", "bpm": 110.0},
]


## Poses que se eligen manteniendo el dedo sobre el personaje: nombre y lo que aporta quedarse
## en ella (necesidad que recupera; "fitness" entrena la habilidad de Físico).
const POSES: Array[Dictionary] = [
	{"id": "arm_stretching", "name": "Estirarse", "gives": "energy"},
	{"id": "yawn", "name": "Bostezar", "gives": "sleep"},
	{"id": "praying", "name": "Meditar", "gives": "sleep"},
	{"id": "sitting_laughing", "name": "Reírse sentado", "gives": "fun"},
	{"id": "male_laying_pose", "name": "Tumbarse", "gives": "energy"},
	{"id": "laying_hand_gesture", "name": "Charlar tumbado", "gives": "fun"},
	{"id": "nervously_look_around", "name": "Mirar con nervios", "gives": "fun"},
	{"id": "dismissing_gesture", "name": "Pasar del tema", "gives": "fun"},
	{"id": "hip_hop_dancing", "name": "Hip hop", "gives": "fun"},
	{"id": "boxing", "name": "Boxear", "gives": "fitness"},
	{"id": "jogging", "name": "Trotar", "gives": "fitness"},
	{"id": "speedbag", "name": "Pera de boxeo", "gives": "fitness"},
	{"id": "snatch", "name": "Arrancada", "gives": "fitness"},
	{"id": "crouch_to_stand", "name": "Agacharse", "gives": "energy"},
	{"id": "drunk_walk", "name": "Mareo", "gives": "fun"},
	{"id": "fall_flat", "name": "Caída", "gives": "fun"},
	{"id": "running_to_turn", "name": "Media vuelta", "gives": "fun"},
	{"id": "pike_walk", "name": "Marcha", "gives": "fun"},
]

const CATEGORIES := ["dance", "gym", "gesture", "rest", "move"]
static var _clips_cache: Array[Dictionary] = []
static var _clips_loaded := false


## Clips externos validados (se lee y comprueba el manifiesto una sola vez): sin ids vacíos
## ni repetidos (tampoco con los procedurales), con recurso existente, duración finita y
## acotada, categoría conocida y BPM coherente con la duración del bucle.
static func _manifest_clips() -> Array[Dictionary]:
	if not _clips_loaded:
		_clips_loaded = true
		_load_manifest()
	var copy: Array[Dictionary] = []
	for c: Dictionary in _clips_cache:
		copy.append(c.duplicate())
	return copy


static func _load_manifest() -> void:
	_clips_cache.clear()
	if not FileAccess.file_exists(MANIFEST_PATH):
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(MANIFEST_PATH))
	if not (parsed is Dictionary and parsed.has("clips") and parsed["clips"] is Array):
		return
	var seen := {}
	for d: Dictionary in BUILTIN:
		seen[str(d["id"])] = true
	for g: Dictionary in BUILTIN_GYM:
		seen[str(g["id"])] = true
	for c: Variant in parsed["clips"]:
		if not (c is Dictionary and c.has("id") and c.has("path")):
			continue
		var cd: Dictionary = c
		var id: String = str(cd["id"]).strip_edges()
		var path: String = str(cd["path"]).strip_edges()
		if id == "" or seen.has(id) or not path.begins_with("res://") or not ResourceLoader.exists(path):
			continue
		seen[id] = true
		var dur: float = _num(cd.get("duration", 4.0), 4.0)
		if is_nan(dur) or is_inf(dur) or dur <= 0.0:
			dur = 4.0
		dur = clampf(dur, 0.1, 120.0)
		var cat: String = str(cd.get("category", "dance")).strip_edges().to_lower()
		if not (cat in CATEGORIES):
			cat = "gesture"
		var bpm: float = _num(cd.get("bpm", 0.0), 0.0)
		if is_nan(bpm) or bpm < 40.0 or bpm > 220.0:
			bpm = loop_bpm(dur)
		_clips_cache.append({
			"id": id,
			"name": str(cd.get("name", id)),
			"kind": "clip",
			"category": cat,
			"path": path,
			"duration": dur,
			"bpm": bpm,
		})


static func _num(v: Variant, fallback: float) -> float:
	if v is float or v is int:
		return float(v)
	if v is String and (v as String).is_valid_float():
		return (v as String).to_float()
	return fallback


## BPM cercano a 120 con un número entero de pulsos en el bucle (el compás cae justo en el
## punto de reinicio del clip). Duraciones muy cortas (poses) se quedan en 120.
static func loop_bpm(duration: float, target := 120.0) -> float:
	if duration < 0.5:
		return target
	var beats := maxf(1.0, roundf(duration * target / 60.0))
	return clampf(60.0 * beats / duration, 60.0, 180.0)


## Devuelve la lista de bailes (procedurales + clips externos con categoría "dance").
static func list_dances() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for d: Dictionary in BUILTIN:
		out.append(d.duplicate())
	for c: Dictionary in _manifest_clips():
		if str(c["category"]) == "dance":
			out.append(c)
	return out


## Devuelve los ejercicios disponibles para el Gym exterior del patio.
static func list_gym() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for g: Dictionary in BUILTIN_GYM:
		out.append(g.duplicate())
	for c: Dictionary in _manifest_clips():
		if str(c["category"]) == "gym":
			out.append(c)
	return out


## Devuelve los gestos/reacciones/movimientos extra convertidos desde Mixamo.
static func list_gestures() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for c: Dictionary in _manifest_clips():
		if str(c["category"]) in ["gesture", "rest", "move"]:
			out.append(c)
	return out


static func list_all() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for d: Dictionary in BUILTIN:
		out.append(d.duplicate())
	for g: Dictionary in BUILTIN_GYM:
		out.append(g.duplicate())
	for c: Dictionary in _manifest_clips():
		out.append(c)
	return out


static func find(id: String) -> Dictionary:
	for d: Dictionary in list_all():
		if str(d["id"]) == id:
			return d
	return BUILTIN[0].duplicate()
