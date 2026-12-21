extends SceneTree
## Genera las texturas PBR procedurales de la casa (512 px, cíclicas): albedo, normal y
## rugosidad para suelo de madera, pared, azulejos, tela del sofá, ropa de cama,
## encimera y las telas de la ropa de dormir (algodón del pijama y satén del camisón).
## Se ejecuta en la CI antes de importar (tools/ci/gen_assets.sh):
##   godot --headless -s res://tools/gen_textures.gd
## Escribe también los .import con compresión VRAM (ETC2/ASTC en Android).
## El albedo es neutro (gris): el color lo pone el material, así la misma textura
## sirve para habitaciones de distinto color.

const N := 512
const OUT := "res://assets/gen/tex"
const KINDS := ["wood", "wall", "tiles", "fabric", "bed", "stone", "cotton", "satin"]

var _rng := RandomNumberGenerator.new()


func _init() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var t0 := Time.get_ticks_msec()
	for kind: String in KINDS:
		_rng.seed = hash(kind)
		var maps: Dictionary = call("_" + kind)
		_save(kind, maps)
	print("PULSE_TEXTURES ok=%d ms=%d" % [KINDS.size(), Time.get_ticks_msec() - t0])
	quit(0)


# --- Ruido de valor periódico (cíclico en ambos ejes) -------------------------------

func _lattice(px: int, py: int) -> PackedFloat32Array:
	var a := PackedFloat32Array()
	a.resize(px * py)
	for i in a.size():
		a[i] = _rng.randf()
	return a


## Ruido fractal cíclico: devuelve N*N valores en [0, 1]. px/py = celdas de la primera
## octava en x/y (distintas = ruido estirado, como la veta de la madera).
func _fbm(px: int, py: int, octaves := 4, gain := 0.5) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(N * N)
	out.fill(0.0)
	var amp := 1.0
	var total := 0.0
	var cx := px
	var cy := py
	for o in octaves:
		var lat := _lattice(cx, cy)
		var sx := float(cx) / N
		var sy := float(cy) / N
		for y in N:
			var fy := y * sy
			var iy := int(fy)
			var ty := fy - iy
			ty = ty * ty * (3.0 - 2.0 * ty)
			var r0 := (iy % cy) * cx
			var r1 := ((iy + 1) % cy) * cx
			var row := y * N
			for x in N:
				var fx := x * sx
				var ix := int(fx)
				var tx := fx - ix
				tx = tx * tx * (3.0 - 2.0 * tx)
				var x1 := (ix + 1) % cx
				var a := lerpf(lat[r0 + ix], lat[r0 + x1], tx)
				var b := lerpf(lat[r1 + ix], lat[r1 + x1], tx)
				out[row + x] += lerpf(a, b, ty) * amp
		total += amp
		amp *= gain
		cx *= 2
		cy *= 2
	for i in out.size():
		out[i] /= total
	return out


func _norm(a: PackedFloat32Array) -> PackedFloat32Array:
	var lo := 1e9
	var hi := -1e9
	for v in a:
		lo = minf(lo, v)
		hi = maxf(hi, v)
	var s := 1.0 / maxf(hi - lo, 1e-6)
	for i in a.size():
		a[i] = (a[i] - lo) * s
	return a


# --- Materiales ----------------------------------------------------------------------

## Tarima: 4 tablas por textura, juntas al tresbolillo, veta estirada y tono por pieza.
## Albedo: 0 = tono oscuro de la madera, 1 = claro (el shader mezcla los dos colores).
func _wood() -> Dictionary:
	var grain := _norm(_fbm(24, 2, 4, 0.55))
	var fine := _fbm(96, 6, 2)
	var alb := PackedFloat32Array()
	var h := PackedFloat32Array()
	var r := PackedFloat32Array()
	alb.resize(N * N)
	h.resize(N * N)
	r.resize(N * N)
	var pw := N / 4
	var joints: Array[float] = []
	var tone: Array[float] = []
	for p in 4:
		joints.append(_rng.randf_range(0.1, 0.9) * N)
		tone.append(_rng.randf())
		tone.append(_rng.randf())
	for y in N:
		for x in N:
			var p := x / pw
			var fx := float(x % pw) / pw
			var j: float = joints[p]
			var seg := 0 if y < j else 1
			var dj := absf(y - j)
			dj = minf(dj, N - dj)
			var i := y * N + x
			var g := grain[i]
			var rings := 0.5 + 0.5 * sin(g * 26.0 + fx * 1.5)
			var seam := smoothstep(0.0, 0.035, fx) * smoothstep(1.0, 0.965, fx) * smoothstep(0.0, 3.0, dj)
			var t: float = tone[p * 2 + seg]
			var v := clampf(0.25 + 0.5 * t + 0.2 * (rings - 0.5) + 0.12 * (fine[i] - 0.5), 0.0, 1.0)
			alb[i] = lerpf(0.0, v, 0.35 + 0.65 * seam)
			h[i] = seam * (0.75 + 0.12 * rings) + 0.05 * fine[i]
			r[i] = lerpf(0.82, 0.5 + 0.2 * rings, seam)
	return {"albedo": alb, "height": h, "rough": r, "strength": 3.0}


## Pared de yeso pintado: grano fino y ondulación muy suave.
func _wall() -> Dictionary:
	var low := _fbm(6, 6, 3)
	var fine := _fbm(32, 32, 2, 0.5)
	var alb := PackedFloat32Array()
	var h := PackedFloat32Array()
	var r := PackedFloat32Array()
	alb.resize(N * N)
	h.resize(N * N)
	r.resize(N * N)
	for i in N * N:
		# Yeso liso pintado: relieve muy suave (a 1 m no debe parecer gotelé).
		alb[i] = 0.95 + 0.03 * low[i] + 0.02 * (fine[i] - 0.5)
		h[i] = 0.5 * fine[i] + 0.5 * low[i]
		r[i] = 0.86 + 0.06 * fine[i]
	return {"albedo": alb, "height": h, "rough": r, "strength": 0.25}


## Azulejos: 2×2 piezas con junta, bisel y leve alabeo por pieza. La junta tiene
## rugosidad alta: el shader la usa como máscara para colorearla aparte.
func _tiles() -> Dictionary:
	var low := _fbm(4, 4, 2)
	var fine := _fbm(128, 128, 2)
	var alb := PackedFloat32Array()
	var h := PackedFloat32Array()
	var r := PackedFloat32Array()
	alb.resize(N * N)
	h.resize(N * N)
	r.resize(N * N)
	var cell := N / 2
	var tone: Array[float] = [_rng.randf(), _rng.randf(), _rng.randf(), _rng.randf()]
	for y in N:
		for x in N:
			var fx := float(x % cell) / cell
			var fy := float(y % cell) / cell
			var e := minf(minf(fx, 1.0 - fx), minf(fy, 1.0 - fy))
			var tile := smoothstep(0.022, 0.05, e)
			var id := (y / cell) * 2 + (x / cell)
			var i := y * N + x
			var tv: float = tone[id]
			alb[i] = lerpf(0.78 + 0.08 * fine[i], 0.95 + 0.04 * tv + 0.02 * low[i], tile)
			h[i] = tile * (0.8 + 0.1 * low[i]) + 0.04 * fine[i] * (1.0 - tile)
			r[i] = lerpf(0.9, 0.16 + 0.06 * low[i], tile)
	return {"albedo": alb, "height": h, "rough": r, "strength": 4.0}


## Tela tejida (sofá, cojines): urdimbre y trama alternas con pelusa.
func _fabric() -> Dictionary:
	var fuzz := _fbm(64, 64, 3, 0.6)
	var low := _fbm(8, 8, 2)
	var alb := PackedFloat32Array()
	var h := PackedFloat32Array()
	var r := PackedFloat32Array()
	alb.resize(N * N)
	h.resize(N * N)
	r.resize(N * N)
	const P := 8
	for y in N:
		for x in N:
			var cx := x / P
			var cy := y / P
			var fx := float(x % P) / P
			var fy := float(y % P) / P
			var warp := (cx + cy) % 2 == 0
			var prof := sin(PI * (fx if warp else fy))
			var along := 0.75 + 0.25 * sin(PI * (fy if warp else fx))
			var i := y * N + x
			var v := prof * along
			h[i] = 0.75 * v + 0.25 * fuzz[i]
			alb[i] = 0.82 + 0.12 * v + 0.05 * (fuzz[i] - 0.5) + 0.04 * (low[i] - 0.5)
			r[i] = 0.86 + 0.1 * (1.0 - v)
	return {"albedo": alb, "height": h, "rough": r, "strength": 3.0}


## Algodón de la ropa de cama: tejido fino y arrugas suaves.
func _bed() -> Dictionary:
	var wr := _norm(_fbm(4, 5, 4, 0.5))
	var fuzz := _fbm(128, 128, 2)
	var alb := PackedFloat32Array()
	var h := PackedFloat32Array()
	var r := PackedFloat32Array()
	alb.resize(N * N)
	h.resize(N * N)
	r.resize(N * N)
	for y in N:
		for x in N:
			var i := y * N + x
			var weave := 0.5 + 0.25 * (sin(x * PI * 0.5) + sin(y * PI * 0.5))
			# Arrugas: crestas suaves del ruido.
			var wrinkle := 1.0 - absf(wr[i] * 2.0 - 1.0)
			h[i] = 0.8 * wrinkle * wrinkle + 0.12 * weave + 0.08 * fuzz[i]
			alb[i] = 0.93 + 0.05 * wrinkle - 0.03 * (1.0 - weave)
			r[i] = 0.9 + 0.06 * fuzz[i]
	return {"albedo": alb, "height": h, "rough": r, "strength": 2.2}


## Encimera de cuarzo: base clara con motas oscuras y claras, pulida.
func _stone() -> Dictionary:
	var low := _fbm(6, 6, 3)
	var sp := _fbm(96, 96, 2, 0.4)
	var sp2 := _fbm(160, 160, 1)
	var alb := PackedFloat32Array()
	var h := PackedFloat32Array()
	var r := PackedFloat32Array()
	alb.resize(N * N)
	h.resize(N * N)
	r.resize(N * N)
	for i in N * N:
		var dark := smoothstep(0.7, 0.78, sp[i])
		var light := smoothstep(0.8, 0.86, sp2[i])
		alb[i] = clampf(0.88 + 0.06 * low[i] - 0.45 * dark + 0.1 * light, 0.0, 1.0)
		h[i] = 0.5 + 0.1 * low[i] - 0.15 * dark
		r[i] = 0.26 + 0.08 * low[i] + 0.12 * dark
	return {"albedo": alb, "height": h, "rough": r, "strength": 0.8}


## Algodón de pijama (popelín/franela fina): tafetán 1×1 de hilo grueso, pelusa suave y
## arrugas de uso muy suaves. Mate, con algo menos de rugosidad en la cresta del hilo.
func _cotton() -> Dictionary:
	var fuzz := _fbm(128, 128, 2, 0.6)
	var slub := _fbm(64, 4, 2)
	var wr := _norm(_fbm(3, 4, 3, 0.5))
	var alb := PackedFloat32Array()
	var h := PackedFloat32Array()
	var r := PackedFloat32Array()
	alb.resize(N * N)
	h.resize(N * N)
	r.resize(N * N)
	const P := 4
	for y in N:
		for x in N:
			var fx := float(x % P) / P
			var fy := float(y % P) / P
			var warp := (x / P + y / P) % 2 == 0
			var prof := sin(PI * (fx if warp else fy))
			var along := 0.8 + 0.2 * sin(PI * (fy if warp else fx))
			var i := y * N + x
			var v := prof * along
			# Hilo irregular (slub) en la trama y arrugas: crestas anchas del ruido.
			var irr := 0.85 + 0.3 * (slub[i] - 0.5)
			var wrinkle := 1.0 - absf(wr[i] * 2.0 - 1.0)
			h[i] = 0.55 * v * irr + 0.15 * fuzz[i] + 0.3 * wrinkle * wrinkle
			alb[i] = clampf(0.86 + 0.08 * v + 0.05 * (fuzz[i] - 0.5) + 0.04 * (irr - 0.85), 0.0, 1.0)
			r[i] = 0.84 + 0.1 * (1.0 - v) + 0.04 * fuzz[i]
	return {"albedo": alb, "height": h, "rough": r, "strength": 2.4}


## Satén de camisón: raso de 5 (los hilos de urdimbre flotan sobre 4 de trama), muy
## fino y liso; vetas largas de brillo en la dirección del hilo y ondulación suave.
func _satin() -> Dictionary:
	var streak := _fbm(64, 2, 3, 0.55)
	var low := _fbm(4, 3, 2)
	var alb := PackedFloat32Array()
	var h := PackedFloat32Array()
	var r := PackedFloat32Array()
	alb.resize(N * N)
	h.resize(N * N)
	r.resize(N * N)
	const P := 2
	for y in N:
		for x in N:
			var cx := x / P
			var cy := y / P
			var fy := float(y % P) / P
			# Punto de ligadura del raso: un cruce de cada 5, desplazado 2 por fila.
			var tie := (cx * 2 + cy) % 5 == 0
			var i := y * N + x
			var float_v := 0.75 + 0.25 * sin(PI * fy)
			var v := 0.35 if tie else float_v
			h[i] = 0.25 * v + 0.35 * streak[i] + 0.4 * low[i]
			alb[i] = clampf(0.9 + 0.05 * (streak[i] - 0.5) + 0.03 * (v - 0.7), 0.0, 1.0)
			r[i] = clampf(0.24 + 0.12 * (1.0 - v) + 0.1 * (streak[i] - 0.5), 0.0, 1.0)
	return {"albedo": alb, "height": h, "rough": r, "strength": 0.9}


# --- Salida ---------------------------------------------------------------------------

func _save(kind: String, maps: Dictionary) -> void:
	var alb: PackedFloat32Array = maps["albedo"]
	var h: PackedFloat32Array = maps["height"]
	var r: PackedFloat32Array = maps["rough"]
	var s: float = maps["strength"]
	var ab := PackedByteArray()
	var nb := PackedByteArray()
	var rb := PackedByteArray()
	ab.resize(N * N * 3)
	nb.resize(N * N * 3)
	rb.resize(N * N)
	for y in N:
		var yu := ((y + N - 1) % N) * N
		var yd := ((y + 1) % N) * N
		for x in N:
			var i := y * N + x
			var a := int(clampf(alb[i], 0.0, 1.0) * 255.0)
			ab[i * 3] = a
			ab[i * 3 + 1] = a
			ab[i * 3 + 2] = a
			# Normal por diferencias centrales con vuelta (cíclica); convención OpenGL.
			var xl := (x + N - 1) % N
			var xr := (x + 1) % N
			var dx := (h[y * N + xr] - h[y * N + xl]) * s
			var dy := (h[yd + x] - h[yu + x]) * s
			var n := Vector3(-dx, dy, 1.0).normalized()
			nb[i * 3] = int((n.x * 0.5 + 0.5) * 255.0)
			nb[i * 3 + 1] = int((n.y * 0.5 + 0.5) * 255.0)
			nb[i * 3 + 2] = int((n.z * 0.5 + 0.5) * 255.0)
			rb[i] = int(clampf(r[i], 0.0, 1.0) * 255.0)
	_write(kind + "_albedo", Image.create_from_data(N, N, false, Image.FORMAT_RGB8, ab), false)
	_write(kind + "_normal", Image.create_from_data(N, N, false, Image.FORMAT_RGB8, nb), true)
	_write(kind + "_rough", Image.create_from_data(N, N, false, Image.FORMAT_L8, rb), false)


func _write(file: String, img: Image, normal: bool) -> void:
	var path := "%s/%s.png" % [OUT, file]
	img.save_png(path)
	# Compresión VRAM con mipmaps (ETC2/ASTC en el móvil, S3TC/BPTC en escritorio).
	var imp := FileAccess.open(path + ".import", FileAccess.WRITE)
	imp.store_string("[remap]\n\nimporter=\"texture\"\ntype=\"CompressedTexture2D\"\n\n[params]\n\n"
		+ "compress/mode=2\ncompress/high_quality=false\ncompress/normal_map=%d\n" % (1 if normal else 2)
		+ "mipmaps/generate=true\nroughness/mode=0\ndetect_3d/compress_to=0\n")
	imp.close()
