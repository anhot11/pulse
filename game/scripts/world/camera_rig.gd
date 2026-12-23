class_name CameraRig
extends Camera3D
## Cámara con encuadres por acción y transiciones suaves (amortiguación crítica).

const SHOTS := {
	"full": {"pos": Vector3(0.0, 1.02, 3.75), "look": Vector3(0.0, 0.9, 0.0), "fov": 40.0},
	# Cara algo por debajo del centro: la tarjeta de necesidades ocupa el tercio superior.
	"face": {"pos": Vector3(0.28, 1.68, 1.25), "look": Vector3(0.0, 1.58, 0.0), "fov": 38.0},
	"bath": {"pos": Vector3(0.0, 1.22, 2.55), "look": Vector3(0.0, 1.08, 0.0), "fov": 40.0},
	"play": {"pos": Vector3(0.0, 1.5, 5.1), "look": Vector3(0.0, 1.3, 0.4), "fov": 42.0},
	# Relativo al centro del dormitorio: cama en (-0.2, 0.5, -1.1), cabeza hacia -X.
	"sleep": {"pos": Vector3(-0.15, 2.2, 0.75), "look": Vector3(-0.72, 0.68, -1.1), "fov": 40.0},
	# Cocina: torso, mostrador y plato.
	# Desde arriba para ver la comida sobre el plato.
	"kitchen": {"pos": Vector3(0.2, 2.0, 2.45), "look": Vector3(-0.08, 1.08, 0.25), "fov": 40.0},
	# Hospital (primera partida): mamá con bebé sobre el panel inferior.
	"hospital": {"pos": Vector3(0.1, 1.25, 2.55), "look": Vector3(0.05, 0.85, 0.1), "fov": 42.0},
	# Gym exterior del patio (relativo al centro del patio).
	"gym": {"pos": Vector3(1.48, 1.32, 3.25), "look": Vector3(1.48, 0.96, 0.45), "fov": 42.0},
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
const STILL_SHOTS := {"pc_sit": 0.06, "tv_sit": 0.06, "sleep": 0.05, "hospital": 0.08, "bed": 0.12, "stargaze": 0.15}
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
const WIDE_SHOTS := {"living_wide": 6.0, "bath": 5.0, "kitchen": 5.0, "play": 5.0, "gym": 5.0, "sleep": 4.0}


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
func fit_full(top_frac: float, bottom_frac: float, top_y: float, bottom_y := -0.04) -> void:
	_full_params = {"top_frac": top_frac, "bottom_frac": bottom_frac, "top_y": top_y, "bottom_y": bottom_y}
	var free := clampf(bottom_frac - top_frac, 0.3, 0.95)
	var k := _landscape_k()
	var base_fov: float = SHOTS["full"]["fov"]
	var fov_deg := base_fov + 7.0 * k
	var span := (top_y - bottom_y) / free  # alto del mundo visible en el plano del personaje
	var dist := span / (2.0 * tan(deg_to_rad(fov_deg) * 0.5))
	var center_y := top_y - (0.5 - top_frac) * span
	shots["full"] = {"pos": Vector3(0.0, center_y + 0.1 + 0.04 * k, dist), "look": Vector3(0.0, center_y, 0.0), "fov": fov_deg}
	_last_aspect = _aspect()
	if shot == "full":
		set_shot("full", true)


func define_shot(shot_name: String, pos: Vector3, look: Vector3, fov_deg := 40.0) -> void:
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
	var s: Dictionary = shots[shot]
	var base_fov: float = float(s["fov"])
	if s.has("focus") or not WIDE_SHOTS.has(shot):
		return base_fov
	return base_fov + float(WIDE_SHOTS[shot]) * _landscape_k()


## Posición o punto de mira del plano actual, con el zoom, horizontal y cuarto aplicados.
func _goal(key: String) -> Vector3:
	var s: Dictionary = shots[shot]
	var p: Vector3 = s[key]
	if s.has("focus"):
		var f: Vector3 = s["focus"]
		p = f + (p - f) / zoom
		if key == "pos":
			p.y = maxf(p.y, 0.12)  # nunca bajo el suelo
	elif WIDE_SHOTS.has(shot):
		var k := _landscape_k()
		if k > 0.0:
			var base_fov: float = float(s["fov"])
			var adj_fov: float = base_fov + float(WIDE_SHOTS[shot]) * k
			var l: Vector3 = s["look"]
			if shot == "living_wide":
				if key == "look":
					p = Vector3(lerpf(p.x, p.x * 0.4, k), p.y + 0.04 * k, p.z - 0.1 * k)
				elif key == "pos":
					var ratio := tan(deg_to_rad(base_fov) * 0.5) / tan(deg_to_rad(adj_fov) * 0.5)
					p = Vector3(p.x, p.y + 0.06 * k, l.z + (p.z - l.z) * ratio)
			elif key == "pos":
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


## Muelle críticamente amortiguado (aproximación polinómica de exp(-ωt)): llega sin rebotar.
## El eje X responde más rápido (ω=12, tope 0.42 m) para no cortar al personaje al correr.
## El paso se acota a MAX_DT para que un fotograma largo no lo vuelva inestable.
func _smooth(cur: Vector3, goal: Vector3, delta: float, is_pos: bool) -> Vector3:
	var vel := _vel_pos if is_pos else _vel_look
	var dt := clampf(delta, 0.0, MAX_DT)
	var ox := _smooth_1d(cur.x, goal.x, vel.x, dt, 12.0)
	var oy := _smooth_1d(cur.y, goal.y, vel.y, dt, 4.5)
	var oz := _smooth_1d(cur.z, goal.z, vel.z, dt, 4.5)
	var nx := clampf(ox.x, goal.x - 0.42, goal.x + 0.42)
	var out := Vector3(nx, oy.x, oz.x)
	var nv := Vector3(ox.y, oy.y, oz.y)
	if is_pos:
		_vel_pos = nv
	else:
		_vel_look = nv
	return out


func _smooth_1d(cur: float, goal: float, vel: float, dt: float, omega: float) -> Vector2:
	var x := omega * dt
	var e := 1.0 / (1.0 + x + 0.48 * x * x + 0.235 * x * x * x)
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
