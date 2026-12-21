class_name DanceLibrary
extends RefCounted
## Catálogo de bailes disponibles en la Sala. Incluye 4 coreografías procedurales listas
## para usar y descubre automáticamente clips externos convertidos desde .fbx en
## res://assets/animations/dance/dance_manifest.json (generado por Blender CI).

const MANIFEST_PATH := "res://assets/animations/dance/dance_manifest.json"
const BUILTIN := [
	{"id": "pop", "name": "Pop", "kind": "proc", "bpm": 120.0},
	{"id": "hiphop", "name": "Hip-Hop", "kind": "proc", "bpm": 108.0},
	{"id": "salsa", "name": "Salsa", "kind": "proc", "bpm": 128.0},
	{"id": "wave", "name": "Onda", "kind": "proc", "bpm": 100.0},
]


## Devuelve la lista completa de bailes (procedurales + externos importados).
static func list_dances() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for d: Dictionary in BUILTIN:
		out.append(d.duplicate())
	if FileAccess.file_exists(MANIFEST_PATH):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(MANIFEST_PATH))
		if parsed is Dictionary and parsed.has("clips") and parsed["clips"] is Array:
			for c in parsed["clips"]:
				if c is Dictionary and c.has("id") and c.has("path"):
					out.append({
						"id": str(c["id"]),
						"name": str(c.get("name", c["id"])),
						"kind": "clip",
						"path": str(c["path"]),
						"duration": float(c.get("duration", 4.0)),
						"bpm": float(c.get("bpm", 120.0)),
					})
	return out


static func find(id: String) -> Dictionary:
	for d: Dictionary in list_dances():
		if str(d["id"]) == id:
			return d
	return BUILTIN[0].duplicate()
