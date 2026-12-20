class_name CameraRig
extends Camera3D
## Cámara con encuadres por acción y transiciones suaves (amortiguación crítica).

const SHOTS := {
	"full": {"pos": Vector3(0.0, 1.02, 3.75), "look": Vector3(0.0, 0.9, 0.0), "fov": 40.0},
	# Cara algo por debajo del centro: la tarjeta de necesidades ocupa el tercio superior.
	"face": {"pos": Vector3(0.28, 1.68, 1.25), "look": Vector3(0.0, 1.58, 0.0), "fov": 38.0},
	"bath": {"pos": Vector3(0.0, 1.22, 2.55), "look": Vector3(0.0, 1.08, 0.0), "fov": 40.0},
	"play": {"pos": Vector3(0.0, 1.62, 5.0), "look": Vector3(0.0, 1.55, 0.4), "fov": 42.0},
	"sleep": {"pos": Vector3(0.1, 1.9, 2.05), "look": Vector3(-0.5, 0.3, 0.15), "fov": 40.0},
}

var shot := "full"
var _pos := Vector3.ZERO
var _look := Vector3.ZERO
var _fov := 40.0
var _vel_pos := Vector3.ZERO
var _vel_look := Vector3.ZERO
var _sway_t := 0.0


func _ready() -> void:
	var s: Dictionary = SHOTS[shot]
	_pos = s["pos"]
	_look = s["look"]
	_fov = s["fov"]
	_apply()


func set_shot(shot_name: String, instant := false) -> void:
	shot = shot_name
	if instant:
		var s: Dictionary = SHOTS[shot]
		_pos = s["pos"]
		_look = s["look"]
		_fov = s["fov"]
		_vel_pos = Vector3.ZERO
		_vel_look = Vector3.ZERO
		_apply()


func _process(delta: float) -> void:
	var s: Dictionary = SHOTS[shot]
	var goal_pos: Vector3 = s["pos"]
	var goal_look: Vector3 = s["look"]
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
