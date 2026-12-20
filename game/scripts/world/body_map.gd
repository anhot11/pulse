class_name BodyMap
extends RefCounted
## Mapa anatómico del cuerpo en reposo, calculado una vez al cargar el personaje.
##
## Cada vértice recibe coordenadas normalizadas por el tamaño del tronco, para que
## la misma prenda sirva a Lía y a Nico:
##   x: lateral (+ = izquierda del personaje), u: altura (0 = cadera, 1 = cuello),
##   z: delante (+) / detrás (-), part: 0 tronco/cabeza, 1 brazo, 2 pierna,
##   ta: posición a lo largo del brazo (0 hombro, 0.5 codo, 1 muñeca),
##   tl: a lo largo de la pierna (0 cadera, 0.5 rodilla, 1 tobillo).
## Las prendas se describen con estas coordenadas (ver GarmentShape).

const ARM_BONES := ["upperarm", "lowerarm", "hand", "thumb", "index", "middle", "ring", "pinky"]
const LEG_BONES := ["thigh", "calf", "foot", "ball"]

var ok := false
var arrays: Array = []
var blend_arrays: Array = []
var blend_names: PackedStringArray = []
var blend_mode := Mesh.BLEND_SHAPE_MODE_RELATIVE
var surface_flags := 0
var vcount := 0

var px := PackedFloat32Array()
var pu := PackedFloat32Array()
var pz := PackedFloat32Array()
var part := PackedInt32Array()
var ta := PackedFloat32Array()
var tl := PackedFloat32Array()
var beard := PackedFloat32Array()
var scalp := PackedFloat32Array()
## Bits de las máscaras de ocultación de las prendas MakeHuman (UV2.x del GLB):
## bit k = la prenda k (orden alfabético de las mallas de ropa) cubre el vértice.
var mask_bits := PackedInt32Array()
var mask_names: PackedStringArray = []
var normals := PackedVector3Array()
var verts := PackedVector3Array()
var indices := PackedInt32Array()

## Escala (m) y origen de la normalización.
var scale := 0.5
var hip_y := 0.8
var zc := 0.0
var arm_len := 0.6  # longitud del brazo hombro-muñeca en unidades normalizadas
var leg_len := 1.4
## Puntos de referencia (normalizados).
var bust := Vector3(0.17, 0.68, 0.2)
var underbust_u := 0.58
## Glúteo: punto más retrasado bajo la cadera (x, u, z normalizados), para la física secundaria.
var seat := Vector3(0.1, -0.12, -0.25)
var waist_u := 0.3
var shoulder := Vector3(0.3, 0.85, 0.0)
var hip_x := 0.18
var top_u := 2.0
var female := true

## Perfil del tronco y la cabeza (espacio de la malla, metros): por cada rodaja de altura,
## centro en z y radio máximo en TP_BINS direcciones. Sirve para que los brazos no
## atraviesen el cuerpo (ver Human._torso_push).
const TP_BINS := 16
const TP_DY := 0.03
var tp_y0 := 0.0
var tp_n := 0
var tp_cz := PackedFloat32Array()
var tp_r := PackedFloat32Array()
var skel_to_mesh := Transform3D.IDENTITY

var _shoulders := {}
var _elbows := {}
var _wrists := {}
var _hips := {}
var _knees := {}
var _ankles := {}


func build(body: MeshInstance3D, skeleton: Skeleton3D, is_female: bool, mh_clothes: PackedStringArray = []) -> void:
	female = is_female
	var mesh := body.mesh as ArrayMesh
	if mesh == null or skeleton == null:
		return
	arrays = mesh.surface_get_arrays(0)
	blend_arrays = mesh.surface_get_blend_shape_arrays(0)
	blend_mode = mesh.blend_shape_mode
	for i in mesh.get_blend_shape_count():
		blend_names.append(mesh.get_blend_shape_name(i))
	surface_flags = mesh.surface_get_format(0) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS
	verts = arrays[Mesh.ARRAY_VERTEX]
	normals = arrays[Mesh.ARRAY_NORMAL]
	indices = arrays[Mesh.ARRAY_INDEX]
	vcount = verts.size()
	_read_masks(mh_clothes)

	# Huesos en reposo, expresados en el espacio de la malla.
	var to_mesh := body.global_transform.affine_inverse() * skeleton.global_transform
	var bone := func(n: String) -> Vector3:
		var idx := skeleton.find_bone(n)
		return to_mesh * skeleton.get_bone_global_rest(idx).origin if idx >= 0 else Vector3.ZERO
	hip_y = (bone.call("thigh_l").y + bone.call("thigh_r").y) * 0.5
	var neck_y: float = bone.call("neck_01").y
	scale = maxf(neck_y - hip_y, 0.2)
	zc = bone.call("pelvis").z
	for side in ["l", "r"]:
		_shoulders[side] = _norm(bone.call("upperarm_" + side))
		_elbows[side] = _norm(bone.call("lowerarm_" + side))
		_wrists[side] = _norm(bone.call("hand_" + side))
		_hips[side] = _norm(bone.call("thigh_" + side))
		_knees[side] = _norm(bone.call("calf_" + side))
		_ankles[side] = _norm(bone.call("foot_" + side))
	shoulder = _shoulders["l"]
	hip_x = absf(_hips["l"].x)
	arm_len = (_shoulders["l"] as Vector3).distance_to(_elbows["l"]) + (_elbows["l"] as Vector3).distance_to(_wrists["l"])
	leg_len = (_hips["l"] as Vector3).distance_to(_knees["l"]) + (_knees["l"] as Vector3).distance_to(_ankles["l"])

	skel_to_mesh = to_mesh
	_classify_parts(body, skeleton, verts)
	_landmarks()
	_torso_profile()
	_face_masks(verts, bone.call("head"))
	ok = true


func _read_masks(mh_clothes: PackedStringArray) -> void:
	mask_bits.resize(vcount)
	mask_bits.fill(0)
	var names := Array(mh_clothes)
	names.sort()
	mask_names = PackedStringArray(names)
	var uv2: Variant = arrays[Mesh.ARRAY_TEX_UV2]
	if uv2 == null or (uv2 as PackedVector2Array).size() != vcount:
		push_warning("El cuerpo no trae máscaras de ropa (UV2): se usa la forma analítica")
		return
	var a := uv2 as PackedVector2Array
	for i in vcount:
		mask_bits[i] = int(round(a[i].x))
	# UV2 solo sirve de canal de datos: no debe llegar al render.
	arrays[Mesh.ARRAY_TEX_UV2] = null


## Bit de la máscara de una prenda MakeHuman (0 si no hay).
func mask_bit(mh_name: String) -> int:
	var k := mask_names.find(mh_name)
	return (1 << k) if k >= 0 else 0


## Índice de un hueso en el skin del cuerpo (para pesar mallas generadas).
static func bind_index(body: MeshInstance3D, skeleton: Skeleton3D, bone_name: String) -> int:
	var skin := body.skin
	var bone := skeleton.find_bone(bone_name)
	if skin == null:
		return bone
	for b in skin.get_bind_count():
		var bi := skin.get_bind_bone(b)
		if bi == bone or (bi < 0 and String(skin.get_bind_name(b)) == bone_name):
			return b
	return -1


func _norm(p: Vector3) -> Vector3:
	return Vector3(p.x / scale, (p.y - hip_y) / scale, (p.z - zc) / scale)


func norm_point(p: Vector3) -> Vector3:
	return _norm(p)


func meters(n: float) -> float:
	return n * scale


func _classify_parts(body: MeshInstance3D, skeleton: Skeleton3D, vs: PackedVector3Array) -> void:
	# Parte de cada hueso del skin: 0 tronco, 1 brazo, 2 pierna.
	var skin := body.skin
	var bind_part := PackedInt32Array()
	var nb := skin.get_bind_count() if skin else skeleton.get_bone_count()
	bind_part.resize(nb)
	for b in nb:
		var bname := ""
		if skin:
			var bi := skin.get_bind_bone(b)
			bname = skeleton.get_bone_name(bi) if bi >= 0 else String(skin.get_bind_name(b))
		else:
			bname = skeleton.get_bone_name(b)
		bname = bname.to_lower()
		var p := 0
		for k: String in ARM_BONES:
			if bname.begins_with(k):
				p = 1
		for k: String in LEG_BONES:
			if bname.begins_with(k):
				p = 2
		bind_part[b] = p
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var per := bones.size() / maxi(vcount, 1)
	px.resize(vcount)
	pu.resize(vcount)
	pz.resize(vcount)
	part.resize(vcount)
	ta.resize(vcount)
	tl.resize(vcount)
	for i in vcount:
		var acc := [0.0, 0.0, 0.0]
		for j in per:
			var w := weights[i * per + j]
			if w > 0.0:
				var bi := bones[i * per + j]
				acc[bind_part[bi] if bi < nb else 0] += w
		var p := 0
		if acc[1] > acc[0] and acc[1] >= acc[2]:
			p = 1
		elif acc[2] > acc[0] and acc[2] > acc[1]:
			p = 2
		var n := _norm(verts[i])
		px[i] = n.x
		pu[i] = n.y
		pz[i] = n.z
		part[i] = p
		var side := "l" if n.x >= 0.0 else "r"
		ta[i] = _limb_t(n, _shoulders[side], _elbows[side], _wrists[side])
		tl[i] = _limb_t(n, _hips[side], _knees[side], _ankles[side])


## Posición a lo largo de un miembro de dos segmentos: 0 raíz, 0.5 articulación, 1 extremo.
static func _limb_t(p: Vector3, a: Vector3, b: Vector3, c: Vector3) -> float:
	var ab := b - a
	var s := (p - a).dot(ab) / maxf(ab.length_squared(), 1e-6)
	if s < 1.0:
		return s * 0.5
	var bc := c - b
	return 0.5 + 0.5 * (p - b).dot(bc) / maxf(bc.length_squared(), 1e-6)


func _landmarks() -> void:
	# Busto: punto más adelantado del tronco a media altura, a cada lado.
	var best := -1e9
	var bx := 0.0
	var bu := 0.68
	var top := -1e9
	for i in vcount:
		top = maxf(top, pu[i])
		if part[i] != 0 or pu[i] < 0.42 or pu[i] > 0.88 or absf(px[i]) < 0.05 or absf(px[i]) > 0.35:
			continue
		if pz[i] > best:
			best = pz[i]
			bx = absf(px[i])
			bu = pu[i]
	top_u = top
	# Glúteo: el punto más retrasado del tronco o el muslo justo bajo la cadera.
	var back := 1e9
	var sx := hip_x * 0.6
	var su := -0.12
	for i in vcount:
		if part[i] == 1 or pu[i] < -0.3 or pu[i] > 0.05 or absf(px[i]) < 0.03 or absf(px[i]) > 0.3:
			continue
		if pz[i] < back:
			back = pz[i]
			sx = absf(px[i])
			su = pu[i]
	if back < 1e8:
		seat = Vector3(sx, su, back)
	bust = Vector3(bx, bu, best)
	underbust_u = bu - (0.12 if female else 0.08)
	# Cintura: la altura con el tronco más estrecho entre la cadera y el pecho.
	var widths := {}
	for i in vcount:
		if part[i] != 0 or pu[i] < 0.1 or pu[i] > 0.55:
			continue
		var k := int(pu[i] * 50.0)
		widths[k] = maxf(widths.get(k, 0.0), absf(px[i]))
	var wmin := 1e9
	for k: int in widths:
		if widths[k] < wmin:
			wmin = widths[k]
			waist_u = (k + 0.5) / 50.0
	waist_u = clampf(waist_u, 0.3, 0.42)


func _torso_profile() -> void:
	var y_min := 1e9
	var y_max := -1e9
	for i in vcount:
		if part[i] == 0:
			y_min = minf(y_min, verts[i].y)
			y_max = maxf(y_max, verts[i].y)
	# Desde algo por encima de la entrepierna (las piernas no cuentan) hasta la coronilla.
	tp_y0 = maxf(y_min, hip_y - 0.12)
	tp_n = maxi(1, int((y_max - tp_y0) / TP_DY) + 1)
	var zmin := PackedFloat32Array()
	var zmax := PackedFloat32Array()
	zmin.resize(tp_n)
	zmax.resize(tp_n)
	zmin.fill(1e9)
	zmax.fill(-1e9)
	for i in vcount:
		if part[i] != 0 or verts[i].y < tp_y0:
			continue
		var k := mini(int((verts[i].y - tp_y0) / TP_DY), tp_n - 1)
		zmin[k] = minf(zmin[k], verts[i].z)
		zmax[k] = maxf(zmax[k], verts[i].z)
	tp_cz.resize(tp_n)
	tp_r.resize(tp_n * TP_BINS)
	tp_r.fill(0.0)
	for k in tp_n:
		tp_cz[k] = (zmin[k] + zmax[k]) * 0.5 if zmax[k] > zmin[k] else zc
	for i in vcount:
		if part[i] != 0 or verts[i].y < tp_y0:
			continue
		var k := mini(int((verts[i].y - tp_y0) / TP_DY), tp_n - 1)
		var dx := verts[i].x
		var dz := verts[i].z - tp_cz[k]
		var r := sqrt(dx * dx + dz * dz)
		var b := int(floor((atan2(dz, dx) / TAU + 0.5) * TP_BINS + 0.5)) % TP_BINS
		# Cada vértice cuenta también en los sectores vecinos: perfil sin huecos.
		for o: int in [-1, 0, 1]:
			var bb := (b + o + TP_BINS) % TP_BINS
			var rr: float = r * (1.0 if o == 0 else 0.97)
			tp_r[k * TP_BINS + bb] = maxf(tp_r[k * TP_BINS + bb], rr)


## Cuánto hay que empujar un punto (espacio de la malla, en reposo) para que quede fuera
## del tronco/cabeza con un margen. Vector cero si ya está fuera.
func torso_push(p: Vector3, margin: float) -> Vector3:
	if tp_n == 0:
		return Vector3.ZERO
	var fk := (p.y - tp_y0) / TP_DY - 0.5
	if fk < -0.5 or fk > tp_n - 0.5:
		return Vector3.ZERO
	var k0 := clampi(int(floor(fk)), 0, tp_n - 1)
	var k1 := mini(k0 + 1, tp_n - 1)
	var wk := clampf(fk - k0, 0.0, 1.0)
	var cz := lerpf(tp_cz[k0], tp_cz[k1], wk)
	var dx := p.x
	var dz := p.z - cz
	var r := sqrt(dx * dx + dz * dz)
	var fb := (atan2(dz, dx) / TAU + 0.5) * TP_BINS
	var b0 := int(floorf(fb)) % TP_BINS
	var b1 := (b0 + 1) % TP_BINS
	var wb: float = fb - floorf(fb)
	var r0 := lerpf(tp_r[k0 * TP_BINS + b0], tp_r[k0 * TP_BINS + b1], wb)
	var r1 := lerpf(tp_r[k1 * TP_BINS + b0], tp_r[k1 * TP_BINS + b1], wb)
	var limit := maxf(r0, r1) + margin
	if r >= limit or limit <= margin:
		return Vector3.ZERO
	var out := Vector3(dx, 0.0, dz) / r if r > 1e-4 else Vector3(0, 0, 1)
	return out * (limit - r)


## Máscaras faciales en metros alrededor de la boca: barba y cuero cabelludo.
func _face_masks(vs: PackedVector3Array, head: Vector3) -> void:
	beard.resize(vcount)
	scalp.resize(vcount)
	beard.fill(0.0)
	scalp.fill(0.0)
	var mouth := head + Vector3(0, 0.02, 0.1)
	var lips := PackedFloat32Array()
	lips.resize(vcount)
	lips.fill(0.0)
	var pucker := blend_names.find("pucker")
	if pucker >= 0 and pucker < blend_arrays.size():
		var shape: PackedVector3Array = blend_arrays[pucker][Mesh.ARRAY_VERTEX]
		var maxd := 0.0
		var d := PackedFloat32Array()
		d.resize(vcount)
		for i in vcount:
			d[i] = (shape[i] - verts[i]).length() if blend_mode == Mesh.BLEND_SHAPE_MODE_NORMALIZED else shape[i].length()
			maxd = maxf(maxd, d[i])
		# Con modo relativo Godot guarda la forma absoluta; se detecta por magnitud.
		if maxd > 0.5:
			maxd = 0.0
			for i in vcount:
				d[i] = (shape[i] - verts[i]).length()
				maxd = maxf(maxd, d[i])
		if maxd > 1e-4:
			var c := Vector3.ZERO
			var wsum := 0.0
			for i in vcount:
				var w := d[i] / maxd
				lips[i] = w
				if w > 0.55:
					c += verts[i] * w
					wsum += w
			if wsum > 0.0:
				mouth = c / wsum
	var top_y := hip_y + top_u * scale
	var head_k := clampf((top_y - head.y) / 0.14, 0.8, 1.3)
	for i in vcount:
		if part[i] != 0:
			continue
		var v := verts[i]
		if v.y < mouth.y - 0.16 * head_k:
			continue
		var dx := absf(v.x) / head_k
		var dy := (v.y - mouth.y) / head_k
		var back := (mouth.z - v.z) / head_k  # profundidad hacia atrás desde los labios
		# Barba: delante de las orejas, de la mandíbula/cuello a la patilla.
		var up_edge := 0.012 + dx * 0.55
		var b := smoothstep(up_edge + 0.004, up_edge - 0.006, dy)
		b *= smoothstep(-0.085, -0.06, dy)  # bajo la mandíbula, en el cuello
		b *= smoothstep(0.1, 0.082, back)  # delante de la oreja
		b *= 1.0 - smoothstep(0.35, 0.7, lips[i])  # labios limpios
		# Bigote: estrecho sobre el labio.
		var m := smoothstep(0.034, 0.026, dx) * smoothstep(0.032, 0.022, dy) * smoothstep(0.0, 0.01, dy)
		m *= 1.0 - smoothstep(0.35, 0.7, lips[i])
		beard[i] = clampf(maxf(b, m * 0.9), 0.0, 1.0)
		# Cuero cabelludo: por encima de la línea frente-orejas-nuca.
		var hy := (v.y - head.y) / head_k
		var front := clampf((v.z - head.z) / 0.09, -1.0, 1.0)
		var edge := lerpf(0.085, 0.118, maxf(front, 0.0)) if front > 0.0 else lerpf(0.085, -0.005, -front)
		scalp[i] = smoothstep(edge, edge + 0.018, hy)


# --- Malla del cuerpo con triángulos ocultos ------------------------------------

## Nueva malla del cuerpo sin los triángulos indicados y con las máscaras de cara.
func body_mesh(hidden: PackedByteArray) -> ArrayMesh:
	var a := arrays.duplicate()
	var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var keep := PackedInt32Array()
	keep.resize(idx.size())
	var n := 0
	for t in idx.size() / 3:
		if not hidden.is_empty() and hidden[t] != 0:
			continue
		keep[n] = idx[t * 3]
		keep[n + 1] = idx[t * 3 + 1]
		keep[n + 2] = idx[t * 3 + 2]
		n += 3
	keep.resize(n)
	a[Mesh.ARRAY_INDEX] = keep
	var custom := PackedFloat32Array()
	custom.resize(vcount * 4)
	for i in vcount:
		custom[i * 4] = beard[i]
		custom[i * 4 + 1] = scalp[i]
		custom[i * 4 + 2] = pu[i]
		custom[i * 4 + 3] = float(part[i])
	a[Mesh.ARRAY_CUSTOM0] = custom
	var c1 := PackedFloat32Array()
	c1.resize(vcount * 4)
	for i in vcount:
		c1[i * 4] = px[i]
		c1[i * 4 + 1] = pz[i]
		c1[i * 4 + 2] = tl[i] if part[i] == 2 else (ta[i] if part[i] == 1 else 0.0)
		c1[i * 4 + 3] = 0.0
	a[Mesh.ARRAY_CUSTOM1] = c1
	var m := ArrayMesh.new()
	m.blend_shape_mode = blend_mode
	for bn in blend_names:
		m.add_blend_shape(bn)
	var flags := surface_flags | (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT) \
			| (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT)
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, blend_arrays, {}, flags)
	return m


func triangle_count() -> int:
	return (arrays[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
