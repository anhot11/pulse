class_name CameraRig
extends Camera3D
## Cámara con encuadres por acción y transiciones suaves (amortiguación crítica).

const SHOTS := {
	"full": {"pos": Vector3(0.0, 1.02, 3.55), "look": Vector3(0.0, 0.9, 0.0), "fov": 40.0},
	# Alias unificado con "full": la Sala comparte exactamente la misma distancia que el resto de cuartos.
	"living_wide": {"pos": Vector3(0.0, 1.02, 3.55), "look": Vector3(0.0, 0.9, 0.0), "fov": 40.0},
	# Cara algo por debajo del centro: la tarjeta de necesidades ocupa el tercio superior.
	"face": {"pos": Vector3(0.28, 1.68, 1.25), "look": Vector3(0.0, 1.58, 0.0), "fov": 38.0},
	"bath": {"pos": Vector3(0.0, 1.18, 2.75), "look": Vector3(0.0, 1.04, 0.0), "fov": 40.0},
	"play": {"pos": Vector3(0.0, 1.35, 3.85), "look": Vector3(0.0, 1.16, 0.25), "fov": 42.0},
	# Relativo al centro del dormitorio: cama en (-0.2, 0.5, -1.1), cabeza hacia -X.
	"sleep": {"pos": Vector3(-0.15, 2.2, 0.75), "look": Vector3(-0.72, 0.68, -1.1), "fov": 40.0},
	# Cocina: torso, mostrador y plato.
	# Desde arriba para ver la comida sobre el plato.
	"kitchen": {"pos": Vector3(0.16, 1.92, 2.75), "look": Vector3(-0.04, 1.06, 0.2), "fov": 40.0},
	# Hospital (primera partida): mamá con bebé sobre el panel inferior.
	"hospital": {"pos": Vector3(0.1, 1.25, 2.55), "look": Vector3(0.05, 0.85, 0.1), "fov": 42.0},
	# Gym exterior del patio (relativo al centro del patio).
	"gym": {"pos": Vector3(1.48, 1.32, 3.25), "look": Vector3(1.48, 0.96, 0.45), "fov": 42.0},
	# La calle: cliente y repartidor delante de la puerta (relativo a la calle).
	"street": {"pos": Vector3(0.12, 1.45, 5.3), "look": Vector3(0.04, 0.86, 0.0), "fov": 40.0},
	# Mirar estrellas acostado en la manta del patio (plano contrapicado al cielo).
	"stargaze": {"pos": Vector3(-0.6, 0.65, 2.45), "look": Vector3(-0.15, 3.25, -2.0), "fov": 60.0},
}

var shots: Dictionary = SHOTS.duplicate(true)
var shot := "full"
var _pos := Vector3.ZERO
var _look := Vector3.ZERO
var _fov := 40.0
var _vel_pos := Vector3.ZERO
var _vel_look := Vector3.ZERO
var _sway_t := 0.0
## Amplitud actual del balanceo de "cámara en mano" (se funde al cambiar de plano).
var _sway_k := 1.0
## Planos fijos (sentada, dormida, hospital): la cámara queda casi quieta.
const STILL_SHOTS := {"pc_sit": 0.06, "tv_sit": 0.06, "sleep": 0.05, "hospital": 0.08, "bed": 0.12, "stargaze": 0.15, "crawl": 0.4}
## Paso máximo del muelle: un pico de fotograma en Android no dispara ni pasa de largo.
const MAX_DT := 0.05
## Los planos se definen relativos al cuarto; la cámara sigue este X (suavizado).
var follow_x := 0.0
## Acercamiento del armario: escala el plano alrededor de su foco (solo planos con "focus").
const ZOOM_MIN := 0.8
const ZOOM_MAX := 2.0
var zoom := 1.0
## Últimos parámetros de fit_full y aspecto aplicado (para reencuadrar al rotar).
var _full_params: Dictionary = {}
var _last_aspect := -1.0
## Planos de cuarto a los que se ajusta suavemente FOV/distancia en horizontal.
const WIDE_SHOTS := {"bath": 3.5, "kitchen": 3.5, "play": 3.0, "gym": 3.5, "sleep": 3.0, "bed": 3.0}
## Lo que la interfaz no puede tapar en cada plano de acción (metros respecto al cuarto):
## punto alto (con "head", la coronilla del personaje) y punto bajo; "mode" es el modo del HUD.
const ACTION_KEEP := {
	"bath": {"mode": "bath", "head": true, "high": Vector3(0.0, 1.7, -0.15), "low": Vector3(0.0, 0.45, -0.15)},
	"kitchen": {"mode": "eat", "head": true, "high": Vector3(0.0, 1.7, 0.08), "low": Vector3(0.0, 0.88, 0.5)},
	# Pelota en su techo (BallGame.CEILING) y media pantorrilla.
	"play": {"mode": "play", "head": false, "high": Vector3(0.0, 2.2, 0.85), "low": Vector3(0.0, 0.25, 0.0)},
	# Barra de dominadas y pies.
	"gym": {"mode": "gym", "head": false, "high": Vector3(1.56, 2.15, 0.05), "low": Vector3(1.56, 0.0, 1.0)},
}
## Rango unificado de distancia de cuerpo entero para los 5 cuartos (evita ver 3 cuartos a la vez).
const PORTRAIT_DIST_MIN := 3.0
const PORTRAIT_DIST_MAX := 4.05
const LANDSCAPE_DIST_MIN := 2.65
const LANDSCAPE_DIST_MAX := 3.6
const ROOM_FOV_WIDE_ADD := 4.0


func _ready() -> void:
	_last_aspect = _aspect()
	_pos = _goal("pos")
	_look = _goal("look")
	_fov = _goal_fov()
	_apply()


## Aspecto actual del viewport (ancho / alto). Seguro antes de entrar al árbol.
func _aspect() -> float:
	var vp := get_viewport()
	if vp == null:
		return 9.0 / 16.0
	var sz := vp.get_visible_rect().size
	return sz.x / maxf(sz.y, 1.0)


## Verdadero cuando el viewport está en horizontal (landscape).
func is_landscape() -> bool:
	return _aspect() > 1.05


## Factor suave 0..1 desde vertical (<= 1.05) hasta horizontal panorámico (~1.8).
func _landscape_k() -> float:
	return clampf((_aspect() - 1.05) / 0.75, 0.0, 1.0)


## Actualiza el objetivo lateral X que la cámara sigue suavemente.
func set_follow_x(world_x: float) -> void:
	follow_x = world_x


## Ajusta el plano de cuerpo entero para que el personaje (de los pies a lo alto de
## la cabeza) quepa entre la tarjeta de necesidades y la barra inferior. Esa zona
## libre cambia con la proporción de la pantalla (16:9, 20:9, tableta, horizontal).
## Solo corta al plano nuevo la primera vez o al girar la pantalla; si no, llega con suavidad.
func fit_full(top_frac: float, bottom_frac: float, top_y: float, bottom_y := -0.04) -> void:
	var cut := _full_params.is_empty() or absf(_aspect() - _last_aspect) > 0.02
	_full_params = {"top_frac": top_frac, "bottom_frac": bottom_frac, "top_y": top_y, "bottom_y": bottom_y}
	var free := clampf(bottom_frac - top_frac, 0.45, 0.90)
	var k := _landscape_k()
	var base_fov: float = SHOTS["full"]["fov"]
	var fov_deg := base_fov + ROOM_FOV_WIDE_ADD * k
	var half_tan_2 := 2.0 * tan(deg_to_rad(fov_deg) * 0.5)
	var raw_dist := ((top_y - bottom_y) / free) / half_tan_2
	var dist_min := lerpf(PORTRAIT_DIST_MIN, LANDSCAPE_DIST_MIN, k)
	var dist_max := lerpf(PORTRAIT_DIST_MAX, LANDSCAPE_DIST_MAX, k)
	var dist := clampf(raw_dist, dist_min, dist_max)
	var vis_span := dist * half_tan_2  # alto real visible en el plano del personaje
	var mid_y := (top_y + bottom_y) * 0.5
	var mid_frac := (top_frac + bottom_frac) * 0.5
	var center_y := clampf(mid_y - (0.5 - mid_frac) * vis_span, 0.55, 1.12)
	var full_shot := {"pos": Vector3(0.0, center_y + 0.1 + 0.04 * k, dist), "look": Vector3(0.0, center_y, 0.0), "fov": fov_deg}
	shots["full"] = full_shot
	shots["living_wide"] = full_shot.duplicate(true)
	_last_aspect = _aspect()
	if cut and (shot == "full" or shot == "living_wide"):
		set_shot(shot, true)


## Coloca un plano de acción (baño, cocina, pelota, gym) para que lo importante quede entre
## top_frac y bottom_frac: se desplaza lo justo y solo se aleja si no cabe.
func fit_action(shot_name: String, top_frac: float, bottom_frac: float, head_top: float) -> void:
	var s: Dictionary = SHOTS[shot_name]
	var keep: Dictionary = ACTION_KEEP[shot_name]
	var pos: Vector3 = s["pos"]
	var look: Vector3 = s["look"]
	var fov_deg: float = float(s["fov"])
	var high: Vector3 = keep["high"]
	var low: Vector3 = keep["low"]
	if bool(keep["head"]):
		high.y = head_top
	var free := maxf(bottom_frac - top_frac, 0.3)
	# La perspectiva no es lineal: tres pasadas dejan el error por debajo del 1 %.
	for i in 3:
		var span_f := _frac_y(pos, look, fov_deg, low) - _frac_y(pos, look, fov_deg, high)
		pos = look + (pos - look) * maxf(span_f / free, 1.0)
		var shift := maxf(top_frac - _frac_y(pos, look, fov_deg, high), 0.0) \
				- maxf(_frac_y(pos, look, fov_deg, low) - bottom_frac, 0.0)
		var dy := shift * 2.0 * pos.distance_to(look) * tan(deg_to_rad(fov_deg) * 0.5)
		pos.y += dy
		look.y += dy
	shots[shot_name] = {"pos": pos, "look": look, "fov": fov_deg}


## Altura en pantalla (0 arriba, 1 abajo) de un punto visto desde un plano dado.
func _frac_y(pos: Vector3, look: Vector3, fov_deg: float, p: Vector3) -> float:
	var v := (p - pos) * Basis.looking_at(look - pos)
	return 0.5 - v.y / maxf(-v.z, 0.05) / (2.0 * tan(deg_to_rad(fov_deg) * 0.5))


func define_shot(shot_name: String, pos: Vector3, look: Vector3, fov_deg := 40.0) -> void:
	if shot_name == "living_wide":
		shots["living_wide"] = (shots["full"] as Dictionary).duplicate(true)
		return
	shots[shot_name] = {"pos": pos, "look": look, "fov": fov_deg}


## Plano que mete de `low_y` a `high_y` (y al menos `min_w` metros de ancho) en la franja
## libre de la pantalla, entre top_frac y bottom_frac. `tilt` eleva la cámara sobre el punto
## al que mira. El centro de la zona queda como foco: ahí se ancla el zoom.
func frame_zone(shot_name: String, low_y: float, high_y: float, min_w: float, top_frac: float,
		bottom_frac: float, tilt := 0.1, fov_deg := 40.0) -> void:
	var free := clampf(bottom_frac - top_frac, 0.3, 0.95)
	var view := get_viewport().get_visible_rect().size
	var aspect := view.x / maxf(view.y, 1.0)
	var span := maxf((high_y - low_y) / free, min_w / aspect)
	var dist := span / (2.0 * tan(deg_to_rad(fov_deg) * 0.5))
	var mid := (low_y + high_y) * 0.5
	var center_y := mid - (0.5 - (top_frac + bottom_frac) * 0.5) * span
	shots[shot_name] = {"pos": Vector3(0.0, maxf(center_y + tilt, 0.12), dist), "look": Vector3(0.0, center_y, 0.0),
		"fov": fov_deg, "focus": Vector3(0.0, mid, 0.0)}


func set_zoom(z: float) -> void:
	zoom = clampf(snappedf(z, 0.1), ZOOM_MIN, ZOOM_MAX)


## La cámara ya ha llegado al plano actual.
func settled(eps := 0.02) -> bool:
	return _pos.distance_to(_goal("pos")) < eps and _look.distance_to(_goal("look")) < eps


## FOV objetivo del plano actual (amplía suavemente en horizontal para mostrar más cuarto).
func _goal_fov() -> float:
	var key_shot := "full" if shot == "living_wide" else shot
	var s: Dictionary = shots[key_shot]
	var base_fov: float = float(s["fov"])
	if s.has("focus") or not WIDE_SHOTS.has(key_shot):
		return base_fov
	return base_fov + float(WIDE_SHOTS[key_shot]) * _landscape_k()


## Posición o punto de mira del plano actual, con el zoom, horizontal y cuarto aplicados.
func _goal(key: String) -> Vector3:
	var key_shot := "full" if shot == "living_wide" else shot
	var s: Dictionary = shots[key_shot]
	var p: Vector3 = s[key]
	if s.has("focus"):
		var f: Vector3 = s["focus"]
		p = f + (p - f) / zoom
		if key == "pos":
			p.y = maxf(p.y, 0.12)  # nunca bajo el suelo
	elif WIDE_SHOTS.has(key_shot):
		var k := _landscape_k()
		if k > 0.0:
			var base_fov: float = float(s["fov"])
			var adj_fov: float = base_fov + float(WIDE_SHOTS[key_shot]) * k
			var l: Vector3 = s["look"]
			if key == "pos":
				var ratio := tan(deg_to_rad(base_fov) * 0.5) / tan(deg_to_rad(adj_fov) * 0.5)
				p = Vector3(p.x, p.y + 0.04 * k, l.z + (p.z - l.z) * ratio)
	return p + Vector3(follow_x, 0, 0)


func set_shot(shot_name: String, instant := false) -> void:
	shot = shot_name
	if instant:
		_sway_k = float(STILL_SHOTS.get(shot, 1.0))
		_pos = _goal("pos")
		_look = _goal("look")
		_fov = _goal_fov()
		_vel_pos = Vector3.ZERO
		_vel_look = Vector3.ZERO
		_apply()


func _process(delta: float) -> void:
	var asp := _aspect()
	if _last_aspect > 0.0 and absf(asp - _last_aspect) > 0.02:
		_last_aspect = asp
		if not _full_params.is_empty():
			fit_full(float(_full_params["top_frac"]), float(_full_params["bottom_frac"]),
					float(_full_params["top_y"]), float(_full_params["bottom_y"]))
	# Subpasos de MAX_DT como mucho (y un pico de más de 4 pasos se descarta): el muelle
	# es estable en cualquier fotograma y conserva su velocidad aunque el móvil vaya lento.
	var dt := clampf(delta, 0.0, MAX_DT * 4.0)
	var goal_pos := _goal("pos")
	var goal_look := _goal("look")
	var left := dt
	while left > 1e-6:
		var h := minf(left, MAX_DT)
		_pos = _smooth(_pos, goal_pos, h, true)
		_look = _smooth(_look, goal_look, h, false)
		left -= h
	var goal_fov := _goal_fov()
	_fov = lerpf(_fov, goal_fov, 1.0 - exp(-dt * 3.0))
	var sway_goal: float = float(STILL_SHOTS.get(shot, 1.0))
	_sway_k = lerpf(_sway_k, sway_goal, 1.0 - exp(-dt * 2.5))
	_sway_t += dt
	_apply()


## Muelle críticamente amortiguado (solución exacta, igual a 30 que a 120 FPS): llega sin rebotar.
## El eje X responde más rápido (ω=22, tope 0.22 m): en vertical solo se ven unos 0.6 m a cada lado y al correr se salía.
## El paso se acota a MAX_DT para que un fotograma largo no lo vuelva inestable.
func _smooth(cur: Vector3, goal: Vector3, delta: float, is_pos: bool) -> Vector3:
	var vel := _vel_pos if is_pos else _vel_look
	var dt := clampf(delta, 0.0, MAX_DT)
	var ox := _smooth_1d(cur.x, goal.x, vel.x, dt, 22.0)
	var oy := _smooth_1d(cur.y, goal.y, vel.y, dt, 4.5)
	var oz := _smooth_1d(cur.z, goal.z, vel.z, dt, 4.5)
	var nx := clampf(ox.x, goal.x - 0.22, goal.x + 0.22)
	var out := Vector3(nx, oy.x, oz.x)
	var nv := Vector3(ox.y, oy.y, oz.y)
	if is_pos:
		_vel_pos = nv
	else:
		_vel_look = nv
	return out


func _smooth_1d(cur: float, goal: float, vel: float, dt: float, omega: float) -> Vector2:
	var x := omega * dt
	var e := exp(-x)
	var change := cur - goal
	var temp := (vel + change * omega) * dt
	var nv := (vel - temp * omega) * e
	return Vector2(goal + (change + temp) * e, nv)


func _apply() -> void:
	# Leve respiración de cámara en mano: dos armónicos no múltiplos por eje (sin bucle
	# visible), sutil en planos normales y casi nula en los planos fijos.
	var t := _sway_t
	var handheld := Vector3(
		sin(t * 0.7) * 0.0035 + sin(t * 1.73 + 0.6) * 0.0012,
		sin(t * 0.9 + 1.1) * 0.003 + sin(t * 2.11) * 0.001,
		0.0) * _sway_k
	global_position = _pos + handheld
	var to_look := _look - global_position
	# look_at falla si el objetivo coincide con la cámara o el eje es paralelo a UP.
	if to_look.length_squared() > 1e-8 and absf(to_look.normalized().dot(Vector3.UP)) < 0.999:
		look_at(_look, Vector3.UP)
	fov = _fov
