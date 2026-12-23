class_name BallGame
extends Node3D
## Minijuego "toques": mantener la pelota en el aire tocándola. Física propia
## (determinista, sin motor), con rebote en paredes y sombra sobre el suelo.
##  - Efecto Magnus: el giro (spin) curva la trayectoria lateralmente.
##  - Squash-and-stretch elástico (muelle amortiguado) en cada golpe y bote; solo es
##    visual: el radio de colisión `RADIUS` no cambia.
##  - Combo: los golpes centrados encadenan combo y multiplican el bonus de monedas.

signal hit(count: int)
signal ended(score: int)
## Bonus de monedas durante la ronda (+$1 x combo cada 3 toques, +$3 en hitos de 10).
signal coin_bonus(amount: int, msg: String)

const GRAVITY := 6.2
const RADIUS := 0.17
const Z := 0.85
const X_LIMIT := 1.05
const START_Y := 1.45
## Techo invisible: la pelota nunca sale del encuadre de la cámara de juego.
const CEILING := 2.2
## Efecto Magnus simplificado: aceleración lateral por rad/s de giro en Z.
const MAGNUS := 0.45
## Decaimiento del giro por rozamiento con el aire (1/s).
const SPIN_DRAG := 0.8
## Rozamiento del aire sobre la velocidad (1/s): muy suave, solo quita "flotación".
const AIR_DRAG := 0.08
## Restitución (normal) y rozamiento tangencial en paredes y techo.
const WALL_RESTITUTION := 0.72
const WALL_FRICTION := 0.9
const CEIL_RESTITUTION := 0.45
const CEIL_FRICTION := 0.88
## Muelle del squash: rigidez y amortiguación (subamortiguado: rebota 2-3 veces).
const SQUASH_K := 260.0
const SQUASH_DAMP := 13.0
const SQUASH_MAX := 0.32
## |side| por debajo de esto es un golpe centrado (sube el combo).
const CENTER_HIT := 0.45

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

var _x_limit := X_LIMIT  # pared invisible: nunca más allá del borde visible
var active := false
var waiting := true
var score := 0
## Golpes centrados seguidos y mejor combo de la ronda.
var combo := 0
var best_combo := 0
## Récord histórico de toques (main.gd lo guarda/carga).
var best_score := 0
## true si la última ronda terminada batió el récord.
var last_was_record := false
## Pivote de squash (escala sin rotación) con la esfera girando dentro.
var _pivot: Node3D
var ball: MeshInstance3D
var shadow: MeshInstance3D
var pos := Vector3.ZERO
var vel := Vector3.ZERO
## Velocidad angular (rad/s). `_rot` es la orientación visual acumulada.
var _spin := Vector3.ZERO
var _rot := Vector3.ZERO
var _t := 0.0
## Estado del muelle de squash: desplazamiento (>0 aplasta, <0 estira) y su velocidad.
var _sq := 0.0
var _sq_v := 0.0
## Eje (unitario) del último impacto: el aplastamiento ocurre a lo largo de él.
var _sq_axis := Vector3.UP


func _ready() -> void:
	_pivot = Node3D.new()
	add_child(_pivot)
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
	_pivot.add_child(ball)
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
	combo = 0
	best_combo = 0
	last_was_record = false
	pos = Vector3(0.0, START_Y, Z)
	vel = Vector3.ZERO
	_spin = Vector3.ZERO
	_sq = 0.0
	_sq_v = 0.0
	visible = true
	_sync()


func stop() -> void:
	active = false
	visible = false


## Multiplicador del bonus por combo: x1 (0-3), x2 (4-7), x3 (8+ golpes centrados).
func combo_mult() -> int:
	return 1 + mini(int(combo / 4.0), 2)


func _process(delta: float) -> void:
	if not visible:
		return
	var dt := minf(delta, 0.05)
	_t += dt
	_fit_limit()
	if active and waiting:
		pos.y = START_Y + sin(_t * 3.0) * 0.05
	elif active:
		_integrate(dt)
		if absf(pos.x) > _x_limit:
			_bounce_wall()
		if pos.y > CEILING and vel.y > 0.0:
			pos.y = CEILING
			var impact := absf(vel.y)
			vel.y = -vel.y * CEIL_RESTITUTION
			vel.x *= CEIL_FRICTION
			# El roce con el techo transfiere parte del avance lateral al giro.
			_spin.z = lerpf(_spin.z, vel.x * 1.1, 0.4)
			_impact(Vector3.UP, impact)
		if pos.y < RADIUS:
			pos.y = RADIUS
			Sfx.play("ball", -3.0, 0.85)
			_impact(Vector3.UP, absf(vel.y))
			vel = Vector3(vel.x * 0.5, absf(vel.y) * 0.35, 0.0)
			_spin *= 0.5
			active = false
			best_combo = maxi(best_combo, combo)
			last_was_record = score > best_score
			best_score = maxi(best_score, score)
			ended.emit(score)
	else:
		# Tras fallar, la pelota sigue botando un poco en el suelo.
		vel.y -= GRAVITY * dt
		pos += vel * dt
		if absf(pos.x) > _x_limit:
			_bounce_wall()
		if pos.y < RADIUS:
			pos.y = RADIUS
			var impact := absf(vel.y)
			if impact > 0.6:
				Sfx.play("ball", linear_to_db(clampf(impact / 4.0, 0.1, 1.0)) - 4.0, 0.85)
				_impact(Vector3.UP, impact)
			vel.y = impact * 0.4
			vel.x *= 0.8
			# Rodando por el suelo: el giro se acopla al avance (sin deslizar).
			_spin.z = -vel.x / RADIUS * 0.5
	_spin *= exp(-SPIN_DRAG * dt)
	# Giro visual: rodadura aparente + spin real (exagerado para que se lea en móvil).
	_rot += (Vector3(vel.y * 0.4, 0.0, -vel.x * 2.0) + _spin * 2.5) * dt
	_update_squash(dt)
	_sync()


## En vertical la pantalla enseña menos patio: la pared se acerca para no perder la pelota.
func _fit_limit() -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var depth := cam.global_position.z - (global_position.z + Z)
	if depth <= 0.1:
		return
	var size := get_viewport().get_visible_rect().size
	var right := cam.project_position(Vector2(size.x, size.y * 0.5), depth).x - global_position.x
	var left := cam.project_position(Vector2(0.0, size.y * 0.5), depth).x - global_position.x
	_x_limit = clampf(minf(right, -left) - RADIUS, 0.3, X_LIMIT)


## Gravedad, rozamiento del aire y efecto Magnus (el giro curva la trayectoria).
func _integrate(dt: float) -> void:
	vel.y -= GRAVITY * dt
	vel.x += _spin.z * MAGNUS * dt
	vel *= exp(-AIR_DRAG * dt)
	pos += vel * dt


## Rebote amortiguado en la pared invisible: pierde energía normal, roza en vertical
## y el roce convierte parte de la velocidad vertical en giro.
func _bounce_wall() -> void:
	var side := signf(pos.x)
	pos.x = side * _x_limit
	var impact := absf(vel.x)
	if vel.x * side > 0.0:
		vel.x = -vel.x * WALL_RESTITUTION
	vel.y *= WALL_FRICTION
	_spin.z = lerpf(_spin.z, -side * vel.y * 0.5, 0.5)
	_impact(Vector3(side, 0.0, 0.0), impact)
	if impact > 0.8 and active:
		Sfx.play("ball", linear_to_db(clampf(impact / 4.0, 0.1, 1.0)) - 6.0, 1.05)


## Impulso al muelle de squash a lo largo de `axis`, proporcional a la velocidad de impacto.
func _impact(axis: Vector3, speed: float) -> void:
	if speed < 0.05:
		return
	_sq_axis = axis.normalized()
	# Pico de aplastamiento ≈ v / ω (ω = √k ≈ 16 rad/s): ~0,18 al golpear, ~0,28 al caer.
	_sq_v += clampf(speed * 0.9, 0.0, 5.0)


## Muelle subamortiguado: x'' = -k x - c x'. Tras el aplastamiento se estira un poco
## (overshoot) y vuelve a la esfera perfecta.
func _update_squash(dt: float) -> void:
	# Subpasos para que el muelle rígido sea estable con dt de hasta 50 ms.
	var steps := 4
	var h := dt / float(steps)
	for _i in steps:
		_sq_v += (-SQUASH_K * _sq - SQUASH_DAMP * _sq_v) * h
		_sq += _sq_v * h
		if _sq > SQUASH_MAX:
			_sq = SQUASH_MAX
			_sq_v = minf(_sq_v, 0.0)
		elif _sq < -SQUASH_MAX * 0.6:
			_sq = -SQUASH_MAX * 0.6
			_sq_v = maxf(_sq_v, 0.0)
	if absf(_sq) < 0.0005 and absf(_sq_v) < 0.005:
		_sq = 0.0
		_sq_v = 0.0


## Base de escala que aplasta a lo largo de `_sq_axis` conservando el volumen.
func _squash_basis() -> Basis:
	if _sq == 0.0:
		return Basis.IDENTITY
	var along := 1.0 - _sq
	var across := 1.0 / sqrt(maxf(along, 0.2))
	var n := _sq_axis
	# Escala anisótropa: S = across·I + (along - across)·n·nᵀ.
	var bx := Vector3.RIGHT * across + n * ((along - across) * n.x)
	var by := Vector3.UP * across + n * ((along - across) * n.y)
	var bz := Vector3.BACK * across + n * ((along - across) * n.z)
	return Basis(bx, by, bz)


func _sync() -> void:
	_pivot.position = pos
	_pivot.basis = _squash_basis()
	ball.rotation = _rot
	shadow.position = Vector3(pos.x, 0.018, pos.z)
	var h := clampf(pos.y / 2.0, 0.0, 1.0)
	shadow.scale = Vector3.ONE * lerpf(0.9, 1.6, h)
	(shadow.material_override as ShaderMaterial).set_shader_parameter("strength", lerpf(0.6, 0.15, h))


## Devuelve true si el toque en pantalla golpea la pelota.
func try_tap(screen_pos: Vector2, cam: Camera3D) -> bool:
	if not active:
		return false
	# ball es nieta de BallGame (Patio, X=9.0): ball.global_position siempre está en mundo
	# (el pivote de squash no se desplaza respecto a `pos`).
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
	var s := clampf(side, -1.5, 1.5)
	var centered := absf(s) < CENTER_HIT
	if centered:
		combo += 1
		best_combo = maxi(best_combo, combo)
	else:
		combo = 0
	# Golpe centrado: subida limpia y poca dispersión; de refilón: más ruido lateral.
	var jitter := 0.18 if centered else 0.35
	vel = Vector3(s * 0.9 + randf_range(-jitter, jitter), 4.0, 0.0)
	# El golpe de refilón imprime giro contrario al empuje (Magnus lo curva de vuelta).
	_spin.z = -s * 1.2 + randf_range(-0.15, 0.15)
	_impact(Vector3.UP, 3.2)
	score += 1
	hit.emit(score)
	if score % 10 == 0:
		coin_bonus.emit(3, "¡%d toques! +$3" % score)
	elif score % 3 == 0:
		var mult := combo_mult()
		if mult > 1:
			coin_bonus.emit(mult, "¡Combo x%d! +$%d" % [mult, mult])
		else:
			coin_bonus.emit(1, "+$1")
