class_name Outfit
extends RefCounted
## Construye la ropa visible de un personaje a partir de una lista de prendas del
## catálogo (Wardrobe). Reglas contra el clipping:
##  - Cuerpo base desnudo; cada slot tiene como mucho una prenda y al cambiarla se
##    liberan sus mallas (nunca conviven dos prendas del mismo slot).
##  - Las piezas generadas ("shells") son copias del cuerpo desplazadas por la normal,
##    con el mismo skin: se deforman igual que la piel y no la atraviesan.
##  - Cada capa tiene su separación (ropa interior 2,5 mm … abrigo 14 mm).
##  - Lo que queda tapado por una pieza opaca exterior (con 0,03 de margen ≈ 1,5 cm
##    en cintura, mangas, perneras y tobillos) se elimina de la malla interior y del
##    cuerpo; con una prenda MakeHuman se elimina todo lo que cubre su máscara.
##  - Zapatos: además de su máscara, se rasteriza la malla del zapato en un mapa de
##    alturas (celdas de 1 cm) y se quita la piel y las medias que quedan por debajo
##    de su superficie (con 4 mm de margen): nada asoma a través del zapato.
##  - Grosor real: el borde visible de cada pieza (la curva sdf = 0, no los triángulos) se
##    extrae como línea continua y se le construye un cordón 3D que rueda desde la tela
##    hasta la piel, con los pesos de hueso de la piel (ver _add_hems).
##  - Caída: las prendas sueltas salvan los huecos del cuerpo en vez de calcarlos (_drape).

const CLOTH := preload("res://shaders/cloth.gdshader")
const CLOTH_LITE := preload("res://shaders/cloth_lite.gdshader")
const HIDE_MARGIN := 0.03
const INCLUDE_MARGIN := -0.04
const SHOE_CELL := 0.01
const SHOE_MARGIN := 0.004
const SHOE_COLLAR_SAFE := 0.004
## Cordón del dobladillo por capa: [realce sobre la tela, vuelo hacia fuera, solape] (m).
const HEM := {"underwear": [0.0009, 0.0013, 0.0035], "swim": [0.0012, 0.0016, 0.004], "tight": [0.0014, 0.0018, 0.0045],
	"bottom": [0.0019, 0.0028, 0.007], "top": [0.002, 0.0032, 0.007], "outer": [0.003, 0.0046, 0.01]}
## Separación entre secciones del cordón (m) y ancho de la puntilla de encaje.
const MESH_CACHE_MAX := 24
const HEM_STEP := 0.009
const HEM_STEP_LITE := 0.015
const LACE_W := 0.0095
const LACE_PITCH := 0.0105
## Zona de cada vértice en CUSTOM0.z: 0 tela, 1 cordón, 2 puntilla.
const ZONE_RIM := 1.0
const ZONE_LACE := 2.0

var map: BodyMap
var body: MeshInstance3D
var skeleton: Skeleton3D
var parent: Node3D
var mh_meshes := {}  # nombre de malla MH -> MeshInstance3D
var lite := false

var _sdf_cache := {}  # "id#k" -> {"sdf": PackedFloat32Array, "sheer": PackedFloat32Array, "prims": Dictionary}
var _nodes: Array[Node] = []
var _materials: Array[ShaderMaterial] = []
var _equipped: Array[String] = []
var _report := {}
var _hidden_body := PackedByteArray()
var _shoe_cache := {}  # malla MH del zapato -> {"depth", "safe", "ground_offset"}
var _shoe_depth := PackedFloat32Array()
var _shoe_safe := PackedByteArray()
var _shoe_ground_offset := 0.0
var _shoe_bit := 0
var _eyes_center := Vector3.ZERO
var _eyes_half := 0.032
var _weld := PackedInt32Array()  # vértice -> primer vértice con la misma posición (costuras UV)
var _hem_loops_built := 0
var _mesh_cache := {}  # "id#k|lite|huella de lo oculto" -> {"mesh": ArrayMesh, "hems": int}


func _init(m: BodyMap, body_mi: MeshInstance3D, skel: Skeleton3D, mh: Dictionary) -> void:
	map = m
	body = body_mi
	skeleton = skel
	parent = body.get_parent() as Node3D
	mh_meshes = mh
	for n: String in mh_meshes:
		(mh_meshes[n] as MeshInstance3D).visible = false


func equipped() -> Array[String]:
	return _equipped


## Viste al personaje con estas prendas (ya resueltas por Wardrobe.resolve).
func apply(ids: Array[String], colors: Dictionary) -> void:
	for n in _nodes:
		if is_instance_valid(n):
			n.queue_free()
	_nodes.clear()
	_materials.clear()
	_equipped = ids.duplicate()
	for n: String in mh_meshes:
		(mh_meshes[n] as MeshInstance3D).visible = false

	var tris := map.triangle_count()
	var idx := map.indices
	# Piezas generadas, de dentro afuera.
	var pieces: Array[Dictionary] = []
	var mh_bits := 0
	_shoe_depth = PackedFloat32Array()
	_shoe_safe = PackedByteArray()
	_shoe_ground_offset = 0.0
	_shoe_bit = 0
	var slots_seen := {}
	var dup_slots: Array[String] = []
	for id in ids:
		var it := Wardrobe.item(id)
		if it.is_empty():
			continue
		var slot: String = it["slot"]
		if slot != "accessories":
			if slots_seen.has(slot):
				dup_slots.append(slot)
			slots_seen[slot] = id
		var col: Array = colors.get(id, it["colors"])
		match String(it["kind"]):
			"mh":
				var mesh_name: String = it["mh"]
				if mh_meshes.has(mesh_name):
					(mh_meshes[mesh_name] as MeshInstance3D).visible = true
				if slot == "footwear":
					# La máscara MH del zapato llega a media espinilla (tapaba el tubo de tela,
					# que ya no se dibuja): solo se ocultan suela y dedos estrictamente por debajo
					# del borde del collar, así el tobillo, el empeine y la media se ven enteros.
					var profile: Dictionary = _shoe_profile(mesh_name)
					_shoe_depth = profile["depth"]
					_shoe_safe = profile["safe"]
					_shoe_ground_offset = float(profile["ground_offset"])
					_shoe_bit = map.mask_bit(mesh_name)
				else:
					mh_bits |= map.mask_bit(mesh_name)
			"acc":
				_add_accessory(String(it["acc"]), col)
			_:
				var parts: Array = it["parts"]
				for k in parts.size():
					var p: Dictionary = parts[k]
					pieces.append({"id": id, "k": k, "item": it, "part": p, "colors": col,
						"offset": float(Wardrobe.LAYERS[p["layer"]]) + 0.0002 * k, "tube": p.get("tube", false)})
	pieces.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["offset"] < b["offset"])

	# Distancias por vértice de cada pieza (cacheadas por personaje).
	for pc in pieces:
		if not pc["tube"]:
			pc["data"] = _shell_data(pc)

	# Ocultación: el cuerpo y cada pieza pierden lo que tapa una pieza opaca exterior.
	_hidden_body = _hidden_mask(-1.0, pieces, mh_bits, tris, idx)
	body.mesh = map.body_mesh(_hidden_body)
	var visible_tris := 0
	for t in tris:
		if _hidden_body[t] == 0:
			visible_tris += 1
	var built := 0
	_hem_loops_built = 0
	for pc in pieces:
		if pc["tube"]:
			_build_tube(pc)
			built += 1
			continue
		var hidden := _hidden_mask(pc["offset"], pieces, mh_bits, tris, idx)
		if _build_shell(pc, hidden):
			built += 1
	_report = {"items": ids.duplicate(), "duplicate_slots": dup_slots, "body_tris_visible": visible_tris,
		"pieces": built, "hems": _hem_loops_built, "mh_visible": _visible_mh(), "ok": dup_slots.is_empty() and _visible_mh().size() <= 2}


## Desplazamiento vertical (m) para apoyar la suela del zapato equipado en y = 0.0.
func shoe_ground_offset() -> float:
	return _shoe_ground_offset


## Profundidad (m) de cada vértice de pie estrictamente dentro del zapato (≤ 0 si
## está fuera o por encima del borde del collar). Rasteriza la malla del zapato (ya sin
## el tubo de tobillo) en un mapa de alturas y detecta la abertura del collar por pie.
func _shoe_profile(mesh_name: String) -> Dictionary:
	if _shoe_cache.has(mesh_name):
		return _shoe_cache[mesh_name] as Dictionary
	var depth := PackedFloat32Array()
	depth.resize(map.vcount)
	depth.fill(-1.0)
	var safe := PackedByteArray()
	safe.resize(map.vcount)
	safe.fill(0)
	var mi: MeshInstance3D = mh_meshes.get(mesh_name)
	if mi == null or mi.mesh == null:
		var empty_prof := {"depth": depth, "safe": safe, "ground_offset": 0.0}
		_shoe_cache[mesh_name] = empty_prof
		return empty_prof
	var xf := body.transform.affine_inverse() * mi.transform
	if mi.is_inside_tree() and body.is_inside_tree():
		xf = body.global_transform.affine_inverse() * mi.global_transform
	var top := {}
	var shoe_min_y := 1e9
	var side_min_y := PackedFloat32Array([1e9, 1e9])
	var side_max_y := PackedFloat32Array([-1e9, -1e9])
	var collar_min_y := PackedFloat32Array([1e9, 1e9])
	var collar_max_y := PackedFloat32Array([-1e9, -1e9])
	var collar_max_z := PackedFloat32Array([-1e9, -1e9])
	var has_collar := PackedByteArray([0, 0])
	# Recolectar triángulos transformados para detectar la componente principal y el borde del collar por pie.
	var tris_p := PackedVector3Array()
	var tris_side := PackedByteArray()
	var tris_key := PackedInt32Array()
	var pos_to_id := {}
	var parent_uf := PackedInt32Array()
	for si in mi.mesh.get_surface_count():
		var arr := mi.mesh.surface_get_arrays(si)
		var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var ix: Variant = arr[Mesh.ARRAY_INDEX]
		var ids := ix as PackedInt32Array if ix != null else PackedInt32Array(range(vs.size()))
		for t in ids.size() / 3:
			var a := xf * vs[ids[t * 3]]
			var b := xf * vs[ids[t * 3 + 1]]
			var c := xf * vs[ids[t * 3 + 2]]
			var s := 0 if a.x >= 0.0 else 1
			for p: Vector3 in [a, b, c]:
				shoe_min_y = minf(shoe_min_y, p.y)
				side_min_y[s] = minf(side_min_y[s], p.y)
				side_max_y[s] = maxf(side_max_y[s], p.y)
				var q := Vector3i((p * 10000.0).round())
				var pid: int
				if pos_to_id.has(q):
					pid = int(pos_to_id[q])
				else:
					pid = parent_uf.size()
					pos_to_id[q] = pid
					parent_uf.append(pid)
				tris_p.append(p)
				tris_key.append(pid)
			tris_side.append(s)
			var n := maxi(1, int(ceilf(maxf(a.distance_to(b), maxf(b.distance_to(c), c.distance_to(a))) / (SHOE_CELL * 0.7))))
			for i in n + 1:
				for j in n + 1 - i:
					var p := a + (b - a) * (float(i) / n) + (c - a) * (float(j) / n)
					var key := Vector2i(floori(p.x / SHOE_CELL), floori(p.z / SHOE_CELL))
					if p.y > float(top.get(key, -1e9)):
						top[key] = p.y
	# Union-find para aislar la carcasa principal de cada zapato (ignora hebillas/adornos sueltos).
	var tri_count := tris_side.size()
	for t in tri_count:
		var k0 := tris_key[t * 3]
		var k1 := tris_key[t * 3 + 1]
		var k2 := tris_key[t * 3 + 2]
		_uf_union(parent_uf, k0, k1)
		_uf_union(parent_uf, k1, k2)
	var comp_cnt := {}
	var main_comp := PackedInt32Array([-1, -1])
	var main_cnt := PackedInt32Array([0, 0])
	for t in tri_count:
		var r := _uf_find(parent_uf, tris_key[t * 3])
		var cnt := int(comp_cnt.get(r, 0)) + 1
		comp_cnt[r] = cnt
		var s := tris_side[t]
		if cnt > main_cnt[s]:
			main_cnt[s] = cnt
			main_comp[s] = r
	# Aristas de contorno (count == 1) de la carcasa principal = abertura real del collar.
	var edge_cnt := {}
	var edge_pts := {}
	for t in tri_count:
		var s := tris_side[t]
		if _uf_find(parent_uf, tris_key[t * 3]) != main_comp[s]:
			continue
		for e in 3:
			var e2 := (e + 1) % 3
			var u := tris_key[t * 3 + e]
			var v := tris_key[t * 3 + e2]
			var ek := Vector3i(s, mini(u, v), maxi(u, v))
			var c_now := int(edge_cnt.get(ek, 0)) + 1
			edge_cnt[ek] = c_now
			if c_now == 1:
				edge_pts[ek] = [tris_p[t * 3 + e], tris_p[t * 3 + e2]]
	for ek_v in edge_cnt:
		var ek: Vector3i = ek_v
		if int(edge_cnt[ek]) != 1:
			continue
		var s := ek.x
		var pair: Array = edge_pts[ek]
		for pt_v in pair:
			var pt: Vector3 = pt_v
			has_collar[s] = 1
			collar_min_y[s] = minf(collar_min_y[s], pt.y)
			collar_max_y[s] = maxf(collar_max_y[s], pt.y)
			collar_max_z[s] = maxf(collar_max_z[s], pt.z)
	for s in 2:
		if has_collar[s] == 0:
			var lo := side_min_y[s] if side_min_y[s] < 1e8 else 0.0
			var hi := side_max_y[s] if side_max_y[s] > -1e8 else 0.09
			collar_min_y[s] = lo + (hi - lo) * 0.55
			collar_max_y[s] = hi * 0.85
			collar_max_z[s] = 0.08
	var ground_off := clampf(-shoe_min_y, -0.05, 0.05) if shoe_min_y < 1e8 else 0.0
	var hidden := 0
	for i in map.vcount:
		if map.part[i] != 2:
			continue
		var v := map.verts[i]
		var s := 0 if v.x >= 0.0 else 1
		var in_collar := v.z <= collar_max_z[s] + 0.005
		var ceil_y := (collar_min_y[s] if in_collar else collar_max_y[s]) - SHOE_COLLAR_SAFE
		if v.y >= ceil_y:
			continue
		safe[i] = 1
		var key := Vector2i(floori(v.x / SHOE_CELL), floori(v.z / SHOE_CELL))
		var h := float(top.get(key, -1e9))
		if h > -1e8:
			depth[i] = h - v.y
			if depth[i] > SHOE_MARGIN:
				hidden += 1
	print("PULSE_SHOE %s celdas=%d vertices_ocultos=%d ground=%.4f" % [mesh_name, top.size(), hidden, ground_off])
	var prof := {"depth": depth, "safe": safe, "ground_offset": ground_off}
	_shoe_cache[mesh_name] = prof
	return prof


static func _uf_find(parent: PackedInt32Array, x: int) -> int:
	var r := x
	while parent[r] != r:
		r = parent[r]
	var cur := x
	while parent[cur] != r:
		var nxt := parent[cur]
		parent[cur] = r
		cur = nxt
	return r


static func _uf_union(parent: PackedInt32Array, a: int, b: int) -> void:
	var ra := _uf_find(parent, a)
	var rb := _uf_find(parent, b)
	if ra != rb:
		parent[rb] = ra


## Para el autotest: triángulos de pie visibles estrictamente dentro del zapato que
## asoman por debajo de su superficie (deberían ser 0). El anillo de borde del collar
## queda excluido porque su vértice inferior entra en la abertura para no dejar huecos.
func shoe_poke_count() -> int:
	if _shoe_depth.is_empty():
		return 0
	var n := 0
	var idx := map.indices
	for t in _hidden_body.size():
		if _hidden_body[t] != 0:
			continue
		var a := idx[t * 3]
		var b := idx[t * 3 + 1]
		var c := idx[t * 3 + 2]
		var dmin := minf(_shoe_depth[a], minf(_shoe_depth[b], _shoe_depth[c]))
		if dmin > SHOE_MARGIN + 0.002:
			n += 1
			if n <= 5:
				print("PULSE_POKE y=%.3f x=%.3f z=%.3f hundido=%.4f" % [map.verts[a].y, map.verts[a].x, map.verts[a].z, dmin])
	return n


func _visible_mh() -> Array[String]:
	var out: Array[String] = []
	for n: String in mh_meshes:
		if (mh_meshes[n] as MeshInstance3D).visible:
			out.append(n)
	return out


## Informe para el autotest: slots duplicados, prendas MH visibles y solapes.
func report() -> Dictionary:
	return _report


## Materiales de todas las prendas puestas (para la física secundaria).
func materials() -> Array[ShaderMaterial]:
	return _materials


func set_wet(w: float) -> void:
	for m in _materials:
		m.set_shader_parameter("wet", w)
	# Prendas con textura (camiseta, vaqueros, camisa…): tela empapada, más oscura y con brillo.
	var k := smoothstep(0.0, 1.0, clampf(w, 0.0, 1.0))
	for n: String in _visible_mh():
		var mi := mh_meshes[n] as MeshInstance3D
		for i in mi.get_surface_override_material_count():
			var sm := mi.get_surface_override_material(i) as StandardMaterial3D
			if sm == null or not sm.has_meta("dry_color"):
				continue
			var dry: Color = sm.get_meta("dry_color")
			var dark := lerpf(1.0, 0.56, k)
			sm.albedo_color = Color(dry.r * dark, dry.g * dark, dry.b * dark, dry.a)
			sm.roughness = lerpf(float(sm.get_meta("dry_rough")), 0.3, k)


# --- Distancias ---------------------------------------------------------------------

func _shell_data(pc: Dictionary) -> Dictionary:
	var key := "%s#%d" % [pc["id"], pc["k"]]
	if _sdf_cache.has(key):
		return _sdf_cache[key]
	var part: Dictionary = pc["part"]
	var shape: Dictionary = (part["shape"] as Callable).call(map)
	GarmentShape.prepare(shape, map)
	var pr := GarmentShape.prims(shape, map)
	var has_prims := not (pr["tris"] as Array).is_empty() or not (pr["caps"] as Array).is_empty()
	var sdf := PackedFloat32Array()
	var sheer := PackedFloat32Array()
	sdf.resize(map.vcount)
	sheer.resize(map.vcount)
	var arms: bool = shape.has("sleeve") or has_prims or shape.has("neck")
	var arm_max: float = float(shape.get("sleeve", 0.3)) + 0.25
	for i in map.vcount:
		# Cabeza, manos y piernas que la prenda no puede alcanzar: sin evaluar.
		if map.pu[i] > 1.2 or (map.part[i] == 1 and (not arms or map.ta[i] > arm_max)):
			sdf[i] = -GarmentShape.FAR
			continue
		var d := GarmentShape.vertex_sdf(shape, map, i)
		if has_prims and d < 0.1 and map.part[i] != 2 and map.pu[i] > 0.2:
			d = maxf(d, GarmentShape.prim_sdf(pr, Vector3(map.px[i], map.pu[i], map.pz[i])))
		sdf[i] = d
		sheer[i] = GarmentShape.vertex_sheer(shape, map, i)
	var data := {"sdf": sdf, "sheer": sheer, "prims": pr, "shape": shape}
	_sdf_cache[key] = data
	return data


## Triángulos (del cuerpo si offset < 0, o de la capa con ese offset) ocultos por
## piezas opacas más exteriores o por la máscara de una prenda MakeHuman.
func _hidden_mask(offset: float, pieces: Array[Dictionary], mh_bits: int, tris: int, idx: PackedInt32Array) -> PackedByteArray:
	var hidden := PackedByteArray()
	hidden.resize(tris)
	hidden.fill(0)
	var covers: Array[Dictionary] = []
	for pc in pieces:
		if not pc["tube"] and float(pc["offset"]) > offset + 0.0001:
			covers.append(pc["data"])
	for t in tris:
		var a := idx[t * 3]
		var b := idx[t * 3 + 1]
		var c := idx[t * 3 + 2]
		if mh_bits != 0 and ((map.mask_bits[a] | map.mask_bits[b] | map.mask_bits[c]) & mh_bits) != 0:
			hidden[t] = 1
			continue
		if not _shoe_depth.is_empty():
			var da := _shoe_depth[a]
			var db := _shoe_depth[b]
			var dc := _shoe_depth[c]
			# Solo se ocultan suela y dedos estrictamente dentro del zapato y por debajo
			# del borde del collar: el tobillo y el empeine quedan siempre visibles.
			var off := maxf(offset, 0.0)
			if minf(da, minf(db, dc)) - off > SHOE_MARGIN:
				hidden[t] = 1
				continue
			# Máscara MH del zapato, solo si los tres vértices están en la zona segura bajo el collar.
			if _shoe_bit != 0 and _shoe_safe[a] != 0 and _shoe_safe[b] != 0 and _shoe_safe[c] != 0 \
					and (map.mask_bits[a] & _shoe_bit) != 0 and (map.mask_bits[b] & _shoe_bit) != 0 \
					and (map.mask_bits[c] & _shoe_bit) != 0:
				hidden[t] = 1
				continue
		for data in covers:
			var sdf: PackedFloat32Array = data["sdf"]
			var sh: PackedFloat32Array = data["sheer"]
			if sdf[a] > HIDE_MARGIN and sdf[b] > HIDE_MARGIN and sdf[c] > HIDE_MARGIN \
					and sh[a] < 0.5 and sh[b] < 0.5 and sh[c] < 0.5:
				hidden[t] = 1
				break
	return hidden


# --- Piezas sobre la piel -------------------------------------------------------------

func _material(pc: Dictionary) -> ShaderMaterial:
	var it: Dictionary = pc["item"]
	var part: Dictionary = pc["part"]
	var col: Array = pc["colors"]
	var m := ShaderMaterial.new()
	m.shader = CLOTH_LITE if lite else CLOTH
	var ca := Color(str(col[0]))
	var cb := Color(str(col[1] if col.size() > 1 else col[0]))
	# Conjuntos de dos piezas: una puede intercambiar los colores o ir en un tono más oscuro.
	if bool(part.get("swap", false)):
		var tmp := ca
		ca = cb
		cb = tmp
	var shade: float = part.get("shade", 1.0)
	m.set_shader_parameter("color_a", Color(ca.r * shade, ca.g * shade, ca.b * shade))
	m.set_shader_parameter("color_b", cb)
	m.set_shader_parameter("fabric", int(part.get("fabric", 0)))
	m.set_shader_parameter("pattern", int(part.get("pattern", it.get("pattern", 0))))
	m.set_shader_parameter("trim_style", int(it.get("trim", 0)))
	m.set_shader_parameter("trim_w", float(it.get("trim_w", 0.0)))
	m.set_shader_parameter("sheer_opacity", float(part.get("sheer_opacity", 0.42)))
	var band: Variant = part.get("band", null)
	if band is Array:
		m.set_shader_parameter("band", Vector2(float(band[0]), float(band[1])))
	var band_ub: Variant = part.get("band_ub", null)
	if band_ub is Array:
		m.set_shader_parameter("band", Vector2(map.underbust_u + float(band_ub[0]), float(band_ub[1])))
	# La tela termina debajo del lomo del cordón: nunca asoma por fuera de él.
	m.set_shader_parameter("hem_cut", float((HEM[part["layer"]] as Array)[2]) * 0.4 / map.scale)
	m.set_shader_parameter("placket", bool(part.get("placket", false)))
	_detail_params(m, it, part)
	# Ejes de brazo y pierna en reposo (coordenadas de patronaje del shader).
	for k: int in 3:
		var arm: Vector3 = ([map._shoulders, map._elbows, map._wrists][k] as Dictionary).get("l", Vector3(0.3 + 0.25 * k, 0.85 - 0.25 * k, 0.0))
		var leg: Vector3 = ([map._hips, map._knees, map._ankles][k] as Dictionary).get("l", Vector3(0.18, -0.85 * k, 0.0))
		m.set_shader_parameter("limb_arm%d" % k, Vector3(absf(arm.x), arm.y, arm.z))
		m.set_shader_parameter("limb_leg%d" % k, Vector3(absf(leg.x), leg.y, leg.z))
	m.set_shader_parameter("hem_w", {"underwear": 0.014, "swim": 0.02, "tight": 0.03}.get(part["layer"], 0.045))
	if bool(it.get("sleep", false)):
		_sleep_fabric(m, int(part.get("fabric", 0)))
	_materials.append(m)
	return m


## Detalles opcionales de confección. Solo se envían si la prenda los pide: el resto conserva
## los valores por defecto del shader (apagados).
func _detail_params(m: ShaderMaterial, it: Dictionary, part: Dictionary) -> void:
	for flag: String in ["band_self", "drawcord", "trouser_crease"]:
		if bool(part.get(flag, false)):
			m.set_shader_parameter(flag, true)
	if it.has("lurex"):
		m.set_shader_parameter("lurex", float(it["lurex"]))
	if part.has("ruche"):
		var rc: Array = part["ruche"]
		m.set_shader_parameter("ruching", float(rc[0]))
		m.set_shader_parameter("ruche_u", float(rc[1]))
	if part.has("yoke"):
		# Canesú de encaje: altura sobre el busto (cada cuerpo tiene el suyo).
		m.set_shader_parameter("yoke_u", map.bust.y + float(part["yoke"]))
	if part.has("suit"):
		var sv: Array = part["suit"]
		m.set_shader_parameter("suit_detail", true)
		m.set_shader_parameter("suit_v", Vector3(float(sv[0]), float(sv[1]), float(sv[2])))


## Ropa de dormir: textura PBR real (algodón del pijama o satén del camisón) con normal y
## rugosidad del mapa. Sin texturas generadas se queda la tela procedural.
static func _sleep_fabric(m: ShaderMaterial, fabric: int) -> void:
	var kind := "satin" if fabric == Wardrobe.FABRIC["satin"] else "cotton"
	if not Pbr.has(kind):
		return
	m.set_shader_parameter("use_fab", true)
	m.set_shader_parameter("fab_albedo", Pbr.tex(kind, "albedo"))
	m.set_shader_parameter("fab_normal", Pbr.tex(kind, "normal"))
	m.set_shader_parameter("fab_rough", Pbr.tex(kind, "rough"))
	# Algodón: hilo visible; satén más fino y con brillo suave.
	m.set_shader_parameter("fab_scale", 5.0 if kind == "cotton" else 4.5)
	m.set_shader_parameter("fab_normal_k", 1.25 if kind == "cotton" else 0.9)


func _set_prims(m: ShaderMaterial, pr: Dictionary) -> void:
	var tris: Array = pr["tris"]
	var caps: Array = pr["caps"]
	var ta := PackedVector4Array()
	var tb := PackedVector4Array()
	for k in mini(tris.size() / 2, 2):
		ta.append(tris[k * 2])
		tb.append(tris[k * 2 + 1])
	while ta.size() < 2:
		ta.append(Vector4.ZERO)
		tb.append(Vector4.ZERO)
	var ca := PackedVector4Array()
	var cb := PackedVector4Array()
	for k in mini(caps.size() / 2, 12):
		ca.append(caps[k * 2])
		cb.append(caps[k * 2 + 1])
	var n := ca.size()
	while ca.size() < 12:
		ca.append(Vector4.ZERO)
		cb.append(Vector4.ZERO)
	m.set_shader_parameter("tri_a", ta)
	m.set_shader_parameter("tri_b", tb)
	m.set_shader_parameter("tri_n", mini(tris.size() / 2, 2))
	m.set_shader_parameter("cap_a", ca)
	m.set_shader_parameter("cap_b", cb)
	m.set_shader_parameter("cap_n", n)
	m.set_shader_parameter("strap_side", float(pr.get("side", 0)))
	var wrap: Array = pr.get("wrap", [])
	if not wrap.is_empty():
		m.set_shader_parameter("wrap", Vector4(float(wrap[0]), float(wrap[1]), float(wrap[2]), float(wrap[3])))
	var strip: Array = pr.get("strip", [])
	if not strip.is_empty():
		m.set_shader_parameter("strip", Vector3(float(strip[0]), float(strip[1]), float(strip[2])))


func _build_shell(pc: Dictionary, hidden: PackedByteArray) -> bool:
	var data: Dictionary = pc["data"]
	var sdf: PackedFloat32Array = data["sdf"]
	var sheer: PackedFloat32Array = data["sheer"]
	# Cambiar solo el color o volver a un conjunto ya visto no reconstruye la malla.
	var key := "%s#%d|%s|%d" % [pc["id"], pc["k"], lite, hash(hidden)]
	if _use_cached(key, pc, "Cloth_%s_%d" % [pc["id"], pc["k"]]):
		return true
	var hems_before := _hem_loops_built
	var idx := map.indices
	var remap := PackedInt32Array()
	remap.resize(map.vcount)
	remap.fill(-1)
	var out_idx := PackedInt32Array()
	var order := PackedInt32Array()
	_drape(pc, data)
	var dpos: PackedVector3Array = data["dpos"]
	var dnor: PackedVector3Array = data["dnor"]
	var arm_w: PackedFloat32Array = data["arm"]
	var weld := _welded()
	for t in idx.size() / 3:
		if hidden[t] != 0:
			continue
		var a := idx[t * 3]
		var b := idx[t * 3 + 1]
		var c := idx[t * 3 + 2]
		if maxf(sdf[a], maxf(sdf[b], sdf[c])) <= INCLUDE_MARGIN:
			continue
		for v in [a, b, c]:
			if remap[v] < 0:
				remap[v] = order.size()
				order.append(v)
			out_idx.append(remap[v])
	if out_idx.is_empty():
		return false
	var src_bones: PackedInt32Array = map.arrays[Mesh.ARRAY_BONES]
	var src_w: PackedFloat32Array = map.arrays[Mesh.ARRAY_WEIGHTS]
	var per := src_bones.size() / maxi(map.vcount, 1)
	var n := order.size()
	var pos := PackedVector3Array()
	var nor := PackedVector3Array()
	var bones := PackedInt32Array()
	var weights := PackedFloat32Array()
	var c0 := PackedFloat32Array()
	var c1 := PackedFloat32Array()
	pos.resize(n)
	nor.resize(n)
	bones.resize(n * per)
	weights.resize(n * per)
	c0.resize(n * 4)
	c1.resize(n * 4)
	for j in n:
		var i := order[j]
		pos[j] = dpos[weld[i]]
		nor[j] = dnor[weld[i]]
		for k in per:
			bones[j * per + k] = src_bones[i * per + k]
			weights[j * per + k] = src_w[i * per + k]
		c0[j * 4] = clampf(sdf[i], -0.1, 0.1)
		c0[j * 4 + 1] = sheer[i]
		c0[j * 4 + 3] = arm_w[weld[i]] if not arm_w.is_empty() else 0.0
		c1[j * 4] = map.px[i]
		c1[j * 4 + 1] = map.pu[i]
		c1[j * 4 + 2] = map.pz[i]
		c1[j * 4 + 3] = float(map.part[i])
	var pr: Dictionary = data["prims"]
	if (pr["tris"] as Array).is_empty() and (pr["caps"] as Array).is_empty() and (pr["strip"] as Array).is_empty() \
			and not (pc["data"]["shape"] as Dictionary).has("wrap"):
		# Sin copas ni tirantes las coordenadas salen de la tela drapeada, no de la piel: rayas
		# y cuadros caen rectos en vez de ondular con cada músculo.
		for j in n:
			var q := map.norm_point(pos[j])
			c1[j * 4] = q.x
			c1[j * 4 + 1] = q.y
			c1[j * 4 + 2] = q.z
	var buf := {"pos": pos, "nor": nor, "bones": bones, "weights": weights, "c0": c0, "c1": c1, "idx": out_idx, "per": per}
	_add_hems(pc, hidden, buf)
	pos = buf["pos"]
	nor = buf["nor"]
	bones = buf["bones"]
	weights = buf["weights"]
	c0 = buf["c0"]
	c1 = buf["c1"]
	out_idx = buf["idx"]
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = pos
	a[Mesh.ARRAY_NORMAL] = nor
	a[Mesh.ARRAY_BONES] = bones
	a[Mesh.ARRAY_WEIGHTS] = weights
	a[Mesh.ARRAY_CUSTOM0] = c0
	a[Mesh.ARRAY_CUSTOM1] = c1
	a[Mesh.ARRAY_INDEX] = out_idx
	var flags := map.surface_flags | (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT) \
			| (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT)
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, flags)
	_store_mesh(key, mesh, _hem_loops_built - hems_before)
	var mat := _material(pc)
	_set_prims(mat, data["prims"])
	_add_skinned(mesh, mat, "Cloth_%s_%d" % [pc["id"], pc["k"]])
	return true


func _store_mesh(key: String, mesh: ArrayMesh, hems: int) -> void:
	if _mesh_cache.size() >= MESH_CACHE_MAX:
		_mesh_cache.erase(_mesh_cache.keys()[0])
	_mesh_cache[key] = {"mesh": mesh, "hems": hems}


func _use_cached(key: String, pc: Dictionary, node_name: String) -> bool:
	if not _mesh_cache.has(key):
		return false
	var hit: Dictionary = _mesh_cache[key]
	_hem_loops_built += int(hit["hems"])
	var mat := _material(pc)
	if bool(pc["tube"]):
		_tube_material(mat, pc)
	else:
		_set_prims(mat, pc["data"]["prims"])
	_add_skinned(hit["mesh"] as ArrayMesh, mat, node_name)
	return true


## Vértices soldados: los duplicados de las costuras UV comparten índice.
func _welded() -> PackedInt32Array:
	if _weld.size() == map.vcount:
		return _weld
	var w := PackedInt32Array()
	w.resize(map.vcount)
	var seen := {}
	for i in map.vcount:
		var key := Vector3i((map.verts[i] * 20000.0).round())
		if not seen.has(key):
			seen[key] = i
		w[i] = seen[key]
	_weld = w
	return w


## Superficie de la tela (posición y normal por vértice soldado). Parte del cuerpo separado
## por la capa, añade holgura en mangas, tronco y perneras, y alisa varias veces: la tela
## salta entre los relieves (escote, ombligo, glúteos, axila) en vez de calcarlos como
## pintura. Nunca queda a menos separación de la piel que la de su capa. Se calcula una
## vez por pieza y personaje.
func _drape(pc: Dictionary, data: Dictionary) -> void:
	if data.has("dpos"):
		return
	var sdf: PackedFloat32Array = data["sdf"]
	var part: Dictionary = pc["part"]
	var off: float = pc["offset"]
	var fabric: int = part.get("fabric", 0)
	var ez: Array = part.get("ease", [0.0, 0.0, 0.0])
	var ease_body: float = ez[0]
	var ease_arm: float = ez[1]
	var ease_leg: float = ez[2]
	var crease: float = part.get("crease", 0.0)
	var layer := String(part["layer"])
	var steps := 1 if layer == "underwear" else (3 if layer == "swim" or layer == "tight" else 9)
	var max_gap := 0.004 if steps == 1 else (0.008 if steps == 3 else 0.036)
	var weld := _welded()
	var idx := map.indices
	var vs := map.verts
	var ns := map.normals
	var tris := PackedInt32Array()
	var used := PackedInt32Array()
	var mark := PackedByteArray()
	mark.resize(map.vcount)
	for t in idx.size() / 3:
		var a := idx[t * 3]
		var b := idx[t * 3 + 1]
		var c := idx[t * 3 + 2]
		if maxf(sdf[a], maxf(sdf[b], sdf[c])) <= INCLUDE_MARGIN:
			continue
		for v: int in [weld[a], weld[b], weld[c]]:
			tris.append(v)
			if mark[v] == 0:
				mark[v] = 1
				used.append(v)
	var noise := FastNoiseLite.new()
	noise.seed = hash(String(pc["id"])) & 0xffff
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 1.0
	noise.fractal_octaves = 2
	var pos := vs.duplicate()
	var nor := ns.duplicate()
	var low := PackedFloat32Array()  # separación mínima de cada vértice
	low.resize(map.vcount)
	var knee: Vector3 = map._knees.get("l", Vector3(map.hip_x, -0.85, 0.0))
	for v in used:
		# Junto al borde la prenda vuelve a ceñirse: el dobladillo apoya en la piel.
		var inner := smoothstep(0.025, 0.19, sdf[v])
		var e := 0.0
		match map.part[v]:
			1:
				e = ease_arm * smoothstep(0.02, 0.2, map.ta[v])
			2:
				e = maxf(ease_leg * smoothstep(0.12, 0.42, map.tl[v]), ease_body * smoothstep(0.3, 0.0, map.tl[v]))
			_:
				e = ease_body * smoothstep(map.bust.y + 0.02, map.bust.y - 0.2, map.pu[v])
		e *= lerpf(0.3, 1.0, inner)
		if crease > 0.0:
			# Arrugas con volumen: caen en vertical en el tronco y se cruzan en codo y rodilla.
			var q := Vector3(map.px[v] * 7.0, map.pu[v] * 2.6, map.pz[v] * 7.0)
			var joint := 0.0
			if map.part[v] == 2:
				joint = exp(-pow((map.pu[v] - knee.y) / 0.13, 2.0))
			elif map.part[v] == 1:
				joint = exp(-pow((map.ta[v] - 0.5) / 0.14, 2.0))
			var wr := noise.get_noise_3dv(q)
			if joint > 0.05:
				wr = lerpf(wr, noise.get_noise_3d(map.px[v] * 5.0, map.pu[v] * 9.0, map.pz[v] * 5.0), joint)
			e += crease * (wr + 0.35) * inner
		if map.female and map.part[v] == 0:
			# Copa forrada: la tela redondea el busto en vez de marcar la piel.
			var bd := Vector3(absf(map.px[v]) - map.bust.x, map.pu[v] - map.bust.y, map.pz[v] - map.bust.z).length()
			e += 0.0055 * exp(-pow(bd / 0.085, 2.0)) * (1.0 - 0.95 * exp(-pow(bd / 0.032, 2.0)))
		low[v] = off + maxf(e, 0.0)
		pos[v] = vs[v] + ns[v] * low[v]
	# Caída recta de perneras sueltas (joggers, vaqueros, pijama): evita el efecto "pintado/malla"
	# sobre rodillas y gemelos y añade pliegues de acumulación en el tobillo.
	var straight_leg := ease_leg >= 0.010 and fabric != Wardrobe.FABRIC["lycra"]
	# Corte recto (jogger urbano): la pernera conserva el diámetro del muslo hasta el bajo.
	var straight_cut: bool = part.get("straight", false)
	if straight_leg:
		var hip_l: Vector3 = map._hips.get("l", Vector3(map.hip_x, 0.0, 0.0))
		var ank_l: Vector3 = map._ankles.get("l", Vector3(map.hip_x, -1.6, 0.0))
		var leg_col := PackedFloat32Array()
		var leg_cnt := PackedInt32Array()
		const NB := 12
		leg_col.resize(2 * NB)
		leg_cnt.resize(2 * NB)
		for v in used:
			if map.part[v] != 2:
				continue
			var side_i := 0 if map.px[v] >= 0.0 else 1
			var kn_t := clampf((hip_l.y - map.pu[v]) / maxf(hip_l.y - knee.y, 0.05), 0.0, 1.0)
			var an_t := clampf((knee.y - map.pu[v]) / maxf(knee.y - ank_l.y, 0.05), 0.0, 1.0)
			var cx := lerpf(lerpf(hip_l.x, knee.x, kn_t), ank_l.x, an_t) * (1.0 if side_i == 0 else -1.0)
			var cz := lerpf(lerpf(hip_l.z, knee.z, kn_t), ank_l.z, an_t)
			var r_xz := Vector2(map.px[v] - cx, map.pz[v] - cz).length() * map.scale
			var bi := clampi(int(map.tl[v] * NB), 0, NB - 1)
			var slot := side_i * NB + bi
			leg_col[slot] = maxf(leg_col[slot], r_xz)
			leg_cnt[slot] += 1
		# Propagar envolvente suave y cónica desde el muslo hacia abajo (pantalón recto real, sin efecto globo).
		var keep_k := 0.42 if fabric == Wardrobe.FABRIC["knit"] else 0.25
		var lift_cap := 0.018 if fabric == Wardrobe.FABRIC["knit"] else (0.014 if ease_leg >= 0.015 else 0.008)
		for side_i in 2:
			var r_max := 0.0
			for bi in range(1, NB):
				var slot := side_i * NB + bi
				r_max = maxf(r_max * 0.875, leg_col[slot])
				leg_col[slot] = lerpf(leg_col[slot], r_max, keep_k) if leg_cnt[slot] > 0 else r_max
		var thigh_r := PackedFloat32Array([0.0, 0.0])
		for side_i in 2:
			for bi in [3, 4]:
				thigh_r[side_i] = maxf(thigh_r[side_i], leg_col[side_i * NB + bi])
		for v in used:
			if map.part[v] != 2:
				continue
			var tl := map.tl[v]
			if tl < 0.12:
				continue
			var side_i := 0 if map.px[v] >= 0.0 else 1
			var kn_t := clampf((hip_l.y - map.pu[v]) / maxf(hip_l.y - knee.y, 0.05), 0.0, 1.0)
			var an_t := clampf((knee.y - map.pu[v]) / maxf(knee.y - ank_l.y, 0.05), 0.0, 1.0)
			var cx := lerpf(lerpf(hip_l.x, knee.x, kn_t), ank_l.x, an_t) * (1.0 if side_i == 0 else -1.0)
			var cz := lerpf(lerpf(hip_l.z, knee.z, kn_t), ank_l.z, an_t)
			var r_xz := Vector2(map.px[v] - cx, map.pz[v] - cz).length() * map.scale
			var bi := clampi(int(tl * NB), 0, NB - 1)
			var target_r := leg_col[side_i * NB + bi]
			# Acumulación sutil en el tobillo (4 pliegues suaves tipo jogger/cargo).
			var stack := 0.0
			if tl > 0.72:
				var st_k := smoothstep(0.72, 0.88, tl) * smoothstep(1.0, 0.94, tl)
				stack = (0.0038 if fabric == Wardrobe.FABRIC["knit"] else 0.0022) * st_k * (0.5 + 0.5 * sin(tl * 40.0 + float(side_i) * 1.1))
			var lift := minf(maxf((target_r - r_xz) * 0.44, 0.0) + stack, lift_cap)
			if straight_cut:
				# Perfil continuo (sin escalones por tramo), algo más estrecho hacia el bajo.
				var tube_r := thigh_r[side_i] * lerpf(1.0, 0.7, smoothstep(0.1, 0.75, tl))
				lift = minf(maxf(tube_r - r_xz, 0.0) * smoothstep(0.12, 0.5, tl) + stack * 0.5, 0.045)
			# Los joggers ajustan en el tobillo; vaqueros y pijama caen algo más rectos.
			var inner_w := smoothstep(0.02, 0.14, sdf[v])
			if fabric != Wardrobe.FABRIC["knit"] and tl > 0.75:
				inner_w = maxf(inner_w, 0.55)
			if straight_cut:
				inner_w = maxf(inner_w, smoothstep(0.3, 0.6, tl))
			low[v] += lift * inner_w
			pos[v] = vs[v] + ns[v] * low[v]
	var sum := PackedVector3Array()
	sum.resize(map.vcount)
	var cnt := PackedInt32Array()
	cnt.resize(map.vcount)
	for step in steps:
		sum.fill(Vector3.ZERO)
		cnt.fill(0)
		for t in tris.size() / 3:
			var a := tris[t * 3]
			var b := tris[t * 3 + 1]
			var c := tris[t * 3 + 2]
			var pa := pos[a]
			var pb := pos[b]
			var pc3 := pos[c]
			sum[a] += pb + pc3
			sum[b] += pa + pc3
			sum[c] += pa + pb
			cnt[a] += 2
			cnt[b] += 2
			cnt[c] += 2
		for v in used:
			if cnt[v] == 0:
				continue
			var k := 0.85 * smoothstep(0.01, 0.1, sdf[v])
			var q := pos[v].lerp(sum[v] / float(cnt[v]), k)
			var h := (q - vs[v]).dot(ns[v])
			# Suelo: la separación de la capa. Techo: nunca un globo. Solo se mueve a lo largo
			# de la normal: un desplazamiento lateral torcería rayas y costillas.
			pos[v] = vs[v] + ns[v] * clampf(h, low[v], low[v] + max_gap)
	# Normales de la tela ya drapeada (no las de la piel): los pliegues y los huecos salvados
	# se iluminan de verdad. En el borde manda la piel, donde faltan triángulos vecinos.
	sum.fill(Vector3.ZERO)
	for t in tris.size() / 3:
		var a := tris[t * 3]
		var b := tris[t * 3 + 1]
		var c := tris[t * 3 + 2]
		var fn := (pos[c] - pos[a]).cross(pos[b] - pos[a])
		sum[a] += fn
		sum[b] += fn
		sum[c] += fn
	for v in used:
		var n := sum[v]
		if n.length_squared() < 1e-18:
			continue
		n = n.normalized()
		if n.dot(ns[v]) < 0.0:
			n = -n
		nor[v] = ns[v].lerp(n, smoothstep(-0.02, 0.03, sdf[v]) * 0.9).normalized()
	if fabric != Wardrobe.FABRIC["lace"]:
		_smooth_normals(nor, tris, used, 2 if steps < 7 else 3)
	data["dpos"] = pos
	data["dnor"] = nor
	data["arm"] = _arm_blend(tris, used) if ease_arm > 0.0 or fabric == Wardrobe.FABRIC["mesh"] else PackedFloat32Array()


## Pertenencia al brazo difuminada (0 tronco, 1 manga, 0,5 en la sisa): el shader funde ahí
## el estampado del tronco con el de la manga y dibuja la costura como una curva suave en
## vez de seguir el zigzag de los triángulos.
func _arm_blend(tris: PackedInt32Array, used: PackedInt32Array) -> PackedFloat32Array:
	var w := PackedFloat32Array()
	w.resize(map.vcount)
	for v in used:
		w[v] = 1.0 if map.part[v] == 1 else 0.0
	var ring := PackedInt32Array()
	for t in tris.size() / 3:
		var a := tris[t * 3]
		if map.pu[a] > 0.4 and absf(map.px[a]) > map.shoulder.x * 0.45 and (map.part[a] != 1 or map.ta[a] < 0.35):
			ring.append(t)
	var acc := PackedFloat32Array()
	acc.resize(map.vcount)
	var cnt := PackedInt32Array()
	cnt.resize(map.vcount)
	for step in 4:
		acc.fill(0.0)
		cnt.fill(0)
		for t in ring:
			var a := tris[t * 3]
			var b := tris[t * 3 + 1]
			var c := tris[t * 3 + 2]
			var s := w[a] + w[b] + w[c]
			acc[a] += s
			acc[b] += s
			acc[c] += s
			cnt[a] += 3
			cnt[b] += 3
			cnt[c] += 3
		for v in used:
			if cnt[v] > 6:
				w[v] = acc[v] / cnt[v]
	return w


func _smooth_normals(nor: PackedVector3Array, tris: PackedInt32Array, used: PackedInt32Array, steps: int) -> void:
	for step in steps:
		var acc := nor.duplicate()
		for t in tris.size() / 3:
			var a := tris[t * 3]
			var b := tris[t * 3 + 1]
			var c := tris[t * 3 + 2]
			var s := (nor[a] + nor[b] + nor[c]) * 0.34
			acc[a] += s
			acc[b] += s
			acc[c] += s
		for v in used:
			if acc[v].length_squared() > 1e-12:
				nor[v] = acc[v].normalized()


# --- Dobladillos con volumen ----------------------------------------------------------

## Añade a la malla de la pieza un cordón 3D a lo largo de cada borde visible: sube desde la
## tela, redondea el canto y baja hasta tocar la piel (no queda rendija al mirar de lado).
## El borde es la curva sdf = 0 que recorta el shader, extraída triángulo a triángulo,
## encadenada y remuestreada a paso fijo, así que tapa también los dientes del recorte.
func _add_hems(pc: Dictionary, hidden: PackedByteArray, buf: Dictionary) -> void:
	var part: Dictionary = pc["part"]
	var fabric: int = part.get("fabric", 0)
	var spec: Array = HEM[part["layer"]]
	var lift: float = spec[0]
	var rout: float = spec[1]
	var win: float = spec[2]
	if fabric == Wardrobe.FABRIC["mesh"]:
		lift *= 0.5
		rout *= 0.6
	var lace: bool = int((pc["item"] as Dictionary).get("trim", 0)) == 2 and not lite
	var prims: Dictionary = pc["data"]["prims"]
	var sheer: PackedFloat32Array = pc["data"]["sheer"]
	var step := HEM_STEP_LITE if lite else HEM_STEP
	for loop: Dictionary in _border_loops(pc["data"], hidden):
		var ring := _resample(loop, step)
		var n: int = ring["n"]
		if n < 4:
			continue
		_hem_loops_built += 1
		var closed: bool = ring["closed"]
		var skin: PackedVector3Array = ring["skin"]
		var cloth: PackedVector3Array = ring["cloth"]
		var nor: PackedVector3Array = ring["nor"]
		var out: PackedVector3Array = ring["out"]
		var q: PackedVector3Array = ring["q"]
		var infl: Array = ring["infl"]
		var mean_u := 0.0
		for p in q:
			mean_u += p.y / n
		# Cuello de camisa, polo o sudadera: el mismo cordón, más alto y ancho.
		var neck: float = part.get("collar", 1.0) if mean_u > 0.8 else 1.0
		var lift_k := lift * neck
		var rout_k := rout * lerpf(1.0, neck, 0.6)
		var win_k := win * neck
		var rows := 4 if lite else 6
		var base := (buf["pos"] as PackedVector3Array).size()
		for j in n:
			var nn := nor[j]
			var o := out[j]
			var h := maxf((cloth[j] - skin[j]).dot(nn), 0.001)
			var s := cloth[j] - nn * h
			var top := h + lift_k
			var sh: float = 1.0 if sheer[ring["vert"][j]] > 0.5 else 0.0
			# Sección del cordón: (vuelo, altura, normal) de la tela a la piel.
			var sec: Array[Vector4]
			if lite:
				sec = [Vector4(-win_k, h - 0.0008, 0.0, 1.0), Vector4(-win_k * 0.2, top, 0.15, 1.0),
					Vector4(rout_k, top * 0.55, 1.0, 0.1), Vector4(rout_k * 0.4, -0.0015, 0.6, -0.8)]
			else:
				sec = [Vector4(-win_k, h - 0.0008, -0.25, 1.0), Vector4(-win_k * 0.6, h + lift_k * 0.75, -0.3, 1.0),
					Vector4(-win_k * 0.08, top, 0.1, 1.0), Vector4(rout_k * 0.76, top * 0.84, 0.75, 0.7),
					Vector4(rout_k, top * 0.45, 1.0, -0.05), Vector4(rout_k * 0.45, -0.0015, 0.6, -0.8)]
			var pk := _pack(infl[j], buf["per"])
			for r in rows:
				var c := sec[r]
				_vert(buf, s + o * c.x + nn * c.y, (o * c.z + nn * c.w).normalized(), pk,
					Color(0.05, sh, ZONE_RIM, float(r) / (rows - 1)), q[j], map.part[ring["vert"][j]])
		_strip(buf, base, n, rows, closed)
		if lace:
			_add_lace(buf, ring, prims)


## Puntilla de encaje cosida bajo el cordón y apoyada en la piel; se estrecha hasta
## desaparecer en los tirantes (solo adorna escotes, copas y cinturillas).
func _add_lace(buf: Dictionary, ring: Dictionary, prims: Dictionary) -> void:
	var n: int = ring["n"]
	var closed: bool = ring["closed"]
	var q: PackedVector3Array = ring["q"]
	var skin: PackedVector3Array = ring["skin"]
	var nor: PackedVector3Array = ring["nor"]
	var out: PackedVector3Array = ring["out"]
	var infl: Array = ring["infl"]
	var length: float = ring["length"]
	var waves := maxf(roundf(length / LACE_PITCH), 1.0)
	var base := (buf["pos"] as PackedVector3Array).size()
	var count := n + 1 if closed else n
	for k in count:
		var j := k % n
		var w := LACE_W * smoothstep(-0.012, -0.05, GarmentShape.caps_sdf(prims, q[j]))
		var along := waves * float(k) / maxf(count - 1, 1)
		var pk := _pack(infl[j], buf["per"])
		for r in 3:
			var f := r * 0.5
			var p := skin[j] + out[j] * (w * f) + nor[j] * lerpf(0.0026, 0.0014, f)
			_vert(buf, p, (nor[j] + out[j] * 0.15 * f).normalized(), pk, Color(0.05, along, ZONE_LACE, f), q[j],
				map.part[ring["vert"][j]])
	_strip(buf, base, count, 3, false)


## Los per huesos con más peso, normalizados: [huesos, pesos].
func _pack(infl: Dictionary, per: int) -> Array:
	var keys: Array = infl.keys()
	if keys.size() > per:
		keys.sort_custom(func(a: int, b: int) -> bool: return infl[a] > infl[b])
		keys.resize(per)
	var bones := PackedInt32Array()
	var weights := PackedFloat32Array()
	bones.resize(per)
	weights.resize(per)
	var total := 0.0
	for k in keys.size():
		bones[k] = keys[k]
		weights[k] = infl[keys[k]]
		total += weights[k]
	for k in keys.size():
		weights[k] /= maxf(total, 1e-6)
	return [bones, weights]


## (Sin "as": convertir un array empaquetado hace una copia y el vértice se perdería.)
func _vert(buf: Dictionary, p: Vector3, n: Vector3, pk: Array, custom: Color, q: Vector3, part_id: float) -> void:
	buf["pos"].append(p)
	buf["nor"].append(n)
	buf["bones"].append_array(pk[0])
	buf["weights"].append_array(pk[1])
	buf["c0"].append_array(PackedFloat32Array([custom.r, custom.g, custom.b, custom.a]))
	buf["c1"].append_array(PackedFloat32Array([q.x, q.y, q.z, part_id]))


## Cose n secciones de rows vértices; cada triángulo se orienta con sus normales (cara
## frontal en sentido horario, como el resto de mallas de Godot).
func _strip(buf: Dictionary, base: int, n: int, rows: int, closed: bool) -> void:
	var pos: PackedVector3Array = buf["pos"]
	var nor: PackedVector3Array = buf["nor"]
	var idx := PackedInt32Array()
	for j in (n if closed else n - 1):
		var a0 := base + j * rows
		var b0 := base + ((j + 1) % n) * rows
		for r in rows - 1:
			var a := a0 + r
			var b := b0 + r
			var flip := (pos[b] - pos[a]).cross(pos[a + 1] - pos[a]).dot(nor[a] + nor[b] + nor[a + 1] + nor[b + 1]) > 0.0
			if flip:
				idx.append_array(PackedInt32Array([a, a + 1, b, b, a + 1, b + 1]))
			else:
				idx.append_array(PackedInt32Array([a, b, a + 1, b, b + 1, a + 1]))
	buf["idx"].append_array(idx)


## Curvas sdf = 0 de la pieza sobre los triángulos visibles. Los triángulos cercanos a un
## tirante o copa se subdividen (los tirantes miden menos de dos triángulos de ancho).
func _border_loops(data: Dictionary, hidden: PackedByteArray) -> Array[Dictionary]:
	var sdf: PackedFloat32Array = data["sdf"]
	var pr: Dictionary = data["prims"]
	var has_prims := not (pr["tris"] as Array).is_empty() or not (pr["caps"] as Array).is_empty()
	var weld := _welded()
	var idx := map.indices
	# Punto = arista soldada (a, b) y fracción; los puntos medios llevan id >= vcount.
	var mids := {}  # Vector2i(a, b) -> id
	var mid_a := PackedInt32Array()
	var mid_b := PackedInt32Array()
	var mid_s := PackedFloat32Array()
	var cross := {}  # Vector2i(id, id) -> índice de cruce
	var ca := PackedInt32Array()
	var cb := PackedInt32Array()
	var ct := PackedFloat32Array()
	var n0 := PackedInt32Array()
	var n1 := PackedInt32Array()
	var near := 0.04 if has_prims else 0.0
	for t in idx.size() / 3:
		if hidden[t] != 0:
			continue
		var i := idx[t * 3]
		var j := idx[t * 3 + 1]
		var k := idx[t * 3 + 2]
		var si := sdf[i]
		var sj := sdf[j]
		var sk := sdf[k]
		var hi := maxf(si, maxf(sj, sk))
		var lo := minf(si, minf(sj, sk))
		if hi <= -near or lo > near or (not has_prims and (hi <= 0.0 or lo > 0.0)):
			continue
		var corners := PackedInt32Array([weld[i], weld[j], weld[k]])
		var faces: Array[PackedInt32Array] = [corners]
		if has_prims:
			var m := PackedInt32Array()
			for e in 3:
				var a := mini(corners[e], corners[(e + 1) % 3])
				var b := maxi(corners[e], corners[(e + 1) % 3])
				var key := Vector2i(a, b)
				if not mids.has(key):
					mids[key] = map.vcount + mid_a.size()
					mid_a.append(a)
					mid_b.append(b)
					var q := Vector3(map.px[a] + map.px[b], map.pu[a] + map.pu[b], map.pz[a] + map.pz[b]) * 0.5
					mid_s.append(maxf((clampf(sdf[a], -0.1, 0.1) + clampf(sdf[b], -0.1, 0.1)) * 0.5, GarmentShape.prim_sdf(pr, q)))
				m.append(int(mids[key]))
			faces = [PackedInt32Array([corners[0], m[0], m[2]]), PackedInt32Array([m[0], corners[1], m[1]]),
				PackedInt32Array([m[2], m[1], corners[2]]), m]
		for f in faces:
			var hits := PackedInt32Array()
			for e in 3:
				var a := mini(f[e], f[(e + 1) % 3])
				var b := maxi(f[e], f[(e + 1) % 3])
				var sa := clampf(sdf[a], -0.1, 0.1) if a < map.vcount else mid_s[a - map.vcount]
				var sb := clampf(sdf[b], -0.1, 0.1) if b < map.vcount else mid_s[b - map.vcount]
				if (sa > 0.0) == (sb > 0.0):
					if e == 1 and hits.is_empty():
						break  # tres vértices del mismo lado: no pasa el borde
					continue
				var key := Vector2i(a, b)
				if not cross.has(key):
					cross[key] = ca.size()
					ca.append(a)
					cb.append(b)
					# Cerca de un vértice el cruce se aparta un poco: sin segmentos nulos.
					ct.append(clampf(sa / (sa - sb), 0.04, 0.96))
					n0.append(-1)
					n1.append(-1)
				hits.append(int(cross[key]))
			if hits.size() == 2:
				for h in 2:
					var u := hits[h]
					if n0[u] < 0:
						n0[u] = hits[1 - h]
					elif n1[u] < 0:
						n1[u] = hits[1 - h]
	# Encadena los cruces: primero las líneas abiertas (acaban bajo otra prenda), luego los anillos.
	var loops: Array[Dictionary] = []
	var seen := PackedByteArray()
	seen.resize(ca.size())
	for closed: bool in [false, true]:
		for start in ca.size():
			if seen[start] != 0 or (not closed and n0[start] >= 0 and n1[start] >= 0):
				continue
			var line := PackedInt32Array()
			var cur := start
			var prev := -1
			while cur >= 0 and seen[cur] == 0:
				seen[cur] = 1
				line.append(cur)
				var nx := n0[cur] if n0[cur] != prev and n0[cur] >= 0 else n1[cur]
				if nx == prev:
					nx = -1
				prev = cur
				cur = nx
			if line.size() >= 3:
				loops.append(_loop_points(data, line, closed, ca, cb, ct, mid_a, mid_b, mid_s))
	return loops


## Posiciones, normales, dirección hacia fuera de la tela y pesos de los cruces de una línea.
func _loop_points(data: Dictionary, line: PackedInt32Array, closed: bool, ca: PackedInt32Array, cb: PackedInt32Array,
		ct: PackedFloat32Array, mid_a: PackedInt32Array, mid_b: PackedInt32Array, mid_s: PackedFloat32Array) -> Dictionary:
	var sdf: PackedFloat32Array = data["sdf"]
	var dpos: PackedVector3Array = data["dpos"]
	var dnor: PackedVector3Array = data["dnor"]
	var src_bones: PackedInt32Array = map.arrays[Mesh.ARRAY_BONES]
	var src_w: PackedFloat32Array = map.arrays[Mesh.ARRAY_WEIGHTS]
	var per := src_bones.size() / maxi(map.vcount, 1)
	var skin := PackedVector3Array()
	var cloth := PackedVector3Array()
	var nor := PackedVector3Array()
	var q := PackedVector3Array()
	var out := PackedVector3Array()
	var vert := PackedInt32Array()
	var infl: Array[Dictionary] = []
	for c in line:
		var ends := PackedInt32Array([ca[c], cb[c]])
		var ws := PackedFloat32Array([1.0 - ct[c], ct[c]])
		var ps := Vector3.ZERO
		var pd := Vector3.ZERO
		var nn := Vector3.ZERO
		var pq := Vector3.ZERO
		var bw := {}
		var best := 0
		var best_w := -1.0
		var tip: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
		for e in 2:
			var id := ends[e]
			var src := PackedInt32Array([id]) if id < map.vcount else PackedInt32Array([mid_a[id - map.vcount], mid_b[id - map.vcount]])
			var w := ws[e] / src.size()
			for v in src:
				ps += map.verts[v] * w
				pd += dpos[v] * w
				nn += dnor[v] * w
				pq += Vector3(map.px[v], map.pu[v], map.pz[v]) * w
				tip[e] += map.verts[v] / float(src.size())
				for k in per:
					var sw := src_w[v * per + k]
					if sw > 0.0:
						var bone := src_bones[v * per + k]
						bw[bone] = float(bw.get(bone, 0.0)) + sw * w
				if w > best_w:
					best_w = w
					best = v
		# De dentro de la tela hacia fuera (el extremo con distancia negativa).
		var inside_a := (sdf[ends[0]] if ends[0] < map.vcount else mid_s[ends[0] - map.vcount]) > 0.0
		skin.append(ps)
		cloth.append(pd)
		nor.append(nn.normalized())
		q.append(pq)
		out.append((tip[1] - tip[0]) if inside_a else (tip[0] - tip[1]))
		vert.append(best)
		infl.append(bw)
	return {"skin": skin, "cloth": cloth, "nor": nor, "q": q, "out": out, "vert": vert, "infl": infl, "closed": closed}


## Remuestrea una línea a paso fijo, la suaviza y calcula la dirección hacia fuera exacta
## (perpendicular a la línea y a la normal).
func _resample(loop: Dictionary, step: float) -> Dictionary:
	var skin: PackedVector3Array = loop["skin"]
	var cloth: PackedVector3Array = loop["cloth"]
	var nor: PackedVector3Array = loop["nor"]
	var q: PackedVector3Array = loop["q"]
	var out: PackedVector3Array = loop["out"]
	var vert: PackedInt32Array = loop["vert"]
	var infl: Array = loop["infl"]
	var closed: bool = loop["closed"]
	var m := skin.size()
	var acc := PackedFloat32Array([0.0])
	for k in range(1, m + 1 if closed else m):
		acc.append(acc[k - 1] + skin[k % m].distance_to(skin[k - 1]))
	var total := acc[acc.size() - 1]
	var cells := int(roundf(total / step))
	# Restos diminutos de recorte: no merecen cordón.
	if cells < 4:
		return {"n": 0}
	var n := cells if closed else cells + 1
	var r_skin := PackedVector3Array()
	var r_cloth := PackedVector3Array()
	var r_nor := PackedVector3Array()
	var r_q := PackedVector3Array()
	var r_out := PackedVector3Array()
	var r_vert := PackedInt32Array()
	var r_infl: Array[Dictionary] = []
	var j := 0
	for k in n:
		var goal := total * k / cells
		while j < acc.size() - 2 and acc[j + 1] < goal:
			j += 1
		var f := clampf((goal - acc[j]) / maxf(acc[j + 1] - acc[j], 1e-7), 0.0, 1.0)
		var b := (j + 1) % m
		r_skin.append(skin[j].lerp(skin[b], f))
		r_cloth.append(cloth[j].lerp(cloth[b], f))
		r_nor.append(nor[j].lerp(nor[b], f))
		r_q.append(q[j].lerp(q[b], f))
		r_out.append(out[j].normalized().lerp(out[b].normalized(), f))
		r_vert.append(vert[j] if f < 0.5 else vert[b])
		var bw := {}
		for bone: int in infl[j]:
			bw[bone] = float(infl[j][bone]) * (1.0 - f)
		for bone: int in infl[b]:
			bw[bone] = float(bw.get(bone, 0.0)) + float(infl[b][bone]) * f
		r_infl.append(bw)
	for arr: PackedVector3Array in [r_skin, r_cloth, r_nor, r_q, r_out]:
		for pass_i in 2:
			var src := arr.duplicate()
			for k in n:
				if not closed and (k == 0 or k == n - 1):
					continue
				arr[k] = (src[(k + n - 1) % n] + src[k] * 2.0 + src[(k + 1) % n]) * 0.25
	# El lado de fuera es el mismo en toda la línea: se decide por mayoría (en triángulos muy
	# alargados la dirección local es ambigua y el cordón se daba la vuelta a trozos).
	var side := 0.0
	var dirs := PackedVector3Array()
	for k in n:
		var a := (k + n - 1) % n if closed else maxi(k - 1, 0)
		var b := (k + 1) % n if closed else mini(k + 1, n - 1)
		r_nor[k] = r_nor[k].normalized()
		var o := (r_skin[b] - r_skin[a]).cross(r_nor[k])
		dirs.append(o)
		side += o.dot(r_out[k])
	for k in n:
		var o := dirs[k] * (1.0 if side >= 0.0 else -1.0)
		r_out[k] = o.normalized() if o.length_squared() > 1e-14 else Vector3.DOWN
	return {"n": n, "closed": closed, "skin": r_skin, "cloth": r_cloth, "nor": r_nor, "q": r_q, "out": r_out,
		"vert": r_vert, "infl": r_infl, "length": total}


func _add_skinned(mesh: ArrayMesh, mat: Material, node_name: String) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = mesh
	mi.material_override = mat
	mi.transform = body.transform
	parent.add_child(mi)
	mi.skin = body.skin
	mi.skeleton = mi.get_path_to(skeleton)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_nodes.append(mi)
	return mi


# --- Faldas y vestidos: tubo pesado a pelvis y muslos ---------------------------------

## Límites [arriba, bajo] de la falda en unidades del cuerpo.
func _tube_range(pc: Dictionary) -> Vector2:
	var part: Dictionary = pc["part"]
	var full: bool = String(pc["item"]["slot"]) == "full_body"
	return Vector2(float(part.get("top_u", map.waist_u - 0.02 if full else 0.2)), float(part.get("hem_u", -0.5)))


func _tube_material(mat: ShaderMaterial, pc: Dictionary) -> void:
	var lim := _tube_range(pc)
	mat.set_shader_parameter("tube", true)
	# El vuelo nace en la cadera (la cinturilla no se mueve) y crece hasta el bajo.
	mat.set_shader_parameter("drape_range", Vector2(minf(lim.x, 0.02), lim.y))
	_set_prims(mat, {"tris": [], "caps": []})


func _build_tube(pc: Dictionary) -> void:
	var key := "%s#tube|%s" % [pc["id"], lite]
	if _use_cached(key, pc, "Skirt_%s" % pc["id"]):
		return
	var part: Dictionary = pc["part"]
	var lim := _tube_range(pc)
	var top_u := lim.x
	var hem_u := lim.y
	var flare: float = part.get("flare", 0.15)
	var full: bool = String(pc["item"]["slot"]) == "full_body"
	var fabric: int = part.get("fabric", 0)
	# Pares siempre: hay un vértice en el centro de la espalda, donde el estampado hace espejo.
	var sectors := 36 if lite else 56
	var rings := 10 if lite else 14
	# Falda fruncida: anillos bastante juntos para que las ondas horizontales sean geometría.
	var ruche: Array = part.get("ruche", [])
	if not ruche.is_empty():
		rings = 20 if lite else 34
	var w := sectors + 1
	# Soporte radial del cuerpo (tronco y piernas) por altura y sector.
	var support: Array[PackedFloat32Array] = []
	for r in rings + 1:
		var row := PackedFloat32Array()
		row.resize(sectors)
		row.fill(0.05)
		support.append(row)
	var dirs := PackedVector2Array()
	for s in sectors:
		dirs.append(Vector2(sin(TAU * s / sectors), cos(TAU * s / sectors)))
	for i in map.vcount:
		if map.part[i] == 1:
			continue
		var u := map.pu[i]
		if u > top_u + 0.03 or u < hem_u - 0.03:
			continue
		var r := clampi(int(round((top_u - u) / maxf(top_u - hem_u, 0.01) * rings)), 0, rings)
		var row := support[r]
		var pt := Vector2(map.px[i], map.pz[i])
		for s in sectors:
			row[s] = maxf(row[s], pt.dot(dirs[s]))
	# Monótono hacia abajo + vuelo.
	for r in range(1, rings + 1):
		var prev := support[r - 1]
		var row := support[r]
		for s in sectors:
			row[s] = maxf(row[s], prev[s])
	# Contorno exacto del cuerpo en las alturas de cadera y cintura: arriba la falda sigue la
	# cintura (nace bajo el corpiño) y solo hacia abajo pasa a la envolvente redonda.
	var exact := _slice_radius(top_u, hem_u, rings, sectors)
	# Envolvente convexa suavizada alrededor (filtro circular 1-2-1 sobre el máximo con los
	# vecinos) sin quedar nunca por dentro del cuerpo: caída redonda sin facetas ni bultos.
	var radius: Array[PackedFloat32Array] = []
	for r in rings + 1:
		var row := support[r]
		var ex := exact[r]
		var loose := smoothstep(0.0, 0.4, float(r) / rings)
		var base := PackedFloat32Array()
		base.resize(sectors)
		for s in sectors:
			var env := maxf(row[s], maxf(row[(s + 1) % sectors], row[(s + sectors - 1) % sectors]) * 0.97)
			base[s] = maxf(lerpf(ex[s], env, loose), ex[s]) if ex[s] > 0.0 else env
		var sm := PackedFloat32Array()
		sm.resize(sectors)
		for s in sectors:
			var avg := (base[(s + sectors - 1) % sectors] + 2.0 * base[s] + base[(s + 1) % sectors]) * 0.25
			sm[s] = maxf(avg, ex[s])
		radius.append(sm)
	# Radio final de cada sección (normalizado): separación + campana + ondas de la tela.
	var mm := 0.001 / map.scale
	var off_top := 4.5 * mm if full else (float(Wardrobe.LAYERS["bottom"]) + 0.001) / map.scale
	var off_n := (float(Wardrobe.LAYERS["outer"]) + 0.004) / map.scale
	if not ruche.is_empty():
		off_n = (float(Wardrobe.LAYERS["top"]) + 0.005) / map.scale
	var wave := (9.0 if fabric == Wardrobe.FABRIC["satin"] else 7.5) * mm
	var rows: Array[Dictionary] = []  # {r: radios, u: altura, t, zone, v, edge}
	for r in rings + 1:
		var t := float(r) / rings
		# Campana suave: nace sin pendiente en la cadera, gana volumen a media altura y
		# abre menos de golpe en el bajo (antes t², casi un cono rígido).
		var bell := t * t * (1.6 - 0.6 * t)
		var rad := PackedFloat32Array()
		var us := PackedFloat32Array()
		var fold := PackedFloat32Array()
		for s in sectors:
			var ang := TAU * s / sectors
			var rr := radius[r][s] + lerpf(off_top, off_n, smoothstep(0.02, 0.3, t))
			rr += flare * bell * (0.7 + 0.3 * absf(dirs[s].y))
			# Ondas del vuelo: ocho pliegues irregulares que crecen hacia el bajo.
			var ripple := sin(ang * 8.0 + 0.9 * sin(ang * 3.0 + 0.7)) + 0.35 * sin(ang * 13.0 + 1.9)
			if ruche.is_empty():
				rr += wave * t * sqrt(t) * (ripple + 0.6)
			else:
				# Ceñida: en vez de vuelo, frunces horizontales recogidos en las costuras laterales.
				var side_k := absf(dirs[s].x)
				var ru := lerpf(top_u, hem_u, t) + 0.045 * (1.0 - side_k * side_k)
				var gather := sin(ru * 128.0 + 1.7 * sin(ang * 2.0 + ru * 17.0) + 1.1 * sin(ang * 5.0 + 0.6))
				rr += mm * float(ruche[0]) * (2.3 + 1.2 * side_k) * (gather + 1.0) * smoothstep(0.02, 0.14, t) * smoothstep(1.0, 0.94, t)
				ripple = gather * 0.55  # el shader sombrea el fondo de cada frunce
			rad.append(rr)
			fold.append(ripple * t)
			# El bajo sube y baja un poco con cada pliegue: no es un corte de tijera.
			us.append(lerpf(top_u, hem_u, t) + 5.0 * mm * t * t * t * ripple)
		var u_mid := lerpf(top_u, hem_u, t)
		rows.append({"r": rad, "u": us, "fold": fold, "t": t, "zone": 0.0, "v": 0.0, "edge": minf((top_u - u_mid) + 0.05, (u_mid - hem_u) + 0.06)})
	var strips: Array[Array] = []
	if not full:
		# Cinturilla con canto redondo que se mete hasta la piel.
		strips.append(_roll_rows(rows[0], [Vector2(-off_top / mm - 1.5, 1.0), Vector2(-off_top / mm * 0.5, 4.0), Vector2(1.0, 4.4),
			Vector2(2.8, 1.5), Vector2(2.0, -3.0), Vector2(0.0, -6.5)], mm))
	strips.append(rows)
	# Bajo vuelto: el canto rueda hacia fuera, baja y vuelve a entrar por dentro.
	var last := rows[rings]
	strips.append(_roll_rows(last, [Vector2(-0.6, 9.0), Vector2(2.2, 4.5), Vector2(3.6, 0.5), Vector2(3.0, -3.0), Vector2(0.4, -5.0),
		Vector2(-2.6, -3.0), Vector2(-3.4, 9.0)] if not lite else [Vector2(-0.6, 8.0), Vector2(3.4, 1.5), Vector2(0.4, -4.5), Vector2(-3.0, 8.0)], mm))
	if int((pc["item"] as Dictionary).get("trim", 0)) == 2:
		# Volante de encaje bajo el dobladillo.
		var lace := _roll_rows(last, [Vector2(-0.8, -1.0), Vector2(1.4, -10.0), Vector2(4.6, -21.0)], mm)
		for d: Dictionary in lace:
			d["zone"] = ZONE_LACE
		strips.append(lace)
	var top_infl: Array[Dictionary] = _waist_influences(top_u, dirs, radius[0])
	var b_pelvis := BodyMap.bind_index(body, skeleton, "pelvis")
	var b_tl := BodyMap.bind_index(body, skeleton, "thigh_l")
	var b_tr := BodyMap.bind_index(body, skeleton, "thigh_r")
	# Sin huesos de muslo válidos el tubo va entero a la pelvis (nunca al hueso 0).
	var thigh_k := 0.55 if b_tl >= 0 and b_tr >= 0 else 0.0
	var buf := {"pos": PackedVector3Array(), "nor": PackedVector3Array(), "bones": PackedInt32Array(),
		"weights": PackedFloat32Array(), "c0": PackedFloat32Array(), "c1": PackedFloat32Array(), "idx": PackedInt32Array(), "per": 4}
	var waves := roundf(last["r"][0] * TAU * map.scale / LACE_PITCH)
	for strip: Array in strips:
		var base := (buf["pos"] as PackedVector3Array).size()
		var nr := strip.size()
		var pts := PackedVector3Array()
		for d: Dictionary in strip:
			for s in w:
				var sc := s % sectors
				var rr: float = d["r"][sc]
				pts.append(Vector3(dirs[sc].x * rr, float(d["u"][sc]), dirs[sc].y * rr))
		for r in nr:
			var d: Dictionary = strip[r]
			var t: float = d["t"]
			var zone: float = d["zone"]
			for s in w:
				var sc := s % sectors
				var pt := pts[r * w + s]
				# Normales reales de la superficie (diferencias centrales en la rejilla, cerrando
				# el anillo): la luz sigue campana, ondas y canto. El avance de las filas (de
				# arriba abajo y del canto hacia dentro) da el sentido hacia fuera.
				var tan_s := pts[r * w + (sc + 1) % sectors] - pts[r * w + (sc + sectors - 1) % sectors]
				var tan_r := pts[mini(r + 1, nr - 1) * w + sc] - pts[maxi(r - 1, 0) * w + sc]
				var n := tan_r.cross(tan_s)
				n = n.normalized() if n.length_squared() > 1e-14 else Vector3(dirs[sc].x, 0.0, dirs[sc].y)
				var side := clampf(dirs[sc].x * 1.6, -1.0, 1.0)
				var wt := t * thigh_k
				var wl := wt * clampf(0.5 + side * 0.5, 0.0, 1.0)
				# La cintura acompaña al tronco (mismos pesos que la piel); el resto, a la pelvis.
				var k_top := 1.0 - smoothstep(0.0, 0.35, t)
				var infl := {}
				for bone: int in top_infl[sc]:
					infl[bone] = float(top_infl[sc][bone]) * k_top
				var parts := {maxi(b_pelvis, 0): 1.0 - wt}
				if thigh_k > 0.0:
					parts[b_tl] = wl
					parts[b_tr] = wt - wl
				for bone: int in parts:
					infl[bone] = float(infl.get(bone, 0.0)) + float(parts[bone]) * (1.0 - k_top)
				var custom := Color(float(d["edge"]), 0.0, zone, float(d["v"]) if zone > 0.0 else float(d["fold"][sc]))
				if zone == ZONE_LACE:
					custom = Color(0.05, waves * s / sectors, zone, float(r) / (nr - 1))
				_vert(buf, Vector3(pt.x * map.scale, map.hip_y + pt.y * map.scale, map.zc + pt.z * map.scale), n, _pack(infl, 4), custom,
					Vector3(pt.x, pt.y, pt.z), 0.0)
		var idx := PackedInt32Array()
		for r in nr - 1:
			for s in sectors:
				var a := base + r * w + s
				# Sentido horario visto desde fuera (al revés se veía el interior: la falda gris).
				idx.append_array(PackedInt32Array([a, a + 1, a + w, a + 1, a + w + 1, a + w]))
		buf["idx"].append_array(idx)
	_hem_loops_built += 1
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = buf["pos"]
	arr[Mesh.ARRAY_NORMAL] = buf["nor"]
	arr[Mesh.ARRAY_BONES] = buf["bones"]
	arr[Mesh.ARRAY_WEIGHTS] = buf["weights"]
	arr[Mesh.ARRAY_CUSTOM0] = buf["c0"]
	arr[Mesh.ARRAY_CUSTOM1] = buf["c1"]
	arr[Mesh.ARRAY_INDEX] = buf["idx"]
	var flags := (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT) \
			| (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT)
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, flags)
	var mat := _material(pc)
	_tube_material(mat, pc)
	_store_mesh(key, mesh, 1)
	_add_skinned(mesh, mat, "Skirt_%s" % pc["id"])


## Filas de un canto enrollado a partir de una fila de la falda: cada Vector2 es un
## desplazamiento (radio, altura) en milímetros.
func _roll_rows(src: Dictionary, prof: Array, mm: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for k in prof.size():
		var o: Vector2 = prof[k]
		var rad: PackedFloat32Array = (src["r"] as PackedFloat32Array).duplicate()
		var us: PackedFloat32Array = (src["u"] as PackedFloat32Array).duplicate()
		for s in rad.size():
			rad[s] += o.x * mm
			us[s] += o.y * mm
		out.append({"r": rad, "u": us, "t": src["t"], "zone": ZONE_RIM, "v": 0.65 * float(k) / maxi(prof.size() - 1, 1), "edge": 0.06})
	return out


## Radio exacto del contorno del cuerpo (0 si el sector no lo corta) en cada altura de la
## falda, cortando los triángulos de tronco y piernas con planos horizontales.
func _slice_radius(top_u: float, hem_u: float, rings: int, sectors: int) -> Array[PackedFloat32Array]:
	var out: Array[PackedFloat32Array] = []
	for r in rings + 1:
		var row := PackedFloat32Array()
		row.resize(sectors)
		out.append(row)
	var idx := map.indices
	var du := (top_u - hem_u) / rings
	for t in idx.size() / 3:
		var v := PackedInt32Array([idx[t * 3], idx[t * 3 + 1], idx[t * 3 + 2]])
		var lo := minf(map.pu[v[0]], minf(map.pu[v[1]], map.pu[v[2]]))
		var hi := maxf(map.pu[v[0]], maxf(map.pu[v[1]], map.pu[v[2]]))
		if hi < hem_u or lo > top_u or map.part[v[0]] == 1 or map.part[v[1]] == 1 or map.part[v[2]] == 1:
			continue
		for r in range(maxi(ceili((top_u - hi) / du), 0), mini(floori((top_u - lo) / du), rings) + 1):
			var u := top_u - du * r
			var pts := PackedVector2Array()
			for e in 3:
				var a := v[e]
				var b := v[(e + 1) % 3]
				if (map.pu[a] > u) == (map.pu[b] > u):
					continue
				var f := (u - map.pu[a]) / (map.pu[b] - map.pu[a])
				pts.append(Vector2(lerpf(map.px[a], map.px[b], f), lerpf(map.pz[a], map.pz[b], f)))
			if pts.size() < 2:
				continue
			var a0 := atan2(pts[0].x, pts[0].y)
			var d := wrapf(atan2(pts[1].x, pts[1].y) - a0, -PI, PI)
			var s0 := ceili(minf(a0, a0 + d) / TAU * sectors)
			var s1 := floori(maxf(a0, a0 + d) / TAU * sectors)
			for s in range(s0, s1 + 1):
				var ang := TAU * s / sectors
				var dir := Vector2(sin(ang), cos(ang))
				var seg := pts[1] - pts[0]
				var den := dir.cross(seg)
				if absf(den) < 1e-9:
					continue
				var rr := pts[0].cross(seg) / den
				var sc := posmod(s, sectors)
				out[r][sc] = maxf(out[r][sc], rr)
	return out


## Pesos de la piel más cercana a cada sector del borde superior de la falda.
func _waist_influences(top_u: float, dirs: PackedVector2Array, rad: PackedFloat32Array) -> Array[Dictionary]:
	var src_bones: PackedInt32Array = map.arrays[Mesh.ARRAY_BONES]
	var src_w: PackedFloat32Array = map.arrays[Mesh.ARRAY_WEIGHTS]
	var per := src_bones.size() / maxi(map.vcount, 1)
	var near := PackedInt32Array()
	for i in map.vcount:
		if map.part[i] == 0 and absf(map.pu[i] - top_u) < 0.05:
			near.append(i)
	var out: Array[Dictionary] = []
	for s in dirs.size():
		var goal := Vector3(dirs[s].x * rad[s], top_u, dirs[s].y * rad[s])
		var best := 1e9
		var bi := -1
		for i in near:
			var d := goal.distance_squared_to(Vector3(map.px[i], map.pu[i], map.pz[i]))
			if d < best:
				best = d
				bi = i
		var infl := {}
		if bi >= 0:
			for k in per:
				if src_w[bi * per + k] > 0.0:
					infl[src_bones[bi * per + k]] = src_w[bi * per + k]
		else:
			infl[maxi(BodyMap.bind_index(body, skeleton, "pelvis"), 0)] = 1.0
		out.append(infl)
	return out


# --- Accesorios rígidos ------------------------------------------------------------

func set_eyes(center: Vector3, half: float) -> void:
	_eyes_center = center
	_eyes_half = half


func _bone_attach(bone: String) -> BoneAttachment3D:
	var ba := BoneAttachment3D.new()
	ba.bone_name = bone
	skeleton.add_child(ba)
	_nodes.append(ba)
	return ba


## Punto en espacio de malla -> local del hueso en reposo.
func _to_bone(bone: String, p_mesh: Vector3) -> Vector3:
	var bi := skeleton.find_bone(bone)
	var mesh_to_skel := skeleton.global_transform.affine_inverse() * body.global_transform
	return skeleton.get_bone_global_rest(bi).affine_inverse() * (mesh_to_skel * p_mesh)


func _basis_to_bone(bone: String) -> Basis:
	var bi := skeleton.find_bone(bone)
	var mesh_to_skel := skeleton.global_transform.affine_inverse() * body.global_transform
	return (skeleton.get_bone_global_rest(bi).basis.inverse() * mesh_to_skel.basis).orthonormalized()


func _mat(c: Color, rough: float, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metal
	return m


func _add_accessory(kind: String, col: Array) -> void:
	if skeleton.find_bone("head") < 0:
		return
	var c1 := Color(str(col[0]))
	var c2 := Color(str(col[1] if col.size() > 1 else col[0]))
	match kind:
		"glasses":
			var ba := _bone_attach("head")
			var holder := Node3D.new()
			ba.add_child(holder)
			holder.position = _to_bone("head", _eyes_center + Vector3(0, 0, 0.018))
			holder.basis = _basis_to_bone("head")
			var frame := _mat(c1, 0.35)
			var lens := _mat(Color(c2.r, c2.g, c2.b, 0.25), 0.05)
			lens.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			lens.metallic_specular = 0.9
			for s in [-1.0, 1.0]:
				var ring := TorusMesh.new()
				ring.inner_radius = 0.019
				ring.outer_radius = 0.023
				ring.rings = 16
				ring.ring_segments = 6
				var mi := MeshInstance3D.new()
				mi.mesh = ring
				mi.material_override = frame
				mi.rotation = Vector3(PI / 2, 0, 0)
				mi.position = Vector3(s * _eyes_half, 0, 0)
				holder.add_child(mi)
				var disc := CylinderMesh.new()
				disc.top_radius = 0.02
				disc.bottom_radius = 0.02
				disc.height = 0.002
				disc.radial_segments = 16
				var li := MeshInstance3D.new()
				li.mesh = disc
				li.material_override = lens
				li.rotation = Vector3(PI / 2, 0, 0)
				li.position = Vector3(s * _eyes_half, 0, 0)
				li.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				holder.add_child(li)
				var arm := BoxMesh.new()
				arm.size = Vector3(0.004, 0.004, 0.1)
				var ai := MeshInstance3D.new()
				ai.mesh = arm
				ai.material_override = frame
				ai.position = Vector3(s * (_eyes_half + 0.03), 0.004, -0.05)
				ai.rotation = Vector3(0, s * 0.12, 0)
				holder.add_child(ai)
			var bridge := BoxMesh.new()
			bridge.size = Vector3(_eyes_half * 2.0 - 0.044, 0.004, 0.004)
			var bi := MeshInstance3D.new()
			bi.mesh = bridge
			bi.material_override = frame
			bi.position = Vector3(0, 0.006, 0)
			holder.add_child(bi)
		"necklace":
			var bone := "neck_01" if skeleton.find_bone("neck_01") >= 0 else "head"
			var ba := _bone_attach(bone)
			var neck_y := map.hip_y + (1.0 + 0.0) * map.scale
			var r := _neck_radius(neck_y - 0.03)
			var ring := TorusMesh.new()
			ring.inner_radius = r + 0.006
			ring.outer_radius = r + 0.011
			ring.rings = 32
			ring.ring_segments = 6
			var mi := MeshInstance3D.new()
			mi.mesh = ring
			mi.material_override = _mat(c1, 0.25, 0.9)
			ba.add_child(mi)
			mi.position = _to_bone(bone, Vector3(0, neck_y - 0.035, map.zc + 0.012))
			mi.basis = _basis_to_bone(bone) * Basis(Vector3.RIGHT, -0.35)
			var pend := SphereMesh.new()
			pend.radius = 0.009
			pend.height = 0.018
			var pi := MeshInstance3D.new()
			pi.mesh = pend
			pi.material_override = _mat(c2, 0.1, 0.3)
			ba.add_child(pi)
			pi.position = _to_bone(bone, Vector3(0, neck_y - 0.075, map.zc + r + 0.03))
		"beanie":
			var ba := _bone_attach("head")
			var top_y := map.hip_y + map.top_u * map.scale
			var cap := SphereMesh.new()
			cap.radius = 0.112
			cap.height = 0.15
			cap.is_hemisphere = true
			cap.radial_segments = 24
			cap.rings = 8
			var mi := MeshInstance3D.new()
			mi.mesh = cap
			var m := _mat(c1, 0.95)
			mi.material_override = m
			ba.add_child(mi)
			mi.position = _to_bone("head", Vector3(0, top_y - 0.085, _eyes_center.z - 0.085))
			mi.basis = _basis_to_bone("head") * Basis(Vector3.RIGHT, -0.18)
			var brim := TorusMesh.new()
			brim.inner_radius = 0.1
			brim.outer_radius = 0.125
			brim.rings = 24
			brim.ring_segments = 8
			var bi := MeshInstance3D.new()
			bi.mesh = brim
			bi.material_override = _mat(c2, 0.95)
			mi.add_child(bi)
			bi.position = Vector3(0, 0.008, 0)
			bi.scale = Vector3(1.0, 0.9, 1.0)


func _neck_radius(y: float) -> float:
	var r := 0.05
	for i in map.vcount:
		if map.part[i] == 0 and absf(map.verts[i].y - y) < 0.01:
			r = maxf(r, Vector2(map.verts[i].x, map.verts[i].z - map.zc).length())
	return minf(r, 0.075)


func has_beanie() -> bool:
	return "beanie" in _equipped
