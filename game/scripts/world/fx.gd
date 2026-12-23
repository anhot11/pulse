class_name Fx
extends Node3D
## Efectos ligeros compatibles con gl_compatibility: lluvia de la ducha (hilos
## semitransparentes con regueros, gotas en lágrima, ondas en el plato, vapor y burbujas),
## destellos, letras "Z" flotantes y toalla mullida.

const WATER_SHADER := """
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled, specular_schlick_ggx;
uniform float speed = 3.2;
uniform float seed = 0.0;
uniform float strength = 1.0;
void fragment() {
	// Hilo de lluvia: UV.y crece hacia abajo. Cerca del rociador es continuo y al caer se
	// parte en gotas alargadas (tramos de longitud irregular que aceleran).
	float fall = UV.y * (1.35 - 0.35 * UV.y);
	float t = TIME * speed;
	float wob = sin(UV.y * 9.0 - t * 2.3 + seed * 5.1) * 0.16 * UV.y;
	float edge = 1.0 - abs(UV.x - 0.5 + wob) * 2.0;
	float s = sin(fall * 24.0 - t * 5.6 + seed * 7.0) * 0.5 + 0.5;
	float s2 = sin(fall * 57.0 - t * 10.3 + seed * 3.0) * 0.5 + 0.5;
	float beads = mix(1.0, smoothstep(0.12, 0.7, s * 0.65 + s2 * 0.35), smoothstep(0.05, 0.6, UV.y));
	float core = smoothstep(0.45, 0.95, edge);
	ALBEDO = mix(vec3(0.74, 0.89, 1.0), vec3(1.0), core * s2);
	ROUGHNESS = 0.05;
	SPECULAR = 0.9;
	ALPHA = (0.14 + 0.4 * beads) * smoothstep(0.0, 0.55, edge) * strength
			* smoothstep(0.0, 0.06, UV.y) * (1.0 - smoothstep(0.9, 1.0, UV.y));
	EMISSION = vec3(0.22, 0.3, 0.36) * (0.35 + 0.65 * core) * beads * strength;
}
"""

## Ondas concéntricas sobre el plato: cinco gotas que caen en puntos distintos, cada una con
## su anillo que se abre y se apaga. Sin texturas ni luces: solo distancias.
const RIPPLE_SHADER := """
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled, unshaded;
uniform float strength = 0.0;
vec2 hash2(float n) {
	// Hash aritmético: fract(sin(x) * k) pierde precisión en Mali.
	vec3 p3 = fract(vec3(n) * vec3(0.1031, 0.1030, 0.0973));
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.xx + p3.yz) * p3.zy);
}
void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float a = 0.0;
	float shade = 0.0;
	for (int i = 0; i < 5; i++) {
		float fi = float(i);
		float ph = TIME * (0.85 + fi * 0.07) + fi * 0.37;
		float k = fract(ph);
		// Cada ciclo la gota cae en otro sitio (el índice se acota: precisión en móvil).
		vec2 c = (hash2(mod(floor(ph), 61.0) + fi * 17.0 + 1.0) - 0.5) * 0.95;
		float d = length(p - c);
		float r = k * 0.62;
		float w = 0.03 + k * 0.03;
		float ring = 1.0 - smoothstep(0.0, w, abs(d - r));
		float ring2 = 1.0 - smoothstep(0.0, w * 0.8, abs(d - r * 0.58));
		// Valle azulado justo por dentro de la cresta: se lee también sobre el plato blanco.
		float dip = 1.0 - smoothstep(0.0, w * 1.4, abs(d - r + w * 1.5));
		float fade = (1.0 - k) * (1.0 - k);
		a += (ring + ring2 * 0.55) * fade;
		shade += (dip + ring2 * 0.4) * fade;
	}
	float mask = 1.0 - smoothstep(0.62, 1.0, length(p));
	ALBEDO = mix(vec3(0.3, 0.56, 0.72), vec3(0.93, 0.98, 1.0), clamp(a / (a + shade + 0.05), 0.0, 1.0));
	ALPHA = clamp(a * 0.5 + shade * 0.6 + 0.08, 0.0, 0.75) * mask * strength;
}
"""

## Golpe cómico de tebeo en un solo quad: onda expansiva nítida con eco interior, líneas
## radiales de «pop» y una nubecita festoneada. `k` avanza de 0 a 1 y todo se apaga solo.
const POP_SHADER := """
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled, unshaded;
uniform float k = 1.0;
uniform float turn = 0.0;
uniform float power = 1.0;
uniform vec3 tint : source_color = vec3(1.0, 0.6, 0.7);
uniform vec3 puff : source_color = vec3(1.0, 0.95, 0.9);
void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float r = length(p);
	float a = atan(p.y, p.x) + turn;
	float e = 1.0 - (1.0 - k) * (1.0 - k) * (1.0 - k);
	float out_k = 1.0 - k;
	// Onda: borde fino que se abre deprisa y se afila; el eco va por dentro, más tenue.
	float R = mix(0.14, 0.62, e) * mix(0.8, 1.0, power);
	float w = mix(0.075, 0.012, e);
	float ring = 1.0 - smoothstep(w * 0.55, w, abs(r - R));
	float echo = 1.0 - smoothstep(w * 0.3, w * 0.7, abs(r - R * 0.7));
	// Doce rayos alternos (largo y corto) que nacen en la onda y se encogen hacia fuera.
	float s = a / 6.2831853 * 12.0;
	float id = floor(s);
	float across = abs(fract(s) - 0.5) * 6.2831853 / 12.0 * r;
	float len = mix(0.27, 0.16, mod(id, 2.0)) * power;
	float from = R + 0.05 + 0.1 * e;
	float along = (r - from) / max(len * (1.0 - 0.6 * e), 0.001);
	float line = step(0.0, along) * step(along, 1.0)
			* (1.0 - smoothstep(0.55, 1.0, across / (0.046 * (1.0 - along * 0.75) * (0.45 + out_k * 0.55))));
	// Nubecita: contorno de lóbulos, translúcida y solo al principio.
	float lobes = mix(0.14, 0.44, e) * (0.82 + 0.18 * abs(sin(a * 3.5)));
	float cloud = (1.0 - smoothstep(lobes * 0.72, lobes, r)) * 0.42 * out_k * out_k;
	float ink = clamp(ring + line, 0.0, 1.0);
	float fade = 1.0 - smoothstep(0.55, 1.0, k);
	ALBEDO = mix(puff, mix(tint, vec3(1.0), ring * 0.35 * out_k), clamp(ink + echo * 0.6, 0.0, 1.0));
	ALPHA = clamp(max(max(ink * 0.95, echo * 0.4), cloud), 0.0, 1.0) * fade;
}
"""

const STREAMS := 14
## Altura de la película de agua sobre el plato de ducha (House: plato a 1,2 cm).
const TRAY_Y := 0.0175
const ZZZ_COUNT := 3
const ZZZ_PERIOD := 4.2  # segundos que tarda cada letra en nacer, subir y desvanecerse
const TOWEL_W := 0.34
const TERRY_SCALE := 0.024  # metros que cubre la textura del rizo (bucles de 3 mm)
const POP_TIME := 0.42

var sparkles: CPUParticles3D
var splash: CPUParticles3D
var steam: CPUParticles3D
var bubbles: CPUParticles3D
var zzz: Node3D  # contenedor de las tres letras (la posición es el arranque del vuelo)
var towel: Node3D
var water: Node3D

var _steam_low: CPUParticles3D
var _ripple: MeshInstance3D
var _ripple_mat: ShaderMaterial
var _towel_mats: Array[StandardMaterial3D] = []
var _towel_t := 0.0
var _zzz_t := 0.0
var _zzz_k := 0.0  # 0 oculto … 1 visible (fundido de entrada y salida)
var _zzz_on := false
var _letters: Array[Label3D] = []
## Humor de la última nalgada (lo fija Human.react_spank): elige colores y partículas.
static var impact_mood := "shy"
var _pop: MeshInstance3D
var _pop_mat: ShaderMaterial
var _pop_tw: Tween
var _pop_bits: CPUParticles3D
var _pop_bits_mat: StandardMaterial3D
var _bath_t := 0.0  # segundos que quedan de «contexto de baño» desde la última llamada
var _bath_wet := false  # ya ha corrido el agua en este baño
var _bubble_auto := false
var _bubble_pulse := 0.0
var _streams: Array[MeshInstance3D] = []
var _water_mats: Array[ShaderMaterial] = []
var _water_on := 0.0
var _water_goal := 0.0


func _ready() -> void:
	sparkles = _make_sparkles()
	splash = _make_splash()
	steam = _make_steam()
	bubbles = _make_bubbles()
	_build_zzz()
	_build_towel()
	_build_water()
	_build_pop()
	refresh_quality()


func refresh_quality() -> void:
	var k := float(Graphics.q()["particles"])
	sparkles.amount = maxi(6, int(24 * k))
	splash.amount = maxi(10, int(46 * k))
	steam.amount = maxi(5, int(12 * k))
	_steam_low.amount = maxi(4, int(9 * k))
	bubbles.amount = maxi(6, int(16 * k))
	for m in _towel_mats:
		_apply_terry(m)


func _build_water() -> void:
	water = Node3D.new()
	add_child(water)
	var shader := Shader.new()
	shader.code = WATER_SHADER
	# Lluvia: hilos repartidos en espiral por toda la cara del rociador (ángulo áureo), con
	# grosor, longitud y velocidad propios para que no caigan a la vez.
	for i in STREAMS:
		var a := float(i) * 2.39996
		var r := 0.088 * sqrt((float(i) + 0.5) / float(STREAMS))
		var mi := MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = Vector2(0.006 + float(i % 3) * 0.0016, 1.0)
		mi.mesh = q
		var m := ShaderMaterial.new()
		m.shader = shader
		m.set_shader_parameter("seed", float(i) * 1.37)
		m.set_shader_parameter("speed", 2.5 + float((i * 5) % 7) * 0.22)
		m.set_shader_parameter("strength", 0.0)
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.set_meta("off", Vector2(cos(a) * r, sin(a) * r))
		mi.set_meta("drop", float((i * 3) % 5) * 0.012)
		water.add_child(mi)
		_streams.append(mi)
		_water_mats.append(m)
	# Ondas en el plato: un solo plano, visible únicamente con el agua abierta.
	var ripple_shader := Shader.new()
	ripple_shader.code = RIPPLE_SHADER
	_ripple_mat = ShaderMaterial.new()
	_ripple_mat.shader = ripple_shader
	_ripple = MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(0.98, 0.86)
	_ripple.mesh = pm
	_ripple.material_override = _ripple_mat
	_ripple.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	water.add_child(_ripple)
	water.visible = false


## Coloca el chorro desde el rociador hasta lo alto de la cabeza (no atraviesa el cuerpo).
func set_water(from: Vector3, to_y: float, on: bool) -> void:
	_water_goal = 1.0 if on else 0.0
	water.position = from
	var length := maxf(0.1, from.y - to_y)
	for mi in _streams:
		var off: Vector2 = mi.get_meta("off")
		var l := length + float(mi.get_meta("drop"))
		# El cono se abre ligeramente al caer.
		mi.position = Vector3(off.x * 1.25, -l * 0.5 - 0.02, off.y * 1.25)
		mi.scale = Vector3(1, l, 1)
		mi.rotation = Vector3(-off.y * 0.5 / l, 0, off.x * 0.5 / l)
	_ripple.position = Vector3(0.0, TRAY_Y - from.y, 0.1)
	splash.global_position = Vector3(from.x, to_y + 0.02, from.z)
	splash.emitting = on
	_bath_t = 0.3
	_bath_wet = _bath_wet or on
	if steam:
		steam.global_position = Vector3(from.x, maxf(0.9, to_y - 0.35), from.z)
		_steam_low.global_position = Vector3(from.x, 0.42, from.z + 0.12)
		if on:
			steam.visible = true
			steam.emitting = true
			_steam_low.visible = true
			_steam_low.emitting = true
		else:
			clear_steam()
	# Pompas de jabón mientras se ducha y se enjabona; con la toalla ya no nacen más.
	if _bath_wet and not towel.visible:
		set_bubbles(Vector3(from.x, maxf(0.7, to_y - 0.62), from.z + 0.16), true)
		_bubble_auto = true
	elif _bubble_auto and _bubble_pulse <= 0.0:
		set_bubbles(bubbles.global_position, false)


## Corta el vapor al instante y borra las partículas que quedaban (sin halo al secarse).
func clear_steam() -> void:
	for p: CPUParticles3D in [steam, _steam_low]:
		if p == null or not p.emitting:
			continue
		p.restart()
		p.emitting = false
		p.visible = false


## Pompas de jabón flotando alrededor de un punto. Al apagarlas dejan de nacer y las que
## quedan terminan de subir y estallan solas.
func set_bubbles(at: Vector3, on: bool) -> void:
	_bubble_auto = false
	bubbles.global_position = at
	if bubbles.emitting != on:
		bubbles.emitting = on


func water_level() -> float:
	return _water_on


func _process(delta: float) -> void:
	_update_zzz(delta)
	_update_bubbles(delta)
	if absf(_water_on - _water_goal) > 0.001:
		_water_on = move_toward(_water_on, _water_goal, delta * 3.0)
		water.visible = _water_on > 0.01
		for m in _water_mats:
			m.set_shader_parameter("strength", _water_on)
		_ripple_mat.set_shader_parameter("strength", _water_on)
	# Los hilos siempre de cara a la cámara (billboard en Y).
	var cam := get_viewport().get_camera_3d()
	if water.visible and cam:
		for mi in _streams:
			var to_cam := cam.global_position - mi.global_position
			mi.global_rotation.y = atan2(to_cam.x, to_cam.z)


# --- Letras Z ------------------------------------------------------------------------------

func _build_zzz() -> void:
	zzz = Node3D.new()
	zzz.visible = false
	add_child(zzz)
	# Nunito en su peso más grueso: letras redondas y rollizas, no hilos.
	var font := FontVariation.new()
	font.base_font = load("res://fonts/Nunito.ttf")
	font.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): 1000}
	var tints: Array[Color] = [Color("c3d4ff"), Color("d6c8ff"), Color("b4dcff")]
	for i in ZZZ_COUNT:
		var l := Label3D.new()
		l.text = "Z"
		l.font = font
		l.font_size = 96
		l.outline_size = 22
		l.modulate = tints[i % tints.size()]
		l.outline_modulate = Color("5560c4")
		l.pixel_size = 0.0015
		l.no_depth_test = false
		l.render_priority = 2
		l.outline_render_priority = 1
		l.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		zzz.add_child(l)
		_letters.append(l)


## Muestra u oculta las letras; `at` es un punto sobre la cabeza (se llama cada fotograma).
func show_zzz(at: Vector3, on: bool) -> void:
	if on:
		if not zzz.visible:
			_zzz_t = 0.0
			_zzz_k = 0.0
		zzz.visible = true
		zzz.position = at
	_zzz_on = on


## Cada letra nace pequeña junto a la almohada, sube en curva de S creciendo, se ladea un
## poco y se desvanece; las tres van desfasadas un tercio de ciclo.
func _update_zzz(delta: float) -> void:
	if not zzz.visible:
		return
	_zzz_k = move_toward(_zzz_k, 1.0 if _zzz_on else 0.0, delta * (1.2 if _zzz_on else 3.0))
	if not _zzz_on and _zzz_k <= 0.0:
		zzz.visible = false
		return
	_zzz_t += delta
	var cam := get_viewport().get_camera_3d()
	var face := cam.global_basis.orthonormalized() if cam else Basis.IDENTITY
	for i in _letters.size():
		var l := _letters[i]
		var u := _zzz_t / ZZZ_PERIOD - float(i) / float(ZZZ_COUNT)
		# Al empezar, cada letra espera su turno (no aparecen a medio vuelo).
		l.visible = u >= 0.0
		if u < 0.0:
			continue
		u = fmod(u, 1.0)
		var rise := lerpf(u, smoothstep(0.0, 1.0, u), 0.35)
		var sway := sin(u * TAU * 0.95 + 0.4) * (0.022 + 0.05 * u)
		l.position = Vector3(-0.15 + 0.2 * u, -0.17 + 0.46 * rise, 0.1) + face.x * sway
		var size := lerpf(0.3, 1.15, 1.0 - (1.0 - u) * (1.0 - u))
		var tilt := -0.16 + sin(u * TAU * 0.95 + 1.6) * 0.2
		l.global_basis = (face * Basis(Vector3.BACK, tilt)).scaled(Vector3.ONE * size)
		var a := smoothstep(0.0, 0.16, u) * (1.0 - smoothstep(0.62, 1.0, u)) * _zzz_k
		l.modulate.a = a
		l.outline_modulate.a = a * a * 0.6


# --- Toalla --------------------------------------------------------------------------------

## Toalla doblada de rizo: un paño grueso plegado sobre sí mismo (se ven las capas por el
## canto), una solapa delantera que cuelga y una cenefa tejida crema y salvia.
func _build_towel() -> void:
	towel = Node3D.new()
	towel.visible = false
	add_child(towel)
	var coral := _terry_mat(Color("b85648"))
	var cream := _terry_mat(Color("f5ebe0"))
	var sage := _terry_mat(Color("6d9b83"))
	# Perfil (z, y) del pliegue exterior: sube por detrás, rodea el lomo y baja por delante.
	var outer: Array[Vector2] = [Vector2(-0.027, -0.06), Vector2(-0.03, -0.02), Vector2(-0.029, 0.025)]
	for k in 7:
		var a := PI - PI * float(k) / 6.0
		outer.append(Vector2(cos(a) * 0.028, 0.045 + sin(a) * 0.024))
	outer.append_array([Vector2(0.031, 0.02), Vector2(0.033, -0.02), Vector2(0.03, -0.06)])
	# Relleno: la vuelta interior del paño, visible por los cantos y por debajo.
	var inner: Array[Vector2] = [Vector2(-0.006, 0.05), Vector2(-0.011, 0.02), Vector2(-0.011, -0.03)]
	for k in 5:
		var a := PI + PI * float(k) / 4.0
		inner.append(Vector2(cos(a) * 0.011, -0.054 + sin(a) * 0.011))
	inner.append_array([Vector2(0.011, -0.03), Vector2(0.011, 0.02), Vector2(0.006, 0.05)])
	# Solapa: nace en el lomo y cuelga por delante, algo más estrecha y más larga.
	var flap: Array[Vector2] = [Vector2(-0.012, 0.083), Vector2(0.012, 0.087), Vector2(0.034, 0.073),
		Vector2(0.046, 0.045), Vector2(0.05, 0.01), Vector2(0.051, -0.025), Vector2(0.05, -0.06), Vector2(0.046, -0.092)]
	var body := SurfaceTool.new()
	body.begin(Mesh.PRIMITIVE_TRIANGLES)
	_cloth_strip(body, outer, 0.0125, TOWEL_W, 0.0022)
	_cloth_strip(body, inner, 0.0095, TOWEL_W * 0.965, 0.0015)
	_cloth_strip(body, flap, 0.0085, TOWEL_W * 0.8, 0.003)
	_towel_piece(body, coral)
	# Cenefa: bandas que abrazan la solapa (mismo recorrido, un milímetro más gruesas).
	var band := SurfaceTool.new()
	band.begin(Mesh.PRIMITIVE_TRIANGLES)
	_cloth_strip(band, _slice(flap, 0.66, 0.8), 0.0114, TOWEL_W * 0.803, 0.003)
	_towel_piece(band, cream)
	var thin := SurfaceTool.new()
	thin.begin(Mesh.PRIMITIVE_TRIANGLES)
	_cloth_strip(thin, _slice(flap, 0.585, 0.615), 0.0111, TOWEL_W * 0.802, 0.003)
	_cloth_strip(thin, _slice(flap, 0.845, 0.875), 0.0111, TOWEL_W * 0.802, 0.003)
	_towel_piece(thin, sage)


func _towel_piece(st: SurfaceTool, mat: Material) -> void:
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	towel.add_child(mi)


func _terry_mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.94
	# Pelusa del rizo: un borde claro suave en la silueta.
	m.rim_enabled = true
	m.rim = 0.2
	m.rim_tint = 0.8
	_apply_terry(m)
	_towel_mats.append(m)
	return m


## Algodón anclado al objeto: la toalla se mueve con las manos y la trama va con ella. Sobre
## el perfil "cotton" se pone el bucle del rizo (64 px): bucle menudo y relieve suave, para que
## se lea tejido y mullido, no empedrado.
func _apply_terry(m: StandardMaterial3D) -> void:
	Pbr.apply_std(m, "cotton", TERRY_SCALE, 1.0)
	if not m.has_meta("terry_color"):
		m.set_meta("terry_color", m.get_meta("pbr_color", m.albedo_color))
	if _terry_albedo == null:
		_make_terry()
	m.albedo_color = m.get_meta("terry_color")
	m.albedo_texture = _terry_albedo
	m.uv1_triplanar = true
	m.uv1_world_triplanar = false
	m.uv1_scale = Vector3.ONE / TERRY_SCALE
	m.normal_enabled = Pbr.full()
	m.normal_texture = _terry_normal if Pbr.full() else null
	m.normal_scale = 0.42
	m.roughness_texture = null
	m.roughness = 0.94


## Bucles de rizo al tresbolillo, en mosaico: albedo (huecos en sombra) y normal.
static func _make_terry() -> void:
	var px := 64
	var cells := 8.0
	var hs: Array[float] = []
	for y in px:
		for x in px:
			var v := float(y) / px * cells
			var row := floorf(v)
			var u := float(x) / px * cells + 0.5 * fmod(row, 2.0)
			var col := fposmod(floorf(u), cells)
			# Cada bucle tiene su altura y se tuerce un poco.
			var rnd := fposmod(sin(col * 12.99 + row * 78.23) * 43758.5, 1.0)
			var p := Vector2(u - floorf(u) - 0.5 + (rnd - 0.5) * 0.45, v - row - 0.5 + (fposmod(rnd * 7.3, 1.0) - 0.5) * 0.4)
			hs.append(maxf(0.0, 1.0 - p.length_squared() * 3.2) * (0.6 + 0.4 * rnd))
	var alb := Image.create_empty(px, px, false, Image.FORMAT_RGB8)
	var nrm := Image.create_empty(px, px, false, Image.FORMAT_RGB8)
	for y in px:
		for x in px:
			var h := hs[y * px + x]
			var g := lerpf(0.9, 1.0, smoothstep(0.0, 0.75, h))
			alb.set_pixel(x, y, Color(g, g, g))
			var dx := hs[y * px + (x + 1) % px] - hs[y * px + (x + px - 1) % px]
			var dy := hs[((y + 1) % px) * px + x] - hs[((y + px - 1) % px) * px + x]
			var nv := Vector3(-dx * 2.4, dy * 2.4, 1.0).normalized()
			nrm.set_pixel(x, y, Color(nv.x * 0.5 + 0.5, nv.y * 0.5 + 0.5, nv.z * 0.5 + 0.5))
	alb.generate_mipmaps()
	nrm.generate_mipmaps()
	_terry_albedo = ImageTexture.create_from_image(alb)
	_terry_normal = ImageTexture.create_from_image(nrm)


static var _terry_albedo: ImageTexture
static var _terry_normal: ImageTexture


## Tramo [u0, u1] (fracciones de longitud) de un perfil.
static func _slice(path: Array[Vector2], u0: float, u1: float) -> Array[Vector2]:
	var total := 0.0
	for i in path.size() - 1:
		total += path[i].distance_to(path[i + 1])
	var out: Array[Vector2] = []
	for k in 5:
		var want := total * lerpf(u0, u1, float(k) / 4.0)
		var acc := 0.0
		for i in path.size() - 1:
			var d := path[i].distance_to(path[i + 1])
			if acc + d >= want or i == path.size() - 2:
				out.append(path[i].lerp(path[i + 1], clampf((want - acc) / maxf(d, 0.0001), 0.0, 1.0)))
				break
			acc += d
	return out


## Paño grueso: recorre el perfil (z, y) con grosor 2·half, extremos vueltos en media caña y
## cantos laterales redondeados. `puff` es la ondulación mullida de la superficie.
static func _cloth_strip(st: SurfaceTool, path: Array[Vector2], half: float, width: float, puff: float) -> void:
	# Contorno cerrado de la sección: puntos de la línea media y su dirección hacia fuera.
	var mids: Array[Vector2] = []
	var dirs: Array[Vector2] = []
	var n := path.size()
	var normals: Array[Vector2] = []
	for i in n:
		var t := (path[mini(i + 1, n - 1)] - path[maxi(i - 1, 0)]).normalized()
		normals.append(Vector2(-t.y, t.x))
	for i in n:
		mids.append(path[i])
		dirs.append(normals[i])
	for k in range(1, 4):
		mids.append(path[n - 1])
		dirs.append(normals[n - 1].rotated(-PI * float(k) / 4.0))
	for i in range(n - 1, -1, -1):
		mids.append(path[i])
		dirs.append(-normals[i])
	for k in range(1, 4):
		mids.append(path[0])
		dirs.append((-normals[0]).rotated(-PI * float(k) / 4.0))
	# Columnas a lo ancho: apretadas en los cantos, donde el grosor cae en cuarto de círculo.
	var xs: Array[float] = []
	var ks: Array[float] = []
	var hw := width * 0.5
	for k in 4:
		var q := PI * 0.5 * float(k) / 4.0
		xs.append(-hw + half * (1.0 - cos(q)))
		ks.append(sin(q))
	for k in 11:
		xs.append(lerpf(-hw + half, hw - half, float(k) / 10.0))
		ks.append(1.0)
	for k in range(3, -1, -1):
		xs.append(hw - half * (1.0 - cos(PI * 0.5 * float(k) / 4.0)))
		ks.append(sin(PI * 0.5 * float(k) / 4.0))
	var m := mids.size()
	var verts: Array[Vector3] = []
	for c in xs.size():
		var x := xs[c]
		for i in m:
			var wave := sin(x * 41.0 + mids[i].y * 23.0) * 0.6 + sin(x * 23.0 - mids[i].y * 47.0 + 1.7) * 0.4
			var p := mids[i] + dirs[i] * (half + puff * wave) * ks[c]
			verts.append(Vector3(x, p.y, p.x))
	for c in xs.size() - 1:
		for i in m:
			var a := verts[c * m + i]
			var b := verts[(c + 1) * m + i]
			var d := verts[c * m + (i + 1) % m]
			var e := verts[(c + 1) * m + (i + 1) % m]
			for v: Vector3 in [a, b, d, d, b, e]:
				st.add_vertex(v)


## Toalla doblada sostenida entre ambas palmas frente al pecho (nunca tapa el rostro).
## `a` y `b` son las muñecas izquierda y derecha.
func set_towel(on: bool, a := Vector3.ZERO, b := Vector3.ZERO) -> void:
	towel.visible = on
	if not on:
		return
	_towel_t += get_process_delta_time()
	var x := a - b
	if x.length() < 0.01:
		x = Vector3.RIGHT
	var xn := x.normalized()
	var up := Vector3.UP - xn * Vector3.UP.dot(xn)
	up = up.normalized() if up.length() > 0.01 else Vector3.UP
	var fwd := xn.cross(up)
	# Cabeceo lento: el paño pesa y se balancea un poco al frotar.
	var pitch := 0.14 + 0.07 * sin(_towel_t * 3.7)
	var basis_t := Basis(xn, up, fwd) * Basis(Vector3.RIGHT, pitch)
	# El ancho sigue a la separación de las manos sin deformar el grosor.
	var sx := clampf(x.length() / 0.37, 0.85, 1.12)
	towel.global_basis = basis_t * Basis.from_scale(Vector3(sx, 1.0, 0.82))
	# Entre las palmas y el pecho: los dedos quedan por delante, sujetando los bordes.
	towel.global_position = (a + b) * 0.5 - fwd * 0.045 + up * 0.012


# --- Agua, vapor y pompas ------------------------------------------------------------------

func _make_splash() -> CPUParticles3D:
	var p := CPUParticles3D.new()
	var mesh := QuadMesh.new()
	mesh.size = Vector2(0.02, 0.031)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_keep_scale = true
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = drop_texture()
	mesh.material = m
	p.mesh = mesh
	p.amount = 46
	p.lifetime = 0.55
	p.lifetime_randomness = 0.35
	p.emitting = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.06
	p.direction = Vector3.UP
	p.spread = 75.0
	p.gravity = Vector3(0, -6.0, 0)
	p.initial_velocity_min = 0.3
	p.initial_velocity_max = 1.15
	p.scale_amount_min = 0.45
	p.scale_amount_max = 1.35
	p.color_ramp = _ramp([0.0, 0.12, 0.7, 1.0], [Color(1, 1, 1, 0.0), Color(1, 1, 1, 0.95),
		Color(0.92, 0.97, 1.0, 0.8), Color(0.9, 0.96, 1.0, 0.0)])
	add_child(p)
	return p


func _make_sparkles() -> CPUParticles3D:
	var p := CPUParticles3D.new()
	var mesh := QuadMesh.new()
	mesh.size = Vector2(0.05, 0.05)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_texture = load("res://ui/icons/star.svg")
	m.vertex_color_use_as_albedo = true
	mesh.material = m
	p.mesh = mesh
	p.amount = 24
	p.lifetime = 1.0
	p.one_shot = true
	p.explosiveness = 0.9
	p.emitting = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.1
	p.direction = Vector3.UP
	p.spread = 80.0
	p.gravity = Vector3(0, -1.5, 0)
	p.initial_velocity_min = 0.6
	p.initial_velocity_max = 1.3
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.4
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1, 0.95, 0.6, 1))
	ramp.set_color(1, Color(1, 0.7, 1.0, 0))
	p.color_ramp = ramp
	add_child(p)
	return p


func burst_sparkles(at: Vector3) -> void:
	sparkles.global_position = at
	sparkles.restart()
	sparkles.emitting = true
	# En el baño (o recién salida), los destellos arrastran unas pompas.
	if _bath_wet:
		_bubble_pulse = 0.7
		set_bubbles(at, true)
		_bubble_auto = true


## Golpe cómico y sus partículas: nodos únicos creados al arrancar (sin tirones por compilar
## el shader en pleno juego) que se reinician en cada impacto.
func _build_pop() -> void:
	var shader := Shader.new()
	shader.code = POP_SHADER
	_pop_mat = ShaderMaterial.new()
	_pop_mat.shader = shader
	_pop_mat.render_priority = 2
	_pop = MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(0.62, 0.62)
	_pop.mesh = q
	_pop.material_override = _pop_mat
	_pop.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_pop.visible = false
	add_child(_pop)
	var p := CPUParticles3D.new()
	var bit := QuadMesh.new()
	bit.size = Vector2(0.05, 0.05)
	_pop_bits_mat = StandardMaterial3D.new()
	_pop_bits_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_pop_bits_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	_pop_bits_mat.billboard_keep_scale = true
	_pop_bits_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_pop_bits_mat.vertex_color_use_as_albedo = true
	_pop_bits_mat.albedo_texture = pop_texture(5, 0.5)
	_pop_bits_mat.render_priority = 3
	bit.material = _pop_bits_mat
	p.mesh = bit
	p.one_shot = true
	p.explosiveness = 0.95
	p.emitting = false
	p.lifetime_randomness = 0.3
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.06
	p.direction = Vector3.UP
	p.spread = 95.0
	p.angle_min = -40.0
	p.angle_max = 40.0
	# Aparecen de golpe y se encogen hasta desaparecer.
	var shrink := Curve.new()
	shrink.max_value = 1.2
	shrink.add_point(Vector2(0.0, 0.5))
	shrink.add_point(Vector2(0.12, 1.15))
	shrink.add_point(Vector2(0.55, 0.9))
	shrink.add_point(Vector2(1.0, 0.0))
	p.scale_amount_curve = shrink
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)
	_pop_bits = p


## Impacto cómico (nalgada): onda, rayos de «pop» y partículas según el humor. Sin `mood`
## explícito usa `impact_mood` (o "angry" si se pide).
func burst_impact(at: Vector3, angry := false, mood := "") -> void:
	var kind := mood if mood != "" else ("angry" if angry else impact_mood)
	var tint := Color("ff7f96")
	var puff := Color("fff1ea")
	var power := 1.0
	var bits: Array[Color] = [Color("fff0b0"), Color("ff9fae")]
	var tex := pop_texture(5, 0.5)
	var amount := 12
	var life := 0.6
	var speed := Vector2(0.55, 1.15)
	var fall := -1.6
	var spin := 160.0
	match kind:
		"angry":
			# Chispas de cuatro puntas, rápidas y muy cortas.
			tint = Color("ff4a32")
			puff = Color("ffd9b8")
			bits = [Color("ffd05a"), Color("ff3a1e")]
			tex = pop_texture(4, 0.26)
			amount = 16
			life = 0.42
			speed = Vector2(0.9, 1.9)
			fall = -2.6
			spin = 320.0
		"tired":
			# Pocas estrellas apagadas que se dejan caer.
			tint = Color("9aa6c4")
			puff = Color("e6e9f2")
			power = 0.7
			bits = [Color("c9cfe2"), Color("8a93b4")]
			amount = 7
			life = 0.8
			speed = Vector2(0.2, 0.5)
			fall = -0.9
			spin = 50.0
		"happy", "playful":
			tint = Color("ffb02e")
			puff = Color("fff6d8")
			bits = [Color("fff3a0"), Color("ffa24a")]
			amount = 14
	_pop_mat.set_shader_parameter("tint", tint)
	_pop_mat.set_shader_parameter("puff", puff)
	_pop_mat.set_shader_parameter("power", power)
	_pop_mat.set_shader_parameter("turn", randf() * TAU)
	_pop_mat.set_shader_parameter("k", 0.0)
	_pop.visible = true
	_pop.global_position = at
	var cam := get_viewport().get_camera_3d()
	if cam:
		# De cara a la cámara y unos centímetros por delante: el cuerpo no corta el dibujo.
		var to_cam := (cam.global_position - at).normalized()
		_pop.global_position = at + to_cam * 0.16
		_pop.global_basis = cam.global_basis.orthonormalized()
	if _pop_tw:
		_pop_tw.kill()
	_pop_tw = create_tween()
	_pop_tw.tween_method(func(v: float) -> void: _pop_mat.set_shader_parameter("k", v), 0.0, 1.0, POP_TIME)
	_pop_tw.tween_callback(_pop.hide)
	_pop_bits_mat.albedo_texture = tex
	_pop_bits.amount = maxi(4, int(amount * float(Graphics.q()["particles"])))
	_pop_bits.lifetime = life
	_pop_bits.initial_velocity_min = speed.x
	_pop_bits.initial_velocity_max = speed.y
	_pop_bits.gravity = Vector3(0, fall, 0)
	_pop_bits.angular_velocity_min = -spin
	_pop_bits.angular_velocity_max = spin
	var last := bits[1]
	_pop_bits.color_ramp = _ramp([0.0, 0.5, 1.0], [bits[0], last, Color(last.r, last.g, last.b, 0.0)])
	_pop_bits.global_position = _pop.global_position
	_pop_bits.restart()
	_pop_bits.emitting = true


static var _pop_tex := {}


## Estrella blanca de `points` puntas (32 px) con contorno algo más oscuro; `inner` es el
## radio de los valles (0,5 = estrella rolliza; 0,25 = chispa afilada). Se cachea.
static func pop_texture(points: int, inner: float) -> ImageTexture:
	if _pop_tex.has(points):
		return _pop_tex[points]
	var px := 32
	var img := Image.create_empty(px, px, false, Image.FORMAT_RGBA8)
	for y in px:
		for x in px:
			var p := Vector2((float(x) + 0.5) / px * 2.0 - 1.0, (float(y) + 0.5) / px * 2.0 - 1.0)
			# Distancia con signo aproximada al borde recto entre una punta y un valle.
			var sector := PI / float(points)
			var a := absf(fposmod(p.angle() + PI * 0.5 + sector, sector * 2.0) - sector)
			var q := Vector2(cos(a), sin(a)) * p.length()
			var tip := Vector2(0.94, 0.0)
			var valley := Vector2(cos(sector), sin(sector)) * 0.94 * inner
			var n := (valley - tip).orthogonal().normalized()
			var d := (q - tip).dot(n)
			if (Vector2.ZERO - tip).dot(n) > 0.0:
				d = -d
			var cover := clampf(-d * px * 0.5 + 0.5, 0.0, 1.0)
			var g := lerpf(0.72, 1.0, smoothstep(0.03, 0.14, -d))
			img.set_pixel(x, y, Color(g, g, g, cover))
	img.generate_mipmaps()
	var t := ImageTexture.create_from_image(img)
	_pop_tex[points] = t
	return t


## Vapor en dos alturas: bocanadas altas junto a la cabeza y una bruma baja, más ancha y lenta.
func _make_steam() -> CPUParticles3D:
	_steam_low = _steam_layer(Vector2(0.52, 0.42), 9, 3.0, Vector3(0.36, 0.1, 0.24), 0.24)
	_steam_low.initial_velocity_min = 0.08
	_steam_low.initial_velocity_max = 0.2
	_steam_low.gravity = Vector3(0, 0.1, 0)
	return _steam_layer(Vector2(0.38, 0.38), 12, 2.4, Vector3(0.28, 0.15, 0.22), 0.32)


func _steam_layer(size: Vector2, amount: int, life: float, box: Vector3, alpha: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	var q := QuadMesh.new()
	q.size = size
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.billboard_keep_scale = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true
	# Bocanada radial suave: sin textura el quad se veía como un cuadrado gris.
	m.albedo_texture = radial_texture(32, 1.9)
	m.albedo_color = Color(0.96, 0.98, 1.0, alpha)
	q.material = m
	p.mesh = q
	p.amount = amount
	p.lifetime = life
	p.lifetime_randomness = 0.25
	p.emitting = false
	p.visible = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = box
	p.direction = Vector3.UP
	p.spread = 24.0
	p.gravity = Vector3(0, 0.18, 0)
	p.initial_velocity_min = 0.16
	p.initial_velocity_max = 0.36
	p.angle_min = -180.0
	p.angle_max = 180.0
	p.angular_velocity_min = -14.0
	p.angular_velocity_max = 14.0
	p.scale_amount_min = 0.75
	p.scale_amount_max = 1.3
	# Cada bocanada se abre al subir; nace y muere transparente.
	var grow := Curve.new()
	grow.add_point(Vector2(0.0, 0.55))
	grow.add_point(Vector2(1.0, 1.0))
	p.scale_amount_curve = grow
	p.color_ramp = _ramp([0.0, 0.3, 0.6, 1.0], [Color(1, 1, 1, 0.0), Color(1, 1, 1, 1.0),
		Color(1, 1, 1, 0.7), Color(1, 1, 1, 0.0)])
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)
	return p


func _make_bubbles() -> CPUParticles3D:
	var p := CPUParticles3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(0.044, 0.044)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.billboard_keep_scale = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = bubble_texture()
	q.material = m
	p.mesh = q
	p.amount = 16
	p.lifetime = 2.8
	p.lifetime_randomness = 0.4
	p.emitting = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(0.34, 0.3, 0.12)
	p.direction = Vector3.UP
	p.spread = 50.0
	p.gravity = Vector3(0, 0.06, 0)
	p.initial_velocity_min = 0.05
	p.initial_velocity_max = 0.17
	p.scale_amount_min = 0.35
	p.scale_amount_max = 1.25
	# Se infla al nacer y se hincha un poco justo antes de estallar.
	var grow := Curve.new()
	grow.max_value = 1.2
	grow.add_point(Vector2(0.0, 0.2))
	grow.add_point(Vector2(0.18, 1.0))
	grow.add_point(Vector2(0.93, 1.0))
	grow.add_point(Vector2(1.0, 1.18))
	p.scale_amount_curve = grow
	p.color_ramp = _ramp([0.0, 0.15, 0.92, 1.0], [Color(1, 1, 1, 0.0), Color(1, 1, 1, 0.9),
		Color(1, 1, 1, 0.8), Color(1, 1, 1, 0.0)])
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)
	return p


## Fin del contexto de baño: main deja de llamar a set_water() y las pompas se apagan solas.
func _update_bubbles(delta: float) -> void:
	_bubble_pulse = maxf(0.0, _bubble_pulse - delta)
	_bath_t = maxf(0.0, _bath_t - delta)
	if _bath_t > 0.0 or _bubble_pulse > 0.0:
		return
	_bath_wet = false
	if _bubble_auto:
		set_bubbles(bubbles.global_position, false)


static func _ramp(offsets: Array[float], colors: Array[Color]) -> Gradient:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array(offsets)
	g.colors = PackedColorArray(colors)
	return g


## Gota en lágrima de 32 px: punta arriba, base redonda translúcida, borde más denso y un
## brillo especular pequeño.
static func drop_texture() -> ImageTexture:
	var px := 32
	var img := Image.create_empty(px, px, false, Image.FORMAT_RGBA8)
	for y in px:
		for x in px:
			var p := Vector2((float(x) + 0.5) / px * 2.0 - 1.0, (float(y) + 0.5) / px * 2.0 - 1.0)
			# Semiancho de la gota a cada altura: cúbica en la punta, círculo en la base.
			var hw := 0.0
			if p.y > 0.3:
				hw = sqrt(maxf(0.0, 0.62 * 0.62 - (p.y - 0.3) * (p.y - 0.3)))
			elif p.y > -0.95:
				hw = 0.62 * sin(PI * 0.5 * pow((p.y + 0.95) / 1.25, 1.35))
			var k := absf(p.x) / maxf(hw, 0.001)
			var cover := clampf((hw - absf(p.x)) * px * 0.5, 0.0, 1.0)
			var rim := smoothstep(0.45, 1.0, maxf(k, clampf((p.y - 0.3) / 0.62, 0.0, 1.0)))
			var glint := 1.0 - smoothstep(0.08, 0.24, p.distance_to(Vector2(-0.2, 0.16)))
			var low := 1.0 - smoothstep(0.1, 0.34, p.distance_to(Vector2(0.16, 0.56)))
			var c := Color(0.74, 0.89, 1.0).lerp(Color(0.56, 0.78, 0.96), rim * 0.6).lerp(Color.WHITE, clampf(glint + low * 0.45, 0.0, 1.0))
			var a := cover * clampf(0.4 + rim * 0.45 + glint + low * 0.25, 0.0, 1.0)
			img.set_pixel(x, y, Color(c.r, c.g, c.b, a))
	return ImageTexture.create_from_image(img)


## Pompa de jabón de 32 px: hueca, con anillo fino irisado y un punto de brillo blanco.
static func bubble_texture() -> ImageTexture:
	var px := 32
	var img := Image.create_empty(px, px, false, Image.FORMAT_RGBA8)
	for y in px:
		for x in px:
			var p := Vector2((float(x) + 0.5) / px * 2.0 - 1.0, (float(y) + 0.5) / px * 2.0 - 1.0)
			var r := p.length()
			var ring := smoothstep(0.62, 0.86, r) * (1.0 - smoothstep(0.88, 0.97, r))
			var film := (1.0 - smoothstep(0.86, 0.95, r)) * 0.1
			var hue := fposmod(p.angle() / TAU + r * 0.35, 1.0)
			var c := Color.from_hsv(hue, 0.38, 1.0)
			var glint := 1.0 - smoothstep(0.07, 0.22, p.distance_to(Vector2(-0.36, -0.4)))
			var back := (1.0 - smoothstep(0.05, 0.16, p.distance_to(Vector2(0.42, 0.4)))) * 0.6
			c = c.lerp(Color.WHITE, clampf(glint + back, 0.0, 1.0))
			img.set_pixel(x, y, Color(c.r, c.g, c.b, clampf(ring * 0.95 + film + glint + back, 0.0, 1.0)))
	return ImageTexture.create_from_image(img)


## Textura blanca con caída radial (alpha = (1 - r)^power): vapor y estrellas redondas.
static func radial_texture(px: int, power: float) -> ImageTexture:
	var img := Image.create_empty(px, px, false, Image.FORMAT_RGBA8)
	var half := float(px) * 0.5
	for y in px:
		for x in px:
			var r := Vector2(float(x) + 0.5 - half, float(y) + 0.5 - half).length() / half
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, pow(clampf(1.0 - r, 0.0, 1.0), power)))
	return ImageTexture.create_from_image(img)
