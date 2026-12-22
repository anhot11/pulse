class_name GarmentShape
extends RefCounted
## Forma de una prenda como función de distancia con signo (positiva = cubierto) sobre
## las coordenadas normalizadas de BodyMap. Claves (todas opcionales):
##   waist [u, delante, detrás, lado]  límite superior (pantalones, faldas, braguitas)
##   hem   [u, delante, detrás, lado]  límite inferior del tronco (camisetas, tops)
##   neck  [u, delante, detrás, lado]  escote (límite superior de las prendas de arriba)
##   vee   [profundidad, semiancho]    escote en pico
##   sleeve t                          manga hasta t del brazo (0.5 codo, 1 muñeca)
##   armhole r                         sisa: descubre una esfera alrededor del hombro
##   leg   t                           pernera hasta t de la pierna (0.5 rodilla, 1 tobillo)
##   leg_top t                         la pierna empieza en t (medias)
##   brief [u, x0, inclinación, trasera]  corte de braguita en las ingles
##   window [u_lo, u_hi, lado]         aberturas laterales (trikini)
##   open  [semiancho, u_desde, apertura]  delantera abierta (batas)
##   cups  [alto, bajo, semiancho]     copas triangulares (en el shader, bordes nítidos)
##   straps [[x, u, ref, donde], ...]  tirantes: recorridos sobre la superficie
##                                     (ref "bust"/"under"/""; donde 0 detrás, 1 delante, 2 hombro)
##   prims_only true                   solo copas y tirantes (sin región por vértice)
##   sheer "sides"|"sleeves"|"midriff"|"all"  paneles de tul (nunca en zonas íntimas)
## Las distancias van en unidades normalizadas (≈ 0.5 m por unidad).

const FAR := 9.0
## Radio de redondeo de las esquinas de las copas (unidades normalizadas, ≈ 1 cm).
const CUP_ROUND := 0.022
## Suavizado del vértice del escote en pico (fracción del semiancho).
const VEE_SOFT := 0.22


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
		if not shape.has("sleeve"):
			return -FAR
		d = (float(shape["sleeve"]) - m.ta[i]) * m.arm_len
	elif part == 2:
		if shape.has("leg"):
			d = (float(shape["leg"]) - m.tl[i]) * m.leg_len
			if shape.has("leg_top"):
				d = minf(d, (m.tl[i] - float(shape["leg_top"])) * m.leg_len)
		elif not shape.has("brief"):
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
		if shape.has("window"):
			var w: Array = shape["window"]
			var inside := minf(minf(u - float(w[0]), float(w[1]) - u), (nx - float(w[2])) * 0.25)
			d = minf(d, -inside)
		if shape.has("open"):
			var o: Array = shape["open"]
			if z > 0.0 and u > float(o[1]):
				var hw: float = float(o[0]) + (u - float(o[1])) * float(o[2])
				d = minf(d, absf(x) - hw)
	if shape.has("neck"):
		var neck := _mod(shape["neck"], nx, nz)
		if shape.has("vee") and z > 0.0:
			var v: Array = shape["vee"]
			neck -= float(v[0]) * _vee_profile(x, float(v[1]))
		d = minf(d, neck - u)
	if shape.has("armhole") and part == 0:
		var s := Vector3(absf(x), u, z)
		d = minf(d, s.distance_to(Vector3(absf(m.shoulder.x), m.shoulder.y, m.shoulder.z)) - float(shape["armhole"]))
	return d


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
				rr = minf(CUP_ROUND, inr * 0.45)
				var k := (inr - rr) / inr
				apex = inc + (apex - inc) * k
				b1 = inc + (b1 - inc) * k
				b2 = inc + (b2 - inc) * k
			tris.append(Vector4(apex.x, apex.y, b1.x, b1.y))
			tris.append(Vector4(b2.x, b2.y, 0.02, rr))
	if shape.has("straps"):
		var r: float = shape.get("strap_r", 0.022)
		for path: Array in shape["straps"]:
			for s in [1.0, -1.0]:
				var prev := Vector4.ZERO
				for k in path.size():
					var pt: Array = path[k]
					var x := float(pt[0])
					var u := float(pt[1])
					if pt.size() > 2 and str(pt[2]) == "bust":
						x = m.bust.x - 0.015 + x
						u = m.bust.y + u
					elif pt.size() > 2 and str(pt[2]) == "under":
						u = m.underbust_u + u
					var where: int = int(pt[3]) if pt.size() >= 4 else 1
					var p := _surface(m, s * x, u, where)
					var cur := Vector4(p.x, p.y, p.z, r)
					if k > 0:
						caps.append(prev)
						caps.append(cur)
					prev = cur
	return {"tris": tris, "caps": caps}


## Punto de la piel del tronco más cercano a (x, u): delante (1), detrás (0) o, con 2,
## lo alto del hombro en esa x (para que el tirante pase por encima y no por dentro).
static func _surface(m: BodyMap, x: float, u: float, where: int) -> Vector3:
	var best := 1e9
	var bi := -1
	if where == 2:
		var top := -1e9
		for i in m.vcount:
			if m.part[i] != 0 or absf(m.px[i] - x) > 0.02 or m.pu[i] > u + 0.12 or m.pu[i] < u - 0.25:
				continue
			if m.pu[i] > top:
				top = m.pu[i]
				bi = i
		return Vector3(m.px[bi], m.pu[bi], m.pz[bi]) if bi >= 0 else Vector3(x, u, 0.0)
	var front := where == 1
	for i in m.vcount:
		if m.part[i] != 0 or (m.pz[i] > 0.0) != front:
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
	var tris: Array = pr["tris"]
	for k in tris.size() / 2:
		var a: Vector4 = tris[k * 2]
		var b: Vector4 = tris[k * 2 + 1]
		# Copa redondeada (b.w = radio) cortada por delante con una intersección continua.
		var cup := maxf(b.w, 0.0) - _tri2d(Vector2(p.x, p.y), Vector2(a.x, a.y), Vector2(a.z, a.w), Vector2(b.x, b.y))
		d = maxf(d, minf(cup, p.z - b.z))
	var caps: Array = pr["caps"]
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
