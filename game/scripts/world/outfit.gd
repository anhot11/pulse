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

const CLOTH := preload("res://shaders/cloth.gdshader")
const CLOTH_LITE := preload("res://shaders/cloth_lite.gdshader")
const HIDE_MARGIN := 0.03
const INCLUDE_MARGIN := -0.04
const SHOE_CELL := 0.01
const SHOE_MARGIN := 0.004
const SHOE_DEEP := 0.022
const SHOE_MASK_DEPTH := -0.002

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
var _shoe_cache := {}  # malla MH del zapato -> profundidad bajo el zapato por vértice del cuerpo
var _shoe_depth := PackedFloat32Array()
var _shoe_bit := 0
var _eyes_center := Vector3.ZERO
var _eyes_half := 0.032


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
					# que ya no se dibuja): solo cuenta donde el perfil del zapato cubre el pie,
					# así el tobillo y la media se ven por encima del borde.
					_shoe_depth = _shoe_profile(mesh_name)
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
	for pc in pieces:
		if pc["tube"]:
			_build_tube(pc)
			built += 1
			continue
		var hidden := _hidden_mask(pc["offset"], pieces, mh_bits, tris, idx)
		if _build_shell(pc, hidden):
			built += 1
	_report = {"items": ids.duplicate(), "duplicate_slots": dup_slots, "body_tris_visible": visible_tris,
		"pieces": built, "mh_visible": _visible_mh(), "ok": dup_slots.is_empty() and _visible_mh().size() <= 2}


## Profundidad (m) de cada vértice de pierna/pie bajo la superficie del zapato (≤ 0 si
## está fuera). La malla del zapato se rasteriza en un mapa de alturas en planta.
func _shoe_profile(mesh_name: String) -> PackedFloat32Array:
	if _shoe_cache.has(mesh_name):
		return _shoe_cache[mesh_name]
	var depth := PackedFloat32Array()
	depth.resize(map.vcount)
	depth.fill(-1.0)
	var mi: MeshInstance3D = mh_meshes.get(mesh_name)
	if mi == null or mi.mesh == null:
		_shoe_cache[mesh_name] = depth
		return depth
	var xf := body.transform.affine_inverse() * mi.transform
	if mi.is_inside_tree() and body.is_inside_tree():
		xf = body.global_transform.affine_inverse() * mi.global_transform
	var top := {}
	for si in mi.mesh.get_surface_count():
		var arr := mi.mesh.surface_get_arrays(si)
		var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var ix: Variant = arr[Mesh.ARRAY_INDEX]
		var ids := ix as PackedInt32Array if ix != null else PackedInt32Array(range(vs.size()))
		for t in ids.size() / 3:
			var a := xf * vs[ids[t * 3]]
			var b := xf * vs[ids[t * 3 + 1]]
			var c := xf * vs[ids[t * 3 + 2]]
			var n := maxi(1, int(ceilf(maxf(a.distance_to(b), maxf(b.distance_to(c), c.distance_to(a))) / (SHOE_CELL * 0.7))))
			for i in n + 1:
				for j in n + 1 - i:
					var p := a + (b - a) * (float(i) / n) + (c - a) * (float(j) / n)
					var key := Vector2i(floori(p.x / SHOE_CELL), floori(p.z / SHOE_CELL))
					if p.y > float(top.get(key, -1e9)):
						top[key] = p.y
	var hidden := 0
	for i in map.vcount:
		if map.part[i] != 2:
			continue
		var v := map.verts[i]
		var key := Vector2i(floori(v.x / SHOE_CELL), floori(v.z / SHOE_CELL))
		var h := float(top.get(key, -1e9))
		if h > -1e8:
			depth[i] = h - v.y
			if depth[i] > SHOE_MARGIN:
				hidden += 1
	print("PULSE_SHOE %s celdas=%d vertices_ocultos=%d" % [mesh_name, top.size(), hidden])
	_shoe_cache[mesh_name] = depth
	return depth


## Para el autotest: vértices de pie o media visibles por debajo de la superficie del
## zapato (deberían ser 0).
func shoe_poke_count() -> int:
	if _shoe_depth.is_empty():
		return 0
	var n := 0
	var idx := map.indices
	for t in _hidden_body.size():
		if _hidden_body[t] != 0:
			continue
		for k in 3:
			var vi := idx[t * 3 + k]
			if _shoe_depth[vi] > SHOE_MARGIN + 0.002:
				n += 1
				if n <= 5:
					print("PULSE_POKE y=%.3f x=%.3f z=%.3f hundido=%.4f" % [map.verts[vi].y, map.verts[vi].x, map.verts[vi].z, _shoe_depth[vi]])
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


# --- Distancias ---------------------------------------------------------------------

func _shell_data(pc: Dictionary) -> Dictionary:
	var key := "%s#%d" % [pc["id"], pc["k"]]
	if _sdf_cache.has(key):
		return _sdf_cache[key]
	var part: Dictionary = pc["part"]
	var shape: Dictionary = (part["shape"] as Callable).call(map)
	var pr := GarmentShape.prims(shape, map)
	var has_prims := not (pr["tris"] as Array).is_empty() or not (pr["caps"] as Array).is_empty()
	var sdf := PackedFloat32Array()
	var sheer := PackedFloat32Array()
	sdf.resize(map.vcount)
	sheer.resize(map.vcount)
	for i in map.vcount:
		var d := GarmentShape.vertex_sdf(shape, map, i)
		if has_prims and map.part[i] == 0:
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
			# Dentro del zapato: el triángulo entero bajo su superficie, o uno de sus
			# vértices bien hundido (así el borde del tobillo no deja huecos a la vista).
			var off := maxf(offset, 0.0)
			var dmax := maxf(da, maxf(db, dc)) - off
			if minf(da, minf(db, dc)) - off > SHOE_MARGIN or dmax > SHOE_DEEP:
				hidden[t] = 1
				continue
			# Máscara MH del zapato, solo si el triángulo toca la superficie del zapato.
			if _shoe_bit != 0 and dmax > SHOE_MASK_DEPTH \
					and ((map.mask_bits[a] | map.mask_bits[b] | map.mask_bits[c]) & _shoe_bit) != 0:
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
	m.set_shader_parameter("color_a", Color(str(col[0])))
	m.set_shader_parameter("color_b", Color(str(col[1] if col.size() > 1 else col[0])))
	m.set_shader_parameter("fabric", int(part.get("fabric", 0)))
	m.set_shader_parameter("pattern", int(it.get("pattern", 0)))
	m.set_shader_parameter("trim_style", int(it.get("trim", 0)))
	m.set_shader_parameter("trim_w", float(it.get("trim_w", 0.0)))
	m.set_shader_parameter("sheer_opacity", float(part.get("sheer_opacity", 0.42)))
	var band: Variant = part.get("band", null)
	if band is Array:
		m.set_shader_parameter("band", Vector2(float(band[0]), float(band[1])))
	if bool(it.get("sleep", false)):
		_sleep_fabric(m, int(part.get("fabric", 0)))
	_materials.append(m)
	return m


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
	m.set_shader_parameter("fab_scale", 6.0 if kind == "cotton" else 4.5)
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


func _build_shell(pc: Dictionary, hidden: PackedByteArray) -> bool:
	var data: Dictionary = pc["data"]
	var sdf: PackedFloat32Array = data["sdf"]
	var sheer: PackedFloat32Array = data["sheer"]
	var off: float = pc["offset"]
	var idx := map.indices
	var remap := PackedInt32Array()
	remap.resize(map.vcount)
	remap.fill(-1)
	var out_idx := PackedInt32Array()
	var order := PackedInt32Array()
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
		var nn := map.normals[i]
		# Separación algo mayor en el pecho y glúteos (curvas donde la normal diverge).
		pos[j] = map.verts[i] + nn * off
		nor[j] = nn
		for k in per:
			bones[j * per + k] = src_bones[i * per + k]
			weights[j * per + k] = src_w[i * per + k]
		c0[j * 4] = clampf(sdf[i], -0.1, 0.1)
		c0[j * 4 + 1] = sheer[i]
		c1[j * 4] = map.px[i]
		c1[j * 4 + 1] = map.pu[i]
		c1[j * 4 + 2] = map.pz[i]
		c1[j * 4 + 3] = float(map.part[i])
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
	var mat := _material(pc)
	_set_prims(mat, data["prims"])
	_add_skinned(mesh, mat, "Cloth_%s_%d" % [pc["id"], pc["k"]])
	return true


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

func _build_tube(pc: Dictionary) -> void:
	var part: Dictionary = pc["part"]
	var hem_u: float = part.get("hem_u", -0.5)
	var flare: float = part.get("flare", 0.15)
	var top_u: float = part.get("top_u", map.waist_u - 0.02 if String(pc["item"]["slot"]) == "full_body" else 0.2)
	const SECTORS := 28
	const RINGS := 14
	# Soporte radial del cuerpo (tronco y piernas) por altura y sector.
	var support := []
	for r in RINGS + 1:
		var u := lerpf(top_u, hem_u, float(r) / RINGS)
		var row := PackedFloat32Array()
		row.resize(SECTORS)
		row.fill(0.05)
		support.append(row)
	for i in map.vcount:
		if map.part[i] == 1:
			continue
		var u := map.pu[i]
		if u > top_u + 0.03 or u < hem_u - 0.03:
			continue
		var r := clampi(int(round((top_u - u) / maxf(top_u - hem_u, 0.01) * RINGS)), 0, RINGS)
		var row: PackedFloat32Array = support[r]
		for s in SECTORS:
			var ang := TAU * s / SECTORS
			var d := map.px[i] * sin(ang) + map.pz[i] * cos(ang)
			if d > row[s]:
				row[s] = d
	# Monótono hacia abajo + vuelo.
	var off_n: float = (float(Wardrobe.LAYERS["outer"]) + 0.004) / map.scale
	for r in range(1, RINGS + 1):
		var prev: PackedFloat32Array = support[r - 1]
		var row: PackedFloat32Array = support[r]
		for s in SECTORS:
			row[s] = maxf(row[s], prev[s])
	# Envolvente convexa suavizada alrededor (filtro circular 1-2-1 sobre el máximo con los
	# vecinos) sin quedar nunca por dentro del cuerpo: caída redonda sin facetas ni bultos.
	var radius := []
	for r in RINGS + 1:
		var row: PackedFloat32Array = support[r]
		var base := PackedFloat32Array()
		base.resize(SECTORS)
		for s in SECTORS:
			base[s] = maxf(row[s], maxf(row[(s + 1) % SECTORS], row[(s + SECTORS - 1) % SECTORS]) * 0.97)
		var sm := PackedFloat32Array()
		sm.resize(SECTORS)
		for s in SECTORS:
			var avg: float = (base[(s + SECTORS - 1) % SECTORS] + 2.0 * base[s] + base[(s + 1) % SECTORS]) * 0.25
			sm[s] = maxf(avg, row[s])
		radius.append(sm)
	var b_pelvis := BodyMap.bind_index(body, skeleton, "pelvis")
	var b_tl := BodyMap.bind_index(body, skeleton, "thigh_l")
	var b_tr := BodyMap.bind_index(body, skeleton, "thigh_r")
	# Sin huesos de muslo válidos el tubo va entero a la pelvis (nunca al hueso 0).
	var thigh_k := 0.55 if b_tl >= 0 and b_tr >= 0 else 0.0
	var pos := PackedVector3Array()
	var nor := PackedVector3Array()
	var bones := PackedInt32Array()
	var weights := PackedFloat32Array()
	var c0 := PackedFloat32Array()
	var c1 := PackedFloat32Array()
	for r in RINGS + 1:
		var t := float(r) / RINGS
		var u := lerpf(top_u, hem_u, t)
		var row: PackedFloat32Array = radius[r]
		# Campana suave: nace sin pendiente en la cadera, gana volumen a media altura y
		# abre menos de golpe en el bajo (antes t², casi un cono rígido).
		var bell := t * t * (1.6 - 0.6 * t)
		for s in SECTORS + 1:
			var ang := TAU * (s % SECTORS) / SECTORS
			var dir := Vector2(sin(ang), cos(ang))
			var rr: float = row[s % SECTORS]
			rr += off_n + flare * bell * (0.7 + 0.3 * absf(dir.y))
			var nx := dir.x * rr
			var nz := dir.y * rr
			pos.append(Vector3(nx * map.scale, map.hip_y + u * map.scale, map.zc + nz * map.scale))
			nor.append(Vector3(dir.x, 0.0, dir.y))
			var side := clampf(dir.x * 1.6, -1.0, 1.0)
			var wt := t * thigh_k
			var wl := wt * clampf(0.5 + side * 0.5, 0.0, 1.0)
			var wr := wt - wl
			bones.append_array(PackedInt32Array([maxi(b_pelvis, 0), maxi(b_tl, 0), maxi(b_tr, 0), 0]))
			weights.append_array(PackedFloat32Array([1.0 - wt, wl, wr, 0.0]))
			var edge := minf((top_u - u) + 0.05, (u - hem_u) + 0.06)
			c0.append_array(PackedFloat32Array([edge, 0.0, 0.0, 0.0]))
			c1.append_array(PackedFloat32Array([nx, u, nz, 0.0]))
	var w := SECTORS + 1
	# Normales reales de la superficie (diferencias centrales en la rejilla, cerrando el
	# anillo): el sombreado sigue la campana y la costura de cierre no se nota.
	for r in RINGS + 1:
		for s in SECTORS + 1:
			var sc := s % SECTORS
			var tan_s := pos[r * w + (sc + 1) % SECTORS] - pos[r * w + (sc + SECTORS - 1) % SECTORS]
			var tan_r := pos[mini(r + 1, RINGS) * w + sc] - pos[maxi(r - 1, 0) * w + sc]
			var radial := nor[r * w + s]
			var n := tan_r.cross(tan_s)
			if n.length_squared() < 1e-12:
				continue
			n = n.normalized()
			if n.dot(radial) < 0.0:
				n = -n
			nor[r * w + s] = n
	var idx := PackedInt32Array()
	for r in RINGS:
		for s in SECTORS:
			var a := r * w + s
			idx.append_array(PackedInt32Array([a, a + w, a + 1, a + 1, a + w, a + w + 1]))
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = pos
	arr[Mesh.ARRAY_NORMAL] = nor
	arr[Mesh.ARRAY_BONES] = bones
	arr[Mesh.ARRAY_WEIGHTS] = weights
	arr[Mesh.ARRAY_CUSTOM0] = c0
	arr[Mesh.ARRAY_CUSTOM1] = c1
	arr[Mesh.ARRAY_INDEX] = idx
	var flags := (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT) \
			| (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT)
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, flags)
	var mat := _material(pc)
	mat.set_shader_parameter("tube", true)
	# El vuelo nace en la cadera (la cinturilla no se mueve) y crece hasta el bajo.
	mat.set_shader_parameter("drape_range", Vector2(minf(top_u, 0.02), hem_u))
	_set_prims(mat, {"tris": [], "caps": []})
	_add_skinned(mesh, mat, "Skirt_%s" % pc["id"])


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
