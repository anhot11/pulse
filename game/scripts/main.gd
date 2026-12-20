extends Node
## Controlador del juego: une simulación, mundo 3D, interfaz y modos de juego.

const SAVE_INTERVAL := 20.0
const LYING := Vector3(0.86, 0.27, 0.15)
const YUM := ["¡Ñam!", "¡Qué rico!", "¡Mmm, delicioso!", "¡Gracias!"]
const TICKLE := ["¡Jaja, cosquillas!", "¡Jiji, para!", "¡Hola!", "¡Eh, que me rindo!"]

var sim := Biosim.new()
var room: Room
var human: Human
var fx: Fx
var cam: CameraRig
var _stand_head_y := 1.6
var hud: Hud
var ball: BallGame
var mode := "main"
var busy := false
var character_id := "lia"
var autotest_cfg := {}

var _save_t := 0.0
var _flush := 0.0
var _lie := 0.0
var _finger := Vector2.ZERO
var _finger_down := false
var _tickle_cd := 0.0


func _ready() -> void:
	randomize()
	autotest_cfg = Autotest.read_config()
	var data := {} if not autotest_cfg.is_empty() else SaveStore.load_data()
	character_id = str(autotest_cfg.get("character", data.get("character", "lia")))
	if not Catalog.CHARACTERS.has(character_id):
		character_id = "lia"
	sim.from_dict(data.get("sim", {}))
	if data.has("saved_at"):
		sim.catch_up(SaveStore.now_utc() - float(data["saved_at"]))
	print("PULSE user_dir=%s renderer=%s" % [OS.get_user_data_dir(), RenderingServer.get_current_rendering_method()])

	room = Room.new()
	add_child(room)
	human = Human.new()
	add_child(human)
	human.setup(character_id)
	fx = Fx.new()
	add_child(fx)
	# De pie, la altura de la cabeza dice dónde quedará al tumbarse (hacia -X).
	_stand_head_y = human.head_global_position().y
	fx.fit_bed(LYING.x - _stand_head_y)
	ball = BallGame.new()
	add_child(ball)
	cam = CameraRig.new()
	add_child(cam)
	cam.make_current()
	hud = Hud.new()
	add_child(hud)
	hud.set_character_name(Catalog.CHARACTERS[character_id])
	hud.action.connect(do_action)
	hud.food_chosen.connect(eat)
	ball.hit.connect(_on_ball_hit)
	ball.ended.connect(_on_ball_ended)
	hud.update_state(sim)

	if sim.asleep:
		_enter_sleep(true)
	else:
		hud.say("¡Hola! Soy %s" % Catalog.CHARACTERS[character_id])
	get_viewport().size_changed.connect(_fit_camera)
	_fit_camera.call_deferred()
	if not autotest_cfg.is_empty():
		var at := Autotest.new()
		at.main = self
		at.cfg = autotest_cfg
		add_child(at)


func _process(delta: float) -> void:
	var was_asleep := sim.asleep
	sim.advance(delta / 3600.0)
	if was_asleep and not sim.asleep and mode == "sleep":
		_exit_sleep()
		hud.say("¡Buenos días! Qué bien he dormido")
	hud.update_state(sim)

	human.mood = sim.mood()
	_flush = maxf(0.0, _flush - delta * 0.08)
	var dirt := clampf((0.55 - sim.get_need("hygiene")) / 0.55, 0.0, 1.0)
	var pale := clampf((0.3 - minf(sim.get_need("energy"), sim.get_need("hunger"))) / 0.3, 0.0, 1.0)
	human.set_skin_state(_flush, dirt, pale)

	# Transición de pie <-> tumbado en la cama.
	var lie_goal := 1.0 if mode == "sleep" else 0.0
	_lie = move_toward(_lie, lie_goal, delta * 1.6)
	var k := smoothstep(0.0, 1.0, _lie)
	var lying_basis := Basis(Vector3.UP, PI * 0.5) * Basis(Vector3.RIGHT, -PI * 0.5)
	human.transform = Transform3D(Basis(Quaternion.IDENTITY.slerp(lying_basis.get_rotation_quaternion(), k)), Vector3.ZERO.lerp(LYING, k))
	room.contact_shadow.visible = _lie < 0.05

	# Mirada: pelota, dedo o la cámara (te mira a ti).
	if mode == "play":
		human.set_look(ball.pos)
	elif _finger_down and mode in ["main", "food"]:
		var origin := cam.project_ray_origin(_finger)
		var dir := cam.project_ray_normal(_finger)
		human.set_look(origin + dir * cam.global_position.distance_to(human.head_global_position()))
	elif mode == "sleep":
		human.clear_look()
	else:
		human.set_look(cam.global_position)

	if mode == "sleep":
		fx.show_zzz(human.head_global_position() + Vector3(0.15, 0.35, 0.0), _lie > 0.95)
	_tickle_cd = maxf(0.0, _tickle_cd - delta)

	_save_t += delta
	if _save_t > SAVE_INTERVAL:
		save()


func save() -> void:
	_save_t = 0.0
	if not autotest_cfg.is_empty():
		return
	SaveStore.save_data({"sim": sim.to_dict(), "saved_at": SaveStore.now_utc(), "character": character_id})


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		if sim:
			save()


# --- Acciones ------------------------------------------------------------------

func do_action(id: String) -> void:
	if busy and id != "done":
		return
	match id:
		"eat":
			_set_mode("main" if mode == "food" else "food")
		"play":
			_start_play()
		"bath":
			_start_bath()
		"sleep":
			if sim.get_need("energy") > 0.85:
				hud.say("No tengo sueño todavía")
				return
			_enter_sleep(false)
		"done":
			match mode:
				"bath":
					_rinse()
				"play":
					_end_play(ball.score)
				"sleep":
					sim.asleep = false
					_exit_sleep()
					hud.say("¡Ya estoy despierto!" if sim.get_need("energy") > 0.6 else "Mmm… aún tengo sueño")


func _set_mode(m: String) -> void:
	mode = m
	hud.set_mode(m)
	match m:
		"main", "food":
			cam.set_shot("full")
			human.set_pose(Human.Pose.IDLE)


func eat(id: String) -> void:
	if busy:
		return
	var f := Catalog.food(id)
	if f.is_empty():
		return
	if sim.coins < int(f["price"]):
		hud.say("Faltan monedas: ¡juega a la pelota!")
		return
	if sim.get_need("hunger") > 0.95:
		hud.say("¡Estoy lleno!")
		return
	busy = true
	sim.coins -= int(f["price"])
	# La bandeja se cierra para ver el bocado de cerca.
	mode = "eating"
	hud.set_mode(mode)
	cam.set_shot("face")
	human.set_pose(Human.Pose.EAT)
	var from := cam.global_position - cam.global_basis.z * 0.55 - cam.global_basis.y * 0.3
	await fx.fly_food(Catalog.icon(id), from, human.mouth_global_position(), 0.55)
	human.chew(1.5)
	sim.add("hunger", float(f["hunger"]))
	sim.add("fun", float(f["fun"]))
	_flush = maxf(_flush, 0.25)
	hud.say(YUM.pick_random())
	await get_tree().create_timer(1.5).timeout
	_set_mode("main")
	human.set_pose(Human.Pose.HAPPY if float(f["fun"]) > 0.05 else Human.Pose.IDLE)
	human.cheer()
	await get_tree().create_timer(0.6).timeout
	human.set_pose(Human.Pose.IDLE)
	busy = false


func _start_play() -> void:
	if sim.get_need("energy") < 0.12:
		hud.say("Estoy demasiado cansado para jugar")
		return
	_set_mode("play")
	cam.set_shot("play")
	human.set_pose(Human.Pose.PLAY)
	ball.start()


func _on_ball_hit(count: int) -> void:
	hud.set_score(count)
	sim.add("fun", 0.035)
	sim.add("energy", -0.004)
	human.cheer()
	if count % 5 == 0:
		fx.burst_sparkles(ball.pos)
		hud.say("¡%d toques!" % count, 1.2)


func _on_ball_ended(score: int) -> void:
	busy = true
	await get_tree().create_timer(1.0).timeout
	_end_play(score)
	busy = false


func _end_play(score: int) -> void:
	if mode != "play":
		return
	ball.stop()
	sim.coins += score
	sim.add("fun", 0.05)
	_set_mode("main")
	if score > 0:
		human.set_pose(Human.Pose.HAPPY)
		human.cheer()
		hud.say("¡%d toques! +%d monedas" % [score, score])
		get_tree().create_timer(1.6).timeout.connect(_calm_down)
	else:
		hud.say("¡Otra vez será!")


func _calm_down() -> void:
	if mode == "main" and not busy:
		human.set_pose(Human.Pose.IDLE)


func _start_bath() -> void:
	_set_mode("bath")
	cam.set_shot("bath")
	human.set_pose(Human.Pose.BATH)


## Frotar en un punto de pantalla: enjabona y sube la higiene según el recorrido.
func scrub(screen_pos: Vector2, distance_px: float) -> void:
	var origin := cam.project_ray_origin(screen_pos)
	var dir := cam.project_ray_normal(screen_pos)
	var plane := Plane(Vector3.BACK, 0.2)
	var hit: Variant = plane.intersects_ray(origin, dir)
	if hit == null:
		return
	fx.bubbles.global_position = hit
	fx.bubbles.emitting = true
	sim.add("hygiene", distance_px * 0.00045)
	_flush = maxf(_flush, 0.15)


func _rinse() -> void:
	if busy:
		return
	busy = true
	fx.bubbles.emitting = false
	fx.shower.emitting = true
	sim.add("hygiene", 0.08)
	hud.say("¡Qué fresquito!")
	await get_tree().create_timer(1.6).timeout
	fx.shower.emitting = false
	human.cheer()
	_set_mode("main")
	busy = false


func _enter_sleep(instant: bool) -> void:
	sim.asleep = true
	_set_mode("sleep")
	human.set_pose(Human.Pose.SLEEP)
	cam.set_shot("sleep", instant)
	fx.bed.visible = true
	if instant:
		_lie = 1.0
		room.set_night(1.0)
	else:
		create_tween().tween_method(room.set_night, room.get_night(), 1.0, 1.2)


func _exit_sleep() -> void:
	fx.show_zzz(Vector3.ZERO, false)
	_set_mode("main")
	var tw := create_tween()
	tw.tween_method(room.set_night, room.get_night(), 0.0, 1.0)
	tw.tween_callback(func() -> void: fx.bed.visible = mode == "sleep")


# --- Entrada táctil ------------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var t := event as InputEventScreenTouch
		if t.pressed and t.position.y > hud.bottom_ui_top():
			return
		_finger = t.position
		_finger_down = t.pressed
		if t.pressed:
			tap(t.position)
		else:
			fx.bubbles.emitting = false
	elif event is InputEventScreenDrag:
		var d := event as InputEventScreenDrag
		_finger = d.position
		if mode == "bath" and _finger_down:
			scrub(d.position, d.relative.length())


func tap(pos: Vector2) -> void:
	match mode:
		"play":
			ball.try_tap(pos, cam)
		"bath":
			scrub(pos, 0.0)
		"main", "food":
			if _is_on_character(pos) and _tickle_cd <= 0.0:
				_tickle_cd = 1.2
				human.cheer()
				sim.add("fun", 0.02)
				_flush = maxf(_flush, 0.3)
				hud.say(TICKLE.pick_random(), 1.4)


func _fit_camera() -> void:
	# Esperar a que los contenedores del HUD calculen su tamaño.
	await get_tree().process_frame
	var h := get_viewport().get_visible_rect().size.y
	# Si arranca dormido la barra de acciones está oculta y su rect no vale.
	var bottom := hud.action_bar.get_global_rect().position.y if hud.action_bar.visible else h * 0.85
	var top_frac := hud.top_ui_bottom() / h + 0.025
	var bottom_frac := bottom / h - 0.01
	var head_top := _stand_head_y + 0.16
	cam.fit_full(top_frac, bottom_frac, head_top)
	print("PULSE_DEBUG fit_full top=%.3f bottom=%.3f head_top=%.2f pos=%s" % [top_frac, bottom_frac, head_top, cam.shots["full"]["pos"]])


func _is_on_character(pos: Vector2) -> bool:
	var head := cam.unproject_position(human.head_global_position())
	var feet := cam.unproject_position(human.global_position)
	var half_w := absf(feet.y - head.y) * 0.16
	return absf(pos.x - head.x) < half_w and pos.y > head.y - half_w * 0.6 and pos.y < feet.y
