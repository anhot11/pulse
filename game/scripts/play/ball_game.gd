class_name BallGame
extends Node3D
## Minijuego "toques": mantener la pelota en el aire tocándola. Física propia
## (determinista, sin motor), con rebote en paredes y sombra sobre el suelo.

signal hit(count: int)
signal ended(score: int)

const GRAVITY := 6.2
const RADIUS := 0.17
const Z := 0.85
const X_LIMIT := 1.05
const START_Y := 1.45
## Techo invisible: la pelota nunca sale del encuadre de la cámara de juego.
const CEILING := 2.2

const BALL_SHADER := """
shader_type spatial;
varying vec3 obj_pos;
void vertex() { obj_pos = VERTEX; }
void fragment() {
	vec3 p = normalize(obj_pos);
	float a = atan(p.z, p.x) / 6.2831853 + 0.5;
	int seg = clamp(int(floor(a * 6.0)), 0, 5);
	vec3 cols[6] = vec3[6](vec3(1.0, 0.33, 0.33), vec3(1.0, 1.0, 1.0), vec3(1.0, 0.76, 0.27),
		vec3(1.0, 1.0, 1.0), vec3(0.25, 0.72, 0.96), vec3(1.0, 1.0, 1.0));
	vec3 c = cols[seg];
	if (abs(p.y) > 0.93) { c = vec3(1.0); }
	ALBEDO = c;
	ROUGHNESS = 0.32;
	SPECULAR = 0.6;
}
"""

var active := false
var waiting := true
var score := 0
var ball: MeshInstance3D
var shadow: MeshInstance3D
var pos := Vector3.ZERO
var vel := Vector3.ZERO
var _spin := Vector3.ZERO
var _t := 0.0


func _ready() -> void:
	ball = MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = RADIUS
	mesh.height = RADIUS * 2.0
	mesh.radial_segments = 32
	mesh.rings = 16
	ball.mesh = mesh
	var shader := Shader.new()
	shader.code = BALL_SHADER
	var mat := ShaderMaterial.new()
	mat.shader = shader
	ball.material_override = mat
	add_child(ball)
	shadow = MeshInstance3D.new()
	var quad := PlaneMesh.new()
	quad.size = Vector2(0.5, 0.5)
	shadow.mesh = quad
	var sm := ShaderMaterial.new()
	sm.shader = preload("res://shaders/contact_shadow.gdshader")
	shadow.material_override = sm
	shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(shadow)
	visible = false


func start() -> void:
	active = true
	waiting = true
	score = 0
	pos = Vector3(0.0, START_Y, Z)
	vel = Vector3.ZERO
	visible = true
	_sync()


func stop() -> void:
	active = false
	visible = false


func _process(delta: float) -> void:
	if not visible:
		return
	var dt := minf(delta, 0.05)
	_t += dt
	if active and waiting:
		pos.y = START_Y + sin(_t * 3.0) * 0.05
	elif active:
		vel.y -= GRAVITY * dt
		pos += vel * dt
		if absf(pos.x) > X_LIMIT:
			pos.x = signf(pos.x) * X_LIMIT
			vel.x = -vel.x * 0.7
		if pos.y > CEILING and vel.y > 0.0:
			pos.y = CEILING
			vel.y = -vel.y * 0.3
		if pos.y < RADIUS:
			pos.y = RADIUS
			Sfx.play("ball", -3.0, 0.85)
			vel = Vector3(vel.x * 0.5, absf(vel.y) * 0.35, 0.0)
			active = false
			ended.emit(score)
	else:
		# Tras fallar, la pelota sigue botando un poco en el suelo.
		vel.y -= GRAVITY * dt
		pos += vel * dt
		if pos.y < RADIUS:
			pos.y = RADIUS
			if absf(vel.y) > 0.6:
				Sfx.play("ball", linear_to_db(clampf(absf(vel.y) / 4.0, 0.1, 1.0)) - 4.0, 0.85)
			vel.y = absf(vel.y) * 0.4
			vel.x *= 0.8
	_spin += Vector3(vel.y * 0.4, 0.0, -vel.x * 2.0) * dt
	_sync()


func _sync() -> void:
	ball.position = pos
	ball.rotation = _spin
	shadow.position = Vector3(pos.x, 0.018, pos.z)
	var h := clampf(pos.y / 2.0, 0.0, 1.0)
	shadow.scale = Vector3.ONE * lerpf(0.9, 1.6, h)
	(shadow.material_override as ShaderMaterial).set_shader_parameter("strength", lerpf(0.6, 0.15, h))


## Devuelve true si el toque en pantalla golpea la pelota.
func try_tap(screen_pos: Vector2, cam: Camera3D) -> bool:
	if not active:
		return false
	# ball es hija de BallGame (Patio, X=9.0): ball.global_position siempre está en mundo.
	var wp := ball.global_position
	if cam.is_position_behind(wp):
		return false
	var center := cam.unproject_position(wp)
	var edge := cam.unproject_position(wp + cam.global_basis.x * RADIUS)
	var r := maxf(center.distance_to(edge), 24.0)
	if screen_pos.distance_to(center) > maxf(r * 2.4, 96.0):
		return false
	kick((center.x - screen_pos.x) / r)
	return true


## Golpe: `side` > 0 empuja a la derecha (en pantalla).
func kick(side: float) -> void:
	if not active:
		return
	waiting = false
	vel = Vector3(clampf(side, -1.5, 1.5) * 0.9 + randf_range(-0.35, 0.35), 4.0, 0.0)
	score += 1
	hit.emit(score)
