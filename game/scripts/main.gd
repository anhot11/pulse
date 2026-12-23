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
const ACTIVITY_ROOM := {"eat": "kitchen", "play": "patio", "bath": "bath", "sleep": "bedroom"}
## Encuadre del armario por pestaña (cada zona se encuadra en la mitad superior).
const WR_SHOT := {"hair": "wr_face", "underwear": "wr_torso", "top": "wr_torso",
	"accessories": "wr_torso", "colors": "wr_body", "bottom": "wr_legs", "full_body": "wr_body",
	"socks": "wr_feet", "footwear": "wr_feet"}
const HOSPITAL_X := 40.0
const STREET_X := 80.0
## Segundos que tarda el repartidor y probabilidad de que cuente lo de la lista (una vez por partida).
const DELIVERY_SEC := 20.0
const DARK_LIST_CHANCE := 0.8
## Gatear: tiempo manteniendo el suelo y margen de la cabeza por delante de la cadera (m).
const CRAWL_HOLD := 0.55
const CRAWL_HEAD := 0.65
## Energía que gasta cada repetición del gym (ver _do_gym_pulse): base de la ventaja de Físico.
const GYM_REP_ENERGY := 0.008
## Tiempo mínimo fuera (s) para el bono de bienvenida.
const WELCOME_MIN_S := 60.0
const RATION_FULL := 0.92  # saciedad a la que llega como mucho una ración gratuita
## Navegación continua lateral (flechas y bordes) y correr al mantener presionado.
const HOLD_RUN_DELAY := 0.35
const EDGE_START_DELAY := 0.28
const EDGE_HOLD_STOP_DELAY := 0.25
const EDGE_LEFT_FRAC := 0.16
const EDGE_RIGHT_FRAC := 0.84
## Con el dedo puesto, a esta distancia del centro del cuarto ya se encadena el siguiente: más
## que la frenada en carrera, para cruzar varias puertas sin aflojar el paso.
const NAV_CHAIN_DIST := 1.4
## Acción rápida desde otro cuarto: a partir de esta distancia se salta directo a él y se entra
## andando los últimos metros.
const QUICK_JUMP_DIST := 2.3
const QUICK_JUMP_ENTRY := 1.4
const DEFAULT_INSTALLED_APPS := ["store", "browser", "notepad", "shop", "news", "games", "health"]
const STORE_OPTIONAL_APPS := ["wallpaper", "antivirus", "media", "slots", "tor"]
## Clave de `enabled_apps` de cada app del Store; el antivirus es local (como las notas).
const STORE_APP_KEYS := {"wallpaper": "wallpapers", "antivirus": "notes", "media": "media", "slots": "slots", "tor": "browser"}
const MILESTONES: Array[Dictionary] = [
	{"id": "work_pc", "title": "Trabajar o usar la PC", "reward": 15},
	{"id": "cook_meal", "title": "Cocinar o comer en casa", "reward": 15},
	{"id": "water_plant", "title": "Regar una planta", "reward": 15},
	{"id": "buy_gym", "title": "Comprar el Gym del patio", "reward": 30, "needs": "gym"},
	{"id": "place_decor", "title": "Amueblar con 1 decoración", "reward": 20, "needs": "shop"},
	{"id": "meals_10", "title": "Comer 10 veces", "reward": 25, "goal": 10},
	{"id": "skill_3", "title": "Una habilidad a nivel 3", "reward": 25, "goal": 3},
	{"id": "skill_6", "title": "Dominar una habilidad (nivel 6)", "reward": 60, "goal": 6},
]
const MILESTONE_ICONS := {
	"work_pc": "coin",
	"cook_meal": "apple",
	"water_plant": "drop",
	"buy_gym": "bolt",
	"place_decor": "star",
	"meals_10": "pizza",
	"skill_3": "stats",
	"skill_6": "stats",
}

var sim := Biosim.new()
var house: House
var human: Human
var hospital: Hospital
var intro_origin: IntroOrigin
var loading: LoadingScreen
var fx: Fx
var cam: CameraRig
var hud: Hud
var ball: BallGame
var gfx: Graphics
var sfx: Sfx
var mode := "main"
var busy := false
var _ball_round := 0
## Récord de toques de la pelota (se guarda en la partida).
var _ball_best := 0
var _plant_cam_seq := 0
var _gym_reps := 0
var _gym_combo := 0
var _gym_phase := 0.0
var _gym_style := "workout"
## Ritmo del gym. Un pulso cada PI de fase (cursor en el centro); cada pulso se juzga una vez.
## [periodo inicial, periodo mínimo] en segundos según el ejercicio.
const GYM_BEAT := {
	"curl": [1.5, 1.0], "press": [1.7, 1.2], "squat": [1.9, 1.4], "pullup": [2.0, 1.5],
	"bag": [1.3, 0.8], "workout": [1.5, 1.0],
}
## Ventana de acierto (± s) al empezar y con el ritmo al máximo, y combo que lo alcanza.
const GYM_WIN_EASY := 0.15
const GYM_WIN_HARD := 0.09
const GYM_COMBO_TOP := 16.0
## Planos [cámara, mira] relativos al centro del gym; sin entrada, el plano "gym" normal.
const GYM_SHOTS := {
	"press": [Vector3(-0.2, 1.4, 3.9), Vector3(0.0, 1.14, 0.66)],
	"squat": [Vector3(-0.35, 1.3, 4.0), Vector3(0.0, 0.92, 0.6)],
	"pullup": [Vector3(-0.2, 1.45, 3.6), Vector3(0.0, 1.22, 0.0)],
	"bag": [Vector3(2.15, 1.35, 3.6), Vector3(0.55, 1.0, 0.66)],
}
var _gym_k := 0.0  # 0 → 1: dificultad actual (sube con el combo, sin saltos)
var _gym_judged := 0  # último pulso ya acertado o fallado
var _gym_hit_beat := 0  # último pulso acertado
var _gym_reps_paid := 0  # reps ya contadas en la moneda periódica
var _gym_boost := 0.0
var _groom_seq := 0
var _groom_ready_ms := 0
var _work_carry := 0.0  # fracción pendiente de la ventaja de Trabajo
var _work_xp_ready_ms := 0
var _eat_combo := 0
## Toques rítmicos durante la comida (cada 2 dan +$1).
var _eat_taps := 0
var _paused_at := 0.0
var _spank_count := 0
var room := "living"
var character_id := "lia"
var autotest_cfg := {}
var styles := {}  # personaje -> estilo guardado
var names := {}  # personaje -> nombre
var identity := {}  # rasgos permanentes fijados en el hospital
var identity_locked := false
var onboarding_done := false
var owned_items: Array[String] = []
var owned_decor: Array[String] = []
var placed_decor: Array[String] = []
var room_lights: Dictionary = {
	"bath": true,
	"bedroom": true,
	"living": true,
	"kitchen": true,
	"patio": true,
}
var _bedroom_light_before_sleep := true
var _bedroom_sleep_saved := false
var plants: Array[Dictionary] = [
	{"type": "daisy", "stage": 0, "growth": 0.0, "water": 0.0, "watered": false, "next_stage_at": 0.0},
	{"type": "tulip", "stage": 0, "growth": 0.0, "water": 0.0, "watered": false, "next_stage_at": 0.0},
	{"type": "herb", "stage": 0, "growth": 0.0, "water": 0.0, "watered": false, "next_stage_at": 0.0},
]
var _sole_wet := 0.0  # agua en la suela (0 … 1): intensidad de la próxima huella
var _dance_t := 0.0
var _dance_coin_t := 0.0
var _gym_coin_t := 0.0
var _prev_time_of_day := "day"
var settings := {
	"pajamas": true,
	"bath_swimsuit": true,  # false: se ducha con la ropa que lleva puesta
	"led_fx": false,
	"vol_fx": 0.8,
	"vol_amb": 0.5,
	"mute": false,
	"owned": [],
	"wallpapers_owned": ["bliss_xp"],
	"wallpaper": "bliss_xp",
	"gym_unlocked": false,
	"country_id": CountriesConfig.DEFAULT_ID,
}
var food: FoodModel
var bath_step := ""
var wr_set := "daily"
## Clima exterior: hora del día (day/sunset/night) + precipitación (clear/rain/storm/hail).
var time_of_day := "day"
var precip := "clear"
var raining := false
var loading_done := false

var _stand_head_y := 1.6
var _save_t := 0.0
var _flush := 0.0
## Fases en la cama: 0 de pie junto a ella, 1 sentada en el borde, 2 tumbada.
var _lie := 0.0
var _lie_goal := 0.0
var _lie_from := Transform3D.IDENTITY
var _bed_cam_k := -1.0  # último encuadre de la cama aplicado
var _bed_seq := 0  # cambia al acostarse o despertar: corta la secuencia que quedara a medias
var _waking := false
var _cover_tw: Tween
## Máxima penetración (m) de cualquier parte del cuerpo en colchón o suelo al acostarse.
var bed_clip := 0.0
var _finger := Vector2.ZERO
var _finger_down := false
var _finger_start := Vector2.ZERO
var _finger_t := 0.0
var _tickle_cd := 0.0
var _rub_t := 0.0
var _scrub_snd := 0.0
var _water_line := 9.0
var _wet_goal := 0.0
var _towel_pct := -1
## Poses: índice en DanceLibrary.POSES, dedo en espera, dedo arrastrando y tiempo aguantado.
var _pose_idx := 0
var _pose_pending := false
var _pose_drag := false
var _pose_t := 0.0
var _pose_ref := Vector2.ZERO
var _pose_held := 0.0
var _idle_t := 0.0
var _idle_next := 18.0
var _tipsy := false
var _wet_dt := 0.0
## Constantes de tiempo τ (s) de las exponenciales e^(-t/τ) de mojado y secado.
const WET_TAU := 2.0
const DRY_TAU := 18.0  # sin toalla, en un minuto apenas queda agua (el pecho, lo último)
const SOLE_WET_TAU := 0.6
const SOLE_DRY_TAU := 5.0
const WET_TICK := 0.05
var _wr_yaw := 0.0
## De dónde salió para probarse ropa: {"room", "pos"} (vacío fuera del armario).
var _wr_home := {}
var _wr_veil: ColorRect
var _food_id := ""
var _food_bites := 3
var _food_bites_taken := 0
var _health_sync_t := 0.0
var _path: Array[Vector3] = []
var _path_yaw := 0.0
var _path_done: Callable
var _path_active := false  # recorrido de una acción en curso (walk_path)
var _path_leg := Vector3.ZERO  # punto al que va ahora mismo
var _skip_save := false
var _weather_t := 150.0
const SKY_BLEND_TIME := 3.0  # segundos entre día, atardecer y noche
var _day_cycle_t := 180.0
var _sky_tw: Tween
var _thunder_t := 6.0
var _rng := RandomNumberGenerator.new()
var _country_tick := 0.0
var _outage_on := false
var _outage_t := 0.0
var _outage_check_t := 45.0
var _street: Street
var _pc_resume := false  # vuelve a una PC que ya estaba encendida
var _delivery_here := false
var _courier_talks := -1  # -1 al azar; el autotest fuerza 0 o 1
var _crawl_on := false
var _crawl_pending := false
var _crawl_t := 0.0
var _slots_from_pc := false  # al salir de la tragaperras se vuelve al escritorio
var _awake_set := "daily"  # conjunto que llevaba antes de ponerse el pijama
var _bath_prev_set := "daily"  # conjunto que llevaba antes de ponerse el bañador para la ducha
## Inicio (primera partida): "" fuera de él; "origin", "pick", "grow", "done".
var intro_step := ""
var _nav_active := false
var _nav_target_x := 0.0
var _nav_hold_dir := 0
var _nav_hold_source := ""  # "", "arrow", "edge"
var _nav_hold_t := 0.0
var _nav_hold_from := ""  # cuarto donde se empezó a mantener
var _nav_running := false
var _edge_pending_dir := 0
var _edge_pending_t := 0.0
var _footstep_connected := false

signal _walked


func _ready() -> void:
	randomize()
	_rng.randomize()
	# El botón atrás de Android lo atiende _on_back_pressed(): cierra lo abierto o sale guardando.
	get_tree().quit_on_go_back = false
	autotest_cfg = Autotest.read_config()
	loading = LoadingScreen.new()
	add_child(loading)
	loading.set_progress(0.08, "Preparando…")
	_boot.call_deferred()


func _boot() -> void:
	await get_tree().process_frame
	var data := {} if not autotest_cfg.is_empty() else SaveStore.load_data()
	character_id = str(autotest_cfg.get("character", data.get("character", "lia")))
	if not Catalog.CHARACTERS.has(character_id):
		character_id = "lia"
	styles = data.get("styles", {})
	names = data.get("names", {})
	identity = data.get("identity", {})
	onboarding_done = bool(data.get("onboarding_done", not data.is_empty()))
	identity_locked = bool(data.get("identity_locked", not data.is_empty()))
	owned_items.clear()
	for oi in data.get("owned_items", []):
		var oid := str(oi)
		if oid not in owned_items:
			owned_items.append(oid)
	owned_decor.clear()
	var raw_owned_decor: Variant = data.get("owned_decor", [])
	if raw_owned_decor is Array:
		for di in (raw_owned_decor as Array):
			var did := str(di)
			if did != "" and did not in owned_decor:
				owned_decor.append(did)
	placed_decor.clear()
	var raw_placed_decor: Variant = data.get("placed_decor", [])
	if raw_placed_decor is Array:
		for pi in (raw_placed_decor as Array):
			var pid := str(pi)
			if pid != "" and pid not in placed_decor:
				placed_decor.append(pid)
	room_lights = _default_room_lights()
	var raw_lights: Variant = data.get("room_lights", {})
	if raw_lights is Dictionary:
		for lk: Variant in (raw_lights as Dictionary).keys():
			var rk := str(lk)
			if room_lights.has(rk):
				room_lights[rk] = bool((raw_lights as Dictionary)[lk])
	if data.has("plants") and data["plants"] is Array:
		var saved_p: Array = data["plants"]
		for i in mini(saved_p.size(), plants.size()):
			if saved_p[i] is Dictionary:
				plants[i].merge(saved_p[i], true)
	for i in plants.size():
		plants[i]["watered"] = bool(plants[i].get("watered", false))
		plants[i]["next_stage_at"] = float(plants[i].get("next_stage_at", 0.0))
	_ball_best = int(data.get("ball_best", 0))
	settings.merge(data.get("settings", {}), true)
	if settings.get("owned", null) is Array:
		for oi in (settings["owned"] as Array):
			var oid2 := str(oi)
			if oid2 not in owned_items:
				owned_items.append(oid2)
	settings["owned"] = owned_items.duplicate()
	Wardrobe.shop_owned = owned_items.duplicate()
	if not (settings.get("wallpapers_owned", null) is Array):
		settings["wallpapers_owned"] = ["bliss_xp"]
	elif "bliss_xp" not in (settings["wallpapers_owned"] as Array):
		(settings["wallpapers_owned"] as Array).append("bliss_xp")
	if str(settings.get("wallpaper", "")) == "":
		settings["wallpaper"] = "bliss_xp"
	settings["installed_apps"] = _installed_apps()
	_advance_plants_to_now(false)
	_migrate_mh_default()
	var saved_sim: Dictionary = data.get("sim", {}) if data.get("sim", null) is Dictionary else {}
	sim.from_dict(saved_sim)
	var saved_settings: Dictionary = data.get("settings", {}) if data.get("settings", null) is Dictionary else {}
	if saved_settings.has("country_id") and str(saved_settings["country_id"]) != "":
		sim.set_country(str(saved_settings["country_id"]))
	elif not saved_sim.has("country_id"):
		sim.set_country(CountriesConfig.DEFAULT_ID)
	settings["country_id"] = sim.country_id
	# Partidas anteriores al catálogo ampliado: sus adornos pasan al inventario, gratis. Donde
	# no hay tienda para volver a colocarlos se dejan puestos.
	Catalog.migrate_decor(data, owned_decor, placed_decor, not CountriesConfig.app_enabled(sim.country_id, "shop"))
	settings[Catalog.DECOR_REV_KEY] = Catalog.DECOR_REV
	var away := 0.0
	if data.has("saved_at"):
		away = SaveStore.now_utc() - float(data["saved_at"])
		sim.catch_up(away)

	gfx = Graphics.new()
	add_child(gfx)
	var gs: Dictionary = data.get("graphics", {})
	if autotest_cfg.has("preset"):
		gs = {"preset": autotest_cfg["preset"]}
	gfx.load_settings(gs)
	gfx.apply()
	sfx = Sfx.new()
	add_child(sfx)
	Sfx.load_settings(settings)
	print("PULSE user_dir=%s renderer=%s preset=%s" % [OS.get_user_data_dir(),
		RenderingServer.get_current_rendering_method(), Graphics.preset])
	loading.set_progress(0.28, "Cargando texturas…")
	await get_tree().process_frame
	Pbr.loaded()

	house = House.new()
	add_child(house)
	house.set_plants(plants)
	_sync_house_decor_and_lights()
	fx = Fx.new()
	add_child(fx)
	ball = BallGame.new()
	add_child(ball)
	ball.position = House.spot("patio")
	ball.best_score = _ball_best
	cam = CameraRig.new()
	add_child(cam)
	cam.make_current()
	loading.set_progress(0.55, "Construyendo la casa…")
	await get_tree().process_frame

	hud = Hud.new()
	add_child(hud)
	hud.action.connect(do_action)
	hud.food_chosen.connect(eat)
	hud.room_step.connect(step_room)
	hud.room_hold_changed.connect(_on_room_hold)
	hud.setting.connect(_on_setting)
	hud.wardrobe_event.connect(_on_wardrobe)
	hud.intro_changed.connect(hospital_preview)
	hud.intro_confirmed.connect(hospital_confirm)
	hud.enter_pc.connect(open_pc)
	hud.enter_tv.connect(open_tv)
	hud.enter_dance.connect(open_dance)
	hud.enter_slots.connect(open_slots)
	hud.enter_gym.connect(open_gym)
	hud.enter_stargaze.connect(open_stargaze)
	hud.slots_delta.connect(_on_slots_delta)
	hud.slots_overlay.perk.connect(_on_slots_perk)
	hud.dance_picked.connect(set_dance_style)
	hud.gym_picked.connect(set_gym_style)
	hud.gym_pulse.connect(_do_gym_pulse)
	hud.phone_app_installed.connect(_on_phone_app_installed)
	hud.set_led_fx(bool(settings.get("led_fx", false)))
	hud.shop_buy.connect(buy_shop_item)
	hud.buy_wallpaper.connect(_on_buy_wallpaper)
	hud.apply_wallpaper.connect(_on_apply_wallpaper)
	hud.order_food.connect(_on_phone_order)
	hud.go_outside.connect(go_outside)
	hud.pc_overlay.crashed.connect(_on_pc_crashed)
	PowerFx.skip = not autotest_cfg.is_empty()
	hud.pc_coins.connect(_on_pc_coins)
	hud.pc_game.connect(_on_pc_game)
	hud.plant_action.connect(on_plant_action)
	if hud.pc_overlay != null and hud.pc_overlay.has_signal("decor_action"):
		hud.pc_overlay.connect("decor_action", _on_pc_decor_action)
	if hud.pc_overlay != null and hud.pc_overlay.has_signal("app_installed"):
		hud.pc_overlay.connect("app_installed", _on_pc_app_installed)
	hud.set_plant_states(plants)
	_sync_gym_unlock()
	_sync_shop_furniture()
	_sync_phone_unlock()
	_sync_phone_apps(not data.is_empty())
	hud.immersive_closed.connect(close_immersive)
	hud.set_settings(settings)
	hud.set_country(sim.country_id)
	_refresh_quests()
	hud.set_weather(weather_kind())
	ball.hit.connect(_on_ball_hit)
	ball.ended.connect(_on_ball_ended)
	ball.coin_bonus.connect(_on_ball_bonus)
	gfx.changed.connect(_on_graphics_changed)
	loading.set_progress(0.78, "Preparando personaje…")
	await get_tree().process_frame

	_spawn_human(character_id)
	hud.update_state(sim)
	_sync_health()
	await _prewarm_shaders()
	loading.set_progress(0.96, "¡Listo!")
	await get_tree().process_frame

	if not onboarding_done and autotest_cfg.is_empty():
		show_origin_intro()
	elif sim.asleep:
		_enter_sleep(true)
	else:
		_place_in(room)
		hud.say("¡Hola! Soy %s" % _name())
	get_viewport().size_changed.connect(_fit_camera)
	_fit_camera.call_deferred()
	loading_done = true
	_welcome_back(away)
	if loading and is_instance_valid(loading):
		loading.finish(0.35 if autotest_cfg.is_empty() else 0.1)
	if not autotest_cfg.is_empty():
		var at := Autotest.new()
		at.main = self
		at.cfg = autotest_cfg
		add_child(at)


func _name() -> String:
	return str(names.get(character_id, Catalog.CHARACTERS[character_id]))


## v0.11.0: las partidas que aún llevan el conjunto diario inicial plano (camiseta +
## vaqueros sin personalizar) pasan una sola vez al traje MakeHuman texturizado.
func _migrate_mh_default() -> void:
	if int(settings.get("mh_default_migrated", 0)) >= 1:
		return
	for id: String in styles:
		if not (styles[id] is Dictionary):
			continue
		var st: Dictionary = styles[id]
		var sets: Dictionary = st.get("sets", {})
		if not (sets.get("daily", null) is Dictionary):
			continue
		var daily: Dictionary = sets["daily"]
		var g: String = Catalog.gender_of(id)
		var colors: Dictionary = daily.get("colors", {}) if daily.get("colors", {}) is Dictionary else {}
		if str(daily.get("top", "")) == g + "_tee" and str(daily.get("bottom", "")) == g + "_jeans" \
				and str(daily.get("full_body", "")) == "" and colors.is_empty():
			daily["full_body"] = g + "_mh_casual1"
			daily["top"] = ""
			daily["bottom"] = ""
			sets["daily"] = daily
			st["sets"] = sets
			styles[id] = st
	settings["mh_default_migrated"] = 1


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
		var st: Dictionary = Wardrobe.default_style(human.gender, Catalog.default_hair(id))
		st.merge(Wardrobe.migrate_style(styles[id]), true)
		# Vuelve con el conjunto que eligió (calle, bañador o pijama); partidas antiguas: diario.
		var worn := str(st.get("worn_set", "daily"))
		human.apply_style(st, worn if worn in Wardrobe.SETS else "daily")
	styles[id] = human.style.duplicate(true)
	human.position = at
	human.set_yaw(yaw)
	human.set_body_weight(sim.body_weight)
	human.bite_taken.connect(_on_bite)
	human.food_grabbed.connect(_on_food_grabbed)
	human.eat_finished.connect(_on_eat_finished)
	human.arrived.connect(_on_arrived)
	_footstep_connected = false
	if human.has_signal("footstep"):
		human.connect("footstep", _on_human_footstep)
		_footstep_connected = true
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
	var eye := _stand_head_y
	cam.define_shot("face", Vector3(0.28, eye + 0.12, 1.25), Vector3(0.0, eye + 0.02, 0.0), 38.0)


## Planos del armario: cada zona entra entera entre la fila superior y el panel, sea cual
## sea la proporción de la pantalla.
func _define_wardrobe_shots() -> void:
	var h := human.height()
	var eye := _stand_head_y
	var vh := get_viewport().get_visible_rect().size.y
	var top := hud.top_ui_bottom() / vh + 0.015
	# Recién abierto, el panel aún no tiene sitio (y = 0): se usa su alto nominal.
	var panel_y := vh - WardrobePanel.HEIGHT - 24.0
	var laid := hud.wardrobe_panel.get_global_rect().position.y
	if hud.wardrobe_panel.visible and laid > vh * 0.4:
		panel_y = minf(panel_y, laid)
	var bottom := panel_y / vh - 0.015
	cam.frame_zone("wr_face", eye - 0.24, h + 0.1, 0.4, top, bottom, 0.05, 38.0)
	cam.frame_zone("wr_torso", h * 0.43, h + 0.08, 0.84, top, bottom)
	cam.frame_zone("wr_legs", -0.04, h * 0.66, 0.8, top, bottom, 0.2)
	cam.frame_zone("wr_feet", -0.08, 0.5, 0.62, top, bottom, 0.45, 38.0)
	cam.frame_zone("wr_body", -0.06, h + 0.1, 0.9, top, bottom)


func _place_in(id: String) -> void:
	_cancel_manual_nav()
	room = id
	_set_house_active_room(room)
	human.position = House.spot(id)
	human.set_yaw(0.0)
	var rx: float = House.room_x(id)
	if cam.has_method("set_follow_x"):
		cam.call("set_follow_x", rx)
	cam.follow_x = rx
	cam.set_shot("living_wide" if id == "living" else "full", true)
	_update_room_bar()


func _update_room_bar() -> void:
	var i := House.ROOMS.find(room)
	hud.set_room(House.ROOM_NAMES[room], i > 0, i < House.ROOMS.size() - 1, room)


## Coste de la lógica de main en el último fotograma (µs), para el autotest.
var frame_us := 0


func _process(delta: float) -> void:
	var t0 := Time.get_ticks_usec()
	_process_main(delta)
	frame_us = Time.get_ticks_usec() - t0


func _process_main(delta: float) -> void:
	if not loading_done or hud == null or human == null:
		return
	if mode == "origin":
		return
	var was_asleep := sim.asleep
	sim.advance(delta / 3600.0)
	if was_asleep and not sim.asleep and mode == "sleep" and not busy:
		_wake("¡Buenos días! Qué bien he dormido")
	hud.update_state(sim)

	human.mood = sim.mood()
	if human.has_method("set_energy_mood"):
		human.call("set_energy_mood", sim.get_need("energy"), sim.get_need("hunger"))
	_flush = maxf(0.0, _flush - delta * 0.08)
	var dirt := clampf((0.55 - sim.get_need("hygiene")) / 0.55, 0.0, 1.0)
	var pale := clampf((0.3 - minf(sim.get_need("energy"), sim.get_need("hunger"))) / 0.3, 0.0, 1.0)
	human.set_skin_state(_flush, dirt, pale)

	_update_manual_nav(delta)
	_update_crawl(delta)
	_update_pose(delta)
	_update_idle_life(delta)
	_update_delivery()

	# La cámara acompaña al personaje al cruzar de un cuarto a otro o caminar hacia los bordes.
	if mode == "intro":
		cam.follow_x = HOSPITAL_X
	elif mode == "street":
		cam.follow_x = STREET_X
	elif human.is_crawling():
		_crawl_camera()
	elif _nav_active or (human.is_walking() and mode in ["main", "busy"]):
		var tx: float = clampf(human.global_position.x, House.room_x("bath"), House.room_x("patio"))
		if cam.has_method("set_follow_x"):
			cam.call("set_follow_x", tx)
		else:
			cam.follow_x = lerpf(cam.follow_x, tx, clampf(delta * 5.0, 0.0, 1.0))
	elif mode == "main" and cam.shot in ["full", "living_wide"]:
		var tx2: float = clampf(human.global_position.x, House.room_x("bath"), House.room_x("patio"))
		if cam.has_method("set_follow_x"):
			cam.call("set_follow_x", tx2)
		else:
			cam.follow_x = lerpf(cam.follow_x, tx2, clampf(delta * 4.0, 0.0, 1.0))
	elif not human.is_walking():
		cam.follow_x = lerpf(cam.follow_x, House.room_x(room), 1.0 - exp(-3.0 * delta))
	house.follow(cam.follow_x)

	_update_lying(delta)
	_update_bath(delta)
	_update_outdoors_and_plants(delta)
	_update_dance(delta)
	_update_gym(delta)
	_update_look()
	_update_weather(delta)
	_update_country_effects(delta)
	Sfx.ambient("amb_rain" if raining else ("amb_night" if house.get_night() > 0.5 else "amb_day"))

	house.contact_shadow.visible = _lie < 0.05
	house.contact_shadow.position = Vector3(human.global_position.x, 0.016, human.global_position.z + 0.02)
	if mode == "sleep":
		fx.show_zzz(human.head_global_position() + Vector3(0.15, 0.35, 0.0), _lie > 1.95 and sim.asleep)
	if mode == "eat":
		hud.set_eat_state(human.eat_bites_remaining(), human.eat_bites_total(), human.eat_stage())
	if absf(human.body_weight - sim.body_weight) > 0.002:
		human.set_body_weight(sim.body_weight)
	_health_sync_t += delta
	if _health_sync_t >= 1.0:
		_health_sync_t = 0.0
		_sync_health()
	if mode == "play" and ball.active and not ball.waiting:
		# Sigue la pelota con las manos cuando baja cerca.
		var bp := ball.global_position + ball.pos
		if ball.vel.y < 0.0 and bp.y < human.height() + 0.1 and bp.y > 0.9:
			human.reach(bp, 0.15)
	if mode == "tv":
		# Ver la tele relajado en el sofá recupera diversión poco a poco.
		sim.add("fun", delta * 0.025)
	elif mode == "sofa":
		# Descansar en el sofá recupera energía y diversión suavemente.
		sim.add("energy", delta * 0.018)
		sim.add("fun", delta * 0.015)
	_tickle_cd = maxf(0.0, _tickle_cd - delta)
	if _finger_down:
		_finger_t += delta

	_save_t += delta
	if _save_t > SAVE_INTERVAL:
		_refresh_quests()
		save()


## Clima exterior: hora del día (day/sunset/night) + precipitación (clear/rain/storm/hail).
## Nunca llueve dentro de la casa; en tormenta hay relámpagos y trueno sutil.
func weather_kind() -> String:
	return precip if precip != "clear" else time_of_day


func set_weather_state(kind: String) -> void:
	match kind:
		"day", "sunset", "night":
			time_of_day = kind
			precip = "clear"
		"rain", "storm", "hail":
			precip = kind
		_:
			return
	raining = precip != "clear"
	house.set_weather(precip)
	if mode != "sleep":
		_blend_sky()
	if kind == "storm":
		_thunder_t = 0.8
	if hud:
		hud.set_weather(weather_kind())


## Lleva el cielo a la hora actual con una transición corta (al instante en el autotest).
func _blend_sky() -> void:
	_stop_sky_blend()
	var dusk := 1.0 if time_of_day == "sunset" else 0.0
	var night := 1.0 if time_of_day == "night" else 0.0
	if not autotest_cfg.is_empty():
		house.set_dusk(dusk)
		house.set_night(night)
		return
	var dusk_moves := not is_equal_approx(house.get_dusk(), dusk)
	var night_moves := not is_equal_approx(house.get_night(), night)
	if not dusk_moves and not night_moves:
		return
	_sky_tw = create_tween().set_parallel(true)
	if dusk_moves:
		_sky_tw.tween_method(house.set_dusk, house.get_dusk(), dusk, SKY_BLEND_TIME)
	if night_moves:
		_sky_tw.tween_method(house.set_night, house.get_night(), night, SKY_BLEND_TIME)


func _stop_sky_blend() -> void:
	if _sky_tw != null and _sky_tw.is_valid():
		_sky_tw.kill()
	_sky_tw = null


func _update_weather(delta: float) -> void:
	if precip == "storm":
		_thunder_t -= delta
		if _thunder_t <= 0.0:
			# Cuanto más lejos cae, más flojo el destello y más tarda el trueno: de 0,4 a 1,1 km
			# a 343 m/s son 1,2 … 3,2 s (siempre antes del siguiente relámpago).
			var dist := randf_range(0.25, 0.85)
			house.flash(lerpf(1.0, 0.7, dist))
			var km := lerpf(0.1, 1.3, dist)
			get_tree().create_timer(km / 0.343).timeout.connect(func() -> void: Sfx.thunder(dist))
			_thunder_t = randf_range(5.0, 11.0)
	if not autotest_cfg.is_empty():
		return
	# Ciclo automático de hora del día (día -> atardecer -> noche -> día).
	_day_cycle_t -= delta
	if _day_cycle_t <= 0.0 and mode != "stargaze" and mode != "sleep":
		var order := ["day", "sunset", "night"]
		var next_tod: String = order[(order.find(time_of_day) + 1) % order.size()]
		time_of_day = next_tod
		_blend_sky()
		hud.set_weather(weather_kind())
		_day_cycle_t = 180.0
	_weather_t -= delta
	# Mirando las estrellas puede escampar, pero no empezar a llover.
	if _weather_t > 0.0 or (mode == "stargaze" and precip == "clear"):
		return
	if precip != "clear":
		set_weather_state(time_of_day)
		_weather_t = _rng.randf_range(240.0, 480.0)
	else:
		var picked: String = CountriesConfig.pick_weather(sim.country_id, _rng)
		if picked in ["rain", "storm", "hail"]:
			set_weather_state(picked)
			_weather_t = _rng.randf_range(70.0, 180.0)
		else:
			set_weather_state(time_of_day)
			_weather_t = _rng.randf_range(120.0, 300.0)


func set_rain(on: bool) -> void:
	set_weather_state("rain" if on else time_of_day)


func _update_look() -> void:
	if mode == "play":
		human.set_look(ball.global_position + ball.pos)
	elif mode == "street" and _street != null and _street.courier != null:
		human.set_look(_street.courier.head_global_position())
		_street.courier.set_look(human.head_global_position())
	elif human.is_crawling():
		human.clear_look()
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


## De pie <-> sentada en el borde <-> tumbada, sin teletransportes: la pelvis sigue una
## trayectoria continua; al recostarse se inclina hacia la almohada (lado de la cabeza),
## rueda hasta quedar boca arriba y sube las piernas. El cuerpo se eleva lo justo para que
## ningún punto atraviese el colchón.
func _update_lying(delta: float) -> void:
	if not human.lying or mode == "stargaze":
		return
	var spd := 0.7 if (_lie < 1.0) == (_lie_goal > _lie) else 0.55
	_lie = move_toward(_lie, _lie_goal, delta * spd)
	_pose_on_bed(_lie)
	_bed_camera(_lie)
	if _lie_goal <= 0.0 and _lie <= 0.0:
		human.lying = false
		human.sit = 0.0
		human.transform = _lie_from
	else:
		bed_clip = maxf(bed_clip, _bed_penetration(true))


## Encuadre al acostarse o levantarse: sentada en el borde se ve entera (el plano de
## dormir mira a la almohada y la dejaría fuera); al recostarse pasa al plano de dormir.
func _bed_camera(lie: float) -> void:
	if mode != "sleep":
		return
	# Al levantarse la cámara se adelanta (va con retraso): llega antes de sentarse.
	var k := smoothstep(1.35, 1.95, lie) if _lie_goal < lie else smoothstep(1.0, 1.85, lie)
	if cam.shot == "bed" and k == _bed_cam_k:
		return  # dormida el plano no cambia: no se recalcula en cada fotograma
	_bed_cam_k = k
	var s: Dictionary = CameraRig.SHOTS["sleep"]
	var sit_pos := Vector3(0.45, 1.5, 1.8)
	var sit_look := Vector3(0.0, 0.95, -0.5)
	cam.define_shot("bed", sit_pos.lerp(s["pos"], k), sit_look.lerp(s["look"], k), 40.0)
	if cam.shot != "bed":
		cam.set_shot("bed")


func _pose_on_bed(t: float) -> void:
	human.sit_seat = House.MATTRESS_TOP + 0.1
	if t <= 1.0:
		human.sit = smoothstep(0.0, 1.0, t)
		human.transform = _lie_from
		return
	var u := clampf(t - 1.0, 0.0, 1.0)
	human.sit = 1.0 - smoothstep(0.5, 1.0, u)
	# De lado hacia la almohada (-X) y luego boca arriba: Rx(-90) * Rz(90) = tumbada.
	var r1 := smoothstep(0.0, 0.7, u)
	var r2 := smoothstep(0.15, 0.85, u)
	var b := Basis(Vector3.RIGHT, -PI * 0.5 * r2) * Basis(Vector3.BACK, PI * 0.5 * r1) * _lie_from.basis
	var p_sit := _lie_from * human.pelvis_local(1.0)
	var p_lie := house.lying_origin() + LYING_BASIS * human.pelvis_local(0.0)
	var p := p_sit.lerp(p_lie, smoothstep(0.05, 0.9, u))
	var xf := Transform3D(b, p - b * human.pelvis_local(human.sit))
	# Se eleva lo necesario para que cabeza, hombros, caderas y piernas queden por encima
	# del colchón (o del suelo, fuera de la cama).
	var lift := 0.0
	for e: Array in human.body_points():
		var g: Vector3 = xf * (e[1] as Vector3)
		lift = maxf(lift, _surface_at(g) + float(e[2]) - g.y)
	xf.origin.y += lift * smoothstep(0.0, 0.12, u)
	human.transform = xf


const LYING_BASIS := Basis(Vector3(0, 0, -1), Vector3(-1, 0, 0), Vector3(0, 1, 0))


## Altura de la superficie bajo un punto: colchón dentro de la cama, suelo fuera.
func _surface_at(g: Vector3) -> float:
	var bc := house.bed_center()
	if absf(g.x - bc.x) < House.BED_LEN * 0.5 and absf(g.z - bc.z) < House.BED_W * 0.5:
		return House.MATTRESS_TOP
	return 0.0


func _bed_penetration(with_hands: bool) -> float:
	var worst := 0.0
	for e: Array in human.body_points(with_hands):
		var g: Vector3 = human.global_transform * (e[1] as Vector3)
		# El centro del hueso no puede quedar por debajo de la superficie más medio grosor
		# (las manos pueden apoyarse del todo).
		var r := 0.0 if String(e[0]).begins_with("hand") else float(e[2]) * 0.5
		worst = maxf(worst, _surface_at(g) + r - g.y)
	return worst


## Avance exponencial hacia `goal`: exacto para cualquier delta, no depende de los FPS.
static func _approach_exp(from: float, goal: float, tau: float, delta: float) -> float:
	var v := goal + (from - goal) * exp(-delta / tau)
	return goal if absf(v - goal) < 0.005 else v


## Mojado por lluvia y secado de ropa y piel. Acumula tiempo y lo aplica 20 veces por segundo
## (mismo resultado): así no se reescriben todos los materiales en cada fotograma.
func _update_rain_wetness(delta: float) -> void:
	_wet_dt += delta
	if _wet_dt < WET_TICK:
		return
	var w := _approach_exp(human.wetness, _wet_goal, WET_TAU if _wet_goal > human.wetness else DRY_TAU, _wet_dt)
	_wet_dt = 0.0
	if w > human.wetness and _wet_goal > 0.0:
		human.clear_dry()
	if w < 0.03 and _wet_goal <= 0.0:
		w = 0.0
		human.clear_dry()
	if w != human.wetness:
		human.set_wetness(w)


func _update_bath(delta: float) -> void:
	if mode == "bath":
		# Ducha y toalla: rápido y lineal, al ritmo de sus pasos.
		var w := move_toward(human.wetness, _wet_goal, delta * (0.8 if _wet_goal > human.wetness else 0.3))
		if absf(w - human.wetness) > 0.0001:
			human.set_wetness(w)
	else:
		_update_rain_wetness(delta)
	Sfx.set_loop("shower", mode == "bath" and bath_step in ["wet", "rinse"], -3.0)
	Sfx.set_loop("dry", mode == "bath" and bath_step == "dry" and _rub_t > 0.0, -5.0)
	_scrub_snd = maxf(0.0, _scrub_snd - delta)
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
			# La toalla va con el dedo; sin frotar, la sostiene delante.
			human.set_action("rub" if _rub_t > 0.0 else "dry")
			if _rub_t > 0.0:
				var at := human.rub_global_position() + Vector3(0.0, 0.0, 0.07)
				fx.set_towel(true, at + Vector3(0.19, 0.0, 0.0), at - Vector3(0.19, 0.0, 0.0))
			else:
				fx.set_towel(true, human.hand_global_position("l"), human.hand_global_position("r"))
			var pct := roundi(human.towel_progress() * 100.0)
			if pct != _towel_pct:
				_towel_pct = pct
				hud.set_bath_step("Pasa la toalla con el dedo · %d %%" % pct, "Listo")
			if pct >= 100:
				_end_bath()


func save() -> void:
	_save_t = 0.0
	if not autotest_cfg.is_empty() or _skip_save or intro_step != "":
		return
	settings["country_id"] = sim.country_id
	styles[character_id] = human.style.duplicate(true)
	styles[character_id]["worn_set"] = _chosen_set()
	var lights_to_save: Dictionary = room_lights.duplicate()
	if _bedroom_sleep_saved:
		lights_to_save["bedroom"] = _bedroom_light_before_sleep
	SaveStore.save_data({"sim": sim.to_dict(), "saved_at": SaveStore.now_utc(), "character": character_id,
		"styles": styles, "names": names, "identity": identity, "identity_locked": identity_locked,
		"onboarding_done": onboarding_done, "owned_items": owned_items,
		"owned_decor": owned_decor, "placed_decor": placed_decor, "room_lights": lights_to_save,
		"plants": plants, "ball_best": ball.best_score if ball else _ball_best,
		"settings": settings, "graphics": gfx.to_dict()})


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_on_back_pressed()
	elif what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_finger_down = false  # el dedo levantado fuera de la app no avisa
		if sim and human:
			if _paused_at <= 0.0:
				_paused_at = SaveStore.now_utc()
			save()
	elif what == NOTIFICATION_APPLICATION_RESUMED or what == NOTIFICATION_APPLICATION_FOCUS_IN:
		if loading_done and sim and human and _paused_at > 0.0:
			var elapsed := SaveStore.now_utc() - _paused_at
			_paused_at = 0.0
			_refresh_quests()
			if _advance_plants_to_now(true):
				house.set_plants(plants)
				hud.set_plant_states(plants)
			if elapsed >= 15.0 and intro_step == "":
				var was_asleep := sim.asleep
				var sleep_before := sim.get_need("sleep")
				sim.catch_up(elapsed)
				_welcome_back(elapsed)
				hud.update_state(sim)
				save()
				if was_asleep:
					if not sim.asleep and mode == "sleep":
						_wake("¡Descansaste mientras no estabas!")
					elif sim.get_need("sleep") > sleep_before + 0.01:
						hud.say("Recuperaste +%d%% de sueño" % roundi((sim.get_need("sleep") - sleep_before) * 100.0), 2.2)


## Al volver: ingresos y raciones acumulados según el país de residencia más un bono de
## bienvenida. Solo cuenta el tiempo no cobrado ya, así que mover el reloj no lo repite.
func _welcome_back(elapsed: float) -> void:
	_paused_at = 0.0  # al terminar de cargar puede quedar una pausa a medias
	if not autotest_cfg.is_empty() or not onboarding_done or not is_finite(elapsed) or elapsed <= 0.0:
		return
	var now: float = SaveStore.now_utc()
	var payout: Dictionary = sim.country_settle(now - elapsed, now)
	var seconds: float = float(payout["seconds"])
	var bonus: int = welcome_bonus(seconds) if seconds >= WELCOME_MIN_S else 0
	var p_coins: int = maxi(0, int(payout.get("coins", 0)))
	var p_rations: int = maxi(0, int(payout.get("rations", 0)))
	var s_label: String = str(payout.get("stipend_label", "Estipendio"))
	var r_label: String = str(payout.get("ration_label", "Ración básica"))
	var total_coins: int = bonus + p_coins
	if total_coins <= 0 and p_rations <= 0:
		return
	sim.coins += total_coins
	if p_rations > 0:
		var cdata: Dictionary = CountriesConfig.get_country(sim.country_id)
		var rcfg: Dictionary = cdata.get("free_rations", {})
		_deliver_free_rations(p_rations, str(rcfg.get("food_id", "rice_beans")), r_label, false)
	Sfx.play("coin", -2.0)
	var sub := PackedStringArray()
	if bonus > 0:
		sub.append("Bono de bienvenida")
	if p_coins > 0:
		sub.append("%s +$%d" % [s_label, p_coins])
	if p_rations > 0:
		sub.append("%s ×%d" % [r_label, p_rations])
	hud.show_banner("¡Qué alegría volver!" + (" +$%d" % total_coins if total_coins > 0 else ""), " · ".join(sub))
	_sync_wallets()
	# Se guarda ya: cerrar y reabrir la app no repite el bono.
	save()


func _game_reward(base_amount: int) -> int:
	if base_amount <= 0:
		return 0
	var c: Dictionary = CountriesConfig.get_country(sim.country_id)
	var mult: float = float(c.get("game_reward_mult", 1.0))
	return maxi(1, roundi(float(base_amount) * mult))


func _deliver_free_rations(amount: int, food_id: String, label: String, notify := true) -> void:
	if amount <= 0:
		return
	var rname: String = label if label != "" else "Ración básica"
	var f: Dictionary = Catalog.food(food_id)
	var h_each: float = float(f.get("hunger", 0.28)) if not f.is_empty() else 0.28
	# Llega sola, así que solo repone hasta saciar: no pasa por record_bite para que recibirla
	# sin hambre no engorde al personaje.
	var h_full: float = clampf(h_each * float(mini(amount, 3)), 0.0, 0.75)
	var h_gain: float = minf(h_full, maxf(0.0, RATION_FULL - sim.get_need("hunger")))
	sim.add("hunger", h_gain)
	sim.add("fun", 0.03)
	var kcal_each: float = Catalog.food_calories(food_id) if not f.is_empty() else 320.0
	sim.calories_in += kcal_each * float(mini(amount, 2)) * h_gain / maxf(h_full, 0.01)
	_sync_health()
	if notify and hud:
		var gain: int = roundi(h_gain * 100.0)
		hud.say("%s recibida" % rname + (" (+%d%% saciedad)" % gain if gain > 0 else ""), 2.2)


func set_power_outage(on: bool) -> void:
	if _outage_on == on:
		return
	_outage_on = on
	if house:
		house.set_power_outage(on)
	if hud:
		hud.set_power_outage(on)
		if mode != "pc":
			hud.say("Corte breve de energía / señal" if on else "Energía / señal restablecida", 1.8)


## Ingresos, raciones y cortes por país, una vez por segundo. Sin foco no cobra: ese tramo lo
## liquida _welcome_back al volver y así no se paga dos veces.
func _update_country_effects(delta: float) -> void:
	if not autotest_cfg.is_empty() or mode in ["origin", "intro"] or _paused_at > 0.0:
		return
	_country_tick += delta
	if _country_tick < 1.0:
		return
	var dt: float = _country_tick
	_country_tick = 0.0
	sim.country_mark(SaveStore.now_utc())
	var c: Dictionary = CountriesConfig.get_country(sim.country_id)
	var pay: Dictionary = sim.country_advance(dt)
	var s_amount: int = int(pay["coins"])
	if s_amount > 0:
		sim.coins += s_amount
		Sfx.play("coin", -3.0)
		hud.say("%s: +$%d" % [str(pay["stipend_label"]), s_amount], 2.0)
		_sync_wallets()
		save()
	var r_amount: int = int(pay["rations"])
	if r_amount > 0:
		var rat: Dictionary = c.get("free_rations", {})
		_deliver_free_rations(r_amount, str(rat.get("food_id", "rice_beans")), str(pay["ration_label"]), true)
		hud.update_state(sim)
		save()
	if _outage_on:
		_outage_t -= dt
		if _outage_t <= 0.0:
			set_power_outage(false)
	else:
		var chance: float = float(c.get("outage_chance", 0.0))
		if chance > 0.0 and mode != "sleep":
			_outage_check_t -= dt
			if _outage_check_t <= 0.0:
				_outage_check_t = _rng.randf_range(55.0, 95.0)
				if _rng.randf() < chance:
					_outage_t = _rng.randf_range(6.0, 10.0)
					set_power_outage(true)


## Bono por ausencia: hasta $5 en la primera hora (proporcional, para que salir y entrar no
## sea un sueldo) y $1 más por cada hora completa, con tope de $15.
static func welcome_bonus(elapsed: float) -> int:
	var hours: float = clampf(elapsed / 3600.0, 0.0, 24.0)
	return mini(15, int(minf(hours, 1.0) * 5.0) + int(hours))


## Monedas al día en el marcador y en el overlay abierto (PC o tragaperras).
func _sync_wallets() -> void:
	hud.update_state(sim)
	if mode == "slots":
		hud.slots_overlay.set_coins(sim.coins)
	elif mode == "pc":
		hud.pc_overlay.update_wallet(sim.coins, owned_items)
		hud.pc_overlay.set_wallpapers_state(_wallpapers_owned(), _active_wallpaper())
		if hud.pc_overlay.has_method("set_decor_state"):
			hud.pc_overlay.call("set_decor_state", owned_decor, placed_decor)
	_sync_progress()


# --- Misiones del día --------------------------------------------------------------

## Estado de hoy {day, progress, claimed}; se reinicia solo al llegar una fecha nueva.
func _quest_state() -> Dictionary:
	var saved: Dictionary = settings["quests"] if settings.get("quests", null) is Dictionary else {}
	var q: Dictionary = Catalog.quest_state_for(saved, Time.get_date_string_from_system())
	settings["quests"] = q
	return q


## IDs de las misiones de hoy, solo las que se pueden completar en este país.
func _today_quest_ids(day: String) -> Array[String]:
	var out: Array[String] = []
	for def: Dictionary in Catalog.daily_quests_for(sim.country_id, is_gym_unlocked(), day):
		out.append(str(def["id"]))
	return out


func _refresh_quests() -> void:
	var q: Dictionary = _quest_state()
	var day: String = str(q["day"])
	# Con el reloj por detrás de la última fecha jugada no hay misiones nuevas hasta alcanzarla.
	var ahead: bool = day > Time.get_date_string_from_system()
	hud.set_quests(q["progress"], q["claimed"], _today_quest_ids(day),
			"El reloj va atrasado: habrá misiones nuevas después del %s" % day if ahead else "")
	_sync_progress()
	_check_milestones()


func _build_milestones_view() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for m: Dictionary in MILESTONES:
		var mid: String = str(m.get("id", ""))
		var done: bool = sim != null and (mid in sim.goals_done)
		if not done and not Catalog.need_available(str(m.get("needs", "")), sim.country_id, is_gym_unlocked()):
			continue
		var goal: int = int(m.get("goal", 1))
		out.append({
			"id": mid,
			"title": str(m.get("title", mid)),
			"reward": int(m.get("reward", 0)),
			"icon": str(MILESTONE_ICONS.get(mid, "star")),
			"goal": goal,
			"progress": goal if done else clampi(_milestone_progress(mid), 0, goal),
			"done": done,
		})
	return out


## Avance de las metas que se cuentan solas (el resto se completa con su acción).
func _milestone_progress(milestone_id: String) -> int:
	match milestone_id:
		"meals_10":
			return sim.total_meals
		"skill_3", "skill_6":
			var best := 1
			for sid: String in Biosim.SKILL_KEYS:
				best = maxi(best, sim.skill_level(sid))
			return best
	return 0


func _check_milestones() -> void:
	if not loading_done or human == null:
		return
	for m: Dictionary in MILESTONES:
		if m.has("goal") and _milestone_progress(str(m["id"])) >= int(m["goal"]):
			_complete_milestone(str(m["id"]))


func _sync_progress() -> void:
	if hud != null and sim != null and hud.has_method("set_progress_data"):
		hud.call("set_progress_data", sim.skills, _build_milestones_view())


func _award_skill_xp(skill_id: String, amount: float) -> void:
	if sim == null or amount <= 0.0:
		return
	_apply_skill_perk(skill_id)
	var res: Dictionary = sim.add_skill_xp(skill_id, amount)
	if bool(res.get("leveled_up", false)) and hud != null:
		var lvl: int = int(res.get("level", 1))
		var info: Dictionary = Catalog.SKILL_INFO.get(skill_id, {}) if Catalog.SKILL_INFO is Dictionary else {}
		var label: String = str(info.get("label", skill_id.capitalize()))
		if human != null and fx != null:
			fx.burst_sparkles(human.chest_global_position())
		Sfx.play("coin", -1.5, 1.15)
		hud.say("¡%s nivel %d! %s" % [label, lvl, Catalog.skill_perk_text(skill_id, lvl)], 3.0)
		save()
	_sync_progress()
	_check_milestones()
	if skill_id == "cooking":
		quest_progress("cook_1")


## Ventaja que se nota al practicar: comer en casa llena más y entrenar cansa menos. La de
## Trabajo va en _on_pc_coins y la de Jardinería en las macetas.
func _apply_skill_perk(skill_id: String) -> void:
	var perk: float = sim.skill_perk(skill_id)
	if perk <= 0.0:
		return
	match skill_id:
		"cooking":
			sim.add("hunger", perk)
			sim.add("fun", perk)
			hud.say("¡Buena mano en la cocina! +%d%% saciedad" % roundi(perk * 100.0), 1.8)
		"fitness":
			if mode == "gym":
				sim.add("energy", GYM_REP_ENERGY * perk)


func _complete_milestone(milestone_id: String) -> bool:
	if sim == null or milestone_id == "" or milestone_id in sim.goals_done:
		return false
	var def: Dictionary = {}
	for m: Dictionary in MILESTONES:
		if str(m.get("id", "")) == milestone_id:
			def = m
			break
	if def.is_empty():
		return false
	sim.goals_done.append(milestone_id)
	var reward: int = int(def.get("reward", 0))
	if reward > 0:
		sim.coins += reward
	if human != null and fx != null:
		fx.burst_sparkles(human.chest_global_position())
	Sfx.play("coin", -1.0)
	if hud != null:
		hud.show_banner("¡Meta completada! +$%d" % reward, str(def.get("title", milestone_id)))
	_sync_wallets()
	save()
	return true


## Suma progreso a una misión de hoy. Al llegar a la meta cobra la recompensa una sola
## vez, lo celebra y guarda.
func quest_progress(qid: String, amount := 1) -> void:
	var def: Dictionary = Catalog.quest(qid)
	if def.is_empty() or amount <= 0:
		return
	var q: Dictionary = _quest_state()
	if qid not in _today_quest_ids(str(q["day"])):
		return
	var progress: Dictionary = q["progress"]
	var claimed: Dictionary = q["claimed"]
	if bool(claimed.get(qid, false)):
		return
	var goal: int = int(def["goal"])
	var done: int = mini(goal, int(progress.get(qid, 0)) + amount)
	progress[qid] = done
	if done < goal:
		_refresh_quests()
		return
	claimed[qid] = true
	_refresh_quests()
	var reward: int = int(def["reward"])
	sim.coins += reward
	fx.burst_sparkles(human.chest_global_position())
	Sfx.play("coin")
	hud.show_banner("¡Misión cumplida! +$%d" % reward, str(def["name"]))
	_sync_wallets()
	save()


func _on_graphics_changed() -> void:
	house.refresh_quality()
	if house.has_method("set_cloud_detail"):
		house.call("set_cloud_detail", float(Graphics.q().get("cloud_detail", 1.0)))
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
		"bath_swimsuit":
			settings["bath_swimsuit"] = bool(value)
			hud.set_settings(settings)
		"led_fx":
			settings["led_fx"] = bool(value)
			hud.set_led_fx(bool(value))
			hud.set_settings(settings)
		"vol_fx", "vol_amb", "mute":
			settings[key] = value
			Sfx.load_settings(settings)
			hud.set_settings(settings)
		"new_game":
			new_game()
			return
	save()


## Nueva partida: borra el guardado y vuelve a la pantalla de bienvenida (elegir
## personaje). Es la única forma de cambiar de personaje.
func new_game() -> void:
	if autotest_cfg.is_empty():
		SaveStore.clear()
	_skip_save = true
	get_tree().reload_current_scene()


# --- Inicio en el hospital: mamá con el bebé y rasgos permanentes ------------------

func _default_identity() -> Dictionary:
	return {
		"gender": Catalog.gender_of(character_id),
		"skin": 1,
		"base": character_id,
		"eyes": "natural",
		"name": _name(),
	}


func show_origin_intro() -> void:
	mode = "origin"
	intro_step = "origin"
	if hospital and is_instance_valid(hospital):
		hospital.queue_free()
		hospital = null
	if intro_origin and is_instance_valid(intro_origin):
		intro_origin.queue_free()
		intro_origin = null
	hud.set_mode("origin")
	if house:
		house.visible = false
	if human:
		human.visible = false
	intro_origin = IntroOrigin.new()
	intro_origin.name = "IntroOrigin"
	intro_origin.position = Vector3(0.0, -40.0, 0.0)
	intro_origin.country_chosen.connect(_on_origin_country_chosen)
	add_child(intro_origin)
	intro_origin.start()


func _on_origin_country_chosen(country_id: String) -> void:
	sim.set_country(country_id)
	settings["country_id"] = sim.country_id
	sim.country_reset_clock(SaveStore.now_utc())
	set_power_outage(false)
	hud.set_country(sim.country_id)
	if intro_origin and is_instance_valid(intro_origin):
		intro_origin.queue_free()
		intro_origin = null
	if house:
		house.visible = true
	if human:
		human.visible = true
	if cam:
		cam.make_current()
	show_intro()


func show_intro() -> void:
	if intro_origin and is_instance_valid(intro_origin):
		intro_origin.queue_free()
		intro_origin = null
	if house:
		house.visible = true
	if human:
		human.visible = true
	if cam:
		cam.make_current()
	mode = "intro"
	intro_step = "pick"
	var cdata: Dictionary = CountriesConfig.get_country(sim.country_id)
	var bscene: String = str(cdata.get("birth_scene", "modern"))
	if hospital == null or not is_instance_valid(hospital):
		hospital = Hospital.new()
		hospital.name = "Hospital"
		hospital.position = Vector3(HOSPITAL_X, 0.0, 0.0)
		hospital.set_birth_scene(bscene)
		add_child(hospital)
		hospital.build(house)
	else:
		hospital.set_birth_scene(bscene)
	if identity.is_empty():
		identity = _default_identity()
	hospital.preview(identity)
	cam.follow_x = HOSPITAL_X
	cam.set_shot("hospital", true)
	hud.set_country(sim.country_id)
	hud.show_hospital(identity)


func hospital_preview(id: Dictionary) -> void:
	if intro_step != "pick":
		return
	identity = id.duplicate()
	if hospital and is_instance_valid(hospital):
		hospital.preview(identity)


func hospital_confirm(id: Dictionary) -> void:
	if intro_step != "pick":
		return
	intro_step = "grow"
	busy = true
	identity = id.duplicate()
	identity_locked = true
	onboarding_done = true
	var cid := str(identity.get("base", character_id))
	if not Catalog.CHARACTERS.has(cid):
		cid = "lia"
	var chosen_name := str(identity.get("name", Catalog.CHARACTERS[cid])).strip_edges()
	if chosen_name == "":
		chosen_name = str(Catalog.CHARACTERS[cid])
	names[cid] = chosen_name
	hud.hide_hospital()
	await hud.fade_transition(true, "Años después…", 0.45 if autotest_cfg.is_empty() else 0.15)
	if hospital and is_instance_valid(hospital):
		hospital.queue_free()
		hospital = null
	# Crea al personaje ya como joven adulto con los rasgos permanentes fijados.
	var st: Dictionary = Wardrobe.default_style(Catalog.gender_of(cid), Catalog.default_hair(cid))
	st["skin"] = int(identity.get("skin", 1))
	st["eyes"] = str(identity.get("eyes", "natural"))
	styles[cid] = st
	_spawn_human(cid)
	_place_in("living")
	hud.set_character_name(_name())
	_set_mode("main")
	_fit_camera()
	await get_tree().create_timer(0.5 if autotest_cfg.is_empty() else 0.15).timeout
	await hud.fade_transition(false, "", 0.45 if autotest_cfg.is_empty() else 0.15)
	busy = false
	human.cheer()
	hud.say("¡Hola! Soy %s. ¡Ya estoy en casa!" % _name(), 3.0)
	intro_step = ""
	save()
	if not autotest_cfg.is_empty():
		intro_step = "done"


# --- Caminar entre cuartos ---------------------------------------------------------

static func _script_has_method(script_ref: Script, method_name: String) -> bool:
	if script_ref == null:
		return false
	for m: Dictionary in script_ref.get_script_method_list():
		if str(m.get("name", "")) == method_name:
			return true
	return false


func _human_has_shoes() -> bool:
	if human == null:
		return false
	return human.has_shoes_equipped()


func _surface_for_footstep(x: float) -> String:
	# Por posición y no por `room`: go_to_room() la adelanta al destino antes de llegar.
	if raining and House.room_at(x) == "patio":
		return "wet"
	if house != null and house.has_method("surface_at"):
		return str(house.call("surface_at", x))
	if _script_has_method(House, "surface_at"):
		return str((House as GDScript).call("surface_at", x))
	var r: String = House.room_at(x)
	if r == "patio":
		return "wet" if raining else "grass"
	if r == "bath" or r == "kitchen":
		return "tile"
	return "wood"


func _on_human_footstep(_side := "") -> void:
	if human == null:
		return
	# El talón apoya medio paso por delante del cuerpo: al cruzar una puerta suena el suelo nuevo.
	var foot_x: float = human.position.x + sin(human.rotation.y) * Human.STRIDE * 0.5
	var surf: String = _surface_for_footstep(foot_x)
	var has_shoes: bool = _human_has_shoes()
	if sfx != null and sfx.has_method("play_step"):
		sfx.call("play_step", surf, has_shoes, human.step_gain_db)
	elif _script_has_method(Sfx, "play_step"):
		(Sfx as GDScript).call("play_step", surf, has_shoes, human.step_gain_db)
	else:
		Sfx.step()


func _set_running(on: bool) -> void:
	if _nav_running == on:
		return
	_nav_running = on
	if human != null and human.has_method("set_running"):
		human.call("set_running", on)


func _cancel_manual_nav() -> void:
	if _nav_active and is_instance_valid(human) and human.is_walking():
		_brake_nav()
	_nav_active = false
	_nav_hold_dir = 0
	_nav_hold_source = ""
	_nav_hold_t = 0.0
	_edge_pending_dir = 0
	_edge_pending_t = 0.0
	_set_running(false)


## Detiene la caminata manual donde pille, con una frenada natural y sin salirse de la casa.
func _brake_nav() -> void:
	var stop: Vector3 = human.stop_point()
	_nav_target_x = clampf(stop.x, House.room_x("bath"), House.room_x("patio"))
	human.walk_to(Vector3(_nav_target_x, 0.0, stop.z), 0.0)


## Centro del siguiente cuarto hacia `dir` desde `from_x` (por defecto, desde el personaje).
func _next_nav_room_x(dir: int, from_x := INF) -> float:
	var min_x: float = House.room_x("bath")
	var max_x: float = House.room_x("patio")
	var cur_x: float = human.position.x if is_inf(from_x) else from_x
	var eps: float = 0.25
	if dir > 0:
		for rid: String in House.ROOMS:
			var rx: float = House.room_x(rid)
			if rx > cur_x + eps:
				return clampf(rx, min_x, max_x)
		return max_x
	else:
		for i in range(House.ROOMS.size() - 1, -1, -1):
			var rid2: String = House.ROOMS[i]
			var rx2: float = House.room_x(rid2)
			if rx2 < cur_x - eps:
				return clampf(rx2, min_x, max_x)
		return min_x


## Destino de una nueva orden de avanzar: si ya va en esa dirección, un cuarto más allá del que
## llevaba (dos toques seguidos = dos cuartos).
func _nav_goal_x(dir: int) -> float:
	var x: float = human.position.x
	if _nav_active and human.is_walking() and (_nav_target_x - x) * dir > 0.06:
		x = _nav_target_x
	return _next_nav_room_x(dir, x)


func _start_continuous_nav(dir: int, source: String) -> void:
	if busy or mode != "main" or dir == 0:
		return
	_edge_pending_dir = 0
	_edge_pending_t = 0.0
	var target_x: float = _nav_goal_x(dir) if source == "arrow" else _next_nav_room_x(dir)
	if absf(target_x - human.position.x) < 0.06:
		_nav_hold_dir = 0
		_nav_hold_source = ""
		_set_running(false)
		return
	_nav_hold_dir = dir
	_nav_hold_source = source
	_nav_hold_t = 0.0
	_nav_hold_from = House.room_at(human.position.x)
	_nav_active = true
	_nav_target_x = target_x
	human.walk_to(Vector3(target_x, 0.0, 0.0), 0.0)


func _start_edge_walk(dir: int) -> void:
	if busy or mode != "main" or dir == 0:
		return
	_start_continuous_nav(dir, "edge")


func _stop_edge_walk() -> void:
	if _nav_hold_source != "edge":
		return
	_nav_hold_dir = 0
	_nav_hold_source = ""
	_nav_hold_t = 0.0
	_set_running(false)
	# Solo se camina mientras se mantiene el borde; al soltar frena en un par de pasos.
	if _nav_active and human.is_walking():
		_brake_nav()


func _on_room_hold(dir: int) -> void:
	if dir != 0:
		_start_continuous_nav(dir, "arrow")
		return
	if _nav_hold_source != "arrow":
		return
	var held_t: float = _nav_hold_t
	var hold_dir: int = _nav_hold_dir
	_nav_hold_dir = 0
	_nav_hold_source = ""
	_nav_hold_t = 0.0
	_set_running(false)
	if held_t >= HOLD_RUN_DELAY and _nav_active and human.is_walking():
		# Se queda en el cuarto donde suelta: sigue hasta su centro si aún lo tiene delante; si ya lo
		# ha pasado, frena sin volver atrás; y si no ha salido del primero o ya va por la puerta,
		# llega al siguiente (una flecha siempre cambia de cuarto).
		var stop_x: float = human.stop_point().x
		var rx: float = House.room_x(House.room_at(stop_x))
		var ahead: float = (rx - stop_x) * hold_dir
		if ahead < 0.0 and ahead > -1.2 and House.room_at(stop_x) != _nav_hold_from:
			_brake_nav()
			return
		if ahead < 0.0:
			rx = _next_nav_room_x(hold_dir, stop_x)
		_nav_target_x = rx
		human.walk_to(Vector3(rx, 0.0, 0.0), 0.0)


func _update_manual_nav(delta: float) -> void:
	if _path_active and not human.is_walking():
		# Algo recolocó al personaje a mitad de recorrido: lo retoma, para no dejar `busy` colgado.
		human.walk_to(_path_leg, _path_yaw)
	if mode != "main":
		if _nav_active or _nav_running or _nav_hold_dir != 0 or _edge_pending_dir != 0:
			_cancel_manual_nav()
		return
	if _edge_pending_dir != 0:
		if busy:
			_edge_pending_dir = 0
			_edge_pending_t = 0.0
		else:
			_edge_pending_t += delta
			if _edge_pending_t >= EDGE_START_DELAY:
				var pdir := _edge_pending_dir
				_edge_pending_dir = 0
				_edge_pending_t = 0.0
				_start_edge_walk(pdir)
	if _nav_hold_dir != 0:
		_nav_hold_t += delta
		if _nav_hold_t > HOLD_RUN_DELAY and not _nav_running:
			_set_running(true)
	if not _nav_active:
		return
	# Manteniendo pulsado, encadena el siguiente cuarto antes de empezar a frenar.
	if _nav_hold_dir != 0 and _nav_hold_t > HOLD_RUN_DELAY and absf(_nav_target_x - human.position.x) < NAV_CHAIN_DIST:
		var chain_x: float = _next_nav_room_x(_nav_hold_dir, _nav_target_x)
		if (chain_x - _nav_target_x) * _nav_hold_dir > 0.06:
			_nav_target_x = chain_x
			human.walk_to(Vector3(chain_x, 0.0, 0.0), 0.0)
	human.position.x = clampf(human.position.x, House.room_x("bath"), House.room_x("patio"))
	var live_room: String = House.room_at(human.position.x)
	if live_room != room:
		room = live_room
		_set_house_active_room(room)
		_update_room_bar()
	if not human.is_walking():
		if _nav_hold_dir != 0:
			var nxt: float = _next_nav_room_x(_nav_hold_dir)
			if absf(nxt - human.position.x) >= 0.06:
				_nav_target_x = nxt
				human.walk_to(Vector3(nxt, 0.0, 0.0), 0.0)
				return
		_nav_active = false
		_nav_hold_dir = 0
		_nav_hold_source = ""
		_nav_hold_t = 0.0
		_set_running(false)


## Camina por el pasillo (z = 0) atravesando las puertas, punto a punto.
func walk_path(points: Array[Vector3], end_yaw: float, done := Callable()) -> void:
	_cancel_manual_nav()
	_path = points.duplicate()
	_path_yaw = end_yaw
	_path_done = done
	_path_active = true
	busy = true
	_next_leg()


func _next_leg() -> void:
	if _path.is_empty():
		_path_active = false
		busy = false
		var cb := _path_done
		_path_done = Callable()
		if cb.is_valid():
			cb.call()
		return
	var p: Vector3 = _path.pop_front()
	_path_leg = p
	human.walk_to(p, _path_yaw if _path.is_empty() else _yaw_to(p))


func _pts(p: Vector3) -> Array[Vector3]:
	var a: Array[Vector3] = [p]
	return a


func _yaw_to(p: Vector3) -> float:
	var d := p - human.position
	return atan2(d.x, d.z) if d.length() > 0.01 else 0.0


func _on_arrived() -> void:
	room = House.room_at(human.position.x)
	_set_house_active_room(room)
	_update_room_bar()
	if _nav_active:
		if _nav_hold_dir != 0:
			var nxt: float = _next_nav_room_x(_nav_hold_dir)
			if absf(nxt - human.position.x) >= 0.06:
				_nav_target_x = nxt
				human.walk_to(Vector3(nxt, 0.0, 0.0), 0.0)
				return
		_nav_active = false
		_nav_hold_dir = 0
		_nav_hold_source = ""
		_nav_hold_t = 0.0
		_set_running(false)
		return
	# Solo el recorrido propio: `busy` también lo usan acciones que no andan.
	if _path_active:
		_next_leg()


func go_to_room(id: String, done := Callable(), target := Vector3.INF, end_yaw := 0.0) -> void:
	_cancel_manual_nav()
	var pts: Array[Vector3] = []
	var goal: Vector3 = House.spot(id) if target == Vector3.INF else target
	if absf(goal.x - human.position.x) > QUICK_JUMP_DIST:
		_quick_jump(id, goal)
	var here := human.position
	if absf(here.z) > 0.2:
		pts.append(Vector3(here.x, 0.0, 0.0))
	pts.append(goal)
	room = id
	_set_house_active_room(room)
	_update_room_bar()
	walk_path(pts, end_yaw, done)


## Salto directo de los botones de acción: aparece ya dentro del cuarto, por el lado del que venía,
## y la cámara corta con ella en vez de barrer la casa entera.
func _quick_jump(id: String, goal: Vector3) -> void:
	human.position = Vector3(goal.x + signf(human.position.x - goal.x) * QUICK_JUMP_ENTRY, 0.0, 0.0)
	human.set_yaw(_yaw_to(goal))
	cam.set_follow_x(human.position.x)
	cam.set_shot("living_wide" if id == "living" else "full", true)


func step_room(dir: int) -> void:
	if busy or mode != "main" or dir == 0:
		return
	var target_x: float = _nav_goal_x(dir)
	if absf(target_x - human.position.x) < 0.06:
		return
	_nav_hold_dir = 0
	_nav_hold_source = ""
	_nav_hold_t = 0.0
	_edge_pending_dir = 0
	_edge_pending_t = 0.0
	_set_running(false)
	_nav_active = true
	_nav_target_x = target_x
	human.walk_to(Vector3(target_x, 0.0, 0.0), 0.0)


func is_idle() -> bool:
	return not busy and not human.is_walking()


# --- Acciones ----------------------------------------------------------------------

func do_action(id: String) -> void:
	if busy and id != "done" and id != "eat_bite":
		return
	match id:
		"eat":
			_set_mode("main" if mode == "food" else "food")
		"eat_bite":
			take_eat_bite()
		"play":
			if sim.get_need("energy") < 0.12:
				hud.say("Estoy demasiado cansado para jugar")
				return
			_set_mode("busy")
			go_to_room("patio", _start_play)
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
		"sleep_fast":
			if mode == "sleep":
				if sim.coins < 1:
					hud.say("Necesitas 1 moneda para dormir rápido", 1.5)
					return
				sim.coins -= 1
				Sfx.play("coin")
				sim.needs["sleep"] = 1.0
				sim.needs["energy"] = 1.0
				sim.asleep = false
				fx.burst_sparkles(human.chest_global_position())
				hud.update_state(sim)
				_wake("¡Descansaste por completo! (-$1)")
				save()
		"done":
			match mode:
				"bath":
					_bath_next()
				"play":
					_end_play(ball.score)
				"sleep":
					sim.asleep = false
					_wake("¡Ya estoy despierto!" if sim.get_need("energy") > 0.6 else "Mmm… aún tengo sueño")
				"eat":
					_finish_eating()
				"sofa":
					close_sofa_rest()


func _set_mode(m: String) -> void:
	mode = m
	_set_house_active_room(room)
	hud.set_mode(m)
	match m:
		"main", "food":
			cam.set_shot("living_wide" if room == "living" else "full")
			human.set_pose(Human.Pose.IDLE)
			human.set_action("")


# --- Comer en la cocina --------------------------------------------------------------

func eat(id: String) -> void:
	if busy:
		return
	var f: Dictionary = Catalog.food(id)
	if f.is_empty():
		return
	var cost: int = CountriesConfig.scaled_price(sim.country_id, int(f["price"]))
	if sim.coins < cost:
		hud.say("Faltan monedas: ¡juega a la pelota!")
		return
	if sim.get_need("hunger") > 0.95:
		hud.say("¡Estoy lleno!")
		_react_with("dismissing_gesture")
		return
	sim.coins -= cost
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
	_eat_taps = 0
	_food_bites_taken = 0
	add_child(food)
	food.global_position = house.plate_global() - food.center_xz()
	_food_bites = food.bites_total
	hud.set_eat_state(_food_bites, _food_bites, "reach")
	# Un momento para ver la comida servida antes de cogerla.
	var served := food
	await get_tree().create_timer(1.3).timeout
	if mode != "eat" or not is_instance_valid(served) or food != served:
		return  # terminó antes de empezar (o ya hay otro plato servido)
	human.start_eating(house.plate_global() + Vector3(0, 0.04, 0), _food_bites, food, true)


func take_eat_bite() -> bool:
	if mode != "eat" or human == null:
		return false
	if not human.take_next_bite():
		return false
	hud.set_eat_state(human.eat_bites_remaining(), human.eat_bites_total(), human.eat_stage())
	return true


func _on_food_grabbed() -> void:
	if food == null or not is_instance_valid(food):
		return
	# Agarre en la palma: el punto de bocado de cada comida apunta a la boca.
	food.reparent(human.food_grip())
	food.settle_in_hand()
	hud.set_eat_state(human.eat_bites_remaining(), human.eat_bites_total(), human.eat_stage())


func _on_bite(index: int) -> void:
	if food and is_instance_valid(food):
		food.take_bite()
	_food_bites_taken += 1
	Sfx.play("chew", -3.0, randf_range(0.92, 1.08))
	var f: Dictionary = Catalog.food(_food_id)
	var cook_mult: float = float(CountriesConfig.get_country(sim.country_id).get("cook_bonus", 1.0))
	var h_gain: float = (float(f.get("hunger", 0.2)) * cook_mult) / float(maxi(1, _food_bites))
	var kcal_bite: float = Catalog.food_calories(_food_id) / float(maxi(1, _food_bites))
	sim.add("hunger", h_gain)
	sim.add("fun", float(f.get("fun", 0.0)) / float(maxi(1, _food_bites)))
	sim.record_bite(kcal_bite, h_gain)
	human.set_body_weight(sim.body_weight)
	_flush = maxf(_flush, 0.2)
	if index == 1:
		hud.say(YUM.pick_random())
	hud.update_state(sim)
	_sync_health()
	save()


func _on_eat_finished() -> void:
	_finish_eating()


func _finish_eating() -> void:
	if mode != "eat":
		return
	if _food_bites_taken > 0:
		sim.record_meal()
		_food_bites_taken = 0
		_award_skill_xp("cooking", 5.0)
		if not _complete_milestone("cook_meal"):
			save()
	human.stop_eating()
	if food and is_instance_valid(food):
		food.queue_free()
	food = null
	busy = false
	_set_mode("main")
	human.set_body_weight(sim.body_weight)
	_sync_health()
	human.set_pose(Human.Pose.HAPPY)
	human.cheer()
	get_tree().create_timer(0.8).timeout.connect(_calm_down)


# --- Patio: plantas, lluvia y charcos ------------------------------------------------

func _update_outdoors_and_plants(delta: float) -> void:
	# En el patio bajo lluvia/tormenta/granizo se moja la piel y la ropa. Por posición y no por
	# `room`: go_to_room() la adelanta al destino y se mojaría (o secaría) antes de llegar.
	var outside := mode != "intro" and House.room_at(human.global_position.x) == "patio"
	if mode != "bath":
		_wet_goal = 0.85 if outside and precip != "clear" else 0.0
	# La suela se empapa en la hierba mojada y se seca bajo techo, dejando huellas más tenues.
	if outside and (precip != "clear" or house.get_rain() > 0.2):
		_sole_wet = _approach_exp(_sole_wet, 1.0, SOLE_WET_TAU, delta)
		if not human.footstep.is_connected(_on_wet_footstep):
			human.footstep.connect(_on_wet_footstep)
	elif _sole_wet > 0.0:
		_sole_wet = _approach_exp(_sole_wet, 0.0, SOLE_DRY_TAU, delta)
	# Crecimiento REAL por tiempo: la lluvia riega automáticamente si la maceta está seca,
	# pero ninguna planta avanza etapa hasta cumplirse su timestamp next_stage_at.
	var changed := false
	var now: float = SaveStore.now_utc()
	if precip != "clear":
		for p: Dictionary in plants:
			var st := int(p.get("stage", 0))
			if st > 0 and st < Catalog.PLANT_RIPE_STAGE and not bool(p.get("watered", false)):
				p["watered"] = true
				p["water"] = 1.0
				p["next_stage_at"] = now + Catalog.PLANT_STAGE_SECONDS
				changed = true
	if _advance_plants_to_now(room == "patio" and mode == "main"):
		changed = true
	if changed:
		house.set_plants(plants)
		hud.set_plant_states(plants)


## Huella mojada donde apoya ese pie (entre tobillo y bola, con su orientación), solo dentro.
func _on_wet_footstep(side: String) -> void:
	if _sole_wet < 0.06 or mode == "intro":
		return
	var yaw := human.global_rotation.y
	var lat := 0.09 if side == "l" else -0.09
	var at := human.global_position + Basis(Vector3.UP, yaw) * Vector3(lat, 0.0, Human.STRIDE * 0.5)
	var sk := human.skeleton
	if sk:
		var ankle := sk.find_bone("foot_" + side)
		var ball_b := sk.find_bone("ball_" + side)
		if ankle >= 0 and ball_b >= 0:
			var a := sk.global_transform * sk.get_bone_global_pose(ankle).origin
			var b := sk.global_transform * sk.get_bone_global_pose(ball_b).origin
			at = (a + b) * 0.5
			if Vector2(b.x - a.x, b.z - a.z).length() > 0.04:
				yaw = atan2(b.x - a.x, b.z - a.z)
	if House.room_at(at.x) != "patio":
		house.spawn_puddle(at, yaw, side, _sole_wet)


## Avanza etapas de todas las plantas regadas cuyo timestamp `next_stage_at` ya se cumplió.
func _advance_plants_to_now(notify: bool) -> bool:
	var now: float = SaveStore.now_utc()
	var changed := false
	for p: Dictionary in plants:
		var stage: int = int(p.get("stage", 0))
		if stage <= 0 or stage >= Catalog.PLANT_RIPE_STAGE:
			continue
		if not bool(p.get("watered", false)):
			continue
		var target: float = float(p.get("next_stage_at", 0.0))
		# Nunca más de una etapa de espera: aplica la ventaja de Jardinería también al riego de
		# la lluvia y desatasca la maceta si el reloj se atrasó.
		var latest: float = now + _plant_seconds()
		if target > latest:
			target = latest
			p["next_stage_at"] = target
		if target > 0.0 and now >= target:
			var next_stage: int = mini(stage + 1, Catalog.PLANT_RIPE_STAGE)
			p["stage"] = next_stage
			p["growth"] = float(next_stage - 1)
			p["watered"] = false
			p["water"] = 0.0
			p["next_stage_at"] = 0.0
			changed = true
			if notify and hud:
				var pname: String = str(Catalog.PLANT_NAMES.get(str(p.get("type", "daisy")), "Planta"))
				if next_stage >= Catalog.PLANT_RIPE_STAGE:
					hud.say("¡%s lista para cosechar!" % pname, 1.5)
				else:
					hud.say("¡%s creció! Riégala para la siguiente etapa" % pname, 1.4)
	return changed


func _plant_seconds() -> float:
	return Catalog.plant_stage_seconds(sim.skill_level("gardening"))


func on_plant_action(slot: int, op: String) -> void:
	if slot < 0 or slot >= plants.size():
		return
	var p: Dictionary = plants[slot]
	# Planta madura: cualquier acción sobre ella (tocar, semilla, regar) la cosecha.
	if op == "harvest" or int(p.get("stage", 0)) >= Catalog.PLANT_RIPE_STAGE:
		if not _harvest_plant(slot):
			hud.say("Aún no está madura · ¡riégala!", 1.2)
			return
		_award_skill_xp("gardening", 5.0)
		quest_progress("harvest_1")
	elif op == "plant":
		var next_type := str(Catalog.PLANT_TYPES[(Catalog.PLANT_TYPES.find(str(p.get("type", "daisy"))) + 1) % Catalog.PLANT_TYPES.size()])
		p["type"] = next_type
		p["stage"] = 1
		p["growth"] = 0.0
		p["water"] = 0.0
		p["watered"] = false
		p["next_stage_at"] = 0.0
		Sfx.play("plant_water", -2.0, 0.9)
		hud.say("Plantaste %s · ¡riégala!" % Catalog.PLANT_NAMES[next_type], 1.4)
		sim.add("fun", 0.03)
		_award_skill_xp("gardening", 3.0)
	elif op == "water":
		if int(p.get("stage", 0)) <= 0:
			hud.say("Primero planta una semilla", 1.2)
			return
		var now: float = SaveStore.now_utc()
		var target: float = float(p.get("next_stage_at", 0.0))
		if bool(p.get("watered", false)) and target > now:
			var left: int = maxi(1, ceili(target - now))
			hud.say("Ya está regada · creciendo... (%ds)" % left, 1.3)
			return
		p["watered"] = true
		p["water"] = 1.0
		p["next_stage_at"] = now + _plant_seconds()
		sim.add("fun", 0.025)
		Sfx.play("plant_water")
		hud.say("¡Regada! Crece en %ds" % roundi(_plant_seconds()), 1.4)
		_award_skill_xp("gardening", 3.0)
		quest_progress("water_2")
		_complete_milestone("water_plant")
	house.set_plants(plants)
	hud.set_plant_states(plants)
	save()
	# Aparta al personaje a un lado y acerca la cámara a la maceta para ver bien la semilla/planta.
	if room == "patio" and mode == "main":
		_plant_cam_seq += 1
		var seq := _plant_cam_seq
		var local_px := float(House.PLANTER_XS[clampi(slot, 0, House.PLANTER_XS.size() - 1)])
		var world_px := House.room_x("patio") + local_px
		var side_x := 0.85 if slot < 2 else -0.85
		human.position = Vector3(world_px + side_x, 0.0, -0.52)
		human.set_yaw(-0.65 if slot < 2 else 0.65)
		cam.define_shot("plant_focus", Vector3(local_px, 0.86, 0.32), Vector3(local_px, 0.36, House.PLANTER_Z), 36.0)
		cam.set_shot("plant_focus")
		get_tree().create_timer(2.4).timeout.connect(func() -> void:
			if seq == _plant_cam_seq and room == "patio" and mode == "main":
				human.position = House.spot("patio")
				human.set_yaw(0.0)
				cam.set_shot("full"))


## Cosecha la planta madura de la maceta `slot`: monedas según el tipo, destellos y la
## maceta queda vacía (stage 0) lista para volver a plantar. false si aún no está madura.
func _harvest_plant(slot: int) -> bool:
	var p: Dictionary = plants[slot]
	if int(p.get("stage", 0)) < Catalog.PLANT_RIPE_STAGE:
		return false
	var ptype: String = str(p.get("type", "daisy"))
	var h_mult: float = float(CountriesConfig.get_country(sim.country_id).get("harvest_mult", 1.0))
	var reward: int = maxi(1, roundi(float(Catalog.harvest_value(ptype)) * h_mult)) + roundi(sim.skill_perk("gardening"))
	sim.coins += reward
	sim.add("fun", 0.04)
	p["stage"] = 0
	p["growth"] = 0.0
	p["water"] = 0.0
	p["watered"] = false
	p["next_stage_at"] = 0.0
	fx.burst_sparkles(house.planter_top(slot))
	Sfx.play("coin")
	hud.say("¡Cosechada! +$%d" % reward, 1.6)
	hud.update_state(sim)
	return true


# --- Sala de Computadora / TV (modo inmersivo) -------------------------------------

func open_pc() -> void:
	if busy or mode != "main":
		return
	_set_mode("pc")
	# Sienta al personaje en la silla frente al escritorio (se ve en la mitad inferior bajo XP).
	if room == "living":
		var dx := House.room_x("living") + 1.48
		# Vista 3/4: el monitor XP ocupa la mitad superior y la chica sentada la inferior.
		# La silla está en (dx, BACK_Z + 0.86); los pies van ~0.37 m por delante de la pelvis.
		var pc_yaw := PI * 0.78
		human.position = Vector3(dx, 0.0, House.BACK_Z + 0.86) + Vector3(sin(pc_yaw), 0.0, cos(pc_yaw)) * 0.37
		human.set_yaw(pc_yaw)
		_halt_walk(pc_yaw)
		human.sit_seat = 0.58
		human.sit = 1.0
		# Cámara centrada en la X del escritorio: el monitor XP arriba y la chica sentada
		# justo debajo, tecleando.
		cam.follow_x = House.room_x("living")
		cam.define_shot("pc_sit", Vector3(1.48, 1.48, 1.65), Vector3(1.48, 1.46, -0.74), 50.0)
		cam.set_shot("pc_sit")
		human.set_action("type")
	_sync_health()
	hud.pc_overlay.open(sim.coins, owned_items, _wallpapers_owned(), _active_wallpaper(), build_health_data(), {
		"owned_decor": owned_decor.duplicate(),
		"placed_decor": placed_decor.duplicate(),
		"installed_apps": _installed_apps(),
		"dark_list": bool(settings.get("dark_list", false)),
		"user_name": _name(),
		"resume": _pc_resume,
	})
	_pc_resume = false
	# La experiencia por sentarse a trabajar no se repite abriendo y cerrando.
	if Time.get_ticks_msec() >= _work_xp_ready_ms:
		_work_xp_ready_ms = Time.get_ticks_msec() + 60000
		_award_skill_xp("work", 2.0)
	_complete_milestone("work_pc")


## Corta un paseo a medias: sin esto, seguiría desplazando al personaje ya sentado.
func _halt_walk(yaw: float) -> void:
	if human.is_walking():
		human.walk_to(human.position, yaw)


func open_tv() -> void:
	if busy or mode not in ["main", "sofa"]:
		return
	_set_mode("tv")
	# Sentada relajada en el sofá de la sala mirando la Smart TV (mitad superior).
	if room == "living":
		# `position` son los pies (la pelvis queda ~0.4 m por detrás): van delante del canto
		# del cojín (BACK_Z + 0.93, tapa a 0.46 m), así las rodillas doblan fuera y los muslos
		# descansan encima sin atravesarlo.
		human.position = Vector3(House.room_x("living") + 0.05, 0.0, House.BACK_Z + 1.1)
		human.set_yaw(-0.35)
		_halt_walk(-0.35)
		human.sit_seat = 0.57
		human.sit = 1.0
		cam.follow_x = House.room_x("living")
		cam.define_shot("tv_sit", Vector3(0.15, 1.48, 1.95), Vector3(0.15, 1.44, -0.85), 48.0)
		cam.set_shot("tv_sit")
	hud.tv_overlay.open()
	quest_progress("tv_1")


func open_slots(pack := "") -> void:
	if busy or mode != "main":
		return
	if not CountriesConfig.app_enabled(sim.country_id, "slots"):
		hud.say("No disponible en esta zona", 1.8)
		return
	_set_mode("slots")
	hud.hide_toast()
	hud.slots_overlay.set_vip(bool(settings.get("casino_vip", false)))
	hud.slots_overlay.open(sim.coins, pack)


## Premios de club que no son dinero (tres copas, tres diamantes o tres lunas).
func _on_slots_perk(kind: String) -> void:
	match kind:
		"drink":
			sim.add("fun", 0.08)
			sim.add("energy", 0.05)
			hud.say("¡Bebida de la casa! Más energía y diversión", 2.2)
			_tipsy = true
		"vip":
			settings["casino_vip"] = true
			hud.say("¡Pase VIP! Sala privada y fichas de $500", 2.4)
		"dj":
			sim.add("fun", 0.12)
			hud.say("¡Sesión exclusiva de DJ!", 2.2)
	hud.update_state(sim)
	save()


## Apuestas y premios de la tragaperras: solo monedas del juego, nunca dinero real.
func _on_slots_delta(delta_coins: int, msg: String) -> void:
	if not CountriesConfig.app_enabled(sim.country_id, "slots"):
		return
	sim.coins = maxi(0, sim.coins + delta_coins)
	if delta_coins > 0:
		sim.add("fun", 0.06)
		fx.burst_sparkles(human.chest_global_position())
	if msg != "":
		hud.say(msg, 1.8)
	_sync_wallets()
	save()
	if delta_coins > 0:
		quest_progress("slot_win")


func close_immersive() -> void:
	if mode == "dance":
		close_dance()
		return
	if mode == "gym":
		close_gym()
		return
	if mode == "stargaze":
		close_stargaze()
		return
	if mode == "sofa":
		close_sofa_rest()
		return
	if mode not in ["pc", "tv", "slots"]:
		return
	if mode in ["pc", "tv"]:
		if mode == "pc":
			hud.pc_overlay.stop_track()
			hud.pc_overlay.stop_games()
		human.set_action("")
		human.sit = 0.0
		human.position = House.spot("living")
		human.set_yaw(0.0)
		cam.set_shot("full")
	var back_to_pc: bool = mode == "slots" and _slots_from_pc
	_slots_from_pc = false
	_set_mode("main")
	_fit_camera()
	if _tipsy and mode == "main" and not back_to_pc:
		_tipsy = false
		_react_with("drunk_walk")
	if back_to_pc:
		_pc_resume = true
		open_pc()  # la web se abrió desde el PC: Salir vuelve al escritorio


## Atrás de Android: cierra lo que haya abierto; sin nada abierto, guarda y sale de la app.
func _on_back_pressed() -> void:
	if loading_done and hud != null and human != null:
		if mode == "pc":
			hud.pc_overlay.request_close()
			return
		if mode == "tv":
			hud.tv_overlay.request_close()
			return
		if mode in ["slots", "dance", "gym", "stargaze", "sofa"]:
			close_immersive()
			return
		if mode == "street" or human.is_crawling():
			return
		if hud.close_top_panel():
			return
		if mode == "food":
			_set_mode("main")
			return
		if mode == "wardrobe":
			close_wardrobe()
			return
		save()
	get_tree().quit()


func open_gym(style_id := "workout") -> void:
	if busy or mode != "main":
		return
	if not is_gym_unlocked():
		Sfx.play("click_soft", -3.0, 0.7)
		hud.say("Compra el Pase Gym en la PC", 2.0)
		return
	if room != "patio":
		go_to_room("patio", func() -> void: open_gym(style_id))
		return
	_gym_coin_t = 0.0
	_gym_reps_paid = _gym_reps
	_gym_style = style_id
	if not human.gym_bag_contact.is_connected(_on_gym_bag_contact):
		human.gym_bag_contact.connect(_on_gym_bag_contact)
	_set_mode("gym")
	human.position = Vector3(House.room_x("patio") + 1.48, 0.0, 0.96)
	human.set_yaw(0.0)
	human.set_pose(Human.Pose.IDLE)
	human.set_action("workout")
	set_gym_style(style_id)
	cam.follow_x = House.room_x("patio")
	cam.set_shot("gym")


func _gym_exercise_id(style_id: String) -> String:
	var low: String = style_id.strip_edges().to_lower()
	if low in Human.GYM_EQUIPMENT:
		return low
	return "workout"


func set_gym_style(id: String) -> void:
	_gym_style = id
	var ex: String = _gym_exercise_id(id)
	_reset_gym_rhythm()
	house.set_gym_equipment(ex)
	human.set_action("")
	human.set_action("workout")
	if ex in Human.GYM_EQUIPMENT:
		var found: Dictionary = DanceLibrary.find(ex)
		if str(found.get("id", "")) == ex:
			human.set_dance_style(ex)
		else:
			human.dance_style = ex
		human.gym_bar = house.gym_bar_node()
		human.gym_hang = house.gym_point(House.GYM_HANG)
		human.gym_bag_surface = house.punching_bag_surface
		human.set_gym_style(ex)
	else:
		# Los clips no pasan por set_gym_style: allí se apagaba el clip y todos salían como "Rutina".
		human.set_dance_style(id)
	if mode == "gym":
		var gx: float = House.room_x("patio") + House.GYM_X
		var yaw := 0.0
		match ex:
			"bag":
				# De perfil a la cámara y a la distancia justa del brazo de cada personaje.
				human.position = Vector3(gx + House.GYM_BAG.x - House.BAG_RADIUS - human.gym_bag_distance(), 0.0, House.GYM_BAG.z)
				yaw = PI * 0.5
			"pullup":
				human.position = Vector3(gx, 0.0, House.GYM_HANG.z - human.gym_hang_back())
			"curl", "press", "squat":
				human.position = Vector3(gx, 0.0, 0.66)
			_:
				human.position = Vector3(gx, 0.0, 0.96)
		human.set_yaw(yaw)
		var base: Dictionary = CameraRig.SHOTS["gym"]
		if GYM_SHOTS.has(ex):
			var sh: Array = GYM_SHOTS[ex]
			var off := Vector3(House.GYM_X, 0.0, 0.0)
			cam.define_shot("gym", off + (sh[0] as Vector3), off + (sh[1] as Vector3), float(base["fov"]))
		else:
			cam.define_shot("gym", base["pos"] as Vector3, base["look"] as Vector3, float(base["fov"]))
	hud.set_gym_style(_gym_style if ex in Human.GYM_EQUIPMENT else human.dance_style)


## Combo y ritmo a cero; el primer pulso llega tras medio recorrido del cursor.
func _reset_gym_rhythm() -> void:
	_gym_combo = 0
	_gym_k = 0.0
	_gym_phase = -PI * 0.5
	_gym_judged = -1
	_gym_hit_beat = -1
	_gym_boost = 0.0
	human.gym_phase = _gym_phase


func _gym_beat_period() -> float:
	var b: Array = GYM_BEAT[_gym_exercise_id(_gym_style)]
	return lerpf(float(b[0]), float(b[1]), _gym_k)


func _gym_window() -> float:
	return lerpf(GYM_WIN_EASY, GYM_WIN_HARD, _gym_k)


## El puño acaba de tocar el saco: impulso y sonido en ese mismo fotograma.
func _on_gym_bag_contact(point: Vector3, dir: Vector3, power: float) -> void:
	if mode != "gym":
		return
	house.hit_punching_bag(power, dir)
	Sfx.play("ball", -3.0 if power >= 0.9 else -10.0, 0.6)
	if power >= 0.9:
		fx.burst_sparkles(point)


func play_gesture(id: String) -> void:
	if busy or mode != "main":
		return
	if human.play_gesture(id) > 0.0:
		sim.add("fun", 0.025)


## Reacción espontánea en una situación (al despertar, si está lleno, tras un susto…).
func _react_with(id: String) -> void:
	if autotest_cfg.is_empty() and mode == "main" and not busy and human.action == "" and not human.is_walking():
		human.play_gesture(id)


# --- Poses sin botones: mantener el dedo sobre el personaje ------------------------------

const POSE_HOLD := 0.45
const POSE_STEP_PX := 120.0
const POSE_MAX_S := 90.0

## Mantener: empieza la pose. Arriba o abajo cambia de animación; a los lados la avanza o la
## rebobina. Al soltar se queda en ese instante; un toque corto la libera.
func _update_pose(delta: float) -> void:
	if _pose_pending:
		if not _finger_down:
			_pose_pending = false
			if human.is_posing():
				human.set_action("")
				hud.say("Pose liberada", 0.9)
		elif mode != "main" or busy or (_finger.distance_to(_finger_start) > 40.0 and not human.is_posing()):
			_pose_pending = false
		else:
			_pose_t += delta
			if _pose_t >= POSE_HOLD:
				_pose_pending = false
				_pose_drag = true
				_pose_ref = _finger
				if not human.is_posing():
					_show_pose(0)
				Sfx.play("click_soft", -4.0)
	if _pose_drag:
		if mode != "main" or busy or not human.is_posing():
			_pose_drag = false
		elif not _finger_down:
			_pose_drag = false
			human.pose_frozen = true
			_pose_held = 0.0
			hud.say("Se queda así · tócale para soltar", 1.6)
		else:
			var d := _finger - _pose_ref
			if absf(d.y) > POSE_STEP_PX:
				_pose_ref = _finger
				_show_pose(1 if d.y < 0.0 else -1)
			elif absf(d.x) > 3.0 and absf(d.x) > absf(d.y):
				human.pose_frozen = true
				human.scrub_pose(d.x / maxf(get_viewport().get_visible_rect().size.x, 1.0) * 1.2)
				_pose_ref.x = _finger.x
	elif human.is_posing() and human.pose_frozen and mode == "main":
		_hold_pose(delta)


func _show_pose(step: int) -> void:
	_pose_idx = posmod(_pose_idx + step, DanceLibrary.POSES.size())
	var p: Dictionary = DanceLibrary.POSES[_pose_idx]
	human.start_pose(str(p["id"]))
	hud.say("%s   ·   ↕ cambiar   ↔ mover" % str(p["name"]), 2.0)


## Quedarse en la pose sirve de algo: descansa, divierte o entrena, según cuál sea.
func _hold_pose(delta: float) -> void:
	if _pose_held >= POSE_MAX_S:
		return
	var before := _pose_held
	_pose_held += delta
	var gives := str((DanceLibrary.POSES[_pose_idx] as Dictionary)["gives"])
	if gives == "fitness":
		if floorf(_pose_held / 10.0) > floorf(before / 10.0):
			_award_skill_xp("fitness", 2.0)
	else:
		sim.add(gives, delta * 0.004)


## Con el personaje a su aire, hace lo que pide su estado: bosteza, se estira o mira nervioso.
func _update_idle_life(delta: float) -> void:
	if not autotest_cfg.is_empty() or mode != "main" or busy or _finger_down or human.action != "" or human.is_walking() or human.is_crawling():
		_idle_t = 0.0
		return
	_idle_t += delta
	if _idle_t < _idle_next:
		return
	_idle_t = 0.0
	_idle_next = randf_range(16.0, 34.0)
	if sim.get_need("sleep") < 0.4 or sim.get_need("energy") < 0.3:
		_react_with("yawn")
	elif sim.get_need("fun") < 0.35:
		_react_with("nervously_look_around")
	else:
		_react_with("arm_stretching")


func _update_gym(delta: float) -> void:
	if mode != "gym":
		return
	_gym_coin_t += delta
	# El ritmo se acelera poco a poco con el combo y se relaja al fallar.
	_gym_k = move_toward(_gym_k, clampf(float(_gym_combo) / GYM_COMBO_TOP, 0.0, 1.0), delta * 0.25)
	var rate := PI / _gym_beat_period()
	_gym_phase += delta * rate
	human.gym_phase = _gym_phase
	if _gym_combo > 0 and _gym_phase > float(_gym_hit_beat + 2) * PI + rate * _gym_window():
		_gym_combo = 0  # dos pulsos seguidos sin acertar
	if _gym_boost > 0.0:
		# Empujón al clip: va al doble de velocidad un instante en vez de saltar de pose.
		var b := minf(_gym_boost, delta)
		_gym_boost -= b
		human.dance_t += b
	hud.set_gym_zone(0.48 * sin(rate * _gym_window()))
	hud.set_gym_cursor(0.5 + 0.48 * sin(_gym_phase), _gym_reps, _gym_combo)
	sim.add("fun", delta * 0.025)
	sim.add("energy", -delta * 0.008)
	sim.add("hygiene", -delta * 0.004)
	if _gym_coin_t >= 8.0:
		_gym_coin_t = 0.0
		if _gym_reps == _gym_reps_paid:
			return  # sin repeticiones no hay propina: estar parado no da monedas
		_gym_reps_paid = _gym_reps
		var gcoin: int = _game_reward(1)
		sim.coins += gcoin
		fx.burst_sparkles(human.chest_global_position())
		hud.say("¡Buen entreno! +%d moneda%s" % [gcoin, "" if gcoin == 1 else "s"], 1.2)


func _do_gym_pulse() -> void:
	if mode != "gym":
		return
	# Cada pulso admite un solo toque: el primero lo acierta o lo quema y los demás se ignoran.
	# Pulsar sin parar siempre llega antes de tiempo, así que no puntúa nunca.
	var beat := roundi(_gym_phase / PI)
	if beat <= _gym_judged:
		return
	_gym_judged = beat
	var on_bag := _gym_exercise_id(_gym_style) == "bag"
	var off := absf(_gym_phase - float(beat) * PI) * _gym_beat_period() / PI
	if off <= _gym_window():
		_gym_hit_beat = beat
		_gym_reps += 1
		_gym_combo += 1
		_gym_boost = 0.35
		var praise := "¡PERFECTO" if off <= _gym_window() * 0.5 else "¡BIEN"
		sim.add("fun", 0.04)
		sim.add("energy", -0.008)
		sim.record_gym_rep(24.0)
		human.set_body_weight(sim.body_weight)
		_sync_health()
		fx.burst_sparkles(human.chest_global_position())
		Sfx.play("gym_rep", -2.0, 1.0 + float(mini(_gym_combo, 6)) * 0.03)
		if on_bag:
			human.gym_punch(1.0)
		if _gym_reps % 5 == 0:
			var g_bonus: int = _game_reward(5)
			sim.coins += g_bonus
			Sfx.play("coin", -1.0)
			hud.say("%s x%d! +$%d" % [praise, _gym_combo, g_bonus], 1.4)
			save()
		else:
			hud.say("%s x%d!" % [praise, _gym_combo], 0.7)
		_award_skill_xp("fitness", 4.0)
		quest_progress("gym_3")
	else:
		_gym_combo = 0
		if on_bag:
			human.gym_punch(0.3)  # golpe flojo, a destiempo
		Sfx.play("click_soft", -4.0, 0.7)
		hud.flash_gym_miss()
		hud.say("Muy pronto" if _gym_phase < float(beat) * PI else "Muy tarde", 0.7)
	hud.set_gym_cursor(0.5 + 0.48 * sin(_gym_phase), _gym_reps, _gym_combo)
	hud.update_state(sim)


func close_gym() -> void:
	if mode != "gym":
		return
	human.set_action("")
	house.set_gym_equipment("")
	human.position = House.spot("patio")
	human.set_yaw(0.0)
	human.set_body_weight(sim.body_weight)
	_sync_health()
	_set_mode("main")
	_fit_camera()


func _start_sofa_rest() -> void:
	if busy or mode != "main":
		return
	if room != "living":
		go_to_room("living", _start_sofa_rest)
		return
	_set_mode("sofa")
	human.position = Vector3(House.room_x("living") + 0.05, 0.0, House.BACK_Z + 1.1)
	human.set_yaw(-0.15)
	_halt_walk(-0.15)
	human.sit_seat = 0.57
	human.sit = 1.0
	human.set_pose(Human.Pose.IDLE)
	human.set_action("")
	cam.follow_x = House.room_x("living")
	cam.define_shot("sofa_rest", Vector3(0.18, 1.32, 2.35), Vector3(0.12, 0.85, -0.55), 46.0)
	cam.set_shot("sofa_rest")


func close_sofa_rest() -> void:
	if mode != "sofa":
		return
	human.set_action("")
	human.sit = 0.0
	human.position = House.spot("living")
	human.set_yaw(0.0)
	_set_mode("main")
	_fit_camera()


func _use_bath_mirror() -> void:
	if busy or mode != "main" or human == null or Time.get_ticks_msec() < _groom_ready_ms:
		return
	_groom_ready_ms = Time.get_ticks_msec() + 1800
	var mirror_pos := Vector3(House.room_x("bath") + 1.2, 0.0, House.BACK_Z + 0.026)
	human.set_yaw(_yaw_to(mirror_pos))
	_groom_seq += 1
	var seq: int = _groom_seq
	if human.has_method("set_grooming"):
		human.call("set_grooming", true)
		get_tree().create_timer(1.8).timeout.connect(func() -> void:
			if seq == _groom_seq and is_instance_valid(human) and human.has_method("set_grooming"):
				human.call("set_grooming", false))
	sim.add("hygiene", 0.04)
	sim.add("fun", 0.03)
	_flush = maxf(_flush, 0.15)
	if fx != null:
		fx.burst_sparkles(human.head_global_position())
	Sfx.play("click_soft", -2.0, 1.15)
	quest_progress("mirror_1")
	if hud != null:
		hud.say("¡Lista para el día!" if human.gender == "f" else "¡Listo para el día!", 1.8)
		hud.update_state(sim)
	save()


func open_stargaze() -> void:
	if busy or mode != "main":
		return
	if room != "patio":
		go_to_room("patio", open_stargaze)
		return
	_prev_time_of_day = time_of_day
	if time_of_day != "night" and precip == "clear":
		set_weather_state("night")
	_set_mode("stargaze")
	# Acostado boca arriba sobre la manta del patio mirando hacia el cielo estrellado.
	var bx := House.room_x("patio") - 0.85
	human.set_pose(Human.Pose.IDLE)
	human.lying = true  # conserva la postura: de pie, la marcha reescribe la rotación
	human.transform = Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3(bx, 0.14, 1.72))
	human.set_action("")
	cam.follow_x = House.room_x("patio")
	cam.set_shot("stargaze")
	house.trigger_sky_event("shooting_star")


func close_stargaze() -> void:
	if mode != "stargaze":
		return
	human.lying = false
	human.transform = Transform3D(Basis.IDENTITY, House.spot("patio"))
	human.set_yaw(0.0)
	if _prev_time_of_day != time_of_day and precip == "clear":
		set_weather_state(_prev_time_of_day)
	_set_mode("main")
	_fit_camera()


func _start_dance(style_id := "") -> void:
	if mode == "dance":
		close_dance()
		return
	open_dance(style_id)


func open_dance(style_id := "") -> void:
	if busy or mode not in ["main", "pc"]:
		return
	if room != "living":
		go_to_room("living", func() -> void: open_dance(style_id))
		return
	_dance_t = 0.0
	_dance_coin_t = 0.0
	_set_mode("dance")
	cam.follow_x = House.room_x("living")
	cam.set_shot("full")
	human.position = House.spot("living")
	human.set_yaw(0.0)
	_halt_walk(0.0)
	human.set_pose(Human.Pose.IDLE)
	human.set_action("dance")
	if style_id != "":
		set_dance_style(style_id)
	else:
		hud.set_dance_style(human.dance_style)
	Sfx.set_loop("dance_beat", true, -5.0)
	house.set_dance_mode(true, 0.0)


func set_dance_style(id: String) -> void:
	human.set_dance_style(id)
	hud.set_dance_style(human.dance_style)


func close_dance() -> void:
	if mode != "dance":
		return
	Sfx.set_loop("dance_beat", false)
	house.set_dance_mode(false)
	human.set_action("")
	_set_mode("main")
	_fit_camera()


func _update_dance(delta: float) -> void:
	if mode != "dance":
		return
	_dance_t += delta
	_dance_coin_t += delta
	house.set_dance_mode(true, _dance_t)
	sim.add("fun", delta * 0.04)
	sim.add("energy", -delta * 0.005 * (1.0 - sim.skill_perk("fitness")))
	if _dance_coin_t >= 8.0:
		_dance_coin_t = 0.0
		var dcoin: int = _game_reward(1)
		sim.coins += dcoin
		fx.burst_sparkles(human.chest_global_position())
		hud.say("¡Qué ritmo! +%d moneda%s" % [dcoin, "" if dcoin == 1 else "s"], 1.2)
		_award_skill_xp("fitness", 2.0)
		quest_progress("dance_3")


func is_gym_unlocked() -> bool:
	return ("gym_pass" in owned_items) or bool(settings.get("gym_unlocked", false))


func _is_phone_item(item_id: String) -> bool:
	if item_id in ["celular_pulse", "tel_pulse_lite", "tel_pulse_pro"]:
		return true
	for it: Dictionary in Catalog.SHOP_ITEMS:
		if str(it.get("id", "")) == item_id and str(it.get("category", "")) == "telefono":
			return true
	return false


## Apps instaladas en el celular. Quien ya tenía celular conserva las que veía.
func _sync_phone_apps(old_save: bool) -> void:
	if not (settings.get("phone_apps", null) is Array):
		settings["phone_apps"] = ["comidaya", "health", "quests"] if old_save and has_phone() else []
	hud.set_phone_apps(settings["phone_apps"] as Array)


func _on_phone_app_installed(aid: String) -> void:
	var apps: Array = (settings.get("phone_apps", []) as Array).duplicate()
	if aid not in apps:
		apps.append(aid)
	settings["phone_apps"] = apps
	save()


func has_phone() -> bool:
	var phone_ids: Array[String] = ["celular_pulse", "tel_pulse_lite", "tel_pulse_pro"]
	for it: Dictionary in Catalog.SHOP_ITEMS:
		if str(it.get("category", "")) == "telefono":
			var pid := str(it.get("id", ""))
			if pid != "" and pid not in phone_ids:
				phone_ids.append(pid)
	var saved_owned: Variant = settings.get("owned", [])
	var saved_arr: Array = (saved_owned as Array) if saved_owned is Array else []
	for pid: String in phone_ids:
		if pid in owned_items or pid in saved_arr:
			return true
	return false


func _installed_apps() -> Array[String]:
	var out: Array[String] = []
	for def_id: String in DEFAULT_INSTALLED_APPS:
		if def_id not in out:
			out.append(def_id)
	var raw: Variant = settings.get("installed_apps", [])
	if raw is Array:
		for item: Variant in (raw as Array):
			var aid := str(item)
			if aid != "" and aid not in out:
				out.append(aid)
	if _wallpapers_owned().size() > 1 and "wallpaper" not in out:
		out.append("wallpaper")
	return out


func _on_pc_app_installed(app_id: String) -> void:
	var aid := app_id.strip_edges()
	if aid not in STORE_OPTIONAL_APPS or not CountriesConfig.app_enabled(sim.country_id, str(STORE_APP_KEYS.get(aid, aid))):
		return
	var apps: Array[String] = _installed_apps()
	if aid not in apps:
		apps.append(aid)
	settings["installed_apps"] = apps
	Sfx.play("coin", -3.0, 1.15)
	if hud:
		hud.say("¡App instalada!", 1.4)
	save()


func _sync_gym_unlock() -> void:
	var unlocked: bool = is_gym_unlocked()
	if house and house.has_method("set_gym_unlocked"):
		house.call("set_gym_unlocked", unlocked)
	if hud and hud.has_method("set_gym_unlocked"):
		hud.call("set_gym_unlocked", unlocked)


## Muebles de la tienda: los comprados (también en partidas anteriores) se ven en casa.
func _sync_shop_furniture() -> void:
	if house:
		house.set_shop_furniture(owned_items)


func _sync_phone_unlock() -> void:
	if hud:
		hud.set_phone_unlocked(has_phone())


func _wallpapers_owned() -> Array[String]:
	var out: Array[String] = ["bliss_xp"]
	var raw: Variant = settings.get("wallpapers_owned", [])
	if raw is Array:
		for x in (raw as Array):
			var wid := str(x)
			if wid not in out:
				out.append(wid)
	return out


func _active_wallpaper() -> String:
	var cur: String = str(settings.get("wallpaper", "bliss_xp"))
	return cur if cur != "" else "bliss_xp"


func _on_buy_wallpaper(wp_id: String, price: int) -> void:
	if not CountriesConfig.app_enabled(sim.country_id, "wallpapers"):
		hud.say("No disponible en esta zona", 1.6)
		return
	var wp_info: Dictionary = Catalog.wallpaper(wp_id)
	var base_price: int = int(wp_info.get("price", price))
	var cost: int = CountriesConfig.scaled_price(sim.country_id, base_price) if base_price > 0 else 0
	var owned_wp: Array[String] = _wallpapers_owned()
	if wp_id in owned_wp or sim.coins < cost:
		return
	sim.coins -= cost
	owned_wp.append(wp_id)
	settings["wallpapers_owned"] = owned_wp
	settings["wallpaper"] = wp_id
	settings["installed_apps"] = _installed_apps()
	sim.add("fun", 0.03)
	hud.pc_overlay.update_wallet(sim.coins, owned_items)
	hud.pc_overlay.set_wallpapers_state(owned_wp, wp_id)
	hud.update_state(sim)
	hud.say("¡Wallpaper aplicado!", 1.4)
	save()


func _on_apply_wallpaper(wp_id: String) -> void:
	var owned_wp: Array[String] = _wallpapers_owned()
	if wp_id not in owned_wp:
		return
	settings["wallpaper"] = wp_id
	hud.pc_overlay.set_wallpapers_state(owned_wp, wp_id)
	save()


func _on_phone_order(item_id: String, price: int) -> void:
	if not CountriesConfig.app_enabled(sim.country_id, "phone_comidaya"):
		hud.set_phone_status("No disponible en esta zona")
		hud.say("ComidaYa no está disponible en esta zona", 1.8)
		return
	var item: Dictionary = Catalog.comidaya_item(item_id)
	if item.is_empty():
		return
	var cost: int = CountriesConfig.scaled_price(sim.country_id, int(item.get("price", price)))
	var fname: String = str(item.get("name", "Pedido"))
	if sim.coins < cost:
		hud.set_phone_status("Saldo insuficiente (necesitas $%d)" % cost)
		Sfx.play("click_soft", -3.0, 0.7)
		return
	if sim.get_need("hunger") > 0.96:
		hud.set_phone_status("¡Ya estás lleno!")
		hud.say("¡Estoy lleno!", 1.2)
		_react_with("dismissing_gesture")
		return
	if settings.get("delivery", null) is Dictionary:
		hud.set_phone_status("Ya tienes un pedido en camino")
		return
	sim.coins -= cost
	var wait: float = DELIVERY_SEC if autotest_cfg.is_empty() else 0.0
	settings["delivery"] = {"id": item_id, "at": SaveStore.now_utc() + wait}
	Sfx.play("coin", -2.0)
	hud.update_state(sim)
	hud.set_phone_status("✓ Pedido confirmado: %s. El repartidor va de camino" % fname)
	hud.say("Tu %s viene de camino" % fname, 1.8)
	save()


# --- Reparto a domicilio: salir a la calle ---------------------------------------------

## El repartidor llama cuando pasa el tiempo; espera en la puerta lo que haga falta.
func _update_delivery() -> void:
	if _delivery_here or mode != "main" or busy:
		return
	var raw: Variant = settings.get("delivery", null)
	if not (raw is Dictionary):
		return
	var at := float((raw as Dictionary).get("at", 0.0))
	var now: float = SaveStore.now_utc()
	# Con el reloj atrasado no se queda esperando para siempre.
	if now >= at or at - now > DELIVERY_SEC * 2.0:
		_delivery_here = true
		hud.set_delivery_here(true)
		Sfx.play("coin", -2.0, 0.75)
		get_tree().create_timer(0.35).timeout.connect(func() -> void: Sfx.play("coin", -2.0, 0.6))
		hud.say("¡Ding-dong! Es el repartidor", 2.0)


## Va a la Sala, camina hacia delante hasta la salida y aparece en la calle.
func go_outside() -> void:
	if busy or mode != "main" or not _delivery_here:
		return
	_set_mode("busy")
	go_to_room("living", _enter_street, Vector3(0.0, 0.0, 1.5), 0.0)


func _enter_street() -> void:
	busy = true
	Sfx.play("door_open", -4.0)
	var fade := 0.4 if autotest_cfg.is_empty() else 0.1
	await hud.fade_transition(true, "En la calle…", fade)
	_street = Street.new()
	_street.name = "Street"
	_street.position = Vector3(STREET_X, 0.0, 0.0)
	add_child(_street)
	_street.build(character_id, house.get_night())
	_street.set_door(1.0)
	_set_mode("street")
	human.position = _street.position + Street.DOOR
	human.set_yaw(0.0)
	cam.follow_x = STREET_X
	cam.set_shot("street", true)
	await get_tree().process_frame
	await hud.fade_transition(false, "", fade)
	walk_path(_pts(_street.position + Street.PLAYER_SPOT), PI * 0.38, _courier_greets)


func _courier_greets() -> void:
	busy = true
	create_tween().tween_method(_street.set_door, 1.0, 0.0, 0.6)
	var raw: Variant = settings.get("delivery", {})
	var item: Dictionary = Catalog.comidaya_item(str((raw as Dictionary).get("id", ""))) if raw is Dictionary else {}
	_street.courier.cheer()
	hud.show_dialog("Repartidor de ComidaYa", "¡Buenas! Traigo tu %s, calentito." % str(item.get("name", "pedido")),
		["Recibir el pedido"] as Array[String], func(_i: int) -> void: _courier_delivers(item))


func _courier_delivers(item: Dictionary) -> void:
	_street.hand_over()
	settings.erase("delivery")
	_delivery_here = false
	hud.set_delivery_here(false)
	Sfx.play("coin", -2.0)
	save()
	var tells: bool = randf() < DARK_LIST_CHANCE if _courier_talks < 0 else _courier_talks == 1
	if bool(settings.get("dark_list", false)) or not tells:
		_courier_leaves(item, "¡Buen provecho! Y no le abras a cualquiera, eh.")
		return
	hud.show_dialog("Repartidor de ComidaYa", "Perdona la tardanza… me encontré una lista de páginas de la darkweb y me quedé leyendo. Hay cosas muy raras ahí.",
		["¿Me pasas la lista?", "Mejor no quiero saber"] as Array[String], func(i: int) -> void:
			if i == 0:
				settings["dark_list"] = true
				save()
				_courier_leaves(item, "Te la dejo en el Notepad de tu PC, en «sitios oscuros». Entra con TOR… y yo no te he dicho nada.")
			else:
				_courier_leaves(item, "Haces bien. Yo ya no duermo igual. ¡Buen provecho!"))


func _courier_leaves(item: Dictionary, line: String) -> void:
	hud.show_dialog("Repartidor de ComidaYa", line, ["Volver a casa"] as Array[String], func(_i: int) -> void: _leave_street(item))


func _leave_street(item: Dictionary) -> void:
	var fade := 0.4 if autotest_cfg.is_empty() else 0.1
	await hud.fade_transition(true, "De vuelta en casa", fade)
	_street.queue_free()
	_street = null
	_place_in("living")
	_set_mode("main")
	_fit_camera()
	Sfx.play("door_close", -6.0)
	await hud.fade_transition(false, "", fade)
	busy = false
	if not item.is_empty():
		_eat_delivery(item)


func _eat_delivery(item: Dictionary) -> void:
	sim.add("hunger", float(item.get("hunger", 0.35)))
	sim.add("fun", float(item.get("fun", 0.05)))
	sim.record_meal(Catalog.food_calories(str(item["id"])))
	human.set_body_weight(sim.body_weight)
	_sync_health()
	_flush = maxf(_flush, 0.25)
	Sfx.play("chew", -3.0, randf_range(0.95, 1.08))
	fx.burst_sparkles(human.chest_global_position())
	human.set_pose(Human.Pose.HAPPY)
	human.cheer()
	get_tree().create_timer(1.1).timeout.connect(_calm_down)
	hud.update_state(sim)
	hud.say("¡Qué rico el %s!" % str(item["name"]), 1.8)
	save()


## «No eres idiota» tumbó la PC: se apaga sola y vuelve a la Sala.
func _on_pc_crashed() -> void:
	if mode != "pc":
		return
	close_immersive()
	hud.say("¡La PC se apagó sola!", 2.4)
	_react_with("nervously_look_around")


# --- Gatear -----------------------------------------------------------------------------

## Tocar el suelo (sin nada interactivo) prepara el gateo; hay que mantener el dedo.
func _floor_touched(pos: Vector2) -> bool:
	var origin := cam.project_ray_origin(pos)
	var dir := cam.project_ray_normal(pos)
	if dir.y > -0.02:
		return false
	var p := origin + dir * (-origin.y / dir.y)
	return p.z > House.BACK_Z and p.z < 2.6


func _update_crawl(delta: float) -> void:
	if _crawl_pending:
		if not _finger_down or busy or mode != "main" or _finger.distance_to(_finger_start) > 46.0:
			_crawl_pending = false
		else:
			_crawl_t += delta
			if _crawl_t >= CRAWL_HOLD:
				_crawl_pending = false
				_start_crawl(_finger.x < get_viewport().get_visible_rect().size.x * 0.5)
	if not _crawl_on:
		return
	if not _finger_down:
		_stop_crawl()
		return
	# Deslizar el dedo a un lado gira hacia allí. Nunca de cara a la cámara: ese lado no tiene pared.
	var side := (_finger.x / maxf(get_viewport().get_visible_rect().size.x, 1.0) - 0.5) * 2.0
	if absf(side) > 0.2 and _crawl_t > 1.6:
		human.crawl_heading = clampf(human.crawl_heading - side * 1.3 * minf(delta, 0.1), PI * 0.5, PI * 1.5)
	_crawl_t += delta
	_bound_crawl()
	var here: String = House.room_at(human.position.x)
	if here != room:
		room = here
		_set_house_active_room(room)
		_update_room_bar()


func _start_crawl(to_left: bool) -> void:
	_cancel_manual_nav()
	_crawl_on = true
	_crawl_t = 0.0
	_set_mode("busy")
	busy = true
	human.set_crawling(true)
	human.crawl_heading = PI * 1.5 if to_left else PI * 0.5
	hud.say("Gateando · desliza el dedo para girar", 1.8)


func _stop_crawl() -> void:
	_crawl_on = false
	human.set_crawling(false)
	while human.is_crawling():
		await get_tree().process_frame
	_set_mode("main")
	var x := human.position.x
	# No se queda de pie en mitad de una puerta.
	for w: float in CRAWL_WALLS:
		if absf(x - w) < 0.5:
			x = w + (0.5 if x >= w else -0.5)
	walk_path(_pts(Vector3(clampf(x, House.room_x("bath"), House.room_x("patio")), 0.0, 0.0)), 0.0)


const CRAWL_WALLS := [-6.75, -2.25, 2.25, 6.75]

## Mantiene cadera y cabeza dentro de la casa: muebles del fondo, tabiques (solo se pasa por la
## puerta) e isla de la cocina.
func _bound_crawl() -> void:
	var fwd := Vector3(sin(human.crawl_heading), 0.0, cos(human.crawl_heading))
	for reach: float in [CRAWL_HEAD, 0.0]:
		var p := human.position + fwd * reach
		var q := p
		q.x = clampf(q.x, House.room_x("bath") - 1.7, House.room_x("patio") + 1.2)
		q.z = clampf(q.z, -0.45 if House.room_at(q.x) == "bath" else -0.8, 0.9)
		if absf(q.x - House.room_x("kitchen")) < 0.95:
			q.z = minf(q.z, 0.0)
		for w: float in CRAWL_WALLS:
			if absf(q.x - w) < 0.3:
				if absf(q.z) > 0.38 and absf(human.position.x - w) > 0.3:
					q.x = w + 0.3 * signf(human.position.x - w)
				else:
					q.z = clampf(q.z, -0.38, 0.38)
		human.position += q - p


## Tercera persona: en diagonal por detrás y por encima, desde el lado abierto de la casa, a la
## distancia justa para ver el cuerpo entero.
func _crawl_camera() -> void:
	var yaw := human.rotation.y
	var fwd := Vector3(sin(yaw), 0.0, cos(yaw))
	var pos := Vector3(-fwd.x * 1.5, 1.95, human.position.z - fwd.z * 2.5 + 2.4 * absf(fwd.x))
	var cx := human.position.x + pos.x
	for w: float in CRAWL_WALLS:
		# Un tabique entre la cámara y el personaje: la cámara cruza la puerta con él.
		if (w - cx) * (w - human.position.x) < 0.0:
			pos.x = w + 0.12 * signf(human.position.x - w) - human.position.x
			pos.y = 2.1
	cam.define_shot("crawl", pos, Vector3(fwd.x * 0.12, 0.42, human.position.z + fwd.z * 0.3), 46.0)
	cam.follow_x = human.position.x
	if cam.shot != "crawl":
		cam.set_shot("crawl")


func buy_shop_item(item_id: String, price: int) -> void:
	if not CountriesConfig.app_enabled(sim.country_id, "shop"):
		hud.say("Tienda no disponible en esta zona", 1.6)
		return
	if not CountriesConfig.shop_allowed(sim.country_id, item_id):
		hud.say("Artículo no disponible en esta zona", 1.6)
		return
	var base_price: int = price
	for it: Dictionary in Catalog.SHOP_ITEMS:
		if str(it.get("id", "")) == item_id:
			base_price = int(it.get("price", price))
			break
	var cost: int = CountriesConfig.scaled_price(sim.country_id, base_price)
	if item_id in owned_items or sim.coins < cost:
		return
	sim.coins -= cost
	owned_items.append(item_id)
	settings["owned"] = owned_items.duplicate()
	sim.add("fun", 0.05)
	if item_id == "gym_pass":
		settings["gym_unlocked"] = true
		_sync_gym_unlock()
		hud.say("¡Gym del patio desbloqueado!", 1.8)
		_complete_milestone("buy_gym")
	elif _is_phone_item(item_id):
		_sync_phone_unlock()
		hud.say("¡Celular activo en tu HUD!", 1.8)
	elif item_id.begins_with("ropa_"):
		Wardrobe.shop_owned = owned_items.duplicate()
		hud.say("¡Comprado! Ya está en tu armario", 1.8)
	elif house and house.has_shop_furniture(item_id):
		_sync_shop_furniture()
		hud.say("¡Comprado! Ya está colocado en casa", 1.8)
	else:
		hud.say("¡Comprado!", 1.4)
	hud.pc_overlay.update_wallet(sim.coins, owned_items)
	hud.update_state(sim)
	save()


## Monedas ganadas jugando en el PC (Pulso rápido / Pulse Brick).
func _on_pc_coins(amount: int, msg: String) -> void:
	if amount <= 0:
		return
	var paid: int = _game_reward(amount)
	# Ventaja de Trabajo: las fracciones se acumulan para que también cuente en premios pequeños.
	_work_carry += float(paid) * sim.skill_perk("work")
	var extra: int = floori(_work_carry + 0.0001)
	_work_carry = maxf(0.0, _work_carry - float(extra))
	paid += extra
	sim.coins += paid
	sim.add("fun", 0.02)
	hud.pc_overlay.update_wallet(sim.coins, owned_items)
	if msg != "":
		hud.say(msg if paid == amount else "%s (+$%d)" % [msg, paid], 1.3)
	hud.update_state(sim)
	_award_skill_xp("work", 3.0)
	quest_progress("pc_2")
	if not _complete_milestone("work_pc"):
		save()


func _on_pc_game(game_id: String) -> void:
	if game_id not in ["gym", "slots"] and not CountriesConfig.app_enabled(sim.country_id, "games"):
		return
	if game_id == "ball":
		close_immersive()
		do_action("play")
	elif game_id == "dance":
		close_immersive()
		open_dance()
	elif game_id == "slots":
		close_immersive()
		open_slots()
		_slots_from_pc = mode == "slots"
	elif game_id == "gym":
		close_immersive()
		open_gym()


func build_health_data() -> Dictionary:
	var g: String = human.gender if human else Catalog.gender_of(character_id)
	var low := sim.lowest_need()
	return {
		"name": _name(),
		"gender": g,
		"body_weight": sim.body_weight,
		"weight_kg": sim.weight_kg(g),
		"bmi": sim.estimated_bmi(g),
		"physique": sim.physique_label(g),
		"health_pct": sim.health_percent(),
		"energy": sim.get_need("energy"),
		"hunger": sim.get_need("hunger"),
		"mood_pct": clampi(roundi((sim.mood() * 0.5 + 0.5) * 100.0), 0, 100),
		"mood_text": Catalog.mood_text(sim.mood(), sim.asleep, low, sim.get_need(low)),
		"gym_reps": sim.total_gym_reps,
		"calories_in": sim.calories_in,
		"calories_burned": sim.calories_burned,
		"total_meals": sim.total_meals,
		"gym_unlocked": is_gym_unlocked(),
	}


func _sync_health() -> void:
	if hud and sim:
		hud.set_health_data(build_health_data())


# --- Pelota en el patio ------------------------------------------------------------

func _start_play() -> void:
	_ball_round += 1
	_set_mode("play")
	cam.set_shot("play")
	human.set_pose(Human.Pose.PLAY)
	if house and house.has_method("set_patio_ball_visible"):
		house.call("set_patio_ball_visible", false)
	ball.start()


func _on_ball_hit(count: int) -> void:
	hud.set_score(count)
	Sfx.play("ball")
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
	quest_progress("ball_5")


## Bonus de monedas durante la ronda (cada 3 toques x combo, hitos de 10).
func _on_ball_bonus(amount: int, msg: String) -> void:
	if amount <= 0:
		return
	var paid: int = _game_reward(amount)
	sim.coins += paid
	Sfx.play("coin", -4.0, 1.0 + minf(0.04 * ball.combo, 0.3))
	if paid >= 3:
		fx.burst_sparkles(ball.global_position + ball.pos)
	if msg != "":
		hud.say(msg if paid == amount else "%s (+$%d)" % [msg, paid], 0.9)
	hud.update_state(sim)


func _on_ball_ended(score: int) -> void:
	var round_id := _ball_round
	busy = true
	await get_tree().create_timer(1.0).timeout
	busy = false
	if round_id != _ball_round or ball.active:
		return
	_end_play(score)


func _end_play(score: int) -> void:
	if mode != "play":
		return
	ball.stop()
	if house and house.has_method("set_patio_ball_visible"):
		house.call("set_patio_ball_visible", true)
	var reward: int = _game_reward(score)
	sim.coins += reward
	sim.add("fun", 0.05)
	_set_mode("main")
	_fit_camera()
	if score > 0:
		human.set_pose(Human.Pose.HAPPY)
		human.cheer()
		if ball.last_was_record and score >= 3:
			fx.burst_sparkles(human.chest_global_position())
			hud.say("¡Récord: %d toques! +%d monedas" % [score, reward])
		else:
			hud.say("¡%d toques! +%d monedas (récord %d)" % [score, reward, ball.best_score])
		get_tree().create_timer(1.6).timeout.connect(_calm_down)
	else:
		hud.say("¡Otra vez será!")


func _calm_down() -> void:
	if mode == "main" and not busy:
		human.set_pose(Human.Pose.IDLE)


# --- Baño -------------------------------------------------------------------------------
# Pasos: bañador (o su ropa, según Ajustes) -> mojarse -> enjabonar con el dedo -> aclarar -> secar.
# Al salir sigue con lo que llevaba en la ducha: puede pasear así y cambiarse en el armario.

## Conjunto elegido por el usuario, sin contar el bañador de la ducha ni el pijama de la cama.
func _chosen_set() -> String:
	if mode == "bath":
		return _bath_prev_set
	if mode == "sleep":
		return _awake_set
	return human.current_set


func _start_bath() -> void:
	busy = true
	_bath_prev_set = human.current_set
	_set_mode("bath")
	cam.follow_x = House.room_x("bath")
	cam.set_shot("bath")
	human.set_pose(Human.Pose.BATH)
	human.clear_foam()
	# Antes del agua se pone el bañador, salvo que en Ajustes prefiera ducharse vestido.
	if bool(settings.get("bath_swimsuit", true)):
		fx.burst_sparkles(human.chest_global_position())
		human.wear_set("swim")
		hud.set_bath_step("Poniéndose el bañador…", "…")
	else:
		hud.set_bath_step("Entrando en la ducha…", "…")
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
	# Sin agua: el vapor se corta al instante (no queda halo gris tras la cabeza).
	fx.set_water(house.shower_global(), human.head_global_position().y + 0.12, false)
	fx.clear_steam()
	human.clear_foam()
	human.clear_dry()
	human.set_action("dry")
	# Sigue empapado hasta que se pase la toalla (o se seque solo al salir).
	_wet_goal = 1.0
	_rub_t = 0.0
	_towel_pct = -1


func _end_bath() -> void:
	bath_step = ""
	fx.set_towel(false)
	fx.set_water(house.shower_global(), 1.8, false)
	var dried := human.towel_progress()
	_wet_goal = 0.0
	if dried >= 0.9:
		human.clear_dry()
		human.set_wetness(minf(human.wetness, 0.12))
		sim.add("fun", 0.03)
	else:
		_sole_wet = 1.0  # deja huellas por la casa
	human.set_action("")
	human.clear_foam()
	fx.burst_sparkles(human.chest_global_position())
	human.cheer()
	_set_mode("main")
	_fit_camera()
	hud.say("¡Limpieza y toalla perfectas!" if dried >= 0.9 else ("Casi… aún gotea un poco" if dried > 0.45 else "Sale chorreando: tardará un minuto en secarse"), 2.2)
	# Sale de la ducha al centro del baño.
	walk_path(_pts(House.spot("bath")), 0.0)


## Frotar en un punto de pantalla: pinta espuma sobre la piel (raycast al cuerpo
## aproximado por un plano frente al pecho) y sube la higiene según lo pintado.
func scrub(screen_pos: Vector2, distance_px: float) -> void:
	if mode != "bath" or bath_step not in ["soap", "dry"]:
		return
	var origin := cam.project_ray_origin(screen_pos)
	var dir := cam.project_ray_normal(screen_pos)
	var plane := Plane(Vector3.BACK, human.global_position.z + 0.12)
	var hit: Variant = plane.intersects_ray(origin, dir)
	if hit == null:
		return
	if bath_step == "dry":
		human.paint_dry(hit)
		_rub_t = 0.35
		var th := human.hit_zone(origin, dir)
		if not th.is_empty() and String(th["zone"]) in ["head", "face"]:
			human.dry_hair(0.05)
		return
	var added := human.paint_foam(hit, 0.06)
	_rub_t = 0.4
	if _scrub_snd <= 0.0:
		_scrub_snd = 0.32
		Sfx.play("scrub", -4.0, randf_range(0.9, 1.12))
	# Reacción según la zona frotada (rayo contra los colisionadores del cuerpo).
	var zh := human.hit_zone(origin, dir)
	if not zh.is_empty():
		var bz := bath_zone(zh)
		# Al enjabonar el pelo o la cara la mano sube hacia allí y puede ponerse delante
		# del dedo: se sigue frotando la misma zona en vez de saltar al brazo.
		if bz == "arm" and human.react_bath and human.react_zone in ["head", "face"]:
			bz = human.react_zone
		human.react(bz, String(zh["side"]), zh["point"], 0.9, true)
		if bz in ["side", "belly"]:
			Sfx.giggle(human.gender)
	sim.add("hygiene", added * 0.004 + distance_px * 0.0001)
	_flush = maxf(_flush, 0.12)


## Zona de reacción en la ducha: el hombro por debajo de la clavícula es la axila
## (levanta el brazo); cabeza = pelo, cara, tripa y costados con cosquillas.
func bath_zone(hit: Dictionary) -> String:
	var zone := String(hit["zone"])
	if zone == "shoulders" and String(hit["side"]) != "":
		var p: Vector3 = hit["point"]
		if p.y < human.shoulder_global_y(String(hit["side"])):
			return "side"
	return zone


# --- Dormir ------------------------------------------------------------------------------

func _go_to_bed() -> void:
	busy = true
	walk_path(_pts(house.bed_approach()), 0.0, _lie_down)


func _lie_down() -> void:
	busy = true
	_bed_seq += 1
	var seq := _bed_seq
	_set_mode("sleep")
	cam.follow_x = House.room_x("bedroom")
	_bed_camera(0.0)
	_awake_set = human.current_set
	if bool(settings.get("pajamas", true)):
		fx.burst_sparkles(human.chest_global_position())
		human.wear_set("sleep")
		await get_tree().create_timer(0.5).timeout
		if seq != _bed_seq:
			return
	sim.asleep = true
	# Fase 1: se sienta en el borde. Fase 2: se recuesta con la cabeza en la almohada.
	human.set_pose(Human.Pose.IDLE)
	_lie_from = human.transform
	human.lying = true
	_lie = 0.0
	_lie_goal = 1.0
	await _until_lie(1.0)
	await get_tree().create_timer(0.35).timeout
	if seq != _bed_seq:
		return  # la despertaron a medio acostarse: manda _wake
	_lie_goal = 2.0
	await _until_lie(2.0)
	if seq != _bed_seq:
		return
	human.set_pose(Human.Pose.SLEEP)
	# Fase 3: la manta sube poco a poco mientras se apaga la luz del dormitorio.
	_start_sleep_lights()
	_stop_sky_blend()
	_cover_tw = create_tween()
	_cover_tw.tween_method(house.set_cover, house.cover(), 1.0, 2.4).set_trans(Tween.TRANS_SINE)
	_cover_tw.parallel().tween_method(house.set_night, house.get_night(), 1.0, 3.0).set_trans(Tween.TRANS_SINE)
	_cover_tw.parallel().tween_method(house.set_sleep_dim, 0.0, 1.0, 2.4).set_trans(Tween.TRANS_SINE)
	await _cover_tw.finished
	if seq != _bed_seq:
		return
	busy = false
	if not sim.asleep:
		# Terminó de descansar mientras se tapaba (el aviso normal exige no estar ocupada).
		_wake("¡Buenos días! Qué bien he dormido")


func _until_lie(v: float) -> void:
	while human.lying and absf(_lie - v) > 0.001:
		await get_tree().process_frame


func _enter_sleep(instant: bool) -> void:
	if not instant:
		go_to_room("bedroom", _go_to_bed)
		return
	room = "bedroom"
	_set_house_active_room(room)
	_update_room_bar()
	sim.asleep = true
	mode = "sleep"
	hud.set_mode("sleep")
	_awake_set = human.current_set
	if bool(settings.get("pajamas", true)):
		human.wear_set("sleep")
	human.set_pose(Human.Pose.SLEEP)
	human.position = house.bed_approach()
	human.set_yaw(0.0)
	_lie_from = human.transform
	human.lying = true
	_lie = 2.0
	_lie_goal = 2.0
	_update_lying(0.0)
	_start_sleep_lights()
	_stop_sky_blend()
	house.set_cover(1.0)
	house.set_night(1.0)
	house.set_sleep_dim(1.0)
	cam.follow_x = House.room_x("bedroom")
	cam.set_shot("sleep", true)


## Despertar: secuencia inversa (destaparse con luz, sentarse, levantarse) sin saltos. Vale
## también a medio acostarse o taparse (p. ej. al volver a la app): parte de como esté.
func _wake(msg: String) -> void:
	if _waking:
		return
	_waking = true
	_bed_seq += 1
	if _cover_tw:
		_cover_tw.kill()
		_cover_tw = null
	busy = true
	sim.asleep = false
	fx.show_zzz(Vector3.ZERO, false)
	_end_sleep_lights()
	_stop_sky_blend()
	time_of_day = "day"
	_day_cycle_t = 180.0
	house.set_dusk(0.0)
	hud.set_weather(weather_kind())
	# La penumbra sube a la par que la manta: a medio tapar, ambas valen lo mismo.
	var covered := house.cover()
	var tw := create_tween()
	tw.tween_method(house.set_cover, covered, 0.0, 1.6).set_trans(Tween.TRANS_SINE)
	tw.parallel().tween_method(house.set_night, house.get_night(), 0.0, 2.0).set_trans(Tween.TRANS_SINE)
	tw.parallel().tween_method(house.set_sleep_dim, covered, 0.0, 1.8).set_trans(Tween.TRANS_SINE)
	if covered > 0.0:
		await tw.finished
	human.set_pose(Human.Pose.IDLE)
	if _lie > 1.0:
		_lie_goal = 1.0
		await _until_lie(1.0)
		await get_tree().create_timer(0.3).timeout
	_lie_goal = 0.0
	while human.lying:
		await get_tree().process_frame
	# Vuelve a lo que llevaba antes de acostarse (sea cual sea el conjunto).
	if _awake_set != human.current_set:
		fx.burst_sparkles(human.chest_global_position())
		human.wear_set(_awake_set)
	busy = false
	_waking = false
	_set_mode("main")
	hud.say(msg)
	walk_path(_pts(House.spot("bedroom")), 0.0, func() -> void: _react_with("arm_stretching"))


# --- Armario -------------------------------------------------------------------------------

## Se prueba la ropa siempre en la Sala: delante del personaje no hay nada (ni mampara, ni
## encimera, ni lluvia) y el cuarto queda libre alrededor. Al cerrar vuelve a donde estaba.
func open_wardrobe() -> void:
	if busy or mode == "wardrobe":
		return
	_wr_home = {"room": room, "pos": human.position}
	house.open_closet(room == "bedroom")
	_set_mode("wardrobe")
	human.set_pose(Human.Pose.IDLE)
	wr_set = human.current_set
	_wr_yaw = 0.0
	cam.set_zoom(1.0)
	_define_wardrobe_shots()
	_wr_move("living", House.spot("living"))
	hud.select_wardrobe_tab(hud.wardrobe_tab())
	if str(_wr_home["room"]) != "living":
		cam.set_shot(cam.shot, true)
	_refresh_wardrobe()
	_fit_wardrobe()


## Con el HUD ya colocado, ajusta los planos a la franja libre real.
func _fit_wardrobe() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	if mode == "wardrobe":
		_define_wardrobe_shots()


## Cambia de cuarto sin recorrer la casa: corte de cámara bajo un velo oscuro que se disipa.
func _wr_move(id: String, pos: Vector3) -> void:
	var cut := room != id
	room = id
	_set_house_active_room(room)
	human.position = pos
	human.set_yaw(0.0)
	_update_room_bar()
	if not cut:
		return
	cam.follow_x = House.room_x(id)
	if _wr_veil == null:
		var layer := CanvasLayer.new()
		layer.layer = 9  # entre la escena y el HUD
		add_child(layer)
		_wr_veil = ColorRect.new()
		_wr_veil.set_anchors_preset(Control.PRESET_FULL_RECT)
		_wr_veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
		layer.add_child(_wr_veil)
	_wr_veil.color = Color(0.03, 0.04, 0.06, 1.0)
	_wr_veil.visible = true
	var tw := create_tween()
	tw.tween_property(_wr_veil, "color:a", 0.0, 0.45).set_trans(Tween.TRANS_SINE)
	tw.tween_callback(_wr_veil.hide)


func close_wardrobe() -> void:
	human.set_yaw(0.0)
	house.open_closet(false)
	cam.set_zoom(1.0)
	# Se queda con el conjunto elegido (calle, bañador, pijama o ropa interior).
	styles[character_id] = human.style.duplicate(true)
	var home := str(_wr_home.get("room", room))
	var cut := home != room
	if not _wr_home.is_empty():
		_wr_move(home, _wr_home["pos"])
		_wr_home = {}
	_set_mode("main")
	_fit_camera()
	if cut:
		cam.set_shot(cam.shot, true)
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
		"style": human.style, "worn": Wardrobe.resolve(st), "worn_slot": worn_slot, "colors": st.get("colors", {}), "zoom": cam.zoom}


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
			cam.set_zoom(1.0)
			cam.set_shot(WR_SHOT.get(str(value), "wr_body"))
			_refresh_wardrobe()
			return
		"zoom":
			cam.set_zoom(cam.zoom + float(value))
			_refresh_wardrobe()
			return
		"set":
			wr_set = str(value)
			human.wear_set(wr_set)
			cam.set_shot("wr_body")  # cambia todo el conjunto: cuerpo entero
		"equip":
			var id := str(value)
			_edit_set(func(st: Dictionary) -> Dictionary: return Wardrobe.equip(st, id))
			cam.set_shot(WR_SHOT.get(str(Wardrobe.item(id).get("slot", "")), "wr_body"))
		"clear_slot":
			var slot := str(value)
			_edit_set(func(st: Dictionary) -> Dictionary:
				st[slot] = [] if slot == "accessories" else ""
				return st)
			cam.set_shot(WR_SHOT.get(slot, "wr_body"))
		"random":
			_surprise_outfit()
		"hair", "hair_color":
			style[kind] = str(value)
			human.apply_style(style, wr_set)
		"beard":
			style[kind] = int(value)
			human.apply_style(style, wr_set)
		"skin", "eyes", "gender", "base", "country_id":
			# Rasgos permanentes fijados en el inicio/hospital: el armario no los cambia.
			return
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


## «Sorpréndeme»: viste un conjunto aleatorio coherente del conjunto abierto en el armario.
func _surprise_outfit() -> void:
	_edit_set(func(st: Dictionary) -> Dictionary: return _random_set(st))
	cam.set_shot("wr_body")
	fx.burst_sparkles(human.chest_global_position())
	human.cheer()
	var full := str(human.current_set_state().get("full_body", ""))
	hud.say("¡Nuevo look: %s!" % Wardrobe.item(full)["name"] if full != "" else "¡Nuevo look!", 1.4)


## Conjunto aleatorio seguro: en Diario prioriza los trajes MakeHuman reales (3 de cada 4)
## y si no combina arriba + abajo; Baño y Dormir solo usan prendas de ese tipo.
func _random_set(prev: Dictionary) -> Dictionary:
	var g: String = human.gender
	var st: Dictionary = Wardrobe.default_set(wr_set, g)
	st["underwear"] = prev.get("underwear", st["underwear"])
	st["colors"] = prev.get("colors", {})
	var fulls: Array[String] = []
	for id: String in Wardrobe.for_slot("full_body", g):
		var it: Dictionary = Wardrobe.item(id)
		var fits: bool = str(it["kind"]) == "mh"
		if wr_set == "swim":
			fits = bool(it["swim"])
		elif wr_set == "sleep":
			fits = bool(it["sleep"])
		# Nunca repite el traje que ya lleva.
		if fits and id != str(prev.get("full_body", "")):
			fulls.append(id)
	if wr_set != "daily":
		if not fulls.is_empty():
			st["full_body"] = fulls.pick_random()
		return st
	if not fulls.is_empty() and randf() < 0.75:
		st["full_body"] = fulls.pick_random()
	else:
		var tops: Array[String] = []
		for id: String in Wardrobe.for_slot("top", g):
			if id not in ["f_tulle", "m_mesh"]:  # las transparentes solo si se eligen a mano
				tops.append(id)
		st["full_body"] = ""
		st["top"] = tops.pick_random()
		st["bottom"] = Wardrobe.for_slot("bottom", g).pick_random()
	st["footwear"] = Wardrobe.for_slot("footwear", g).pick_random()
	var acc: Array = []
	if randf() < 0.35:
		acc.append("glasses")
	if randf() < 0.3:
		acc.append("necklace")
	# El gorro no encaja sobre el afro.
	if randf() < 0.2 and str(human.style.get("hair", "")) != "afro01":
		acc.append("beanie")
	st["accessories"] = acc
	return st


# --- Entrada táctil ------------------------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if not loading_done or hud == null or human == null:
		return
	if mode == "origin" and intro_origin != null and is_instance_valid(intro_origin):
		if event is InputEventScreenTouch:
			var ot := event as InputEventScreenTouch
			if ot.pressed:
				intro_origin.tap_screen(ot.position)
		elif event is InputEventMouseButton:
			var mb := event as InputEventMouseButton
			if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
				intro_origin.tap_screen(mb.position)
		return
	if event is InputEventScreenTouch:
		var t := event as InputEventScreenTouch
		if not t.pressed:
			_finger_down = false
			if _edge_pending_dir != 0:
				_edge_pending_dir = 0
				_edge_pending_t = 0.0
				return
			if _nav_hold_source == "edge":
				_stop_edge_walk()
				return
			if mode in ["main", "food"] and _finger_t < 0.35:
				var swipe := t.position - _finger_start
				if swipe.length() > 90.0 and _is_on_character(_finger_start):
					shove(_finger_start, swipe)
			return
		if t.position.y > hud.bottom_ui_top() or hud.settings_panel.visible:
			return
		_finger = t.position
		_finger_down = true
		_finger_start = t.position
		_finger_t = 0.0
		tap(t.position)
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
		"eat":
			# Comer interactivo: si sostiene la comida esperando, inicia un nuevo bocado;
			# si está mordiendo/masticando, acelera y premia toques rítmicos.
			if human.can_take_bite():
				take_eat_bite()
				return
			var res := human.boost_bite()
			if res == "perfect":
				_eat_combo += 1
				sim.add("hunger", 0.06)
				sim.add("fun", 0.04)
				_flush = maxf(_flush, 0.16)
				fx.burst_sparkles(human.mouth_global_position())
				Sfx.play("chew", -2.0, randf_range(1.0, 1.18))
				hud.say("¡Bocado perfecto x%d!" % _eat_combo, 0.8)
			elif res == "chew":
				sim.add("hunger", 0.02)
				Sfx.play("chew", -3.0, randf_range(0.92, 1.12))
				hud.say("¡Ñam!", 0.6)
			if res == "perfect" or res == "chew":
				# Cada 2 toques rítmicos: +$1 con destellos en la boca.
				_eat_taps += 1
				if _eat_taps % 2 == 0:
					sim.coins += 1
					fx.burst_sparkles(human.mouth_global_position())
					Sfx.play("coin", -3.0)
					hud.say("¡Qué rico! +$1", 0.9)
			hud.update_state(sim)
		"gym":
			_do_gym_pulse()
		"wardrobe":
			# Nalgada en glúteo o pierna al tocar en el armario (sin icono/toast de "correcto" ni verde).
			var hit := body_hit(pos)
			if not hit.is_empty():
				var zone := String(hit["zone"])
				if zone == "leg":
					var side: String = String(hit.get("side", ""))
					if side == "":
						side = "l" if ((hit["point"] as Vector3).x - human.global_position.x) < 0.0 else "r"
					leg_slap_wardrobe(side, hit["point"])
				elif absf(_wr_yaw) > 1.7 or zone == "glute":
					spank_wardrobe(hit["point"])
		"dance":
			var d_orig: Vector3 = cam.project_ray_origin(pos)
			var d_dir: Vector3 = cam.project_ray_normal(pos)
			if house.has_method("speaker_hit") and bool(house.call("speaker_hit", d_orig, d_dir)):
				_start_dance()
		"main", "food":
			var ray_orig: Vector3 = cam.project_ray_origin(pos)
			var ray_dir: Vector3 = cam.project_ray_normal(pos)
			var on_char := not body_hit(pos).is_empty()
			if not busy and not on_char and house.has_method("light_switch_hit"):
				var sw_room: String = str(house.call("light_switch_hit", ray_orig, ray_dir))
				if sw_room != "":
					_cancel_manual_nav()
					toggle_room_light(sw_room)
					return
			if room == "living" and not busy and not on_char:
				if house.has_method("speaker_hit") and bool(house.call("speaker_hit", ray_orig, ray_dir)):
					_cancel_manual_nav()
					_start_dance()
					return
				if house.has_method("pc_hit") and bool(house.call("pc_hit", ray_orig, ray_dir)):
					_cancel_manual_nav()
					open_pc()
					return
				if house.has_method("tv_hit") and bool(house.call("tv_hit", ray_orig, ray_dir)):
					_cancel_manual_nav()
					open_tv()
					return
				var obj := house.living_hit(ray_orig, ray_dir)
				if obj == "speaker":
					_cancel_manual_nav()
					_start_dance()
					return
				elif obj == "pc":
					_cancel_manual_nav()
					open_pc()
					return
				elif obj == "tv":
					_cancel_manual_nav()
					open_tv()
					return
				if house.has_method("sofa_hit") and bool(house.call("sofa_hit", ray_orig, ray_dir)):
					_cancel_manual_nav()
					_start_sofa_rest()
					return
			if room == "bath" and not busy and not on_char:
				if house.has_method("mirror_hit") and bool(house.call("mirror_hit", ray_orig, ray_dir)):
					_cancel_manual_nav()
					_use_bath_mirror()
					return
			if room == "patio" and not busy and not on_char:
				if house.has_method("patio_ball_hit") and bool(house.call("patio_ball_hit", ray_orig, ray_dir)):
					_cancel_manual_nav()
					if sim.get_need("energy") < 0.12:
						hud.say("Estoy demasiado cansado para jugar")
					else:
						_start_play()
					return
				var pslot := house.planter_hit(ray_orig, ray_dir)
				if pslot >= 0:
					_cancel_manual_nav()
					var pstage := int(plants[pslot].get("stage", 0))
					var pop := "harvest" if pstage >= Catalog.PLANT_RIPE_STAGE else ("water" if pstage > 0 else "plant")
					on_plant_action(pslot, pop)
					return
			if mode == "main" and is_idle() and on_char:
				_pose_pending = true
				_pose_t = 0.0
				if human.is_posing():
					return
			if _tickle_cd <= 0.0 and is_idle() and on_char:
				tickle(pos)
				return
			if mode == "main" and room == "patio" and not busy and not on_char and pos.y >= hud.top_ui_bottom() and pos.y <= hud.bottom_ui_top():
				if is_gym_unlocked() and house.has_method("gym_hit") and bool(house.call("gym_hit", ray_orig, ray_dir)):
					_cancel_manual_nav()
					open_gym()
					return
				if house.has_method("stargaze_hit") and bool(house.call("stargaze_hit", ray_orig, ray_dir)):
					_cancel_manual_nav()
					open_stargaze()
					return
			if mode == "main" and not busy and pos.y >= hud.top_ui_bottom() and pos.y <= hud.bottom_ui_top():
				var vw: float = get_viewport().get_visible_rect().size.x
				if pos.x < vw * EDGE_LEFT_FRAC:
					_edge_pending_dir = -1
					_edge_pending_t = 0.0
					return
				elif pos.x > vw * EDGE_RIGHT_FRAC:
					_edge_pending_dir = 1
					_edge_pending_t = 0.0
					return
				if not on_char and is_idle() and _floor_touched(pos):
					_crawl_pending = true
					_crawl_t = 0.0


## Reacción dedicada de nalgada según hambre, sueño y ánimo (animación, impacto y humor).
func spank_wardrobe(point_global: Vector3) -> void:
	_spank_count += 1
	var side := "l" if (point_global.x - human.global_position.x) < 0.0 else "r"
	var mood_kind := "shy"
	if sim.get_need("hunger") < 0.35:
		mood_kind = "angry"
	elif sim.get_need("energy") < 0.35 or sim.get_need("sleep") < 0.35:
		mood_kind = "tired"
	elif sim.mood() > 0.3 and _spank_count % 2 == 1:
		mood_kind = "happy"
	human.push(point_global, Vector3(0.0, 0.72, -4.6))
	human.react_spank(side, point_global, mood_kind)
	fx.burst_impact(point_global, mood_kind == "angry", mood_kind)
	_flush = maxf(_flush, 0.65)
	Sfx.play("spank", -1.5, 0.88 if mood_kind == "angry" else randf_range(1.0, 1.14))
	match mood_kind:
		"angry":
			hud.say("¡Oye! Primero dame de comer 😤", 1.5)
		"tired":
			hud.say("¡Qué ladilla, tengo sueño!", 1.4)
		"happy":
			Sfx.giggle(human.gender)
			hud.say("¡Jajaja! ¡Travesura!", 1.3)
		_:
			Sfx.giggle(human.gender)
			hud.say("¡Ey! Qué pena… 😳", 1.3)


## Nalgada en la pierna/muslo: deja marca roja física en la pierna sin marcarla como "correcto".
func leg_slap_wardrobe(side: String, point_global: Vector3) -> void:
	human.push(point_global, Vector3(0.0, 0.25, -2.8))
	if human.has_method("react_leg_slap"):
		human.call("react_leg_slap", side, point_global)
	fx.burst_impact(point_global, false, "shy")
	_flush = maxf(_flush, 0.35)
	Sfx.play("spank", -2.5, randf_range(1.06, 1.18))
	hud.say("¡Ay, mi pierna!", 1.1)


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
	if zone in ["belly", "side", "leg"]:
		Sfx.giggle(human.gender)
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


## Punto del cuerpo bajo el dedo: el de sus colisionadores o, si el gesto empieza justo al lado,
## el del plano del personaje.
func _screen_to_body(pos: Vector2) -> Vector3:
	var body_point := body_hit(pos)
	if not body_point.is_empty():
		return body_point["point"]
	var origin := cam.project_ray_origin(pos)
	var dir := cam.project_ray_normal(pos)
	var hit: Variant = Plane(Vector3.BACK, human.global_position.z + 0.1).intersects_ray(origin, dir)
	return hit if hit != null else human.chest_global_position()


## Encuadra todos los planos con la franja libre nominal del HUD: no depende del modo, de los
## paneles abiertos ni de si las barras ya están colocadas, así que la distancia es siempre la
## misma en los cinco cuartos y al volver de cualquier acción.
func _fit_camera() -> void:
	if mode == "wardrobe":
		# El panel del armario se mide ya colocado.
		await get_tree().process_frame
		if mode == "wardrobe":
			_define_wardrobe_shots()
		return
	if hud == null or hud.overlay_canvas():
		return  # sin barras visibles (hospital, PC, TV…); se encuadra al salir
	var h := get_viewport().get_visible_rect().size.y
	if h <= 1.0:
		return
	var zone := hud.free_zone("main") / h
	var top_frac := clampf(zone.x + 0.01, 0.05, 0.35)
	var bottom_frac := clampf(zone.y - 0.005, top_frac + 0.3, 0.96)
	var head_top := _stand_head_y + 0.16
	cam.fit_full(top_frac, bottom_frac, head_top)
	for shot_name: String in CameraRig.ACTION_KEEP:
		var az := hud.free_zone(str(CameraRig.ACTION_KEEP[shot_name]["mode"])) / h
		cam.fit_action(shot_name, az.x + 0.01, az.y - 0.005, head_top)
	print("PULSE_DEBUG fit_full top=%.3f bottom=%.3f head_top=%.2f pos=%s" % [top_frac, bottom_frac, head_top, cam.shots["full"]["pos"]])


func _is_on_character(pos: Vector2) -> bool:
	if not body_hit(pos).is_empty():
		return true
	var head := cam.unproject_position(human.head_global_position())
	var feet := cam.unproject_position(human.global_position)
	var half_w := absf(feet.y - head.y) * 0.16
	return absf(pos.x - head.x) < half_w and pos.y > head.y - half_w * 0.6 and pos.y < feet.y


# --- Precalentado de shaders, luces por cuarto y decoración -------------------------

func _default_room_lights() -> Dictionary:
	var out: Dictionary = {}
	for rid: String in House.ROOMS:
		out[rid] = true
	return out


func _sync_house_decor_and_lights() -> void:
	if house == null:
		return
	if house.has_method("set_placed_decor"):
		house.call("set_placed_decor", placed_decor)
	if house.has_method("set_room_lights_state"):
		house.call("set_room_lights_state", room_lights)
	if house.has_method("set_cloud_detail"):
		house.call("set_cloud_detail", float(Graphics.q().get("cloud_detail", 1.0)))


func _set_house_active_room(id: String) -> void:
	if house != null and house.has_method("set_active_room"):
		house.call("set_active_room", id)


## Compila shaders y materiales de los 5 cuartos tras la pantalla de carga opaca
## para evitar tirones al cambiar de habitación por primera vez en Alto.
func _prewarm_shaders() -> void:
	if DisplayServer.get_name() == "headless" or house == null or cam == null:
		return
	var prev_room: String = room
	var prev_follow_x: float = cam.follow_x
	var prev_shot: String = cam.shot
	var rooms: Array[String] = ["bath", "bedroom", "living", "kitchen", "patio"]
	for i in rooms.size():
		var rid: String = rooms[i]
		var rx: float = House.room_x(rid)
		room = rid
		_set_house_active_room(rid)
		if cam.has_method("set_follow_x"):
			cam.call("set_follow_x", rx)
		cam.follow_x = rx
		cam.set_shot("full", true)
		house.follow(rx)
		if loading and is_instance_valid(loading):
			var frac: float = lerpf(0.84, 0.94, float(i + 1) / float(rooms.size()))
			loading.set_progress(frac, "Preparando %s…" % str(House.ROOM_NAMES.get(rid, rid)))
		await get_tree().process_frame
	room = prev_room
	_set_house_active_room(prev_room)
	if cam.has_method("set_follow_x"):
		cam.call("set_follow_x", prev_follow_x)
	cam.follow_x = prev_follow_x
	cam.set_shot(prev_shot, true)
	house.follow(prev_follow_x)


## Alterna la luz de un cuarto concreto, la aplica en la casa y guarda la partida.
func toggle_room_light(room_id: String) -> bool:
	if room_id == "" or not room_lights.has(room_id):
		return false
	var on: bool = not bool(room_lights.get(room_id, true))
	room_lights[room_id] = on
	if room_id == "bedroom" and _bedroom_sleep_saved and mode == "sleep":
		_bedroom_light_before_sleep = on
	if house != null and house.has_method("set_room_lights_state"):
		house.call("set_room_lights_state", room_lights)
	Sfx.play("slot_tick", -5.0, 1.15 if on else 0.95)
	if hud:
		hud.say("Luz encendida" if on else "Luz apagada", 1.2)
	save()
	return on


## Al dormir apaga únicamente la luz del dormitorio y recuerda su estado previo.
func _start_sleep_lights() -> void:
	if not _bedroom_sleep_saved:
		_bedroom_light_before_sleep = bool(room_lights.get("bedroom", true))
		_bedroom_sleep_saved = true
	room_lights["bedroom"] = false
	if house != null and house.has_method("set_room_lights_state"):
		house.call("set_room_lights_state", room_lights)


## Al despertar restaura únicamente el estado previo de la luz del dormitorio.
func _end_sleep_lights() -> void:
	if _bedroom_sleep_saved:
		room_lights["bedroom"] = _bedroom_light_before_sleep
		_bedroom_sleep_saved = false
	if house != null and house.has_method("set_room_lights_state"):
		house.call("set_room_lights_state", room_lights)


func _decor_info(decor_id: String) -> Dictionary:
	if decor_id == "":
		return {}
	if _script_has_method(Catalog, "decor_by_id"):
		var res: Variant = (Catalog as GDScript).call("decor_by_id", decor_id)
		if res is Dictionary:
			return res as Dictionary
	return {}


## Compra un adorno del catálogo (si existe), lo coloca automáticamente y guarda.
func buy_decor(decor_id: String) -> bool:
	if decor_id == "" or decor_id in owned_decor:
		return false
	var item: Dictionary = _decor_info(decor_id)
	if item.is_empty():
		return false
	var base_price: int = int(item.get("price", 0))
	var cost: int = CountriesConfig.scaled_price(sim.country_id, base_price) if base_price > 0 else 0
	if sim.coins < cost:
		Sfx.play("click_soft", -3.0, 0.7)
		if hud:
			hud.say("Faltan monedas (necesitas $%d)" % cost, 1.4)
		return false
	sim.coins -= cost
	owned_decor.append(decor_id)
	if decor_id not in placed_decor:
		placed_decor.append(decor_id)
	if house != null and house.has_method("set_placed_decor"):
		house.call("set_placed_decor", placed_decor)
	sim.add("fun", 0.04)
	Sfx.play("coin", -2.0)
	if hud:
		hud.say("¡%s comprado y colocado!" % str(item.get("name", "Adorno")), 1.6)
	_sync_wallets()
	if not _complete_milestone("place_decor"):
		save()
	return true


## Alterna si un adorno comprado está colocado en casa. Devuelve true si quedó colocado.
func toggle_decor_placed(decor_id: String) -> bool:
	if decor_id == "" or decor_id not in owned_decor:
		return false
	var item: Dictionary = _decor_info(decor_id)
	var dname: String = str(item.get("name", "Adorno"))
	var now_placed := false
	if decor_id in placed_decor:
		placed_decor.erase(decor_id)
	else:
		placed_decor.append(decor_id)
		now_placed = true
	if house != null and house.has_method("set_placed_decor"):
		house.call("set_placed_decor", placed_decor)
	Sfx.play("click_soft", -2.0)
	if hud:
		hud.say("%s colocado" % dname if now_placed else "%s guardado" % dname, 1.2)
	_sync_wallets()
	if not (now_placed and _complete_milestone("place_decor")):
		save()
	return now_placed


func _on_pc_decor_action(op: String, decor_id: String) -> void:
	if not CountriesConfig.app_enabled(sim.country_id, "shop"):
		return
	if op == "buy":
		buy_decor(decor_id)
	elif op == "toggle":
		toggle_decor_placed(decor_id)
	if hud != null and hud.pc_overlay != null:
		hud.pc_overlay.update_wallet(sim.coins, owned_items)
		if hud.pc_overlay.has_method("set_decor_state"):
			hud.pc_overlay.call("set_decor_state", owned_decor, placed_decor)
