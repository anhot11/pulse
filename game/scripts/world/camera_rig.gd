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
## Los planos se definen relativos al cuarto; la cámara sigue este X (suavizado).
var follow_x := 0.0


func _ready() -> void:
	var s: Dictionary = shots[shot]
	_pos = s["pos"] + Vector3(follow_x, 0, 0)
	_look = s["look"] + Vector3(follow_x, 0, 0)
	_fov = s["fov"]
	_apply()


## Ajusta el plano de cuerpo entero para que el personaje (de los pies a lo alto de
## la cabeza) quepa entre la tarjeta de necesidades y la barra inferior. Esa zona
## libre cambia con la proporción de la pantalla (16:9, 20:9, tableta).
## La cámara mantiene la altura (KEEP_HEIGHT), así que basta con la fracción vertical.
func fit_full(top_frac: float, bottom_frac: float, top_y: float, bottom_y := -0.04) -> void:
	var free := clampf(bottom_frac - top_frac, 0.3, 0.95)
	var fov_deg: float = SHOTS["full"]["fov"]
	var span := (top_y - bottom_y) / free  # alto del mundo visible en el plano del personaje
	var dist := span / (2.0 * tan(deg_to_rad(fov_deg) * 0.5))
	var center_y := top_y - (0.5 - top_frac) * span
	shots["full"] = {"pos": Vector3(0.0, center_y + 0.1, dist), "look": Vector3(0.0, center_y, 0.0), "fov": fov_deg}
	if shot == "full":
		set_shot("full", true)


func define_shot(shot_name: String, pos: Vector3, look: Vector3, fov_deg := 40.0) -> void:
	shots[shot_name] = {"pos": pos, "look": look, "fov": fov_deg}


func set_shot(shot_name: String, instant := false) -> void:
	shot = shot_name
	if instant:
		var s: Dictionary = shots[shot]
		_pos = s["pos"] + Vector3(follow_x, 0, 0)
		_look = s["look"] + Vector3(follow_x, 0, 0)
		_fov = s["fov"]
		_vel_pos = Vector3.ZERO
		_vel_look = Vector3.ZERO
		_apply()


func _process(delta: float) -> void:
	var s: Dictionary = shots[shot]
	var goal_pos: Vector3 = s["pos"] + Vector3(follow_x, 0, 0)
	var goal_look: Vector3 = s["look"] + Vector3(follow_x, 0, 0)
	_pos = _smooth(_pos, goal_pos, delta, true)
	_look = _smooth(_look, goal_look, delta, false)
	_fov = lerpf(_fov, s["fov"], clampf(delta * 3.0, 0.0, 1.0))
	_sway_t += delta
	_apply()


## Muelle críticamente amortiguado: llega sin rebotar.
func _smooth(cur: Vector3, goal: Vector3, delta: float, is_pos: bool) -> Vector3:
	var omega := 4.0
	var vel := _vel_pos if is_pos else _vel_look
	var x := omega * delta
	var e := 1.0 / (1.0 + x + 0.48 * x * x + 0.235 * x * x * x)
	var change := cur - goal
	var temp := (vel + change * omega) * delta
	vel = (vel - temp * omega) * e
	var out := goal + (change + temp) * e
	if is_pos:
		_vel_pos = vel
	else:
		_vel_look = vel
	return out


func _apply() -> void:
	# Leve respiración de cámara en mano para dar vida al plano.
	var handheld := Vector3(sin(_sway_t * 0.7) * 0.006, sin(_sway_t * 0.9) * 0.005, 0.0)
	global_position = _pos + handheld
	look_at(_look, Vector3.UP)
	fov = _fov
