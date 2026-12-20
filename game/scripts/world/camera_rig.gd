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

var shots: Dictionary = SHOTS.duplicate(true)
var shot := "full"
var _pos := Vector3.ZERO
var _look := Vector3.ZERO
var _fov := 40.0
var _vel_pos := Vector3.ZERO
var _vel_look := Vector3.ZERO
var _sway_t := 0.0


func _ready() -> void:
	var s: Dictionary = shots[shot]
	_pos = s["pos"]
	_look = s["look"]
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


func set_shot(shot_name: String, instant := false) -> void:
	shot = shot_name
	if instant:
		var s: Dictionary = shots[shot]
		_pos = s["pos"]
		_look = s["look"]
		_fov = s["fov"]
		_vel_pos = Vector3.ZERO
		_vel_look = Vector3.ZERO
		_apply()


func _process(delta: float) -> void:
	var s: Dictionary = shots[shot]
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
