extends Node
## Controlador del juego: une simulación, casa de cuatro cuartos, personaje, interfaz,
## ajustes gráficos y modos (comer, pelota, baño, dormir y armario).

const SAVE_INTERVAL := 20.0
const YUM := ["¡Ñam!", "¡Qué rico!", "¡Mmm, delicioso!", "¡Gracias!"]
## Frases según la zona tocada.
const TOUCH_SAY := {
	"head": ["¡Mmm, qué gusto!", "¿Me despeinas?", "Jiji"],
	"face": ["¡Ay, mi cara!", "¡Jiji, me haces cosquillas en la nariz!", "¡Eh!"],
	"shoulders": ["¡Jiji, el hombro no!", "¿Qué pasa?", "¡Hola!"],
	"chest": ["¡Eh! ¿Qué haces?", "¡Oye!", "¡Hola!"],
	"belly": ["¡Jajaja, cosquillas!", "¡Jaja, la tripa no!", "¡Para, que me rindo!"],
	"side": ["¡Jajaja, ahí no!", "¡Jiji, cosquillas!", "¡Para, para!"],
	"arm": ["¿Me das la mano?", "¡Jiji!", "¿Vamos a jugar?"],
	"leg": ["¡Uy, casi me caigo!", "¡Jiji, la pierna!", "¿Damos un paseo?"],
}
## Dónde está cada actividad.
const ACTIVITY_ROOM := {"eat": "kitchen", "play": "living", "bath": "bath", "sleep": "bedroom"}
## Encuadre del armario por pestaña.
const WR_SHOT := {"persona": "wr_face", "hair": "wr_face", "underwear": "wr_torso", "top": "wr_torso",
	"accessories": "wr_torso", "colors": "wr_torso", "bottom": "wr_body", "full_body": "wr_body",
	"socks": "wr_body", "footwear": "wr_body"}

var sim := Biosim.new()
var house: House
var human: Human
var fx: Fx
var cam: CameraRig
var hud: Hud
var ball: BallGame
var gfx: Graphics
var mode := "main"
var busy := false
var room := "living"
var character_id := "lia"
var autotest_cfg := {}
var styles := {}  # personaje -> estilo guardado
var names := {}  # personaje -> nombre
var settings := {"pajamas": true}
var food: FoodModel
var bath_step := ""
var wr_set := "daily"

var _stand_head_y := 1.6
var _save_t := 0.0
var _flush := 0.0
var _lie := 0.0
var _lie_goal := 0.0
var _lie_from := Transform3D.IDENTITY
var _finger := Vector2.ZERO
var _finger_down := false
var _finger_start := Vector2.ZERO
var _finger_t := 0.0
var _tickle_cd := 0.0
var _rub_t := 0.0
var _water_line := 9.0
var _wet_goal := 0.0
var _wr_yaw := 0.0
var _food_id := ""
var _food_bites := 3
var _path: Array[Vector3] = []
var _path_yaw := 0.0
var _path_done: Callable


func _ready() -> void:
	randomize()
	autotest_cfg = Autotest.read_config()
	var data := {} if not autotest_cfg.is_empty() else SaveStore.load_data()
	character_id = str(autotest_cfg.get("character", data.get("character", "lia")))
	if not Catalog.CHARACTERS.has(character_id):
		character_id = "lia"
	styles = data.get("styles", {})
	names = data.get("names", {})
	settings.merge(data.get("settings", {}), true)
	sim.from_dict(data.get("sim", {}))
	if data.has("saved_at"):
		sim.catch_up(SaveStore.now_utc() - float(data["saved_at"]))

	gfx = Graphics.new()
	add_child(gfx)
	var gs: Dictionary = data.get("graphics", {})
	if autotest_cfg.has("preset"):
		gs = {"preset": autotest_cfg["preset"]}
	gfx.load_settings(gs)
	gfx.apply()
	print("PULSE user_dir=%s renderer=%s preset=%s" % [OS.get_user_data_dir(),
		RenderingServer.get_current_rendering_method(), Graphics.preset])

	house = House.new()
	add_child(house)
	fx = Fx.new()
	add_child(fx)
	ball = BallGame.new()
	add_child(ball)
	ball.position = House.spot("living")
	cam = CameraRig.new()
	add_child(cam)
	cam.make_current()
	hud = Hud.new()
	add_child(hud)
	hud.action.connect(do_action)
	hud.food_chosen.connect(eat)
	hud.room_step.connect(step_room)
	hud.setting.connect(_on_setting)
	hud.wardrobe_event.connect(_on_wardrobe)
	hud.set_settings(settings)
	ball.hit.connect(_on_ball_hit)
	ball.ended.connect(_on_ball_ended)
	gfx.changed.connect(_on_graphics_changed)
	_spawn_human(character_id)
	hud.update_state(sim)

	if sim.asleep:
		_enter_sleep(true)
	else:
		_place_in(room)
		hud.say("¡Hola! Soy %s" % _name())
	get_viewport().size_changed.connect(_fit_camera)
	_fit_camera.call_deferred()
	if not autotest_cfg.is_empty():
		var at := Autotest.new()
		at.main = self
		at.cfg = autotest_cfg
		add_child(at)


func _name() -> String:
	return str(names.get(character_id, Catalog.CHARACTERS[character_id]))


func _spawn_human(id: String) -> void:
	var at := Vector3.ZERO
	var yaw := 0.0
	if human:
		at = human.position
		human.queue_free()
	character_id = id
	human = Human.new()
	human.name = "Human_" + id
	add_child(human)
	human.setup(id)
	if styles.has(id):
		var st: Dictionary = Wardrobe.default_style(human.gender)
		st.merge(Wardrobe.migrate_style(styles[id]), true)
		human.apply_style(st, "daily")
	styles[id] = human.style.duplicate(true)
	human.position = at
	human.set_yaw(yaw)
	human.bite_taken.connect(_on_bite)
	human.food_grabbed.connect(_on_food_grabbed)
	human.eat_finished.connect(_on_eat_finished)
	human.arrived.connect(_on_arrived)
	house.watch = human
	hud.set_character_name(_name())
	_stand_head_y = human.head_global_position().y - human.global_position.y
	if _stand_head_y < 0.8:
		# Esqueleto aún sin evaluar: se estima desde la altura del cuerpo.
		_stand_head_y = human.height() - 0.12
	# Al tumbarse la cabeza queda hacia -X: la manta empieza justo bajo la barbilla.
	house.fit_bed(0.81 - _stand_head_y)
	_define_shots()


func _define_shots() -> void:
	var h := human.height()
	var eye := _stand_head_y
	# El armario ocupa la mitad inferior: el personaje se encuadra en la mitad superior.
	cam.define_shot("wr_face", Vector3(0.0, eye + 0.05, 1.7), Vector3(0.0, eye - 0.2, 0.0), 40.0)
	cam.define_shot("wr_torso", Vector3(0.0, h * 0.8, 2.9), Vector3(0.0, h * 0.56, 0.0), 40.0)
	cam.define_shot("wr_body", Vector3(0.0, h * 0.62, 5.6), Vector3(0.0, h * 0.1, 0.0), 40.0)
	cam.define_shot("face", Vector3(0.28, eye + 0.12, 1.25), Vector3(0.0, eye + 0.02, 0.0), 38.0)


func _place_in(id: String) -> void:
	room = id
	human.position = House.spot(id)
	human.set_yaw(0.0)
	cam.follow_x = House.room_x(id)
	cam.set_shot("full", true)
	_update_room_bar()


func _update_room_bar() -> void:
	var i := House.ROOMS.find(room)
	hud.set_room(House.ROOM_NAMES[room], i > 0, i < House.ROOMS.size() - 1)


func _process(delta: float) -> void:
	var was_asleep := sim.asleep
	sim.advance(delta / 3600.0)
	if was_asleep and not sim.asleep and mode == "sleep" and not busy:
		_wake("¡Buenos días! Qué bien he dormido")
	hud.update_state(sim)

	human.mood = sim.mood()
	_flush = maxf(0.0, _flush - delta * 0.08)
	var dirt := clampf((0.55 - sim.get_need("hygiene")) / 0.55, 0.0, 1.0)
	var pale := clampf((0.3 - minf(sim.get_need("energy"), sim.get_need("hunger"))) / 0.3, 0.0, 1.0)
	human.set_skin_state(_flush, dirt, pale)

	# La cámara acompaña al personaje al cruzar de un cuarto a otro.
	if human.is_walking() and mode in ["main", "busy"]:
		cam.follow_x = lerpf(cam.follow_x, human.global_position.x, clampf(delta * 3.0, 0.0, 1.0))
	elif not human.is_walking():
		cam.follow_x = lerpf(cam.follow_x, House.room_x(room), clampf(delta * 3.0, 0.0, 1.0))
	house.follow(cam.follow_x)

	_update_lying(delta)
	_update_bath(delta)
	_update_look()

	house.contact_shadow.visible = _lie < 0.05
	house.contact_shadow.position = Vector3(human.global_position.x, 0.016, human.global_position.z + 0.02)
	if mode == "sleep":
		fx.show_zzz(human.head_global_position() + Vector3(0.15, 0.35, 0.0), _lie > 0.95)
	if mode == "play" and ball.active and not ball.waiting:
		# Sigue la pelota con las manos cuando baja cerca.
		var bp := ball.global_position + ball.pos
		if ball.vel.y < 0.0 and bp.y < human.height() + 0.1 and bp.y > 0.9:
			human.reach(bp, 0.15)
	_tickle_cd = maxf(0.0, _tickle_cd - delta)
	if _finger_down:
		_finger_t += delta

	_save_t += delta
	if _save_t > SAVE_INTERVAL:
		save()


func _update_look() -> void:
	if mode == "play":
		human.set_look(ball.global_position + ball.pos)
	elif mode == "eat" and food and is_instance_valid(food):
		human.set_look(food.global_position)
	elif mode == "sleep" or human.lying:
		human.clear_look()
	elif mode == "bath":
		human.set_look(cam.global_position + Vector3(0, -0.3, 0))
	elif _finger_down and mode in ["main", "food"]:
		var origin := cam.project_ray_origin(_finger)
		var dir := cam.project_ray_normal(_finger)
		human.set_look(origin + dir * cam.global_position.distance_to(human.head_global_position()))
	elif human.is_walking():
		human.clear_look()
	else:
		human.set_look(cam.global_position)


## De pie <-> tumbado: interpola desde donde estaba hasta el colchón.
func _update_lying(delta: float) -> void:
	if not human.lying:
		return
	_lie = move_toward(_lie, _lie_goal, delta * 0.9)
	var k := smoothstep(0.0, 1.0, _lie)
	var lying_basis := Basis(Vector3.UP, PI * 0.5) * Basis(Vector3.RIGHT, -PI * 0.5)
	var q := _lie_from.basis.get_rotation_quaternion().slerp(lying_basis.get_rotation_quaternion(), k)
	# Primero se sienta (sube al colchón) y después se recuesta.
	var pos := _lie_from.origin.lerp(house.lying_origin(), smoothstep(0.0, 0.6, _lie))
	pos.y = lerpf(_lie_from.origin.y, house.lying_origin().y, smoothstep(0.0, 0.45, _lie))
	human.transform = Transform3D(Basis(q), pos)
	if _lie_goal <= 0.0 and _lie <= 0.0:
		human.lying = false
		human.transform = _lie_from


func _update_bath(delta: float) -> void:
	var w := move_toward(human.wetness, _wet_goal, delta * (0.8 if _wet_goal > human.wetness else 0.3))
	if absf(w - human.wetness) > 0.0001:
		human.set_wetness(w)
	if mode != "bath":
		return
	var head_top := human.head_global_position().y + 0.12
	fx.set_water(house.shower_global(), head_top, bath_step in ["wet", "rinse"])
	_rub_t = maxf(0.0, _rub_t - delta)
	match bath_step:
		"soap":
			human.set_action("rub" if _rub_t > 0.0 else "")
		"rinse":
			_water_line = maxf(-1.7, _water_line - delta * 1.6)
			var left := human.rinse_foam(delta * 1.6, minf(_water_line, 1.7))
			if left < 0.5 and _water_line < -1.0:
				_bath_dry()
		"dry":
			fx.set_towel(true, human.hand_global_position("l"), human.hand_global_position("r"))


func save() -> void:
	_save_t = 0.0
	if not autotest_cfg.is_empty():
		return
	styles[character_id] = human.style.duplicate(true)
	SaveStore.save_data({"sim": sim.to_dict(), "saved_at": SaveStore.now_utc(), "character": character_id,
		"styles": styles, "names": names, "settings": settings, "graphics": gfx.to_dict()})


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		if sim and human:
			save()


func _on_graphics_changed() -> void:
	house.refresh_quality()
	human.refresh_quality()
	fx.refresh_quality()


func _on_setting(key: String, value: Variant) -> void:
	match key:
		"preset":
			gfx.set_preset(str(value))
			hud.say("Calidad: %s" % Graphics.q()["name"], 1.2)
		"max_fps":
			gfx.set_max_fps(int(value))
		"show_fps":
			gfx.set_show_fps(bool(value))
		"pajamas":
			settings["pajamas"] = bool(value)
			hud.set_settings(settings)
	save()


# --- Caminar entre cuartos ---------------------------------------------------------

## Camina por el pasillo (z = 0) atravesando las puertas, punto a punto.
func walk_path(points: Array[Vector3], end_yaw: float, done := Callable()) -> void:
	_path = points.duplicate()
	_path_yaw = end_yaw
	_path_done = done
	busy = true
	_next_leg()


func _next_leg() -> void:
	if _path.is_empty():
		busy = false
		var cb := _path_done
		_path_done = Callable()
		if cb.is_valid():
			cb.call()
		return
	var p: Vector3 = _path.pop_front()
	human.walk_to(p, _path_yaw if _path.is_empty() else _yaw_to(p))


func _pts(p: Vector3) -> Array[Vector3]:
	var a: Array[Vector3] = [p]
	return a


func _yaw_to(p: Vector3) -> float:
	var d := p - human.position
	return atan2(d.x, d.z) if d.length() > 0.01 else 0.0


func _on_arrived() -> void:
	room = House.room_at(human.position.x)
	_update_room_bar()
	if busy:
		_next_leg()


func go_to_room(id: String, done := Callable(), target := Vector3.INF, end_yaw := 0.0) -> void:
	var pts: Array[Vector3] = []
	var here := human.position
	if absf(here.z) > 0.05:
		pts.append(Vector3(here.x, 0.0, 0.0))
	pts.append(House.spot(id))
	if target != Vector3.INF:
		pts.append(target)
	room = id
	_update_room_bar()
	walk_path(pts, end_yaw, done)


func step_room(dir: int) -> void:
	if busy or mode != "main":
		return
	var i := clampi(House.ROOMS.find(room) + dir, 0, House.ROOMS.size() - 1)
	var id: String = House.ROOMS[i]
	if id == room:
		return
	go_to_room(id)


func is_idle() -> bool:
	return not busy and not human.is_walking()


# --- Acciones ----------------------------------------------------------------------

func do_action(id: String) -> void:
	if busy and id != "done":
		return
	match id:
		"eat":
			_set_mode("main" if mode == "food" else "food")
		"play":
			if sim.get_need("energy") < 0.12:
				hud.say("Estoy demasiado cansado para jugar")
				return
			_set_mode("busy")
			go_to_room("living", _start_play)
		"bath":
			_set_mode("busy")
			go_to_room("bath", _start_bath, Vector3(House.room_x("bath"), 0.0, -0.15), 0.0)
		"sleep":
			if sim.get_need("energy") > 0.85:
				hud.say("No tengo sueño todavía")
				return
			_set_mode("busy")
			go_to_room("bedroom", _go_to_bed)
		"style":
			open_wardrobe()
		"done":
			match mode:
				"bath":
					_bath_next()
				"play":
					_end_play(ball.score)
				"sleep":
					if busy:
						return
					sim.asleep = false
					_wake("¡Ya estoy despierto!" if sim.get_need("energy") > 0.6 else "Mmm… aún tengo sueño")
				"eat":
					_finish_eating()


func _set_mode(m: String) -> void:
	mode = m
	hud.set_mode(m)
	match m:
		"main", "food":
			cam.set_shot("full")
			human.set_pose(Human.Pose.IDLE)
			human.set_action("")


# --- Comer en la cocina --------------------------------------------------------------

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
	sim.coins -= int(f["price"])
	_food_id = id
	_set_mode("busy")
	go_to_room("kitchen", _serve_food, Vector3(House.room_x("kitchen"), 0.0, 0.08), 0.0)


func _serve_food() -> void:
	busy = true
	_set_mode("eat")
	cam.set_shot("kitchen")
	if food and is_instance_valid(food):
		food.queue_free()
	food = FoodModel.create(_food_id)
	add_child(food)
	food.global_position = house.plate_global() - food.center_xz()
	_food_bites = food.bites_total
	# Un momento para ver la comida servida antes de cogerla.
	await get_tree().create_timer(1.3).timeout
	human.start_eating(house.plate_global() + Vector3(0, 0.04, 0), _food_bites)


func _on_food_grabbed() -> void:
	if food == null or not is_instance_valid(food):
		return
	var hold := human.food_attachment()
	food.reparent(hold, false)
	food.transform = Transform3D.IDENTITY


func _on_bite(index: int) -> void:
	if food and is_instance_valid(food):
		food.take_bite()
	var f := Catalog.food(_food_id)
	sim.add("hunger", float(f.get("hunger", 0.2)) / _food_bites)
	sim.add("fun", float(f.get("fun", 0.0)) / _food_bites)
	_flush = maxf(_flush, 0.2)
	if index == 1:
		hud.say(YUM.pick_random())


func _on_eat_finished() -> void:
	_finish_eating()


func _finish_eating() -> void:
	if mode != "eat":
		return
	human.stop_eating()
	if food and is_instance_valid(food):
		food.queue_free()
	food = null
	busy = false
	_set_mode("main")
	human.set_pose(Human.Pose.HAPPY)
	human.cheer()
	get_tree().create_timer(0.8).timeout.connect(_calm_down)


# --- Pelota en la sala -----------------------------------------------------------------

func _start_play() -> void:
	_set_mode("play")
	cam.set_shot("play")
	human.set_pose(Human.Pose.PLAY)
	ball.start()


func _on_ball_hit(count: int) -> void:
	hud.set_score(count)
	sim.add("fun", 0.035)
	sim.add("energy", -0.004)
	human.cheer()
	# Golpe a la pelota: la mano va a por ella y el cuerpo recibe el impulso.
	var bp := ball.global_position + ball.pos
	human.reach(bp, 0.3)
	var hit_point := human.hand_global_position("r").lerp(bp, 0.5)
	human.push(hit_point, Vector3(-ball.vel.x * 0.4, -1.2, -0.8))
	if count % 5 == 0:
		fx.burst_sparkles(bp)
		hud.say("¡%d toques!" % count, 1.2)


func _on_ball_ended(score: int) -> void:
	busy = true
	await get_tree().create_timer(1.0).timeout
	busy = false
	_end_play(score)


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


# --- Baño -------------------------------------------------------------------------------
# Pasos: bañador -> mojarse -> enjabonar con el dedo -> aclarar -> secar con toalla -> vestirse.

func _start_bath() -> void:
	busy = true
	_set_mode("bath")
	cam.follow_x = House.room_x("bath")
	cam.set_shot("bath")
	human.set_pose(Human.Pose.BATH)
	human.clear_foam()
	# Antes del agua se pone el bañador.
	fx.burst_sparkles(human.chest_global_position())
	human.wear_set("swim")
	hud.set_bath_step("Poniéndose el bañador…", "…")
	bath_step = "dress"
	await get_tree().create_timer(0.7).timeout
	if mode != "bath":
		return
	bath_step = "wet"
	_wet_goal = 1.0
	hud.set_bath_step("Mojándose…", "…")
	await get_tree().create_timer(1.4).timeout
	if mode != "bath":
		return
	bath_step = "soap"
	busy = false
	hud.set_bath_step("Frota con el dedo para enjabonar", "Aclarar")


func _bath_next() -> void:
	if busy:
		return
	match bath_step:
		"soap":
			bath_step = "rinse"
			_water_line = 1.9
			human.set_action("rinse")
			sim.add("hygiene", 0.06)
			hud.set_bath_step("¡Qué fresquito!", "Secar")
		"rinse":
			_bath_dry()
		"dry":
			_end_bath()


func _bath_dry() -> void:
	if bath_step == "dry":
		return
	bath_step = "dry"
	human.clear_foam()
	human.set_action("dry")
	_wet_goal = 0.0
	hud.set_bath_step("Secándose con la toalla", "Vestirse")
	get_tree().create_timer(2.6).timeout.connect(func() -> void:
		if mode == "bath" and bath_step == "dry":
			_end_bath())


func _end_bath() -> void:
	bath_step = ""
	fx.set_towel(false)
	fx.set_water(house.shower_global(), 1.8, false)
	human.set_wetness(minf(human.wetness, 0.15))
	_wet_goal = 0.0
	human.set_action("")
	human.clear_foam()
	human.wear_set("daily")
	fx.burst_sparkles(human.chest_global_position())
	human.cheer()
	_set_mode("main")
	hud.say("¡Limpito y vestido!")
	# Sale de la ducha al centro del baño.
	walk_path(_pts(House.spot("bath")), 0.0)


## Frotar en un punto de pantalla: pinta espuma sobre la piel (raycast al cuerpo
## aproximado por un plano frente al pecho) y sube la higiene según lo pintado.
func scrub(screen_pos: Vector2, distance_px: float) -> void:
	if mode != "bath" or bath_step != "soap":
		return
	var origin := cam.project_ray_origin(screen_pos)
	var dir := cam.project_ray_normal(screen_pos)
	var plane := Plane(Vector3.BACK, human.global_position.z + 0.12)
	var hit: Variant = plane.intersects_ray(origin, dir)
	if hit == null:
		return
	var added := human.paint_foam(hit, 0.06)
	_rub_t = 0.4
	sim.add("hygiene", added * 0.004 + distance_px * 0.0001)
	_flush = maxf(_flush, 0.12)


# --- Dormir ------------------------------------------------------------------------------

func _go_to_bed() -> void:
	busy = true
	walk_path(_pts(house.bed_approach()), 0.0, _lie_down)


func _lie_down() -> void:
	busy = true
	_set_mode("sleep")
	cam.follow_x = House.room_x("bedroom")
	cam.set_shot("sleep")
	if bool(settings.get("pajamas", true)):
		fx.burst_sparkles(human.chest_global_position())
		human.wear_set("sleep")
		await get_tree().create_timer(0.5).timeout
	sim.asleep = true
	human.set_pose(Human.Pose.SLEEP)
	_lie_from = human.transform
	human.lying = true
	_lie = 0.0
	_lie_goal = 1.0
	await get_tree().create_timer(1.3).timeout
	# Se tapa con la manta.
	var tw := create_tween()
	tw.tween_method(house.set_cover, house.cover(), 1.0, 1.0)
	tw.parallel().tween_method(house.set_night, house.get_night(), 1.0, 1.6)
	await tw.finished
	busy = false


func _enter_sleep(instant: bool) -> void:
	if not instant:
		go_to_room("bedroom", _go_to_bed)
		return
	room = "bedroom"
	_update_room_bar()
	sim.asleep = true
	mode = "sleep"
	hud.set_mode("sleep")
	if bool(settings.get("pajamas", true)):
		human.wear_set("sleep")
	human.set_pose(Human.Pose.SLEEP)
	human.position = house.bed_approach()
	human.set_yaw(0.0)
	_lie_from = human.transform
	human.lying = true
	_lie = 1.0
	_lie_goal = 1.0
	_update_lying(0.0)
	house.set_cover(1.0)
	house.set_night(1.0)
	cam.follow_x = House.room_x("bedroom")
	cam.set_shot("sleep", true)


func _wake(msg: String) -> void:
	busy = true
	sim.asleep = false
	fx.show_zzz(Vector3.ZERO, false)
	var tw := create_tween()
	tw.tween_method(house.set_cover, house.cover(), 0.0, 0.8)
	tw.parallel().tween_method(house.set_night, house.get_night(), 0.0, 1.2)
	await tw.finished
	human.set_pose(Human.Pose.IDLE)
	_lie_goal = 0.0
	while human.lying:
		await get_tree().process_frame
	# Se viste para el día.
	fx.burst_sparkles(human.chest_global_position())
	human.wear_set("daily")
	busy = false
	_set_mode("main")
	hud.say(msg)
	walk_path(_pts(House.spot("bedroom")), 0.0)


# --- Armario -------------------------------------------------------------------------------

func open_wardrobe() -> void:
	if busy:
		return
	_set_mode("wardrobe")
	human.set_pose(Human.Pose.IDLE)
	wr_set = human.current_set
	_wr_yaw = 0.0
	house.open_closet(room == "bedroom")
	hud.select_wardrobe_tab(hud.wardrobe_tab())
	_refresh_wardrobe()


func close_wardrobe() -> void:
	human.set_yaw(0.0)
	house.open_closet(false)
	if wr_set != "daily":
		human.wear_set("daily")
	styles[character_id] = human.style.duplicate(true)
	_set_mode("main")
	save()


func _wr_state() -> Dictionary:
	var st: Dictionary = human.style.get("sets", {}).get(wr_set, Wardrobe.default_set(wr_set, human.gender))
	var worn_slot := {}
	for slot: String in Wardrobe.SLOTS:
		var v: Variant = st.get(slot, "")
		if v is Array:
			worn_slot[slot] = (v as Array).duplicate()
		elif str(v) != "":
			worn_slot[slot] = [str(v)]
		else:
			worn_slot[slot] = []
	return {"gender": human.gender, "name": _name(), "character": character_id, "set": wr_set,
		"style": human.style, "worn": Wardrobe.resolve(st), "worn_slot": worn_slot, "colors": st.get("colors", {})}


func _refresh_wardrobe() -> void:
	hud.show_wardrobe(_wr_state())


func _edit_set(fn: Callable) -> void:
	var style := human.style.duplicate(true)
	var sets: Dictionary = style.get("sets", {})
	var st: Dictionary = sets.get(wr_set, Wardrobe.default_set(wr_set, human.gender))
	st = fn.call(st)
	sets[wr_set] = st
	style["sets"] = sets
	human.apply_style(style, wr_set)
	styles[character_id] = human.style.duplicate(true)


func _on_wardrobe(kind: String, value: Variant) -> void:
	var style := human.style.duplicate(true)
	match kind:
		"close":
			close_wardrobe()
			return
		"tab":
			cam.set_shot(WR_SHOT.get(str(value), "wr_body"))
			return
		"set":
			wr_set = str(value)
			human.wear_set(wr_set)
		"equip":
			var id := str(value)
			_edit_set(func(st: Dictionary) -> Dictionary: return Wardrobe.equip(st, id))
		"clear_slot":
			var slot := str(value)
			_edit_set(func(st: Dictionary) -> Dictionary:
				st[slot] = [] if slot == "accessories" else ""
				return st)
		"hair", "hair_color", "eyes":
			style[kind] = str(value)
			human.apply_style(style, wr_set)
		"skin", "beard":
			style[kind] = int(value)
			human.apply_style(style, wr_set)
		"name":
			var n := str(value).strip_edges()
			if n != "":
				names[character_id] = n
				hud.set_character_name(n)
		"character":
			var cid := str(value)
			if cid != character_id and Catalog.CHARACTERS.has(cid):
				styles[character_id] = human.style.duplicate(true)
				_spawn_human(cid)
				human.set_pose(Human.Pose.IDLE)
				wr_set = "daily"
				_fit_camera()
				hud.select_wardrobe_tab(hud.wardrobe_tab())
		_:
			if kind.begins_with("color_a:") or kind.begins_with("color_b:"):
				var id2 := kind.substr(8)
				var which := 0 if kind.begins_with("color_a:") else 1
				_edit_set(func(st: Dictionary) -> Dictionary:
					var cols: Dictionary = st.get("colors", {})
					var cur: Array = cols.get(id2, Wardrobe.item(id2).get("colors", ["ffffff", "ffffff"])).duplicate()
					while cur.size() < 2:
						cur.append(cur[0] if cur.size() > 0 else "ffffff")
					cur[which] = str(value)
					cols[id2] = cur
					st["colors"] = cols
					return st)
	styles[character_id] = human.style.duplicate(true)
	_refresh_wardrobe()


# --- Entrada táctil ------------------------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var t := event as InputEventScreenTouch
		if t.pressed and (t.position.y > hud.bottom_ui_top() or hud.settings_panel.visible):
			return
		_finger = t.position
		_finger_down = t.pressed
		if t.pressed:
			_finger_start = t.position
			_finger_t = 0.0
			tap(t.position)
		elif mode in ["main", "food"] and _finger_t < 0.35:
			var swipe := t.position - _finger_start
			if swipe.length() > 90.0 and _is_on_character(_finger_start):
				shove(_finger_start, swipe)
	elif event is InputEventScreenDrag:
		var d := event as InputEventScreenDrag
		_finger = d.position
		if not _finger_down:
			return
		if mode == "bath":
			scrub(d.position, d.relative.length())
		elif mode == "wardrobe":
			rotate_wardrobe(d.relative.x)


## Swipe en el armario: el personaje gira 360°.
func rotate_wardrobe(dx_px: float) -> void:
	_wr_yaw = wrapf(_wr_yaw + dx_px * 0.012, -PI, PI)
	human.set_yaw(_wr_yaw)


func tap(pos: Vector2) -> void:
	match mode:
		"play":
			ball.try_tap(pos, cam)
		"bath":
			scrub(pos, 0.0)
		"main", "food":
			if _tickle_cd <= 0.0 and is_idle() and not body_hit(pos).is_empty():
				tickle(pos)


## Rayo de la cámara contra los colisionadores por región del personaje.
func body_hit(pos: Vector2) -> Dictionary:
	return human.hit_zone(cam.project_ray_origin(pos), cam.project_ray_normal(pos))


## Toque sobre el personaje: reacción distinta según la zona (cabeza, cara, hombros,
## pecho, tripa, costado, brazo o pierna) y un empujón físico en el punto tocado.
func tickle(pos: Vector2) -> void:
	var hit := body_hit(pos)
	if hit.is_empty():
		return
	_tickle_cd = 1.2
	var zone: String = hit["zone"]
	human.react(zone, hit["side"], hit["point"], 1.4)
	var dir := cam.project_ray_normal(pos)
	human.push(hit["point"], dir * 0.8 + Vector3(randf_range(-0.2, 0.2), 0.15, 0))
	sim.add("fun", 0.03 if zone in ["belly", "side"] else 0.015)
	_flush = maxf(_flush, 0.35 if zone in ["belly", "side", "face"] else 0.15)
	hud.say((TOUCH_SAY.get(zone, TOUCH_SAY["arm"]) as Array).pick_random(), 1.4)
	print("PULSE_TOUCH zone=%s side=%s" % [zone, hit["side"]])


## Empujón con un gesto rápido sobre el personaje.
func shove(from: Vector2, swipe: Vector2) -> void:
	var p := _screen_to_body(from)
	var dir := cam.global_basis.x * swipe.x * 0.004 - cam.global_basis.y * swipe.y * 0.004
	human.push(p, dir.limit_length(2.5) + Vector3(0, 0, -0.6))
	hud.say("¡Eh, sin empujar!", 1.2)


func _screen_to_body(pos: Vector2) -> Vector3:
	var origin := cam.project_ray_origin(pos)
	var dir := cam.project_ray_normal(pos)
	var hit: Variant = Plane(Vector3.BACK, human.global_position.z + 0.1).intersects_ray(origin, dir)
	return hit if hit != null else human.chest_global_position()


func _fit_camera() -> void:
	# Esperar a que los contenedores del HUD calculen su tamaño.
	await get_tree().process_frame
	var h := get_viewport().get_visible_rect().size.y
	var bottom := hud.action_bar.get_global_rect().position.y if hud.action_bar.visible else h * 0.72
	if hud.room_bar.visible:
		bottom = minf(bottom, hud.room_bar.get_global_rect().position.y)
	var top_frac := hud.top_ui_bottom() / h + 0.025
	var bottom_frac := bottom / h - 0.01
	var head_top := _stand_head_y + 0.16
	cam.fit_full(top_frac, bottom_frac, head_top)
	print("PULSE_DEBUG fit_full top=%.3f bottom=%.3f head_top=%.2f pos=%s" % [top_frac, bottom_frac, head_top, cam.shots["full"]["pos"]])


func _is_on_character(pos: Vector2) -> bool:
	if not body_hit(pos).is_empty():
		return true
	var head := cam.unproject_position(human.head_global_position())
	var feet := cam.unproject_position(human.global_position)
	var half_w := absf(feet.y - head.y) * 0.16
	return absf(pos.x - head.x) < half_w and pos.y > head.y - half_w * 0.6 and pos.y < feet.y
