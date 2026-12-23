class_name GarmentShape
extends RefCounted
## Forma de una prenda como función de distancia con signo (positiva = cubierto) sobre
## las coordenadas normalizadas de BodyMap. Claves (todas opcionales):
##   waist [u, delante, detrás, lado]  límite superior (pantalones, faldas, braguitas)
##   hem   [u, delante, detrás, lado]  límite inferior del tronco (camisetas, tops)
##   neck  [u, delante, detrás, lado]  escote (límite superior de las prendas de arriba)
##   neck_r r                          radio del cuello abierto en lo alto del hombro (escotes altos)
##   vee   [profundidad, semiancho]    escote en pico
##   sleeve t                          manga hasta t del brazo (0.5 codo, 1 muñeca)
##   armhole r                         sisa: descubre una cápsula alrededor del brazo (sin
##                                     mangas siempre hay una mínima, ARM_CLEAR)
##   racer [x, u, r]                   espalda nadadora: sisa trasera ampliada con ese círculo
##   cutaway [u_desde, curva]          delanteros redondeados que se abren bajo el último botón
##   leg   t                           pernera hasta t de la pierna (0.5 rodilla, 1 tobillo)
##   leg_top t                         la pierna empieza en t (medias)
##   brief [u, x0, inclinación, trasera]  corte de braguita en las ingles
##   window [u_lo, u_hi, lado]         aberturas laterales (trikini)
##   open  [semiancho, u_desde, apertura]  delantera abierta (batas)
##   cups  [alto, bajo, semiancho]     copas triangulares (en el shader, bordes nítidos)
##   straps [[x, u, ref, donde], ...]  tirantes: recorridos sobre la superficie
##                                     (ref "bust"/"under"/""; donde 0 detrás, 1 delante, 2 hombro)
##   strap_side 1 | -1                 tirante solo en el lado izquierdo (1) o derecho (-1)
##   wrap  [u, pendiente, semiancho, x_max]  dos cintas cruzadas en X alrededor del torso; cada una
##                                     es un corte plano del cuerpo: anillo cerrado, sin huecos
##   strip [u_lo, u_hi, x_max]         banda horizontal exacta en el shader (contorno del sujetador)
##   prims_only true                   solo copas y tirantes (sin región por vértice)
##   sheer "sides"|"sleeves"|"arms"|"midriff"|"all"  paneles de tul (nunca en zonas íntimas)
## Las distancias van en unidades normalizadas (≈ 0.5 m por unidad).

const FAR := 9.0
## Radio de redondeo de las esquinas de las copas (unidades normalizadas, ≈ 1 cm).
const CUP_ROUND := 0.05
## Hueco mínimo alrededor del brazo en las prendas sin mangas.
const ARM_CLEAR := 0.1
## Cápsulas por lado para los tirantes: el shader las evalúa en espejo (|x|), así caben
## 12 tramos cortos por hombro con las 12 uniformes de siempre.
const STRAP_SEGS := 12
## Suavizado del vértice del escote en pico (fracción del semiancho).
const VEE_SOFT := 0.22
## Radio de fusión de las cintas cruzadas. El shader usa uno algo mayor (0,07): la tela del
## cruce siempre llega por debajo del cordón.
const WRAP_SOFT := 0.055


static func _mod(p: Variant, nx: float, nz: float) -> float:
	var a: Array = p
	var v: float = a[0]
	if a.size() > 1:
		v += float(a[1]) * maxf(nz, 0.0)
	if a.size() > 2:
		v += float(a[2]) * maxf(-nz, 0.0)
	if a.size() > 3:
		v += float(a[3]) * nx
	return v


## Prepara una forma antes de evaluarla: los escotes altos (camisetas, camisas, pijama) se
## modelan como un elipsoide alrededor del cuello. Con un simple límite de altura el escote
## se abría de golpe sobre el hombro, donde la piel es casi horizontal.
static func prepare(shape: Dictionary, m: BodyMap) -> void:
	if not shape.has("neck") or shape.has("_collar"):
		return
	var nk: Array = shape["neck"]
	if float(nk[0]) < 0.86:
		return
	var front: float = float(nk[0]) + (float(nk[1]) if nk.size() > 1 else 0.0)
	var back: float = float(nk[0]) + (float(nk[2]) if nk.size() > 2 else 0.0)
	const UC := 1.04
	var pf := _surface(m, 0.0, front, 1)
	var pb := _surface(m, 0.0, back, 0)
	var cz := -0.03
	var rz := 0.3
	# Semieje vertical de cada mitad para que el borde pase justo por delante y por detrás.
	var rf := (UC - front) / sqrt(maxf(1.0 - pow((pf.z - cz) / rz, 2.0), 0.2))
	var rb := maxf(UC - back, 0.03) / sqrt(maxf(1.0 - pow((pb.z - cz) / rz, 2.0), 0.2))
	shape["_collar"] = [float(shape.get("neck_r", 0.165)), UC, rf, rb, rz, cz, front]


## Distancia aproximada (con gradiente unidad) al borde del escote alto; positiva = tela.
static func _collar_sdf(c: Array, x: float, u: float, z: float, vee: Variant) -> float:
	var dz: float = z - float(c[5])
	var ru := lerpf(float(c[3]), float(c[2]), smoothstep(-0.08, 0.08, dz))
	var p := Vector3(x, minf(u - float(c[1]), 0.0), dz)
	var r := Vector3(float(c[0]), ru, float(c[4]))
	var k0 := (p / r).length()
	var k1 := (p / (r * r)).length()
	var d := k0 * (k0 - 1.0) / maxf(k1, 1e-4)
	d = minf(d, 1.1 - u)
	if vee != null and z > 0.0:
		var v: Array = vee
		var depth := float(v[0])
		var w := maxf(float(v[1]), 1e-3)
		var soft := w * VEE_SOFT
		var ax := sqrt(x * x + soft * soft) - soft
		d = minf(d, (float(c[6]) - depth + depth * ax / w - u) / sqrt(1.0 + depth * depth / (w * w)))
	return d


## Distancia con signo por vértice (sin las primitivas finas del shader).
static func vertex_sdf(shape: Dictionary, m: BodyMap, i: int) -> float:
	if shape.get("prims_only", false):
		return -FAR
	var x := m.px[i]
	var u := m.pu[i]
	var z := m.pz[i]
	var part := m.part[i]
	var r := sqrt(x * x + z * z) + 1e-5
	var nx := absf(x) / r
	var nz := z / r
	var d := FAR
	if part == 1:
		if shape.has("sleeve"):
			d = (float(shape["sleeve"]) - m.ta[i]) * m.arm_len
		else:
			# Sin mangas: negativo en todo el brazo, pero continuo con la sisa del tronco.
			d = -0.004 - maxf(m.ta[i], 0.0) * m.arm_len
	elif part == 2:
		if shape.has("leg"):
			d = (float(shape["leg"]) - m.tl[i]) * m.leg_len
			if shape.has("leg_top"):
				d = minf(d, (m.tl[i] - float(shape["leg_top"])) * m.leg_len)
		elif not shape.has("brief") and not shape.has("hem"):
			# Con "hem" (camisetas, sudaderas) el bajo sigue recto sobre los muslos en vez de
			# cortarse en la uve donde acaba el tronco.
			return -FAR
	if shape.has("leg_top") and part != 2:
		return -FAR
	if shape.has("waist"):
		d = minf(d, _mod(shape["waist"], nx, nz) - u)
	if part != 1:
		if shape.has("hem"):
			d = minf(d, u - _mod(shape["hem"], nx, nz))
		if shape.has("brief"):
			var b: Array = shape["brief"]
			var edge: float = float(b[0]) + float(b[2]) * (absf(x) - float(b[1])) - float(b[3]) * maxf(-nz, 0.0)
			d = minf(d, (u - edge) / sqrt(1.0 + float(b[2]) * float(b[2])))
		if shape.has("cutaway"):
			var cw: Array = shape["cutaway"]
			var below := float(cw[0]) - u
			if z > 0.0 and below > 0.0:
				d = minf(d, (absf(x) - float(cw[1]) * below * below) / sqrt(1.0 + pow(2.0 * float(cw[1]) * below, 2.0)))
		if shape.has("window"):
			var w: Array = shape["window"]
			var inside := minf(minf(u - float(w[0]), float(w[1]) - u), (nx - float(w[2])) * 0.25)
			d = minf(d, -inside)
		if shape.has("open"):
			var o: Array = shape["open"]
			if z > 0.0 and u > float(o[1]):
				var hw: float = float(o[0]) + (u - float(o[1])) * float(o[2])
				d = minf(d, absf(x) - hw)
	if shape.has("_collar"):
		d = minf(d, _collar_sdf(shape["_collar"], x, u, z, shape.get("vee")))
	elif shape.has("neck"):
		var neck := _mod(shape["neck"], nx, nz)
		if shape.has("vee") and z > 0.0:
			var v: Array = shape["vee"]
			neck -= float(v[0]) * _vee_profile(x, float(v[1]))
		d = minf(d, neck - u)
	if not shape.has("sleeve") and not shape.has("leg_top") and part != 2 and (shape.has("neck") or shape.has("armhole")):
		var hole := _arm_dist(m, Vector3(absf(x), u, z)) - float(shape.get("armhole", ARM_CLEAR))
		if shape.has("racer"):
			# La sisa se funde hacia la espalda con un círculo que descubre el omóplato.
			var rc: Array = shape["racer"]
			var cut := Vector2(absf(x) - float(rc[0]), u - float(rc[1])).length() - float(rc[2])
			hole = lerpf(hole, minf(hole - 0.035, cut), smoothstep(0.07, -0.05, z))
		d = minf(d, hole)
	return d


## Distancia al eje del brazo (hombro-codo) en reposo: la sisa sale como una curva limpia
## en vez de seguir los triángulos donde el tronco cambia a brazo.
static func _arm_dist(m: BodyMap, p: Vector3) -> float:
	var a := Vector3(absf(m.shoulder.x), m.shoulder.y, m.shoulder.z)
	var e := arm_dir(m) * m.arm_len * 0.5
	var pa := p - a
	return (pa - e * clampf(pa.dot(e) / maxf(e.length_squared(), 1e-8), 0.0, 1.0)).length()


## Dirección del brazo izquierdo en reposo (coordenadas normalizadas).
static func arm_dir(m: BodyMap) -> Vector3:
	var b: Vector3 = m._elbows.get("l", m.shoulder + Vector3(0.5, -0.5, 0.0))
	var d := Vector3(absf(b.x) - absf(m.shoulder.x), b.y - m.shoulder.y, b.z - m.shoulder.z)
	return d.normalized() if d.length_squared() > 1e-6 else Vector3(0.7, -0.7, 0.0).normalized()


## Peso de panel semitransparente (0 opaco .. 1 tul) por vértice.
static func vertex_sheer(shape: Dictionary, m: BodyMap, i: int) -> float:
	if not shape.has("sheer"):
		return 0.0
	var x := absf(m.px[i])
	var u := m.pu[i]
	var z := m.pz[i]
	var part := m.part[i]
	var r := sqrt(x * x + z * z) + 1e-5
	var nx := x / r
	match String(shape["sheer"]):
		"sleeves":
			return 1.0 if part == 1 else smoothstep(0.75, 0.9, nx) * smoothstep(m.underbust_u, m.underbust_u + 0.2, u)
		"arms":
			# Mangas de tul: el corte sigue la cápsula del brazo (curva limpia de sisa) en vez de
			# los triángulos donde el tronco cambia a brazo.
			if part == 2:
				return 0.0
			var far_arm := 1.0 if part == 1 and m.ta[i] > 0.12 else 0.0
			return maxf(far_arm, clampf(0.5 + (0.125 - _arm_dist(m, Vector3(x, u, z))) / 0.12, 0.0, 1.0))
		"sides":
			return smoothstep(0.55, 0.8, nx) if part == 0 else 0.0
		"midriff":
			# Entre el bajo pecho y la cadera, sin tocar la zona íntima.
			return smoothstep(0.14, 0.24, u) * smoothstep(m.underbust_u - 0.01, m.underbust_u - 0.07, u) if part == 0 else 0.0
		"all":
			return 1.0
	return 0.0


# --- Primitivas finas (tirantes y copas), evaluadas también en el shader --------

## Prepara copas y tirantes: triángulos 2D (x, u) delante y cápsulas 3D sobre la piel.
static func prims(shape: Dictionary, m: BodyMap) -> Dictionary:
	var tris: Array[Vector4] = []
	var caps: Array[Vector4] = []
	if shape.has("cups"):
		var c: Array = shape["cups"]
		var bx := m.bust.x
		var bu := m.bust.y
		for s in [1.0, -1.0]:
			var apex := Vector2(s * (bx - 0.015), bu + float(c[0]))
			var b1 := Vector2(s * maxf(bx - float(c[2]), 0.02), bu - float(c[1]))
			var b2 := Vector2(s * (bx + float(c[2])), bu - float(c[1]) + 0.02)
			# Esquinas redondeadas sin cambiar el tamaño: el triángulo se encoge hacia su
			# incentro (homotecia = desplazamiento interior exacto de r) y el shader le suma r.
			var la := b1.distance_to(b2)
			var lb := b2.distance_to(apex)
			var lc := apex.distance_to(b1)
			var per := la + lb + lc
			var area2 := absf((b1 - apex).cross(b2 - apex))
			var rr := 0.0
			if per > 1e-6 and area2 > 1e-8:
				var inr := area2 / per
				var inc := (apex * la + b1 * lb + b2 * lc) / per
				rr = minf(CUP_ROUND, inr * 0.55)
				var k := (inr - rr) / inr
				apex = inc + (apex - inc) * k
				b1 = inc + (b1 - inc) * k
				b2 = inc + (b2 - inc) * k
			tris.append(Vector4(apex.x, apex.y, b1.x, b1.y))
			tris.append(Vector4(b2.x, b2.y, 0.02, rr))
	if shape.has("straps"):
		var r: float = shape.get("strap_r", 0.022)
		var paths: Array = shape["straps"]
		var segs := maxi(STRAP_SEGS / maxi(paths.size(), 1), 1)
		for path: Array in paths:
			var pts := PackedVector3Array()
			for pt: Array in path:
				var x := float(pt[0])
				var u := float(pt[1])
				if pt.size() > 2 and str(pt[2]) == "bust":
					x = m.bust.x - 0.015 + x
					u = m.bust.y + u
				elif pt.size() > 2 and str(pt[2]) == "under":
					u = m.underbust_u + u
				var where: int = int(pt[3]) if pt.size() >= 4 else 1
				pts.append(_surface(m, x, u, where))
			var line := _strap_line(m, pts, segs)
			for k in line.size() - 1:
				caps.append(Vector4(line[k].x, line[k].y, line[k].z, r))
				caps.append(Vector4(line[k + 1].x, line[k + 1].y, line[k + 1].z, r))
	var box := AABB()
	for k in caps.size():
		var p := Vector3(caps[k].x, caps[k].y, caps[k].z)
		box = AABB(p, Vector3.ZERO) if k == 0 else box.expand(p)
	return {"tris": tris, "caps": caps, "box": box.grow(0.14), "strip": shape.get("strip", []),
		"side": int(shape.get("strap_side", 0)), "wrap": shape.get("wrap", [])}


## Vértices y triángulos del tronco (sin cabeza ni miembros), una vez por cuerpo: buscar en
## toda la malla por cada punto de control era lo más caro de estrenar una prenda.
static func _torso(m: BodyMap) -> Dictionary:
	if m.has_meta("torso_sets"):
		return m.get_meta("torso_sets")
	var vs := PackedInt32Array()
	for i in m.vcount:
		if m.part[i] == 0 and m.pu[i] > 0.0 and m.pu[i] < 1.3:
			vs.append(i)
	var ts := PackedInt32Array()
	var idx := m.indices
	for t in idx.size() / 3:
		var a := idx[t * 3]
		if m.part[a] != 2 and m.pu[a] > 0.2 and m.pu[a] < 1.15 and absf(m.px[a]) < m.shoulder.x + 0.1:
			ts.append(t)
	var out := {"v": vs, "t": ts}
	m.set_meta("torso_sets", out)
	return out


## Recorrido continuo de un tirante pegado a la piel. Entre los puntos de control se lanzan
## rayos desde el interior del pecho (delante -> hombro -> espalda) contra los triángulos del
## tronco: ningún tramo corta por dentro del cuerpo, que era lo que rompía los tirantes en
## trozos al pasar por el hombro. Devuelve segs + 1 puntos repartidos por longitud.
static func _strap_line(m: BodyMap, pts: PackedVector3Array, segs: int) -> PackedVector3Array:
	if pts.size() < 2:
		return pts
	var uc := m.bust.y
	var xlo := 1e9
	var xhi := -1e9
	var ang := PackedFloat32Array()
	for p in pts:
		xlo = minf(xlo, p.x - 0.008)
		xhi = maxf(xhi, p.x + 0.008)
		var a := atan2(p.y - uc, p.z)
		# La espalda sigue creciendo por detrás del hombro (sin salto en ±180°).
		ang.append(a if a > -PI * 0.5 else a + TAU)
	# Triángulos candidatos (tronco en la franja de x del tirante) por sector de ángulo.
	const BINS := 48
	var bins: Array[PackedInt32Array] = []
	for k in BINS:
		bins.append(PackedInt32Array())
	var idx := m.indices
	var torso_t: PackedInt32Array = _torso(m)["t"]
	for t in torso_t:
		var a := idx[t * 3]
		var b := idx[t * 3 + 1]
		var c := idx[t * 3 + 2]
		if maxf(m.px[a], maxf(m.px[b], m.px[c])) < xlo or minf(m.px[a], minf(m.px[b], m.px[c])) > xhi:
			continue
		var aa := atan2(m.pu[a] - uc, m.pz[a])
		var ab := aa + wrapf(atan2(m.pu[b] - uc, m.pz[b]) - aa, -PI, PI)
		var ac := aa + wrapf(atan2(m.pu[c] - uc, m.pz[c]) - aa, -PI, PI)
		var lo := floori(minf(aa, minf(ab, ac)) / TAU * BINS)
		var hi := floori(maxf(aa, maxf(ab, ac)) / TAU * BINS)
		for k in range(lo, hi + 1):
			bins[posmod(k, BINS)].append(t)
	const SAMPLES := 36
	var dense := PackedVector3Array()
	for k in SAMPLES + 1:
		var f := float(k) / SAMPLES * (pts.size() - 1)
		var j := mini(int(f), pts.size() - 2)
		var w := f - j
		# Transición suave en x: el tirante no hace esquinas en los puntos de control.
		var x := lerpf(pts[j].x, pts[j + 1].x, w * w * (3.0 - 2.0 * w))
		var th := lerpf(ang[j], ang[j + 1], w)
		var o := Vector3(x, uc, 0.0)
		var dir := Vector3(0.0, sin(th), cos(th))
		var best := -1.0
		for t in bins[posmod(floori(th / TAU * BINS), BINS)]:
			var a := idx[t * 3]
			var b := idx[t * 3 + 1]
			var c := idx[t * 3 + 2]
			var hit: Variant = Geometry3D.ray_intersects_triangle(o, dir, Vector3(m.px[a], m.pu[a], m.pz[a]),
				Vector3(m.px[b], m.pu[b], m.pz[b]), Vector3(m.px[c], m.pu[c], m.pz[c]))
			if hit != null:
				best = maxf(best, (hit as Vector3).distance_to(o))
		if best > 0.0:
			dense.append(o + dir * best)
		elif k == 0 or k == SAMPLES:
			dense.append(pts[0] if k == 0 else pts[pts.size() - 1])
	if dense.size() < 2:
		return pts
	# Reparto uniforme por longitud de arco.
	var acc := PackedFloat32Array([0.0])
	for k in range(1, dense.size()):
		acc.append(acc[k - 1] + dense[k].distance_to(dense[k - 1]))
	var total := acc[acc.size() - 1]
	var out := PackedVector3Array()
	var j := 0
	for k in segs + 1:
		var goal := total * k / segs
		while j < dense.size() - 2 and acc[j + 1] < goal:
			j += 1
		out.append(dense[j].lerp(dense[j + 1], clampf((goal - acc[j]) / maxf(acc[j + 1] - acc[j], 1e-6), 0.0, 1.0)))
	return out


## Punto de la piel del tronco más cercano a (x, u): delante (1), detrás (0) o, con 2,
## lo alto del hombro en esa x (para que el tirante pase por encima y no por dentro).
static func _surface(m: BodyMap, x: float, u: float, where: int) -> Vector3:
	var best := 1e9
	var bi := -1
	var torso_v: PackedInt32Array = _torso(m)["v"]
	if where == 2:
		var top := -1e9
		for i in torso_v:
			if absf(m.px[i] - x) > 0.02 or m.pu[i] > u + 0.12 or m.pu[i] < u - 0.25:
				continue
			if m.pu[i] > top:
				top = m.pu[i]
				bi = i
		return Vector3(m.px[bi], m.pu[bi], m.pz[bi]) if bi >= 0 else Vector3(x, u, 0.0)
	var front := where == 1
	for i in torso_v:
		if (m.pz[i] > 0.0) != front:
			continue
		var dx := m.px[i] - x
		var du := m.pu[i] - u
		var d := dx * dx + du * du
		if d < best:
			best = d
			bi = i
	return Vector3(m.px[bi], m.pu[bi], m.pz[bi]) if bi >= 0 else Vector3(x, u, 0.0)


static func prim_sdf(pr: Dictionary, p: Vector3) -> float:
	var d := -FAR
	var strip: Array = pr["strip"]
	if not strip.is_empty():
		d = minf(minf(p.y - float(strip[0]), float(strip[1]) - p.y), float(strip[2]) - absf(p.x))
	var wrap: Array = pr.get("wrap", [])
	if not wrap.is_empty():
		d = maxf(d, wrap_sdf(wrap, p))
	var tris: Array = pr["tris"]
	for k in tris.size() / 2:
		var a: Vector4 = tris[k * 2]
		var b: Vector4 = tris[k * 2 + 1]
		# Copa redondeada (b.w = radio) cortada por delante con una intersección continua.
		var cup := maxf(b.w, 0.0) - _tri2d(Vector2(p.x, p.y), Vector2(a.x, a.y), Vector2(a.z, a.w), Vector2(b.x, b.y))
		d = maxf(d, minf(cup, p.z - b.z))
	return maxf(d, caps_sdf(pr, p))


## Cintas cruzadas: distancia al plano inclinado más cercano (u = c ± k·x).
static func wrap_sdf(w: Array, p: Vector3) -> float:
	var k := float(w[1])
	var dy := p.y - float(w[0])
	var inv := 1.0 / sqrt(1.0 + k * k)
	var a := absf(dy - k * p.x) * inv
	var b := absf(dy + k * p.x) * inv
	# Unión suave: el ángulo agudo del cruce queda relleno y redondeado (sin rendijas).
	var h := maxf(WRAP_SOFT - absf(a - b), 0.0) / WRAP_SOFT
	return minf(float(w[2]) - minf(a, b) + h * h * WRAP_SOFT * 0.25, float(w[3]) - absf(p.x))


## Solo los tirantes (en espejo: las cápsulas guardan el lado izquierdo).
static func caps_sdf(pr: Dictionary, q: Vector3) -> float:
	var d := -FAR
	if q.x * float(pr.get("side", 0)) < 0.0:
		return d  # tirante asimétrico: este hombro queda libre
	var p := Vector3(absf(q.x), q.y, q.z)
	var caps: Array = pr["caps"]
	if caps.is_empty() or not (pr["box"] as AABB).has_point(p):
		return d
	for k in caps.size() / 2:
		var a: Vector4 = caps[k * 2]
		var b: Vector4 = caps[k * 2 + 1]
		var pa := p - Vector3(a.x, a.y, a.z)
		var ba := Vector3(b.x - a.x, b.y - a.y, b.z - a.z)
		var h := clampf(pa.dot(ba) / maxf(ba.length_squared(), 1e-8), 0.0, 1.0)
		d = maxf(d, a.w - (pa - ba * h).length())
	return d


## Distancia con signo a un triángulo 2D (negativa dentro), de Inigo Quilez.
static func _tri2d(p: Vector2, p0: Vector2, p1: Vector2, p2: Vector2) -> float:
	var e0 := p1 - p0
	var e1 := p2 - p1
	var e2 := p0 - p2
	var v0 := p - p0
	var v1 := p - p1
	var v2 := p - p2
	# Aristas degeneradas: sin división por cero; signo ±1 (signf(0) anulaba la forma).
	var pq0 := v0 - e0 * clampf(v0.dot(e0) / maxf(e0.dot(e0), 1e-8), 0.0, 1.0)
	var pq1 := v1 - e1 * clampf(v1.dot(e1) / maxf(e1.dot(e1), 1e-8), 0.0, 1.0)
	var pq2 := v2 - e2 * clampf(v2.dot(e2) / maxf(e2.dot(e2), 1e-8), 0.0, 1.0)
	var s := -1.0 if (e0.x * e2.y - e0.y * e2.x) < 0.0 else 1.0
	var d0 := Vector2(pq0.dot(pq0), s * (v0.x * e0.y - v0.y * e0.x))
	var d1 := Vector2(pq1.dot(pq1), s * (v1.x * e1.y - v1.y * e1.x))
	var d2 := Vector2(pq2.dot(pq2), s * (v2.x * e2.y - v2.y * e2.x))
	var dmin := Vector2(minf(minf(d0.x, d1.x), d2.x), minf(minf(d0.y, d1.y), d2.y))
	return -sqrt(maxf(dmin.x, 0.0)) * (-1.0 if dmin.y < 0.0 else 1.0)


## Perfil del escote en pico (1 en el centro, 0 a partir del semiancho w): el vértice se
## redondea con un valor absoluto suave y los hombros del pico se funden con el cuello.
static func _vee_profile(x: float, w: float) -> float:
	var hw := maxf(w, 1e-4)
	var r := hw * VEE_SOFT
	var sabs := sqrt(x * x + r * r) - r
	var k := clampf(1.0 - sabs / hw, 0.0, 1.0)
	return lerpf(k, k * k * (3.0 - 2.0 * k), 0.5)
