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


static func _manifest_clips() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not FileAccess.file_exists(MANIFEST_PATH):
		return out
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(MANIFEST_PATH))
	if not (parsed is Dictionary and parsed.has("clips") and parsed["clips"] is Array):
		return out
	for c in parsed["clips"]:
		if c is Dictionary and c.has("id") and c.has("path"):
			out.append({
				"id": str(c["id"]),
				"name": str(c.get("name", c["id"])),
				"kind": "clip",
				"category": str(c.get("category", "dance")),
				"path": str(c["path"]),
				"duration": float(c.get("duration", 4.0)),
				"bpm": float(c.get("bpm", 120.0)),
			})
	return out


## Devuelve la lista de bailes (procedurales + clips externos con categoría "dance").
static func list_dances() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for d: Dictionary in BUILTIN:
		out.append(d.duplicate())
	for c: Dictionary in _manifest_clips():
		if c["category"] == "dance":
			out.append(c)
	return out


## Devuelve los ejercicios disponibles para el Gym exterior del patio.
static func list_gym() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for g: Dictionary in BUILTIN_GYM:
		out.append(g.duplicate())
	for c: Dictionary in _manifest_clips():
		if c["category"] == "gym":
			out.append(c)
	return out


## Devuelve los gestos/reacciones/movimientos extra convertidos desde Mixamo.
static func list_gestures() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for c: Dictionary in _manifest_clips():
		if c["category"] in ["gesture", "rest", "move"]:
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
