class_name Autotest
extends Node
## Recorre todas las acciones del juego y guarda capturas e informe para CI.
## Se activa con `-- --autotest [--out=DIR] [--label=X] [--character=lia]` en escritorio
## o con el archivo user://autotest.json en Android (lo crea el script del emulador).

const CONFIG_FILE := "user://autotest.json"
const TIMEOUT := 300.0

var main  # main.gd (sin tipo para evitar dependencia cíclica)
var cfg := {}
var out_dir := ""
var _fps: Array[float] = []
var _shots: Array[String] = []
var _blank_shots: Array[String] = []
var _t := 0.0
var _sample_t := 0.0
var _errors: Array[String] = []
var _metrics := {}
var _outfits: Array[Dictionary] = []
var _clip_phase := ""
var _clip := {}  # fase -> penetración máxima brazo/torso (m)
var _last_delta := 0.0
var _jump := {}  # fase -> mayor salto del pecho entre dos fotogramas (m): sin teletransportes
var _last_chest := Vector3.INF
const JUMP_MAX := 0.1
const JUMP_SPEED := 3.0
const ARM_CLIP_MAX := 0.012
## Distancia máxima (m) entre el punto de bocado de la comida y la boca al morder.
const EAT_GAP_MAX := 0.06
const TOUCH_ZONES := ["head", "face", "shoulders", "chest", "belly", "arm", "leg"]


static func read_config() -> Dictionary:
	var cfg := {}
	var enabled := false
	for arg in OS.get_cmdline_user_args():
		if arg == "--autotest":
			enabled = true
		elif arg.begins_with("--") and "=" in arg:
			var kv := arg.substr(2).split("=", true, 1)
			cfg[kv[0]] = kv[1]
	if FileAccess.file_exists(CONFIG_FILE):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(CONFIG_FILE))
		if parsed is Dictionary:
			cfg.merge(parsed, true)
			enabled = true
	if not enabled:
		return {}
	cfg["enabled"] = true
	return cfg


func _ready() -> void:
	var label := str(cfg.get("label", "default"))
	out_dir = str(cfg.get("out", "user://autotest/" + label))
	DirAccess.make_dir_recursive_absolute(out_dir)
	print("PULSE_AUTOTEST_START out=%s size=%s" % [ProjectSettings.globalize_path(out_dir), get_viewport().get_visible_rect().size])
	_run()


func _process(delta: float) -> void:
	# --lag_ms=N: simula un render lento (como el de la CI con GPU por software).
	if cfg.has("lag_ms"):
		OS.delay_msec(int(cfg["lag_ms"]))
	_t += delta
	_sample_t += delta
	if _sample_t >= 0.5:
		_sample_t = 0.0
		_fps.append(Engine.get_frames_per_second())
	if _clip_phase != "" and main and main.human:
		_clip[_clip_phase] = maxf(float(_clip.get(_clip_phase, 0.0)), float(main.human.arm_clip))
	if _clip_phase in ["intro", "sleep"] and main and main.human:
		var c: Vector3 = main.human.chest_global_position()
		if _last_chest != Vector3.INF:
			# Lo que excede de un desplazamiento plausible (3 m/s) en ese fotograma: un tirón
			# del render (captura, GPU por software) no cuenta como teletransporte. Según el
			# orden de proceso, el movimiento medido puede ser el del fotograma anterior: se
			# usa el mayor de los dos deltas (un fotograma largo seguido de uno corto no es un salto).
			var excess := c.distance_to(_last_chest) - JUMP_SPEED * maxf(delta, _last_delta)
			if excess > float(_jump.get(_clip_phase, 0.0)):
				_jump[_clip_phase] = excess
				# Dónde ocurrió (paso de la bienvenida, fotograma), para depurarlo en la CI.
				_metrics["jump_at_" + _clip_phase] = {"step": main.intro_step, "anim": main.human.debug_state() if main.human.has_method("debug_state") else "",
					"delta": snappedf(delta, 0.0001), "from": str(_last_chest), "to": str(c), "t": snappedf(_t, 0.01)}
		_last_chest = c
	else:
		_last_chest = Vector3.INF
	_last_delta = delta
	if _t > float(cfg.get("timeout", TIMEOUT)):
		_finish(false, "tiempo agotado")


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _shot(shot_name: String) -> void:
	if DisplayServer.get_name() == "headless":
		# Sin render (prueba local de la lógica): no hay imagen que capturar.
		await get_tree().process_frame
		_shots.append(shot_name)
		print("PULSE_SHOT %s headless" % shot_name)
		return
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var path := out_dir.path_join(shot_name + ".png")
	var err := img.save_png(path)
	_shots.append(shot_name)
	var blank := _is_blank(img)
	if blank:
		_blank_shots.append(shot_name)
	print("PULSE_SHOT %s %s%s" % [shot_name, error_string(err), " BLANK" if blank else ""])


## Una captura es "en blanco" si casi no hay variación de luminancia: el render falló.
static func _is_blank(img: Image) -> bool:
	var w := img.get_width()
	var h := img.get_height()
	if w == 0 or h == 0:
		return true
	var lo := 1.0
	var hi := 0.0
	for gy in 24:
		for gx in 16:
			var l := img.get_pixel(int((gx + 0.5) * w / 16.0), int((gy + 0.5) * h / 24.0)).get_luminance()
			lo = minf(lo, l)
			hi = maxf(hi, l)
	return hi - lo < 0.04


func _run() -> void:
	var sim: Biosim = main.sim
	sim.needs = {"hunger": 0.38, "sleep": 0.72, "energy": 0.72, "hygiene": 0.3, "fun": 0.55}
	sim.coins = 60
	if str(cfg.get("only", "")) == "landscape":
		await _landscape_tour()
		_finish(_errors.is_empty(), "; ".join(_errors))
		return
	await _intro()
	main._place_in("living")
	await _wait(3.0)
	_check_outfit("inicio")
	_check_feet("inicio")
	# v0.11.0: la partida arranca con el traje MakeHuman texturizado (no camiseta + vaqueros planos).
	var start_outfit := str(main.human.current_set_state().get("full_body", ""))
	_metrics["start_outfit"] = start_outfit
	if main.human.current_set == "daily" and start_outfit != str(main.human.gender) + "_mh_casual1":
		_fail("el conjunto diario inicial no es el traje MakeHuman (full_body=%s)" % start_outfit)
	await _shot("01_sala")
	await _check_hud_and_weather()
	await _check_quests()
	await _check_nav_bar_v016()
	await _check_landscape()
	await _check_edge_walk()
	await _check_direct_3d_hits()
	await _check_v017()
	main._place_in("living")
	await _wait(0.6)

	# Toques por zona: cada región del cuerpo responde distinto y los brazos nunca
	# atraviesan el torso.
	_clip_phase = "touch"
	var zones := {}
	for z: String in TOUCH_ZONES:
		var sp: Vector2 = main.cam.unproject_position(main.human.zone_probe(z, "r"))
		var hit: Dictionary = main.body_hit(sp)
		zones[z] = str(hit.get("zone", ""))
		main._tickle_cd = 0.0
		main.tickle(sp)
		await _wait(0.55)
		if z in ["face", "belly", "arm", "leg"]:
			await _shot("02_toque_%s" % z)
		await _wait(1.1)
	_clip_phase = ""
	_metrics["touch_zones"] = zones
	var wrong: Array[String] = []
	for z: String in zones:
		if zones[z] != z:
			wrong.append("%s→%s" % [z, zones[z]])
	if not wrong.is_empty():
		_fail("zonas táctiles mal detectadas: " + ", ".join(wrong))
	_check_clip("touch")

	# Pelota en el patio: nunca en A-pose mientras juega.
	main.do_action("play")
	await _until(func() -> bool: return main.mode == "play", 15.0)
	if main.room != "patio":
		_fail("la pelota no se juega en el patio (%s)" % main.room)
	await _wait(0.8)
	var ball: BallGame = main.ball
	var min_arm := 999.0
	for i in 6:
		ball.kick(randf_range(-0.6, 0.6))
		for k in 5:
			await _wait(0.1)
			min_arm = minf(min_arm, main.human.a_pose_angle())
	_metrics["play_min_arm_deg"] = min_arm
	if min_arm < 12.0:
		_fail("A-pose al jugar (%.1f°)" % min_arm)
	# La pelota en el aire, dentro del plano: el toque real (coordenada global) debe acertar.
	ball.start()
	await _wait(0.2)
	var b_screen: Vector2 = main.cam.unproject_position(ball.global_position + ball.pos)
	if not ball.try_tap(b_screen, main.cam):
		_fail("try_tap no acierta al tocar la pelota en el patio")
	elif ball.combo < 1:
		_fail("un toque centrado en la pelota no suma combo (%d)" % ball.combo)
	_metrics["ball_best"] = ball.best_score
	await _wait(0.2)
	await _shot("03_pelota")
	main.do_action("done")
	await _wait(1.2)

	# Patio: plantas, lluvia exterior, ropa/piel mojadas y charcos al entrar.
	await _check_patio_and_living()
	# Cocina: la comida 3D se ve en el plato y en la mano.
	main.do_action("eat")
	await _wait(0.6)
	await _shot("04_bandeja")
	main.eat("pizza")
	_clip_phase = "eat"
	await _until(func() -> bool: return main.mode == "eat", 12.0)
	await _wait(1.0)
	_metrics["food_on_plate"] = main.food != null and main.food.is_visible_food()
	await _shot("05_cocina_plato")
	await _until(func() -> bool: return main.food != null and main.food.get_parent() != main, 4.0)
	await _wait(0.9)
	var in_hand: bool = main.food != null and main.food.is_visible_food() and main.food.get_parent() != main
	_metrics["food_in_hand"] = in_hand
	if not in_hand:
		_fail("la comida no se ve en la mano")
	await _shot("06_comiendo")
	# Bocados interactivos: el personaje espera sosteniendo la comida; cada toque de
	# "Comer bocado" ejecuta una animación real hasta terminar el plato.
	var gap := INF
	var bend := 0.0
	var t_eat := 0.0
	var bites_triggered := 0
	var waited_hold := false
	while main.mode != "main" and t_eat < 15.0:
		if main.human.eat_stage() == "hold":
			waited_hold = true
			main.do_action("eat_bite")
			if main.human.eat_stage() == "lift":
				bites_triggered += 1
		if main.human.eat_stage() == "bite":
			gap = minf(gap, main.human.bite_gap())
		bend = maxf(bend, main.human.wrist_bend())
		await get_tree().process_frame
		t_eat += get_process_delta_time()
	_metrics["eat_bite_gap_mm"] = gap * 1000.0 if gap < INF else -1.0
	_metrics["eat_wrist_deg"] = bend
	_metrics["eat_waited_hold"] = waited_hold
	_metrics["eat_bites_triggered"] = bites_triggered
	if not waited_hold:
		_fail("la comida no esperó al jugador en fase hold")
	if bites_triggered < 1:
		_fail("do_action(eat_bite) no inició ningún bocado")
	if gap == INF:
		_fail("no se vio ningún bocado")
	elif gap > EAT_GAP_MAX:
		_fail("la comida no llega a la boca (%.0f mm)" % (gap * 1000.0))
	if bend > rad_to_deg(Human.WRIST_MAX) + 1.0:
		_fail("la muñeca se dobla demasiado al comer (%.0f°)" % bend)
	if main.sim.total_meals < 1 or main.sim.calories_in <= 0.0:
		_fail("no se registraron comidas/calorías al comer (meals=%d cal=%.1f)" % [main.sim.total_meals, main.sim.calories_in])
	_clip_phase = ""
	_check_clip("eat")
	await _wait(0.6)
	await _shot("07_cocina")

	# Dormitorio y armario.
	await _go("bedroom")
	await _shot("08_dormitorio")
	main.open_wardrobe()
	await _wait(0.4)
	main.hud.select_wardrobe_tab("top")
	await _wait(1.2)
	await _check_wardrobe_view("arriba", false)
	await _shot("09_armario_arriba")
	var g: String = main.human.gender
	var start_full := str(main.human.current_set_state().get("full_body", ""))
	var tops := Wardrobe.for_slot("top", g)
	if tops.size() > 1:
		main._on_wardrobe("equip", tops[1])
	main.hud.select_wardrobe_tab("bottom")
	var bottoms := Wardrobe.for_slot("bottom", g)
	if bottoms.size() > 1:
		main._on_wardrobe("equip", bottoms[1])
	main._on_wardrobe("color_a:" + str(tops[1] if tops.size() > 1 else ""), "c0396b")
	_check_outfit("armario")
	await _wait(1.0)
	await _shot("09b_armario_abajo")
	# Pestaña de color: cuerpo entero con todo el conjunto a la vista.
	main.hud.select_wardrobe_tab("colors")
	await _wait(1.2)
	await _check_wardrobe_view("cuerpo", true)
	await _shot("10_armario_cuerpo")
	main.hud.select_wardrobe_tab("full_body")
	var fulls := Wardrobe.for_slot("full_body", g)
	for id in fulls:
		main._on_wardrobe("equip", id)
		_check_outfit("full:" + id)
		await _wait(0.05)
	# Camisón (pijama en masculino): la falda satinada debe caer suelta, no como tubo.
	var gown := "f_nightgown" if g == "f" else "m_pajama"
	if gown in fulls:
		# El bucle anterior puede dejar ya puesto el camisón (último de la lista): equipar
		# otra vez lo QUITARÍA (toggle de Wardrobe.equip). Solo se equipa si no lo lleva.
		var cur_full := str(main.human.current_set_state().get("full_body", ""))
		if cur_full != gown:
			main._on_wardrobe("equip", gown)
		var now_full := str(main.human.current_set_state().get("full_body", ""))
		_metrics["camison_full_body"] = now_full
		if now_full != gown:
			_fail("el camisón no queda puesto para 10c (full_body=%s, esperado %s)" % [now_full, gown])
		_check_outfit("camison:" + gown)
	await _wait(1.0)
	await _check_wardrobe_view("camison", true)
	await _shot("10c_armario_camison")
	# Zoom: acerca, se acota y vuelve a 1 al cambiar de pestaña.
	var far: float = main.cam.global_position.distance_to(main.human.chest_global_position())
	for i in 20:
		main._on_wardrobe("zoom", 0.2)
	await _wait(0.6)
	await _until(func() -> bool: return main.cam.settled(), 6.0)
	var near: float = main.cam.global_position.distance_to(main.human.chest_global_position())
	_metrics["wardrobe_zoom"] = {"zoom": main.cam.zoom, "far": snappedf(far, 0.01), "near": snappedf(near, 0.01)}
	if not is_equal_approx(main.cam.zoom, CameraRig.ZOOM_MAX) or near > far * 0.75:
		_fail("el zoom del armario no acerca la cámara (%.2f -> %.2f)" % [far, near])
	# Vuelve a la ropa de calle del conjunto para los pasos siguientes.
	main._on_wardrobe("clear_slot", "full_body")
	if tops.size() > 0:
		main._on_wardrobe("equip", tops[0])
	if bottoms.size() > 0:
		main._on_wardrobe("equip", bottoms[0])
	# Medias y calzado: slots distintos, se llevan a la vez y no asoma nada.
	main.hud.select_wardrobe_tab("socks")
	var socks := Wardrobe.for_slot("socks", g)
	var shoes := Wardrobe.for_slot("footwear", g)
	for so: String in socks:
		main._on_wardrobe("equip", so)
		for sh: String in shoes:
			main._on_wardrobe("equip", sh)
			_check_outfit("pies:%s+%s" % [so, sh])
			_check_feet("%s+%s" % [so, sh])
			await _wait(0.05)
	if not socks.is_empty() and not shoes.is_empty():
		main._on_wardrobe("equip", socks[0])
		main._on_wardrobe("equip", shoes[0])
	# Restaura el traje completo inicial (MakeHuman) para dormir/baño/capturas siguientes.
	if start_full != "" and str(main.human.current_set_state().get("full_body", "")) != start_full:
		main._on_wardrobe("equip", start_full)
		_check_outfit("restaurado:" + start_full)
	main.hud.select_wardrobe_tab("footwear")
	await _wait(1.0)
	await _shot("10b_armario_pies")
	main.hud.select_wardrobe_tab("hair")
	for locked_k: String in WardrobePanel.LOCKED:
		if main.hud.wardrobe_panel.offered.has(locked_k):
			_fail("el armario ofrece un rasgo permanente: %s" % locked_k)
	var hair_tris := {}
	var styles: Array = Wardrobe.HAIR[g]
	for i in styles.size():
		main._on_wardrobe("hair", styles[i])
		hair_tris[styles[i]] = main.human.hair_triangles(styles[i])
		if i == 1 or i == styles.size() - 1:
			await _wait(0.9)
			await _shot("11_pelo_%s" % styles[i])
	_metrics["hair_tris"] = hair_tris
	for h: String in hair_tris:
		if int(hair_tris[h]) >= 3000:
			_fail("peinado %s con %d triángulos" % [h, hair_tris[h]])
	main._on_wardrobe("hair", styles[0])
	main._on_wardrobe("hair_color", "b5432d")
	main.hud.select_wardrobe_tab("hair")
	await _wait(1.0)
	await _shot("12_armario_cara")
	main.hud.select_wardrobe_tab("full_body")
	for k in 30:
		main.rotate_wardrobe(9.0)
		await _wait(0.03)
	await _wait(0.8)
	await _check_wardrobe_view("giro", true)
	await _shot("13_armario_giro")
	# Nalgada en el armario (de espaldas): pose de reacción + anillo de impacto.
	var spanks0: int = main._spank_count
	main.spank_wardrobe(main.human.zone_probe("glute", "r"))
	await _wait(0.16)
	await _shot("13b_armario_nalgada")
	if main._spank_count != spanks0 + 1 or main.human.react_zone == "":
		_fail("la nalgada del armario no reacciona")
	# Deja terminar la reacción antes de seguir (dormir, ducha…).
	await _wait(1.4)
	main._on_wardrobe("hair_color", "natural")
	# «Sorpréndeme»: siempre un conjunto válido; después se restaura el estilo exacto.
	var style0: Dictionary = main.human.style.duplicate(true)
	for i in 6:
		main._on_wardrobe("random", null)
		_check_outfit("sorpresa:%d" % i)
		await _wait(0.05)
	main.human.apply_style(style0, main.wr_set)
	main.styles[main.character_id] = style0.duplicate(true)
	main._refresh_wardrobe()
	# El armario no obliga a vestirse de calle: se puede salir en bañador.
	main._on_wardrobe("set", "swim")
	main._on_wardrobe("close", null)
	await _wait(0.6)
	_metrics["wardrobe_close_set"] = main.human.current_set
	if main.human.current_set != "swim":
		_fail("al cerrar el armario cambia el conjunto elegido (%s)" % main.human.current_set)
	if main.room != "bedroom" or House.room_at(main.human.position.x) != "bedroom":
		_fail("al cerrar el armario no vuelve a su cuarto (%s)" % main.room)
	# Desde el baño (mampara) y la cocina (encimera) nada puede tapar la ropa.
	for rid: String in ["bath", "kitchen"]:
		main._place_in(rid)
		main.open_wardrobe()
		await _wait(1.2)
		await _check_wardrobe_view("desde " + rid, true)
		if rid == "bath":
			await _shot("13c_armario_desde_bano")
		main._on_wardrobe("close", null)
		await _wait(0.3)
		if main.room != rid or House.room_at(main.human.position.x) != rid:
			_fail("al cerrar el armario no vuelve a %s (%s)" % [rid, main.room])
	main._place_in("bedroom")
	await _go("living")
	await _go("bedroom")
	if main.human.current_set != "swim":
		_fail("no deja pasear en bañador (%s)" % main.human.current_set)
	main.open_wardrobe()
	await _wait(0.3)
	main._on_wardrobe("set", "daily")
	main._on_wardrobe("close", null)
	await _wait(1.0)

	# Dormir: camina a la cama, se gira, se sienta en el borde, se recuesta y se tapa.
	sim.needs["energy"] = 0.3
	main.bed_clip = 0.0
	main.do_action("sleep")
	await _until(func() -> bool: return main.human.lying, 15.0)
	_clip_phase = "sleep"
	await _until(func() -> bool: return main._lie >= 0.999, 6.0)
	await _wait(0.2)
	await _shot("14a_sentada_cama")
	_check_on_screen("14a_sentada_cama")
	await _until(func() -> bool: return main._lie > 1.5, 6.0)
	await _shot("14b_recostandose")
	await _until(func() -> bool: return main.mode == "sleep" and not main.busy, 15.0)
	await _wait(0.8)
	_check_outfit("pijama")
	_metrics["cover"] = main.house.cover()
	_metrics["sleep_set"] = main.human.current_set
	_metrics["lying"] = main.human.lying
	if not main.human.lying or main.house.cover() < 0.9:
		_fail("no se acuesta ni se tapa")
	await _shot("14_dormir")
	main.do_action("done")
	await _until(func() -> bool: return main._lie < 1.0 and main._lie > 0.4, 10.0)
	await _shot("14c_levantandose")
	_check_on_screen("14c_levantandose")
	await _until(func() -> bool: return main.mode == "main", 10.0)
	_clip_phase = ""
	_check_jump("sleep")
	_metrics["bed_clip"] = main.bed_clip
	if main.bed_clip > 0.03:
		_fail("al acostarse atraviesa el colchón o el suelo (%.3f m)" % main.bed_clip)
	await _wait(1.2)
	await _shot("15_despierto")
	await _until(func() -> bool: return main.is_idle(), 10.0)
	_metrics["awake_set"] = main.human.current_set
	# Al despertar vuelve a lo que llevaba antes de acostarse.
	if main.human.current_set != "daily":
		_fail("al despertar no recupera su ropa (%s)" % main.human.current_set)

	# Baño: bañador, agua, espuma con el dedo, aclarado y secado.
	main.do_action("bath")
	await _until(func() -> bool: return main.bath_step == "wet", 15.0)
	await _wait(0.8)
	_check_outfit("bañador")
	_metrics["swim_set"] = main.human.current_set
	if main.human.current_set != "swim":
		_fail("no lleva bañador en la ducha")
	await _shot("16_ducha_agua")
	await _until(func() -> bool: return main.bath_step == "soap", 5.0)
	var center: Vector2 = main.cam.unproject_position(main.human.chest_global_position())
	for i in 40:
		var p := center + Vector2(sin(i * 0.7) * 90.0, cos(i * 0.45) * 160.0)
		main.scrub(p, 30.0)
		await _wait(0.03)
	_metrics["foam"] = main.human.foam_total()
	if main.human.foam_total() < 1.0:
		_fail("no se pinta espuma")
	await _shot("17_espuma")
	await _bath_zones()
	main.do_action("done")
	await _wait(0.9)
	await _shot("18_aclarado")
	await _until(func() -> bool: return main.bath_step == "dry", 6.0)
	await _wait(0.6)
	# Secarse es una actividad: la toalla sigue al dedo y seca solo por donde pasa.
	var tc: Vector2 = main.cam.unproject_position(main.human.chest_global_position())
	for i in 14:
		main.scrub(tc + Vector2(-70.0 + 10.0 * i, -40.0 + 9.0 * (i % 5)), 20.0)
		await _wait(0.03)
	await _shot("19_secado")
	_metrics["towel_part"] = snappedf(main.human.towel_progress(), 0.01)
	if main.human.towel_progress() <= 0.0 or main.human.wetness < 0.8 or main.bath_step != "dry":
		_fail("frotar con la toalla no seca por zonas (%s)" % str(_metrics["towel_part"]))
	var tvp: Vector2 = get_viewport().get_visible_rect().size
	for pass_i in 6:
		for gy in 24:
			for gx in 7:
				if main.bath_step == "dry":
					main.scrub(Vector2(tvp.x * (0.2 + 0.1 * gx), tvp.y * (0.14 + 0.03 * gy)), 20.0)
			await get_tree().process_frame
	_metrics["towel_full"] = snappedf(main.human.towel_progress(), 0.01)
	await _until(func() -> bool: return main.mode == "main", 4.0)
	if main.mode != "main" or main.human.wetness > 0.2:
		_fail("pasar la toalla por todo el cuerpo no termina de secar (%s)" % str(_metrics["towel_full"]))
	await _wait(1.5)
	# Sale de la ducha con el bañador puesto: nada le obliga a vestirse.
	_metrics["after_bath_set"] = main.human.current_set
	if main.human.current_set != "swim":
		_fail("al salir del baño le cambian la ropa (%s)" % main.human.current_set)
	await _shot("20_baño")

	# Ajuste «Ducha: con tu ropa»: entra y sale con el conjunto que llevaba.
	main._on_setting("bath_swimsuit", false)
	main.human.wear_set("daily")
	await _until(func() -> bool: return main.is_idle(), 10.0)
	main.do_action("bath")
	await _until(func() -> bool: return main.bath_step == "soap", 15.0)
	_metrics["bath_own_clothes"] = main.human.current_set
	if main.bath_step != "soap" or main.human.current_set != "daily":
		_fail("con el ajuste de ducharse vestido le cambian la ropa (%s)" % main.human.current_set)
	await _shot("20b_ducha_vestido")
	for step: String in ["rinse", "dry"]:
		main.do_action("done")
		await _until(func() -> bool: return main.bath_step == step, 6.0)
	main.do_action("done")
	await _until(func() -> bool: return main.mode == "main", 6.0)
	if main.human.wetness < 0.7:
		_fail("sin toalla no sale mojada (%.2f)" % main.human.wetness)
	for mh_name: String in main.human.outfit._visible_mh():
		var mh_mat := (main.human.outfit.mh_meshes[mh_name] as MeshInstance3D).get_surface_override_material(0) as StandardMaterial3D
		if mh_mat != null and mh_mat.has_meta("dry_color") and mh_mat.albedo_color.v >= (mh_mat.get_meta("dry_color") as Color).v - 0.1:
			_fail("la ropa con textura no se ve mojada (%s)" % mh_name)
	await _wait(0.8)
	await _shot("20c_sale_mojada")
	await _until(func() -> bool: return main.is_idle(), 10.0)
	if main.human.current_set != "daily":
		_fail("tras ducharse vestido no conserva su ropa (%s)" % main.human.current_set)
	main._on_setting("bath_swimsuit", true)
	main.human.wear_set("swim")
	main.human.set_wetness(0.0)

	await _check_secondary("alto")
	await _check_sound()

	# Perfiles gráficos extremos.
	main._on_setting("preset", Graphics.ULTRA_LOW)
	await _go("living")
	await _wait(1.0)
	# Coste por fotograma en Ultra bajo (CPU: lógica + física + animación). En móvil
	# gama baja el presupuesto de 30 FPS son 33 ms; aquí exigimos la mitad para dejar
	# margen a la GPU. Los FPS del render por software se registran aparte.
	await _wait(1.0)
	var cpu: Array[float] = []
	var anim: Array[float] = []
	var fps_ul: Array[float] = []
	var proc: Array[float] = []
	for i in 90:
		await get_tree().process_frame
		# CPU del juego medida con temporizadores propios (lógica + animación). El monitor
		# TIME_PROCESS incluye la espera al render y con Xvfb (GPU por software) equivale
		# al fotograma entero, así que solo se registra como dato.
		cpu.append(float(main.frame_us + main.human.update_us) / 1000.0
			+ Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0)
		proc.append(Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0)
		anim.append(float(main.human.update_us) / 1000.0)
		if i % 30 == 29:
			fps_ul.append(Engine.get_frames_per_second())
	cpu.sort()
	anim.sort()
	var cpu_p50 := cpu[cpu.size() / 2]
	var cpu_p90 := cpu[int(cpu.size() * 0.9)]
	_metrics["ultra_low_cpu_ms"] = {"p50": cpu_p50, "p90": cpu_p90, "max": cpu[-1]}
	_metrics["ultra_low_anim_ms"] = {"p50": anim[anim.size() / 2], "p90": anim[int(anim.size() * 0.9)]}
	_metrics["ultra_low_fps"] = fps_ul
	proc.sort()
	_metrics["ultra_low_split_ms"] = {"process_p50": proc[proc.size() / 2],
		"physics": Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0,
		"objects": Performance.get_monitor(Performance.OBJECT_NODE_COUNT),
		"draw_calls": Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		"prims": Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)}
	# Presupuesto: 30 FPS = 33 ms. Un móvil de gama baja va ~3-4x más lento que el runner,
	# así que en escritorio exigimos medianas < 16 ms de CPU y < 4 ms de animación.
	var anim_p50 := anim[anim.size() / 2]
	if cpu_p50 > 16.0:
		_fail("Ultra bajo: mediana de %.1f ms de CPU por fotograma (> 16)" % cpu_p50)
	if anim_p50 > 4.0:
		_fail("Ultra bajo: mediana de animación %.1f ms (> 4)" % anim_p50)
	await _shot("21_ultra_bajo")
	await _check_secondary("ultra_bajo")
	main._on_setting("preset", Graphics.HIGH)
	await _wait(1.0)
	await _shot("22_alto")
	main._on_setting("show_fps", true)
	main.hud.open_settings(true)
	await _wait(0.5)
	await _shot("23_ajustes")
	main.hud.open_settings(false)
	_finish(_errors.is_empty(), "; ".join(_errors))


## Patio (macetas, lluvia mojando piel/ropa y charcos interiores) + Sala PC/TV inmersiva.
func _check_patio_and_living() -> void:
	await _go("patio")
	main.on_plant_action(0, "plant")
	if int(main.plants[0]["stage"]) != 1 or bool(main.plants[0].get("watered", false)):
		_fail("plantar no deja la maceta en etapa 1 seca (%s)" % str(main.plants[0]))
	main.on_plant_action(0, "water")
	if int(main.plants[0]["stage"]) != 1 or not bool(main.plants[0].get("watered", false)):
		_fail("regar no debe crecer la planta al instante (%s)" % str(main.plants[0]))
	if float(main.plants[0].get("next_stage_at", 0.0)) <= SaveStore.now_utc():
		_fail("regar no fija timestamp next_stage_at futuro")
	# Doble riego mientras está regada: no avanza etapa.
	main.on_plant_action(0, "water")
	if int(main.plants[0]["stage"]) != 1:
		_fail("doble riego hace crecer la planta sin esperar")
	# Al cumplirse el tiempo, avanza a etapa 2 y vuelve a pedir agua.
	main.plants[0]["next_stage_at"] = SaveStore.now_utc() - 1.0
	if not main._advance_plants_to_now(false) or int(main.plants[0]["stage"]) != 2 or bool(main.plants[0].get("watered", false)):
		_fail("la planta no avanza etapa al cumplirse next_stage_at (%s)" % str(main.plants[0]))
	# Cosecha: una planta madura (etapa 3) da +$12..$18 y la maceta queda vacía.
	main.plants[1]["stage"] = 3
	main.plants[1]["growth"] = 2.2
	main.plants[1]["water"] = 0.5
	main.plants[1]["watered"] = false
	main.plants[1]["next_stage_at"] = 0.0
	var coins_h0: int = main.sim.coins
	var quest_h0 := _quest_claimed("harvest_1")
	main.on_plant_action(1, "harvest")
	var gained: int = main.sim.coins - coins_h0
	# La primera cosecha del día cumple además su misión: su premio se descuenta aparte.
	if not _quest_claimed("harvest_1"):
		_fail("cosechar no cumple la misión harvest_1")
	elif not quest_h0:
		gained -= int(Catalog.quest("harvest_1")["reward"])
	_metrics["harvest_coins"] = gained
	if int(main.plants[1]["stage"]) != 0 or float(main.plants[1]["growth"]) != 0.0:
		_fail("la maceta no se vacía al cosechar (stage %d)" % int(main.plants[1]["stage"]))
	if gained < 12 or gained > 18:
		_fail("la cosecha no da entre $12 y $18 (%d)" % gained)
	var patio_cx: float = House.room_x("patio")
	var empty_px: float = patio_cx + float(House.PLANTER_XS[1])
	var above_hit: int = main.house.planter_hit(Vector3(empty_px, 0.55, House.PLANTER_Z + 1.5), Vector3(0.0, 0.0, -1.0))
	var pot_hit: int = main.house.planter_hit(Vector3(empty_px, 0.20, House.PLANTER_Z + 1.5), Vector3(0.0, 0.0, -1.0))
	_metrics["planter_hit_empty"] = {"above": above_hit, "pot": pot_hit}
	if above_hit != -1:
		_fail("planter_hit acepta tocar arriba de una maceta vacía (y=0.55 -> %d)" % above_hit)
	if pot_hit != 1:
		_fail("planter_hit no detecta la maceta vacía en su cuerpo (y=0.20 -> %d)" % pot_hit)
	main.set_weather_state("rain")
	await _wait(1.2)
	var wet_out: float = main.human.wetness
	_metrics["patio_wet_out"] = snappedf(wet_out, 0.01)
	if wet_out < 0.3:
		_fail("bajo la lluvia del patio no se moja (%.2f)" % wet_out)
	await _shot("03b_patio_lluvia")
	# Vuelve adentro mojado: debe dejar al menos un charco que luego se seca.
	await _go("kitchen")
	var puddles: int = main.house.puddle_count()
	_metrics["indoor_puddles"] = puddles
	if puddles <= 0:
		_fail("al entrar mojado no deja charcos en el suelo")
	main.set_weather_state("day")
	# Gym exterior oculto/bloqueado hasta comprar el Pase Gym Patio en la PC.
	await _go("patio")
	main.house.set_gym_unlocked(false)
	var gym_root_v: Variant = main.house.get("_gym_root")
	var gym_hidden_locked: bool = true
	if gym_root_v is Node3D:
		gym_hidden_locked = not (gym_root_v as Node3D).visible
		if not gym_hidden_locked:
			_fail("el gym 3D del patio debe estar oculto sin comprar el Pase Gym")
	main.open_gym("boxing")
	if main.mode == "gym":
		_fail("el gym permite entrar sin comprar el Pase Gym")
	var coins_before_gym: int = main.sim.coins
	var gym_cost: int = CountriesConfig.scaled_price(main.sim.country_id, 40)
	main.sim.coins = maxi(main.sim.coins, gym_cost)
	main.buy_shop_item("gym_pass", gym_cost)
	main.sim.coins = coins_before_gym
	if not main.is_gym_unlocked():
		_fail("comprar gym_pass no desbloquea el gym")
	gym_root_v = main.house.get("_gym_root")
	var gym_visible_unlocked: bool = true
	if gym_root_v is Node3D:
		gym_visible_unlocked = (gym_root_v as Node3D).visible
		if not gym_visible_unlocked:
			_fail("el gym 3D del patio no se muestra al comprar gym_pass")
	_metrics["gym_visibility"] = {
		"has_gym_root": gym_root_v is Node3D,
		"hidden_locked": gym_hidden_locked,
		"visible_unlocked": gym_visible_unlocked,
	}
	main.open_gym("boxing")
	await _wait(0.8)
	if main.hud.top_row.visible or main.human.action != "workout":
		_fail("el gym del patio no oculta el HUD o no anima workout")
	if not main.hud._gym_top_bar.visible:
		_fail("la barra superior de stats del gym no es visible")
	main.hud.flash_gym_miss()
	await _shot("03b2_patio_gym")
	# Ejercicios con equipo: barra a la espalda, dominadas, mancuernas y saco.
	for style: String in ["squat", "pullup", "curl", "bag"]:
		main.set_gym_style(style)
		await _wait(1.6)
		if main.human.is_clip_playing():
			_fail("el ejercicio %s usa un clip genérico en vez del equipo" % style)
		await _shot("03b2_gym_%s" % style)
	main.close_immersive()
	main.open_stargaze()
	main.house.trigger_sky_event("rocket")
	main.house.trigger_sky_event("missile")
	main.house.trigger_patrol_car()
	await _wait(0.8)
	if main.hud.top_row.visible or main.house.sky_event_count < 3:
		_fail("el cielo del patio no lanza estrellas/cohete/misil")
	await _shot("03b3_patio_estrellas")
	main.close_immersive()
	# Gestos Mixamo y efecto opcional Pantalla LED.
	main.play_gesture("yawn")
	await _wait(0.4)
	if main.human.action != "gesture":
		_fail("el gesto Mixamo yawn no se activa")
	main._on_setting("led_fx", true)
	await _wait(0.15)
	main._on_setting("led_fx", false)
	# Sala de PC/TV inmersiva: oculta todo el HUD superior e inferior.
	await _go("living")
	main.open_pc()
	await _wait(0.25)
	if main.hud.top_row.visible or main.hud.action_bar.visible:
		_fail("al abrir la PC no se oculta el HUD")
	if main.human.action != "type" or main.cam.shot != "pc_sit":
		_fail("en la PC no se sienta a teclear (%s, %s)" % [main.human.action, main.cam.shot])
	# Asentamiento: la cámara termina de centrar el encuadre sentado.
	await _wait(0.9)
	await _shot("03c_pc")
	var deco_cost: int = CountriesConfig.scaled_price(main.sim.country_id, 18)
	main.sim.coins = maxi(main.sim.coins, deco_cost)
	main.buy_shop_item("deco_cuadro", deco_cost)
	if not ("deco_cuadro" in main.owned_items):
		_fail("la tienda de la PC no guarda la compra")
	# WallpaperEngine + Salud & Gym + Navegador XP (Proveedor X / incautación) + Celular Pulse.
	main.hud.pc_overlay.select_tab("health")
	await _wait(0.15)
	main.hud.pc_overlay.select_tab("wallpapers")
	await _wait(0.15)
	main.hud.pc_overlay.select_tab("browser")
	await _wait(0.15)
	main.hud.pc_overlay._browser_site = "seized"
	main.hud.pc_overlay._fill_app()
	await _wait(0.15)
	var coins_before_ph: int = main.sim.coins
	var ph_cost: int = CountriesConfig.scaled_price(main.sim.country_id, 35)
	main.sim.coins = maxi(main.sim.coins, ph_cost)
	main.buy_shop_item("celular_pulse", ph_cost)
	main.sim.coins = coins_before_ph
	if not main.has_phone():
		_fail("comprar celular_pulse no activa el celular")
	else:
		main.hud.open_phone(true)
		main.hud.set_phone_apps([])
		main.hud._open_phone_app("store")
		await _wait(0.2)
		await _shot("03h0_play_store")
		main.hud._install_phone_app("comidaya")
		await _until(func() -> bool: return "comidaya" in main.hud._phone_apps, 5.0)
		if "comidaya" not in (main.settings.get("phone_apps", []) as Array):
			_fail("instalar una app del celular no se guarda")
		main.hud.set_phone_apps(["comidaya", "health", "quests", "casino"])
		main.hud._open_phone_app("home")
		await _wait(0.2)
		await _shot("03h_celular_inicio")
		main.hud._open_phone_app("comidaya")
		await _wait(0.1)
		await _shot("03h2_celular_comidaya")
		main.hud._open_phone_app("health")
		await _wait(0.1)
		await _shot("03h3_celular_salud")
		main.hud._on_phone_nav()
		if main.hud._phone_screen != "home" or not main.hud._phone_overlay.visible:
			_fail("la flecha del celular no vuelve al inicio")
		main.hud._on_phone_nav()
		if main.hud._phone_overlay.visible:
			_fail("el botón de apagado no cierra el celular")
		main.hud.open_phone(false)
	var saved_owned_items: Array[String] = main.owned_items.duplicate()
	var saved_settings_owned: Array = (main.settings.get("owned", []) as Array).duplicate() if main.settings.get("owned", null) is Array else []
	for phone_id: String in ["tel_pulse_lite", "tel_pulse_pro", "celular_pulse"]:
		main.owned_items.clear()
		main.owned_items.append(phone_id)
		main.settings["owned"] = [phone_id]
		if not main.has_phone():
			_fail("has_phone() devuelve false para %s" % phone_id)
	main.owned_items = saved_owned_items
	main.settings["owned"] = saved_settings_owned
	# Juegos XP: el arcade Pulse Brick arranca, saca con un toque y se detiene al cerrar.
	main.hud.pc_overlay.select_tab("games")
	await _wait(0.2)
	var brick: PcOverlay.BrickGame = main.hud.pc_overlay._brick
	if brick == null or not is_instance_valid(brick):
		_fail("la app Juegos de la PC no muestra Pulse Brick")
	else:
		brick.start_game()
		if str(brick.state) != "serve":
			_fail("Pulse Brick no prepara el saque (%s)" % str(brick.state))
		brick._pointer(brick.size.x * 0.5, true)
		await _wait(0.2)
		_metrics["brick_state"] = str(brick.state)
		if str(brick.state) not in ["play", "serve", "clear"]:
			_fail("Pulse Brick no se juega tras sacar (%s)" % str(brick.state))
		# Niveles: muro 3x6, tablero y pirámide.
		var left: Array[int] = []
		for lv: int in [1, 2, 3]:
			brick.level = lv
			brick._reset_bricks()
			left.append(brick.bricks_left())
		_metrics["brick_levels"] = left
		if left[0] != 18 or left[1] != 12 or left[2] != 12:
			_fail("los niveles de Pulse Brick no tienen sus ladrillos (%s)" % str(left))
	main.close_immersive()
	if brick != null and is_instance_valid(brick) and str(brick.state) != "idle":
		_fail("Pulse Brick sigue en marcha al cerrar la PC (%s)" % str(brick.state))
	if not main.hud.top_row.visible or not main.hud.action_bar.visible:
		_fail("al salir de la PC no vuelve el HUD")
	if main.human.action != "" or main.human.sit > 0.0:
		_fail("al salir de la PC sigue sentada o tecleando")
	main.open_tv()
	await _wait(0.25)
	if main.hud.top_row.visible or main.hud.action_bar.visible:
		_fail("al abrir la TV no se oculta el HUD")
	if main.human.sit < 1.0 or main.cam.shot != "tv_sit":
		_fail("en la TV no se sienta en el sofá (%s)" % main.cam.shot)
	main.hud.tv_overlay.set_channel(2)
	if main.hud.tv_overlay.current_channel() != "weather":
		_fail("la TV no cambia al canal del clima")
	await get_tree().process_frame
	var tv_aspect: Variant = main.hud.tv_overlay._mat.get_shader_parameter("aspect")
	_metrics["tv_aspect"] = tv_aspect
	if tv_aspect == null or float(tv_aspect) < 0.3 or float(tv_aspect) > 5.0:
		_fail("la TV no actualiza la proporción del radar (aspect=%s)" % str(tv_aspect))
	# Asentamiento del encuadre sentado y fin de la estática del zap.
	await _wait(0.9)
	_check_sofa()
	await _shot("03d_tv")
	main.close_immersive()
	if main.human.sit > 0.0 or main.mode != "main":
		_fail("al salir de la TV sigue sentada en el sofá")
	# Tragaperras inmersiva (packs de Día y Noche, con icono panty en Noche).
	main.open_slots("day")
	await _wait(0.25)
	if main.hud.top_row.visible or not main.hud.slots_overlay.visible:
		_fail("al abrir tragaperras no se oculta el HUD")
	await _shot("03f_tragaperras_dia")
	main.hud.slots_overlay.show_paytable(true)
	await _wait(0.2)
	await _shot("03f2_tragaperras_premios")
	main.hud.slots_overlay.show_paytable(false)
	main.hud.slots_overlay.set_pack("night")
	await _wait(0.25)
	await _shot("03g_tragaperras_noche")
	var coins_before_slots: int = main.sim.coins
	main.hud.slots_overlay._start_party()
	await _wait(0.6)
	await _shot("03g2_tragaperras_jackpot")
	var slot_paid: Array[int] = []
	var pay_cb := func(d: int, _msg: String) -> void: slot_paid.append(d)
	main.hud.slots_overlay.bet_result.connect(pay_cb)
	main.hud.slots_overlay._bill_rain(100, main.hud.slots_overlay._spin_id)
	await _wait(1.6)
	await _shot("03g3_lluvia_billetes")
	main.close_immersive()
	main.hud.slots_overlay.bet_result.disconnect(pay_cb)
	if slot_paid.is_empty() or slot_paid[0] < 100:
		_fail("cerrar la tragaperras a mitad no cobra el premio (%s)" % str(slot_paid))
	# PC: el escritorio solo enseña lo instalado y Salir de la web vuelve al escritorio.
	main.open_pc()
	var slots_btn: Button = main.hud.pc_overlay._app_buttons["slots"]
	main.hud.pc_overlay.set_installed_apps([])
	if slots_btn.visible or not (main.hud.pc_overlay._app_buttons["store"] as Button).visible:
		_fail("el escritorio muestra apps sin instalar")
	main.hud.pc_overlay.set_installed_apps(["slots"])
	if not slots_btn.visible:
		_fail("una app instalada no aparece en el escritorio")
	main.hud.pc_overlay._open_app("slots")
	if main.mode != "slots":
		_fail("Tragaperras no abre su web desde el PC (%s)" % main.mode)
	main.close_immersive()
	if main.mode != "pc":
		_fail("al salir de la tragaperras no vuelve al escritorio (%s)" % main.mode)
	main.close_immersive()
	main.sim.coins = coins_before_slots
	# El premio de prueba deja la diversión al máximo y taparía la subida del baile.
	main.sim.needs["fun"] = minf(main.sim.get_need("fun"), 0.6)
	await _check_street_dark_crawl()
	# Modo Baile en la sala de la compu: oculta HUD principal, cambia estilos y sube diversión.
	var fun0: float = main.sim.get_need("fun")
	main.open_dance("pop")
	await _wait(0.8)
	if main.hud.top_row.visible or main.hud.action_bar.visible:
		_fail("al bailar no se oculta el HUD principal")
	main.set_dance_style("hiphop")
	await _wait(0.6)
	main.set_dance_style("hip_hop_dancing")
	await _wait(0.6)
	await _shot("03e_bailando")
	if main.sim.get_need("fun") <= fun0:
		_fail("bailar no sube la diversión")
	main.close_immersive()
	if main.mode != "main" or main.human.action != "":
		_fail("al salir del baile no vuelve al modo normal")


## Reparto en la calle, lista de la darkweb, TOR, apagados de pantalla y gateo.
func _check_street_dark_crawl() -> void:
	var coins0: int = main.sim.coins
	var needs0: Dictionary = main.sim.needs.duplicate()
	main.sim.coins = 100
	main.sim.needs["hunger"] = 0.5
	main._courier_talks = 1
	main._on_phone_order("hotdog", 8)
	await _until(func() -> bool: return main._delivery_here, 4.0)
	await _wait(0.2)
	if not main._delivery_here or not main.hud._delivery_btn.visible:
		_fail("el repartidor no avisa de que ha llegado")
	await _shot("03i_pedido_en_puerta")
	main.go_outside()
	await _until(func() -> bool: return main.hud._dialog.visible, 20.0)
	await _wait(0.5)
	if main.mode != "street" or main._street == null:
		_fail("no sale a la calle a por el pedido (%s)" % main.mode)
		return
	await _shot("03i2_calle_repartidor")
	(main.hud._dialog_opts.get_child(0) as Button).pressed.emit()
	await _wait(0.2)
	await _shot("03i3_calle_lista")
	(main.hud._dialog_opts.get_child(0) as Button).pressed.emit()
	await _wait(0.1)
	(main.hud._dialog_opts.get_child(0) as Button).pressed.emit()
	await _until(func() -> bool: return main.mode == "main" and not main.busy, 8.0)
	if main.mode != "main" or main.settings.has("delivery") or not bool(main.settings.get("dark_list", false)):
		_fail("tras recibir el pedido no vuelve a casa con la lista")
	if main.sim.get_need("hunger") < 0.7:
		_fail("el pedido a domicilio no quita el hambre")
	await _wait(1.3)

	# Notepad oscuro, TOR sin instalar, web incautada, ventanas emergentes y «eres un idiota».
	main.open_pc()
	var pc: PcOverlay = main.hud.pc_overlay
	pc.set_installed_apps([])
	pc._notes_tab = "dark"
	pc._open_app("notepad")
	await _wait(0.2)
	await _shot("03j_sitios_oscuros")
	pc.open_dark_site("market")
	if pc._app != "not_installed":
		_fail("sin TOR instalado no manda a la Store (%s)" % pc._app)
	pc.set_installed_apps(["tor"])
	pc.open_dark_site("market")
	await _wait(0.2)
	await _shot("03j2_tor_incautada")
	pc.open_dark_site("laura")
	await _wait(0.9)
	if pc._popup_layer.get_child_count() < 1:
		_fail("no salen ventanas emergentes en la darkweb")
	await _shot("03j3_tor_popups")
	pc.open_dark_site("idiot")
	pc._start_hijack()
	await _wait(1.6)
	await _shot("03j4_tor_idiota")
	await _until(func() -> bool: return main.mode == "main", 12.0)
	if main.mode != "main":
		_fail("la web del idiota no apaga la PC")

	# Encendido y apagado animados.
	PowerFx.skip = false
	main.open_pc()
	await _wait(1.0)
	await _shot("03k_pc_arrancando")
	await _until(func() -> bool: return not pc._power.busy(), 8.0)
	pc.request_close()
	await _until(func() -> bool: return main.mode == "main", 8.0)
	if main.mode != "main":
		_fail("Salir no apaga la PC")
	main.open_tv()
	await _until(func() -> bool: return not main.hud.tv_overlay._power.busy(), 5.0)
	main.hud.tv_overlay.request_close()
	await _until(func() -> bool: return main.mode == "main", 5.0)
	if main.mode != "main":
		_fail("Salir no apaga la TV")
	PowerFx.skip = true

	# Gatear manteniendo el suelo; al soltar se levanta.
	main._place_in("living")
	var x0: float = main.human.position.x
	var vp: Vector2 = get_viewport().get_visible_rect().size
	main._finger = Vector2(vp.x * 0.55, vp.y * 0.8)
	main._finger_down = true
	main._start_crawl(false)
	await _wait(3.2)
	_metrics["crawl"] = {"dx": snappedf(main.human.position.x - x0, 0.01), "head_y": snappedf(main.human.head_global_position().y, 0.01)}
	if main.human.position.x - x0 < 0.3 or main.human.head_global_position().y > 0.95:
		_fail("mantener el suelo no pone a gatear (%s)" % str(_metrics["crawl"]))
	await _shot("03l_gateando")
	main._finger_down = false
	await _until(func() -> bool: return main.is_idle() and main.mode == "main", 12.0)
	if main.human.is_crawling() or main.human.head_global_position().y < 1.2 or main.mode != "main":
		_fail("al soltar no se levanta del suelo")
	main._place_in("living")
	# Pose sin botones: mantener sobre el personaje, elegir el instante, soltar y liberar.
	await _wait(0.6)
	main._finger = main.cam.unproject_position(main.human.chest_global_position())
	main._finger_start = main._finger
	main._finger_down = true
	main._pose_pending = true
	main._pose_t = 0.0
	await _until(func() -> bool: return main._pose_drag, 3.0)
	for i in 12:
		main._finger.x += 14.0
		await get_tree().process_frame
	main._finger_down = false
	await _wait(0.4)
	var frozen_t: float = main.human.dance_t
	await _wait(0.6)
	if not main.human.is_posing() or not is_equal_approx(main.human.dance_t, frozen_t) or frozen_t <= 0.0:
		_fail("la pose elegida no se queda quieta (%.2f -> %.2f)" % [frozen_t, main.human.dance_t])
	await _shot("03m_pose_fijada")
	main._pose_pending = true
	await _wait(0.2)
	if main.human.is_posing():
		_fail("un toque corto no libera la pose")
	main.settings.erase("dark_list")
	main._courier_talks = -1
	main.sim.coins = coins0
	main.sim.needs = needs0


func _quest_claimed(qid: String) -> bool:
	var q: Dictionary = main._quest_state()
	return bool((q["claimed"] as Dictionary).get(qid, false))


## Misiones del día: progreso, cobro automático único y reinicio al cambiar de fecha.
## Deja las monedas y las misiones como estaban.
func _check_quests() -> void:
	var coins0: int = main.sim.coins
	var saved: Dictionary = (main._quest_state() as Dictionary).duplicate(true)
	var reward: int = int(Catalog.quest("gym_3")["reward"])
	# Un día anterior ya cobrado se reinicia solo.
	main.settings["quests"] = {"day": "2000-01-01", "progress": {"gym_3": 3}, "claimed": {"gym_3": true}}
	if _quest_claimed("gym_3"):
		_fail("las misiones no se reinician al cambiar de día")
	main.quest_progress("gym_3", 2)
	if main.sim.coins != coins0 or _quest_claimed("gym_3"):
		_fail("la misión del gym se cobra antes de completarse")
	main.quest_progress("gym_3")
	main.quest_progress("gym_3")
	var paid: int = main.sim.coins - coins0
	_metrics["quest_paid"] = paid
	if paid != reward or not _quest_claimed("gym_3"):
		_fail("la misión del gym no paga $%d una sola vez (pagó $%d)" % [reward, paid])
	main.hud.open_quests(true)
	await _wait(0.4)
	if not main.hud.quests_panel.visible:
		_fail("el panel de misiones no se abre")
	await _shot("01d_misiones")
	main.hud.open_quests(false)
	main.sim.coins = coins0
	main.settings["quests"] = saved
	main._refresh_quests()
	main.hud.update_state(main.sim)


## El personaje (cabeza y pelvis) dentro de la pantalla en esa captura.
## Sentada en el sofá: rodillas y tobillos por delante del cojín y pelvis apoyada encima.
func _check_sofa() -> void:
	var front := House.BACK_Z + 0.93  # canto delantero del cojín
	var info := {}
	for e: Array in main.human.body_points(false):
		var n := str(e[0])
		var g: Vector3 = main.human.global_transform * (e[1] as Vector3)
		if n.begins_with("calf_") or n.begins_with("foot_"):
			info[n] = "%.2f, %.2f" % [g.y, g.z]
			if g.z - float(e[2]) < front:
				_fail("en la TV la pierna atraviesa el sofá (%s en z=%.2f, cojín hasta %.2f)" % [n, g.z, front])
		elif n == "pelvis":
			info[n] = "%.2f, %.2f" % [g.y, g.z]
			if g.y < 0.52:
				_fail("en la TV la cadera se hunde en el cojín (y=%.2f)" % g.y)
	_metrics["sofa"] = info


## Armario: en la Sala despejada y, si se pide, de pies a cabeza entre la fila superior y el panel.
func _check_wardrobe_view(tag: String, whole: bool) -> void:
	# Con render por software hay pocos fotogramas por segundo: espera a que la cámara llegue.
	await _until(func() -> bool: return main.cam.settled(), 6.0)
	var h: Human = main.human
	if House.room_at(h.global_position.x) != "living" or absf(main.cam.global_position.x - House.room_x("living")) > 0.3:
		_fail("armario (%s): la vista no está en la Sala despejada" % tag)
	var top: float = main.hud.top_ui_bottom()
	var bottom: float = main.hud.bottom_ui_top()
	var head: Vector2 = main.cam.unproject_position(h.global_position + Vector3(0, h.height(), 0))
	var feet: Vector2 = main.cam.unproject_position(h.global_position)
	_metrics["wardrobe_view_" + tag] = {"top": int(top), "head": int(head.y), "feet": int(feet.y), "panel": int(bottom)}
	if whole and (head.y < top or feet.y > bottom):
		_fail("armario (%s): el personaje no se ve entero (cabeza %d, pies %d, libre %d-%d)" % [tag, head.y, feet.y, top, bottom])


func _check_on_screen(tag: String) -> void:
	var h: Human = main.human
	var vr := get_viewport().get_visible_rect()
	var out: Array[String] = []
	for pair: Array in [["cabeza", h.head_global_position()], ["pecho", h.chest_global_position()]]:
		var g: Vector3 = pair[1]
		if main.cam.is_position_behind(g) or not vr.has_point(main.cam.unproject_position(g)):
			out.append(pair[0])
	if not out.is_empty():
		_fail("%s: fuera de cuadro (%s)" % [tag, ", ".join(out)])


## Física secundaria: pecho y glúteos se han movido al andar (sin pasarse del tope) y
## vuelven al reposo al quedarse quieto. En Ultra bajo, pelo y falda quedan fijos.
## Las texturas PBR deben estar cargadas (8 materiales × albedo, normal, rugosidad).
func _check_secondary(tag: String) -> void:
	var h: Human = main.human
	for k: String in h.jiggle_peak:
		h.jiggle_peak[k] = 0.0
	await _go("kitchen" if main.room != "kitchen" else "living")
	var peak: Dictionary = h.jiggle_peak.duplicate()
	await _wait(2.0)
	var rest := {}
	for k: String in h.jiggle:
		rest[k] = snappedf((h.jiggle[k] as Vector3).length(), 0.00001)
	var res := {"peak": {}, "rest": rest, "pbr": Pbr.loaded(), "pbr_full": Pbr.full()}
	for k: String in peak:
		res["peak"][k] = snappedf(float(peak[k]), 0.00001)
	_metrics["secondary_" + tag] = res
	for k: String in ["chest", "glute"]:
		if float(peak[k]) < 0.0003:
			_fail("física secundaria (%s): %s no se mueve al andar" % [tag, k])
		var cap: float = float(Human.JIGGLE[k]["max"])
		if Human.JIGGLE_OSC.has(k + "_l"):
			cap = (Human.JIGGLE_OSC[k + "_l"]["max_disp"] as Vector3).length()
		if float(peak[k]) > cap + 1e-4:
			_fail("física secundaria (%s): %s se pasa del tope (%.4f > %.4f)" % [tag, k, float(peak[k]), cap])
	for k: String in rest:
		if float(rest[k]) > 0.002:
			_fail("física secundaria (%s): %s no vuelve al reposo (%.4f m)" % [tag, k, rest[k]])
	if tag == "ultra_bajo" and (float(peak["hair"]) > 0.0 or float(peak["drape"]) > 0.0):
		_fail("Ultra bajo: el pelo o la falda siguen simulándose")
	if Pbr.loaded() != Pbr.KINDS.size() * Pbr.MAPS.size():
		_fail("texturas PBR cargadas: %d de %d" % [Pbr.loaded(), Pbr.KINDS.size() * Pbr.MAPS.size()])


## Sonido: los 18 efectos cargados, cada acción ha sonado y los ajustes de volumen
## (Efectos, Ambiente, Silenciar) llegan a los buses de audio.
func _check_sound() -> void:
	var sx := Sfx.instance()
	if sx == null:
		_fail("no hay sistema de sonido")
		return
	# Clic de interfaz: cualquier botón nuevo queda enganchado al sonido.
	var probe := Button.new()
	main.hud.add_child(probe)
	probe.pressed.emit()
	probe.queue_free()
	var c: Dictionary = sx.counts
	var steps := (int(c.get("step_1", 0)) + int(c.get("step_2", 0)) + int(c.get("step_3", 0))
		+ int(c.get("step_wood_1", 0)) + int(c.get("step_wood_2", 0)) + int(c.get("step_wood_3", 0))
		+ int(c.get("step_tile_1", 0)) + int(c.get("step_tile_2", 0)) + int(c.get("step_tile_3", 0))
		+ int(c.get("step_grass_1", 0)) + int(c.get("step_grass_2", 0)) + int(c.get("step_grass_3", 0))
		+ int(c.get("step_wet_1", 0)) + int(c.get("step_wet_2", 0)))
	var giggles := int(c.get("giggle_hi", 0)) + int(c.get("giggle_lo", 0))
	var res := {"loaded": Sfx.loaded(), "counts": c.duplicate(), "steps": steps, "ambient": Sfx.ambient_name()}
	if Sfx.loaded() != Sfx.NAMES.size():
		_fail("sonidos cargados: %d de %d" % [Sfx.loaded(), Sfx.NAMES.size()])
	var need := ["shower", "scrub", "dry", "chew", "ball", "click"]
	var miss: Array[String] = []
	for n: String in need:
		if int(c.get(n, 0)) == 0:
			miss.append(n)
	if steps == 0:
		miss.append("pasos")
	if giggles == 0:
		miss.append("risa")
	if Sfx.ambient_name() == "":
		miss.append("ambiente")
	# Lluvia: el ambiente cambia (con fundido) y vuelve al de siempre al escampar.
	var amb_before := Sfx.ambient_name()
	main.set_rain(true)
	await _wait(0.2)
	res["ambient_rain"] = Sfx.ambient_name()
	if Sfx.ambient_name() != "amb_rain" or int(c.get("amb_rain", 0)) == 0:
		miss.append("lluvia")
	main.set_rain(false)
	await _wait(0.2)
	if Sfx.ambient_name() != amb_before:
		_fail("tras la lluvia el ambiente no vuelve (%s)" % Sfx.ambient_name())
	if not miss.is_empty():
		_fail("no suenan: " + ", ".join(miss))
	var saved := Sfx.to_dict()
	main._on_setting("vol_fx", 0.25)
	main._on_setting("vol_amb", 0.0)
	var fx_q := Sfx.bus_level(Sfx.BUS_FX)
	var amb_q := Sfx.bus_level(Sfx.BUS_AMB)
	main._on_setting("mute", true)
	var fx_m := Sfx.bus_level(Sfx.BUS_FX)
	main._on_setting("mute", false)
	main._on_setting("vol_fx", float(saved["vol_fx"]))
	main._on_setting("vol_amb", float(saved["vol_amb"]))
	res["levels"] = {"fx_25": snappedf(fx_q, 0.001), "amb_0": amb_q, "fx_muted": fx_m,
		"fx_restored": snappedf(Sfx.bus_level(Sfx.BUS_FX), 0.001), "saved": main.settings.get("vol_fx")}
	_metrics["sound"] = res
	if absf(fx_q - 0.25) > 0.01 or amb_q != 0.0 or fx_m != 0.0:
		_fail("ajustes de volumen no llegan a los buses: %s" % str(res["levels"]))
	if absf(Sfx.bus_level(Sfx.BUS_FX) - float(saved["vol_fx"])) > 0.01:
		_fail("el volumen de efectos no se restaura")
	await _wait(0.1)


func _go(room: String) -> void:
	main.go_to_room(room)
	await _until(func() -> bool: return main.is_idle(), 15.0)
	await _wait(0.8)


## Espera hasta que se cumpla la condición (o se agote el tiempo).
func _until(cond: Callable, max_s: float) -> void:
	var t := 0.0
	while not cond.call() and t < max_s:
		await get_tree().process_frame
		t += get_process_delta_time()
	if not cond.call():
		print("PULSE_DEBUG espera agotada (%.1fs)" % max_s)


func _check_outfit(tag: String) -> void:
	var o: Outfit = main.human.outfit
	if o == null:
		return
	var r := o.report()
	_outfits.append({"tag": tag, "items": r.get("items", []), "dup": r.get("duplicate_slots", []),
		"mh": r.get("mh_visible", []), "ok": r.get("ok", false)})
	if not bool(r.get("ok", false)):
		_fail("solape de ropa en %s: %s" % [tag, r])


func _check_jump(phase: String) -> void:
	var j := float(_jump.get(phase, 0.0))
	_metrics["max_jump_" + phase] = j
	if j > JUMP_MAX:
		_fail("%s: salto brusco de %.2f m (teletransporte)" % [phase, j])


func _check_clip(phase: String) -> void:
	var c := float(_clip.get(phase, 0.0))
	_metrics["arm_clip_" + phase] = c
	if c > ARM_CLIP_MAX:
		_fail("el brazo atraviesa el cuerpo al %s (%.1f mm)" % [phase, c * 1000.0])


func _check_feet(tag: String) -> void:
	var o: Outfit = main.human.outfit
	if o == null:
		return
	var n := o.shoe_poke_count()
	# Sin el tubo de tela de MakeHuman: ningún triángulo del zapato sube por la espinilla.
	for mh_name: String in o._visible_mh():
		var mi: MeshInstance3D = o.mh_meshes[mh_name]
		if not mh_name.to_lower().begins_with("shoe") or mi.mesh == null:
			continue
		var top := 0.0
		for si in mi.mesh.get_surface_count():
			var arr := mi.mesh.surface_get_arrays(si)
			var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			for i: int in arr[Mesh.ARRAY_INDEX]:
				top = maxf(top, vs[i].y)
		if top > 0.13:
			_fail("el zapato %s conserva el tubo de tela (llega a %.2f m) en %s" % [mh_name, top, tag])
	var feet: Dictionary = _metrics.get("feet", {})
	feet[tag] = n
	_metrics["feet"] = feet
	var wearing_shoes: bool = str(main.human.current_set_state().get("footwear", "")).strip_edges() != ""
	if wearing_shoes:
		var shoe_poke: Dictionary = _metrics.get("shoe_poke_wearing_shoes", {})
		shoe_poke[tag] = n
		_metrics["shoe_poke_wearing_shoes"] = shoe_poke
		_metrics["shoe_poke_max"] = maxi(int(_metrics.get("shoe_poke_max", 0)), n)
	if n > 0:
		_fail("el pie o la media asoma por el zapato en %s (%d vértices)" % [tag, n])


func _fail(msg: String) -> void:
	print("PULSE_CHECK_FAIL " + msg)
	_errors.append(msg)


func _finish(ok: bool, reason: String) -> void:
	set_process(false)
	if ok and not _blank_shots.is_empty():
		ok = false
		reason = "capturas en blanco: " + ", ".join(_blank_shots)
	var avg := 0.0
	for f in _fps:
		avg += f
	if not _fps.is_empty():
		avg /= _fps.size()
	var report := {
		"ok": ok,
		"reason": reason,
		"shots": _shots,
		"blank_shots": _blank_shots,
		"fps_avg": avg,
		"fps_min": _fps.min() if not _fps.is_empty() else 0.0,
		"renderer": RenderingServer.get_current_rendering_method(),
		"adapter": RenderingServer.get_video_adapter_name(),
		"viewport": [get_viewport().get_visible_rect().size.x, get_viewport().get_visible_rect().size.y],
		"window": [DisplayServer.window_get_size().x, DisplayServer.window_get_size().y],
		"character": main.character_id,
		"needs": main.sim.to_dict(),
		"preset_final": Graphics.preset,
		"errors": _errors,
		"metrics": _metrics,
		"outfits": _outfits,
	}
	var f := FileAccess.open(out_dir.path_join("report.json"), FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(report, "  "))
		f.close()
	print("PULSE_AUTOTEST_DONE ok=%s fps=%.1f %s" % [ok, avg, reason])
	get_tree().quit(0 if ok else 1)


## Ducha: frotar cada zona produce su reacción (pelo/cara: ojos cerrados y cabeza ladeada;
## costado/axila: levanta ese brazo; tripa: risa) y el cuerpo nunca queda congelado.
func _bath_zones() -> void:
	var h: Human = main.human
	var res := {}
	var cases := [["face", "r"], ["head", "r"], ["side", "r"], ["side", "l"], ["belly", "r"]]
	for c: Array in cases:
		var zone: String = c[0]
		var side: String = c[1]
		var got := ""
		var shut := 0.0
		var lift := -9.0
		var head_path := 0.0
		var last := h.head_global_position()
		for i in 45:
			var sp: Vector2 = main.cam.unproject_position(h.zone_probe(zone, side))
			main.scrub(sp + Vector2(sin(i * 0.9) * 4.0, cos(i * 0.7) * 4.0), 6.0)
			await _wait(0.03)
			if i > 15:
				got = h.react_zone
				shut = maxf(shut, minf(h.expr("blink_L"), h.expr("blink_R")))
				lift = maxf(lift, h.hand_global_position(side).y - h.shoulder_global_y(side))
				var hp := h.head_global_position()
				head_path += hp.distance_to(last)
				last = hp
		var key := "%s_%s" % [zone, side]
		res[key] = {"zone": got, "eyes": snappedf(shut, 0.01), "hand_vs_shoulder": snappedf(lift, 0.001),
			"head_motion": snappedf(head_path, 0.0001)}
		if zone == "side" and key == "side_r":
			await _shot("17b_ducha_axila")
		await _wait(0.5)
	_metrics["bath_zones"] = res
	if res["face_r"]["zone"] != "face" or float(res["face_r"]["eyes"]) < 0.8:
		_fail("ducha: al frotar la cara no cierra los ojos")
	if res["head_r"]["zone"] != "head" or float(res["head_r"]["eyes"]) < 0.7:
		_fail("ducha: al frotar el pelo no cierra los ojos")
	for k: String in ["side_r", "side_l"]:
		if res[k]["zone"] != "side" or float(res[k]["hand_vs_shoulder"]) < -0.05:
			_fail("ducha: al frotar el costado (%s) no levanta el brazo" % k)
	if res["belly_r"]["zone"] != "belly":
		_fail("ducha: la tripa no reacciona")
	for k: String in res:
		if float(res[k]["head_motion"]) < 0.004:
			_fail("ducha: pose estática al frotar %s" % k)


## Verificaciones v0.16.0: sin barra flotante de sala, barra inferior transparente con
## 5 iconos nuevos y etiqueta "Vestir".
func _check_nav_bar_v016() -> void:
	if main.hud.get("living_bar") != null:
		_fail("la barra flotante living_bar (Bailar/Tragaperras/Toca la PC o TV) no debe existir")
	if main.hud.get("plant_bar") != null:
		_fail("la barra flotante plant_bar (Gym/Estrellas/Macetas) no debe existir")
	var ab_sb: StyleBox = main.hud.action_bar.get_theme_stylebox("panel")
	if not (ab_sb is StyleBoxEmpty):
		_fail("la barra inferior no debe tener fondo blanco (panel=%s)" % str(ab_sb))
	var vest_lbl: String = main.hud.nav_button_label("style")
	if vest_lbl != "Vestir":
		_fail("el botón de armario debe llamarse 'Vestir' (actual='%s')" % vest_lbl)
	var ids: Array[String] = ["eat", "play", "bath", "sleep", "style"]
	var icons_info := {}
	var labels_info := {}
	for nid: String in ids:
		labels_info[nid] = main.hud.nav_button_label(nid)
		if not main.hud.buttons.has(nid):
			_fail("falta el botón inferior '%s'" % nid)
			continue
		var tex: Texture2D = main.hud.nav_button_texture(nid)
		if tex == null:
			_fail("falta la textura del icono inferior '%s'" % nid)
		else:
			icons_info[nid] = "%dx%d" % [tex.get_width(), tex.get_height()]
			if tex.get_width() < 64 or tex.get_height() < 64:
				_fail("icono inferior '%s' demasiado pequeño (%dx%d)" % [nid, tex.get_width(), tex.get_height()])
	_metrics["nav_bar"] = {"transparent_bg": ab_sb is StyleBoxEmpty, "plant_bar_removed": main.hud.get("plant_bar") == null, "labels": labels_info, "icons": icons_info}


## Recorrido corto con la ventana ya en horizontal (--only=landscape): cuartos, paneles y
## pantallas completas. Cada botón visible debe caber en la pantalla.
func _landscape_tour() -> void:
	main._place_in("living")
	await _wait(2.0)
	var vp: Vector2 = get_viewport().get_visible_rect().size
	_metrics["viewport_h"] = [vp.x, vp.y]
	if DisplayServer.get_name() != "headless" and (vp.x <= vp.y or not main.hud.is_landscape()):
		_fail("la ventana no está en horizontal (%s)" % str(vp))
	for r: String in House.ROOMS:
		main._place_in(r)
		await _wait(0.8)
		await _land_shot("h1_%s" % r)
	main._place_in("living")
	main.hud.open_stats(true)
	await _wait(0.3)
	await _land_shot("h2_estados")
	main.hud.open_stats(false)
	main.hud.open_quests(true)
	await _wait(0.3)
	await _land_shot("h2_objetivos")
	main.hud.open_quests(false)
	main.hud.open_settings(true)
	await _wait(0.3)
	await _land_shot("h2_ajustes")
	main.hud.open_settings(false)
	main.owned_items.append("celular_pulse")
	main._sync_phone_unlock()
	main.hud.set_phone_apps(["comidaya", "health", "quests", "casino"])
	main.hud.open_phone(true)
	await _wait(0.3)
	await _land_shot("h3_celular")
	main.hud._open_phone_app("comidaya")
	await _wait(0.2)
	await _land_shot("h3_comidaya")
	main.hud.open_phone(false)
	main.open_pc()
	await _wait(0.8)
	await _land_shot("h4_pc")
	main.close_immersive()
	main.open_tv()
	await _wait(0.8)
	await _land_shot("h4_tv")
	main.close_immersive()
	for pack: String in ["day", "night"]:
		main.open_slots(pack)
		await _wait(0.4)
		await _land_shot("h5_tragaperras_%s" % pack)
		main.close_immersive()
	main.open_wardrobe()
	await _until(func() -> bool: return main.mode == "wardrobe", 10.0)
	await _wait(1.0)
	await _land_shot("h6_armario")
	main.close_wardrobe()
	await _until(func() -> bool: return main.is_idle() and main.mode == "main", 12.0)
	main.do_action("eat")
	await _wait(0.4)
	await _land_shot("h7_comidas")
	main.eat("pizza")
	await _until(func() -> bool: return main.mode == "eat", 15.0)
	await _wait(2.0)
	await _land_shot("h7_comiendo")
	main.do_action("done")
	await _until(func() -> bool: return main.is_idle() and main.mode == "main", 12.0)
	main.do_action("bath")
	await _until(func() -> bool: return main.bath_step == "soap", 15.0)
	await _land_shot("h8_ducha")
	for i in 3:
		main.do_action("done")
		await _wait(0.4)
	await _until(func() -> bool: return main.is_idle() and main.mode == "main", 12.0)
	main._courier_talks = 0
	main.sim.coins = 100
	main.sim.needs["hunger"] = 0.4
	main._on_phone_order("burguer", 9)
	await _until(func() -> bool: return main._delivery_here, 4.0)
	await _wait(0.2)
	await _land_shot("h9_pedido")
	main.go_outside()
	await _until(func() -> bool: return main.hud._dialog.visible, 20.0)
	await _wait(0.5)
	await _land_shot("h9_calle")
	for i in 2:
		(main.hud._dialog_opts.get_child(0) as Button).pressed.emit()
		await _wait(0.1)
	await _until(func() -> bool: return main.mode == "main" and not main.busy, 8.0)
	await _wait(1.3)
	main._place_in("living")
	main._finger = Vector2(vp.x * 0.55, vp.y * 0.8)
	main._finger_down = true
	main._start_crawl(false)
	await _wait(2.6)
	await _land_shot("h10_gateando")
	main._finger_down = false
	await _until(func() -> bool: return main.is_idle() and main.mode == "main", 12.0)


## Captura y comprueba que ningún botón visible queda cortado por el borde de la pantalla.
func _land_shot(shot_name: String) -> void:
	await _shot(shot_name)
	var area := Rect2(Vector2.ZERO, get_viewport().get_visible_rect().size).grow(3.0)
	var out: Array[String] = []
	for n in main.hud.root.find_children("*", "Button", true, false):
		var b := n as Button
		if not b.is_visible_in_tree() or b.size.x < 2.0 or _in_scroll(b):
			continue
		if not area.encloses(b.get_global_rect()):
			out.append("%s%s" % [b.text if b.text != "" else b.tooltip_text, str(b.get_global_rect())])
	if not out.is_empty():
		_fail("en %s hay botones fuera de la pantalla: %s" % [shot_name, ", ".join(out.slice(0, 4))])


func _in_scroll(c: Node) -> bool:
	var p := c.get_parent()
	while p != null and p != main.hud.root:
		if p is ScrollContainer:
			return true
		p = p.get_parent()
	return false


## Captura y verificación en orientación horizontal (landscape), restaurando el tamaño original.
func _check_landscape() -> void:
	main._place_in("living")
	var orig_size: Vector2i = DisplayServer.window_get_size()
	var can_resize: bool = DisplayServer.get_name() != "headless"
	var target := Vector2i(1170, 540)
	if can_resize:
		DisplayServer.window_set_size(target)
	await _wait(0.25)
	main.hud._apply_responsive_layout()
	await main._fit_camera()
	await _wait(0.55)
	var vp: Vector2 = get_viewport().get_visible_rect().size
	var is_land_vp: bool = vp.x > vp.y
	if is_land_vp and not main.hud.is_landscape():
		_fail("el HUD no se adaptó al modo horizontal (vp=%s)" % str(vp))
	_metrics["landscape"] = {
		"orig_window": [orig_size.x, orig_size.y],
		"viewport": [vp.x, vp.y],
		"hud_landscape": main.hud.is_landscape(),
	}
	await _shot("01e_sala_horizontal")
	if can_resize and orig_size.x > 0 and orig_size.y > 0:
		DisplayServer.window_set_size(orig_size)
		await _wait(0.25)
		main.hud._apply_responsive_layout()
		await main._fit_camera()
		await _wait(0.4)


## Caminata continua lateral tocando bordes (toque rápido NO salta; mantener activa correr) + seguimiento de cámara.
func _check_edge_walk() -> void:
	main._place_in("living")
	await _wait(0.25)
	# Toque rápido en el borde derecho: no debe mover ni saltar de cuarto.
	var qx0: float = main.human.position.x
	var vw: float = main.get_viewport().get_visible_rect().size.x
	var qy: float = clampf(main.hud.top_ui_bottom() + 24.0, 0.0, main.hud.bottom_ui_top() - 24.0)
	var edge_pos := Vector2(vw * 0.94, qy)
	var ev_down := InputEventScreenTouch.new()
	ev_down.index = 0
	ev_down.position = edge_pos
	ev_down.pressed = true
	main._unhandled_input(ev_down)
	await _wait(0.08)
	var ev_up := InputEventScreenTouch.new()
	ev_up.index = 0
	ev_up.position = edge_pos
	ev_up.pressed = false
	main._unhandled_input(ev_up)
	await _wait(0.35)
	var quick_dx: float = absf(main.human.position.x - qx0)
	var quick_room: String = main.room
	if quick_dx > 0.05 or quick_room != "living" or bool(main._nav_active) or int(main._edge_pending_dir) != 0:
		_fail("toque rápido en el borde movió o saltó de cuarto (dx=%.2f, room=%s, active=%s, pending=%d)" % [quick_dx, quick_room, str(main._nav_active), int(main._edge_pending_dir)])
	# Mantener borde: camina, activa correr y frena al soltar.
	var x0: float = main.human.position.x
	var cam_x0: float = main.cam.follow_x
	main._start_edge_walk(1)
	await _wait(1.05)
	var x1: float = main.human.position.x
	var cam_x1: float = main.cam.follow_x
	var ran: bool = bool(main._nav_running)
	var dx: float = x1 - x0
	var dcam: float = cam_x1 - cam_x0
	_metrics["edge_walk"] = {
		"quick_dx": snappedf(quick_dx, 0.01),
		"x0": snappedf(x0, 0.01),
		"x1": snappedf(x1, 0.01),
		"dx": snappedf(dx, 0.01),
		"cam_dx": snappedf(dcam, 0.01),
		"running": ran,
		"room_during": main.room,
	}
	if dx < 0.35:
		_fail("caminar hacia el borde derecho casi no desplaza al personaje (dx=%.2f m)" % dx)
	if dcam < 0.25:
		_fail("la cámara no sigue al personaje al caminar hacia el borde (cam_dx=%.2f m)" % dcam)
	if not ran:
		_fail("mantener el borde > 0.35 s no activa correr")
	await _shot("01f_caminata_borde")
	main._stop_edge_walk()
	await _wait(0.4)
	if bool(main._nav_running):
		_fail("al soltar el borde sigue corriendo")
	if main.human.position.x < House.room_x("bath") - 0.01 or main.human.position.x > House.room_x("patio") + 0.01:
		_fail("la caminata se salió de los límites bath..patio (%.2f)" % main.human.position.x)
	# Cambio de cuarto con flecha: no teletransporta en el primer fotograma.
	main._place_in("living")
	await _wait(0.2)
	var sx0: float = main.human.position.x
	main.step_room(-1)
	await get_tree().process_frame
	var jump_step: float = absf(main.human.position.x - sx0)
	if jump_step > 0.25:
		_fail("step_room teletransportó al personaje (%.2f m en 1 frame)" % jump_step)
	main._cancel_manual_nav()


## Interacciones directas 3D en Sala (corneta, PC, TV) y Patio (pelota).
func _check_direct_3d_hits() -> void:
	main._place_in("living")
	await _wait(0.4)
	var cx: float = House.room_x("living")
	var info := {}
	# 1. PC directa en 3D (encuadre unificado living_wide == full: paneo en 9:16).
	main.cam.set_follow_x(cx + 0.9)
	await _wait(0.25)
	var pc_pos := Vector3(cx + 1.48, 1.0, House.BACK_Z + 0.23)
	var pc_sp: Vector2 = main.cam.unproject_position(pc_pos)
	main.tap(pc_sp)
	await _wait(0.15)
	info["pc_tap_mode"] = main.mode
	if main.mode != "pc":
		_fail("tocar la PC en 3D no abre la PC (mode=%s)" % main.mode)
	else:
		main.close_immersive()
	await _wait(0.2)
	# 2. TV directa en 3D (paneo izquierdo para incluir TV y corneta en 9:16).
	main.cam.set_follow_x(cx - 0.9)
	await _wait(0.25)
	var tv_pos := Vector3(cx - 1.12, 0.8, House.BACK_Z + 0.23)
	var tv_sp: Vector2 = main.cam.unproject_position(tv_pos)
	main.tap(tv_sp)
	await _wait(0.15)
	info["tv_tap_mode"] = main.mode
	if main.mode != "tv":
		_fail("tocar la TV en 3D no abre la TV (mode=%s)" % main.mode)
	else:
		main.close_immersive()
	await _wait(0.2)
	# 3. Corneta 3D (speaker_hit si existe + toggle de baile).
	var has_sp_hit: bool = main.house.has_method("speaker_hit")
	info["has_speaker_hit"] = has_sp_hit
	if has_sp_hit:
		main.cam.set_follow_x(cx - 0.9)
		await _wait(0.25)
		var sp_world := Vector3(cx - 1.48, 0.34, House.BACK_Z + 0.62)
		if main.house.get("speaker_node") != null:
			sp_world = (main.house.speaker_node as Node3D).global_position + Vector3(0.0, 0.23, 0.0)
		var sp_screen: Vector2 = main.cam.unproject_position(sp_world)
		var sp_orig: Vector3 = main.cam.project_ray_origin(sp_screen)
		var sp_dir: Vector3 = main.cam.project_ray_normal(sp_screen)
		var sp_ok: bool = bool(main.house.call("speaker_hit", sp_orig, sp_dir))
		info["speaker_hit_probe"] = sp_ok
		if not sp_ok:
			_fail("house.speaker_hit no detecta la corneta 3D de la Sala")
	main._start_dance()
	info["dance_toggle_on"] = main.mode
	if main.mode != "dance":
		_fail("_start_dance no entra en modo baile (mode=%s)" % main.mode)
	main._start_dance()
	info["dance_toggle_off"] = main.mode
	if main.mode != "main":
		_fail("_start_dance no sale de modo baile al volver a activar (mode=%s)" % main.mode)
	main.cam.set_follow_x(cx)
	await _wait(0.25)
	# 4. Pelota del Patio (patio_ball_hit / set_patio_ball_visible).
	main._place_in("patio")
	await _wait(0.35)
	var has_pb_hit: bool = main.house.has_method("patio_ball_hit")
	var has_pb_vis: bool = main.house.has_method("set_patio_ball_visible")
	info["has_patio_ball_hit"] = has_pb_hit
	info["has_set_patio_ball_visible"] = has_pb_vis
	var energy_saved: float = main.sim.get_need("energy")
	main.sim.needs["energy"] = 0.8
	if has_pb_hit and main.house.get("patio_ball") != null:
		var pb_world: Vector3 = (main.house.patio_ball as Node3D).global_position
		var pb_screen: Vector2 = main.cam.unproject_position(pb_world)
		var pb_orig: Vector3 = main.cam.project_ray_origin(pb_screen)
		var pb_dir: Vector3 = main.cam.project_ray_normal(pb_screen)
		var pb_ok: bool = bool(main.house.call("patio_ball_hit", pb_orig, pb_dir))
		info["patio_ball_hit_probe"] = pb_ok
		if not pb_ok:
			_fail("house.patio_ball_hit no detecta la pelota 3D del patio")
	main._start_play()
	await _wait(0.15)
	if has_pb_vis and main.house.get("patio_ball") != null and (main.house.patio_ball as Node3D).visible:
		_fail("al jugar a la pelota en el patio no se oculta la pelota decorativa")
	if main.mode != "play":
		_fail("no se pudo iniciar el juego de la pelota en el patio")
	main._end_play(0)
	if has_pb_vis and main.house.get("patio_ball") != null and not (main.house.patio_ball as Node3D).visible:
		_fail("al terminar de jugar no vuelve a mostrarse la pelota decorativa del patio")
	main.sim.needs["energy"] = energy_saved
	_metrics["direct_3d"] = info


## Helper: lee si todos los nodos registrados para un adorno están visibles.
func _decor_visible_state(decor_id: String) -> Dictionary:
	var raw_nodes: Variant = main.house.get("_decor_nodes")
	var found := false
	var any_vis := false
	var all_vis := true
	if raw_nodes is Dictionary:
		var entry: Variant = (raw_nodes as Dictionary).get(decor_id, null)
		var nodes: Array = []
		if entry is Array:
			nodes = entry as Array
		elif entry is Node3D:
			nodes = [entry]
		for n: Variant in nodes:
			if n is Node3D:
				found = true
				var vis: bool = (n as Node3D).visible
				any_vis = any_vis or vis
				all_vis = all_vis and vis
	return {"found": found, "any": any_vis, "all": found and all_vis}


## Verificaciones v0.17.0: luces nocturnas por cuarto, decoración limpia,
## hits de muebles/saco de boxeo y habilidades/objetivos.
func _check_v017() -> void:
	main._place_in("living")
	var cx: float = House.room_x("living")
	main.cam.set_follow_x(cx)
	await _wait(0.35)

	# 1. Iluminación nocturna en los 5 cuartos + interruptor + dormir solo apaga dormitorio.
	var prev_tod: String = str(main.time_of_day)
	var saved_lights: Dictionary = (main.room_lights as Dictionary).duplicate()
	var lights_all_on := true
	var lights_before := {}
	for rid: String in House.ROOMS:
		var on: bool = main.house.is_room_light_on(rid)
		lights_before[rid] = on
		if not on:
			lights_all_on = false
	if not lights_all_on:
		_fail("las luces de los 5 cuartos no inician encendidas (%s)" % str(lights_before))
	main.set_weather_state("night")
	await _wait(0.45)
	await _shot("24_noche_luces")
	var sw_off_ret: bool = main.toggle_room_light("living")
	var sw_off_state: bool = main.house.is_room_light_on("living")
	var sw_on_ret: bool = main.toggle_room_light("living")
	var sw_on_state: bool = main.house.is_room_light_on("living")
	if sw_off_ret or sw_off_state:
		_fail("toggle_room_light('living') no apaga la luz de la Sala (ret=%s, state=%s)" % [str(sw_off_ret), str(sw_off_state)])
	if not sw_on_ret or not sw_on_state:
		_fail("toggle_room_light('living') no vuelve a encender la luz de la Sala (ret=%s, state=%s)" % [str(sw_on_ret), str(sw_on_state)])
	main._start_sleep_lights()
	var bed_sleep_on: bool = main.house.is_room_light_on("bedroom")
	var living_sleep_on: bool = main.house.is_room_light_on("living")
	var others_sleep_on: bool = main.house.is_room_light_on("bath") and main.house.is_room_light_on("kitchen") and main.house.is_room_light_on("patio")
	if bed_sleep_on:
		_fail("dormir no apaga la luz del dormitorio")
	if not living_sleep_on or not others_sleep_on:
		_fail("dormir debe apagar SOLO dormitorio (living=%s, otros=%s)" % [str(living_sleep_on), str(others_sleep_on)])
	main._end_sleep_lights()
	var bed_wake_on: bool = main.house.is_room_light_on("bedroom")
	if not bed_wake_on:
		_fail("al despertar no se restaura la luz del dormitorio")
	for rid: String in House.ROOMS:
		main.room_lights[rid] = bool(saved_lights.get(rid, true))
	if main.house.has_method("set_room_lights_state"):
		main.house.call("set_room_lights_state", main.room_lights)
	main.set_weather_state(prev_tod)
	await _wait(0.2)
	_metrics["night_lights"] = {
		"all_on_night": lights_all_on,
		"living_toggle_off": not sw_off_state,
		"living_toggle_on": sw_on_state,
		"sleep_dims_only_bedroom": (not bed_sleep_on) and living_sleep_on and others_sleep_on,
		"wake_restores_bedroom": bed_wake_on,
	}

	# 2. Catálogo de decoración (casa limpia por defecto: cat_statue oculto hasta comprar/colocar).
	var coins_before: int = main.sim.coins
	var owned_before: Array[String] = main.owned_decor.duplicate()
	var placed_before: Array[String] = main.placed_decor.duplicate()
	var cat_init: Dictionary = _decor_visible_state("cat_statue")
	var cat_found: bool = bool(cat_init["found"])
	var cat_vis0: bool = bool(cat_init["any"])
	var cat_item: Dictionary = Catalog.decor_by_id("cat_statue")
	var cat_cost: int = CountriesConfig.scaled_price(main.sim.country_id, int(cat_item.get("price", 14)))
	main.sim.coins = maxi(main.sim.coins, cat_cost)
	var bought_cat: bool = main.buy_decor("cat_statue")
	var cat_after_buy: Dictionary = _decor_visible_state("cat_statue")
	var toggled_off: bool = main.toggle_decor_placed("cat_statue")
	var cat_after_off: Dictionary = _decor_visible_state("cat_statue")
	var toggled_on: bool = main.toggle_decor_placed("cat_statue")
	var cat_after_on: Dictionary = _decor_visible_state("cat_statue")
	if not cat_found:
		_fail("house._decor_nodes no registra 'cat_statue'")
	elif cat_vis0:
		_fail("cat_statue debe iniciar oculto para mantener la casa limpia")
	if not bought_cat or not bool(cat_after_buy["all"]):
		_fail("buy_decor('cat_statue') no muestra el adorno (bought=%s, vis=%s)" % [str(bought_cat), str(cat_after_buy)])
	if toggled_off or bool(cat_after_off["any"]):
		_fail("toggle_decor_placed('cat_statue') no oculta el adorno (ret=%s, vis=%s)" % [str(toggled_off), str(cat_after_off)])
	if not toggled_on or not bool(cat_after_on["all"]):
		_fail("toggle_decor_placed('cat_statue') no vuelve a mostrar el adorno (ret=%s, vis=%s)" % [str(toggled_on), str(cat_after_on)])
	main.owned_decor.clear()
	main.owned_decor.append_array(owned_before)
	main.placed_decor.clear()
	main.placed_decor.append_array(placed_before)
	if main.house.has_method("set_placed_decor"):
		main.house.call("set_placed_decor", main.placed_decor)
	main.sim.coins = coins_before
	main.hud.update_state(main.sim)
	_metrics["decor"] = {
		"found": cat_found,
		"hidden_default": not cat_vis0,
		"bought": bought_cat,
		"vis_after_buy": bool(cat_after_buy["all"]),
		"hidden_after_toggle": (not toggled_off) and (not bool(cat_after_off["any"])),
		"vis_after_restore": toggled_on and bool(cat_after_on["all"]),
	}

	# 3. Hits de muebles (sofá, espejo, interruptor) y saco de boxeo.
	var miss_orig := Vector3(0.0, 5.0, 5.0)
	var miss_dir := Vector3(0.0, 1.0, 0.0)
	var has_sofa_hit: bool = main.house.has_method("sofa_hit")
	var has_mirror_hit: bool = main.house.has_method("mirror_hit")
	var has_switch_hit: bool = main.house.has_method("light_switch_hit")
	var has_bag_hit: bool = main.house.has_method("hit_punching_bag")
	var has_bag_angle: bool = main.house.has_method("get_punching_bag_angle")
	var sofa_miss_ok := false
	var mirror_miss_ok := false
	var switch_hit_val := ""
	var switch_miss_ok := false
	var bag_angle := 0.0
	if not has_sofa_hit:
		_fail("falta house.sofa_hit")
	else:
		var sr: Variant = main.house.call("sofa_hit", miss_orig, miss_dir)
		sofa_miss_ok = (sr is bool and not bool(sr)) or (sr is String and str(sr) == "")
		if not sofa_miss_ok:
			_fail("house.sofa_hit devolvió un resultado inesperado al fallar (%s)" % str(sr))
	if not has_mirror_hit:
		_fail("falta house.mirror_hit")
	else:
		var mr: Variant = main.house.call("mirror_hit", miss_orig, miss_dir)
		mirror_miss_ok = (mr is bool and not bool(mr)) or (mr is String and str(mr) == "")
		if not mirror_miss_ok:
			_fail("house.mirror_hit devolvió un resultado inesperado al fallar (%s)" % str(mr))
	if not has_switch_hit:
		_fail("falta house.light_switch_hit")
	else:
		var sw_pos := Vector3(cx - 2.00, 1.28, House.BACK_Z + 0.024)
		switch_hit_val = str(main.house.call("light_switch_hit", sw_pos + Vector3(0.0, 0.0, 2.0), Vector3(0.0, 0.0, -1.0)))
		var sw_miss: String = str(main.house.call("light_switch_hit", miss_orig, miss_dir))
		switch_miss_ok = sw_miss == ""
		if switch_hit_val != "living" or not switch_miss_ok:
			_fail("house.light_switch_hit fallo (hit='%s', miss='%s')" % [switch_hit_val, sw_miss])
	if not has_bag_hit or not has_bag_angle:
		_fail("faltan métodos del saco de boxeo (hit=%s, angle=%s)" % [str(has_bag_hit), str(has_bag_angle)])
	else:
		main.house.call("hit_punching_bag", 1.0)
		var a0: float = absf(float(main.house.call("get_punching_bag_angle")))
		await _wait(0.1)
		var a1: float = absf(float(main.house.call("get_punching_bag_angle")))
		bag_angle = maxf(a0, a1)
		if bag_angle <= 0.0001:
			_fail("house.hit_punching_bag(1.0) no mueve get_punching_bag_angle() (%.5f)" % bag_angle)
	_metrics["furniture_hits"] = {
		"sofa_hit": has_sofa_hit and sofa_miss_ok,
		"mirror_hit": has_mirror_hit and mirror_miss_ok,
		"light_switch_hit": has_switch_hit and switch_hit_val == "living" and switch_miss_ok,
		"punching_bag_angle": snappedf(bag_angle, 0.0001),
	}

	# 4. Habilidades, hitos y captura del panel Objetivos & Habilidades.
	var orig_fitness_xp: float = float(main.sim.skills.get("fitness", 0.0))
	var lvl_before: int = main.sim.skill_level("fitness")
	var xp_res: Dictionary = main.sim.add_skill_xp("fitness", 25.0)
	var lvl_after: int = main.sim.skill_level("fitness")
	var skills_ok: bool = lvl_after >= 2 and lvl_after > lvl_before and bool(xp_res.get("leveled_up", false))
	if not skills_ok:
		_fail("add_skill_xp('fitness', 25.0) no sube skill_level >= 2 (antes=%d, despues=%d, res=%s)" % [lvl_before, lvl_after, str(xp_res)])
	_metrics["skills_ok"] = skills_ok
	_metrics["skills_probe"] = {"before": lvl_before, "after": lvl_after, "xp": float(xp_res.get("xp", 0.0))}
	main._refresh_quests()
	main.hud.update_state(main.sim)
	var saved_ms: Variant = main.hud.get("_milestones_data")
	var ms_arr: Array = saved_ms as Array if saved_ms is Array else []
	if main.hud.has_method("set_progress_data"):
		main.hud.call("set_progress_data", main.sim.skills, ms_arr)
	main.hud.open_quests(true)
	if main.hud.has_method("set_quests_tab"):
		main.hud.call("set_quests_tab", "habilidades")
	await _wait(0.4)
	if not main.hud.quests_panel.visible:
		_fail("el panel Objetivos & Habilidades no se abre")
	await _shot("25_objetivos_habilidades")
	if main.hud.has_method("set_quests_tab"):
		main.hud.call("set_quests_tab", "objetivos")
	main.hud.open_quests(false)
	main.sim.skills["fitness"] = orig_fitness_xp
	main._refresh_quests()
	if main.hud.has_method("set_progress_data"):
		main.hud.call("set_progress_data", main.sim.skills, ms_arr)
	main.hud.update_state(main.sim)


## HUD compacto (sin barra gigante de anillos) y sistema de clima con relámpagos.
func _check_hud_and_weather() -> void:
	if main.hud.stats_panel.visible:
		_fail("el panel de Estados empieza abierto")
	main.hud.open_stats(true)
	await _wait(0.25)
	await _shot("01b_estados")
	if main.hud.rings.size() != Biosim.NEEDS.size():
		_fail("faltan anillos en el panel de Estados: %d" % main.hud.rings.size())
	main.hud.open_stats(false)
	main.hud.open_weather(true)
	await _wait(0.2)
	await _shot("01c_clima")
	main.hud.open_weather(false)
	var f0: int = main.house.flash_count
	for wk: String in Catalog.WEATHER_KINDS:
		main.set_weather_state(wk)
		if main.weather_kind() != wk:
			_fail("el clima no cambia a %s" % wk)
	main.set_weather_state("storm")
	await _wait(1.3)
	_metrics["storm_flashes"] = main.house.flash_count - f0
	if main.house.flash_count <= f0:
		_fail("no hay destellos de relámpago durante la tormenta")
	main.set_weather_state("day")


## Primera partida: carrera de origen → mapa con 3 destinos → las 3 escenas de
## nacimiento distintas → validación económica por país → transición a la casa.
func _intro() -> void:
	# 1. Validar diferencias reales en CountriesConfig entre Florida, Cuba y Etiopía.
	var c_report := {}
	for cid: String in CountriesConfig.IDS:
		var payout: Dictionary = CountriesConfig.calc_offline_payout(cid, 3600.0)
		c_report[cid] = {
			"birth_scene": str(CountriesConfig.get_country(cid).get("birth_scene", "")),
			"price_100": CountriesConfig.scaled_price(cid, 100),
			"offline_1h": payout,
			"shop": CountriesConfig.app_enabled(cid, "shop"),
			"slots": CountriesConfig.app_enabled(cid, "slots"),
			"browser": CountriesConfig.app_enabled(cid, "browser"),
			"phone_comidaya": CountriesConfig.app_enabled(cid, "phone_comidaya"),
		}
	_metrics["countries"] = c_report
	var fl_p: int = CountriesConfig.scaled_price("florida", 100)
	var cu_p: int = CountriesConfig.scaled_price("cuba", 100)
	var et_p: int = CountriesConfig.scaled_price("ethiopia", 100)
	if fl_p == cu_p or fl_p == et_p or cu_p == et_p:
		_fail("CountriesConfig.scaled_price no difiere entre los 3 países (%d, %d, %d)" % [fl_p, cu_p, et_p])
	var fl_pay: Dictionary = CountriesConfig.calc_offline_payout("florida", 3600.0)
	var cu_pay: Dictionary = CountriesConfig.calc_offline_payout("cuba", 3600.0)
	var et_pay: Dictionary = CountriesConfig.calc_offline_payout("ethiopia", 3600.0)
	if int(fl_pay.get("coins", 0)) == int(cu_pay.get("coins", 0)) or int(cu_pay.get("coins", 0)) == int(et_pay.get("coins", 0)):
		_fail("CountriesConfig.calc_offline_payout monedas no difieren (%s / %s / %s)" % [str(fl_pay), str(cu_pay), str(et_pay)])
	if int(cu_pay.get("rations", 0)) <= 0:
		_fail("Cuba no entrega raciones periódicas offline (%s)" % str(cu_pay))
	if not CountriesConfig.app_enabled("florida", "phone_comidaya") or CountriesConfig.app_enabled("cuba", "phone_comidaya") or CountriesConfig.app_enabled("ethiopia", "phone_comidaya"):
		_fail("app_enabled(phone_comidaya) incorrecto entre países")
	if not CountriesConfig.app_enabled("florida", "slots") or CountriesConfig.app_enabled("cuba", "slots") or CountriesConfig.app_enabled("ethiopia", "slots"):
		_fail("app_enabled(slots) incorrecto entre países")
	if not CountriesConfig.app_enabled("florida", "shop") or CountriesConfig.app_enabled("ethiopia", "shop"):
		_fail("app_enabled(shop) incorrecto entre Florida y Etiopía")

	# 2. Pantalla IntroOrigin: carrera biológica → mapa clásico con 3 X.
	main.show_origin_intro()
	await _wait(0.8)
	if main.mode != "origin" or main.intro_origin == null:
		_fail("IntroOrigin no se activa al iniciar origen")
	else:
		await _shot("00a_origen_carrera")
		main.intro_origin.skip_to_map()
		await _wait(0.7)
		if main.intro_origin.phase != "map":
			_fail("IntroOrigin.skip_to_map() no pasa a fase map (%s)" % str(main.intro_origin.phase))
		await _shot("00b_origen_mapa")

	# 3. Las 3 escenas de nacimiento distintas según destino.
	var birth_shots := [
		["florida", "modern", "00c_nace_florida"],
		["cuba", "classic", "00d_nace_cuba"],
		["ethiopia", "rural", "00e_nace_etiopia"],
	]
	for entry: Array in birth_shots:
		var cid: String = str(entry[0])
		var want_scene: String = str(entry[1])
		var shot_name: String = str(entry[2])
		main.sim.set_country(cid)
		main.settings["country_id"] = cid
		main.show_intro()
		await _wait(0.9)
		if main.hospital == null or main.hospital.mom == null or main.hospital.baby == null:
			_fail("falta la mamá o el bebé en nacimiento %s" % cid)
		elif main.hospital.current_birth_scene() != want_scene:
			_fail("escena de nacimiento incorrecta para %s (%s != %s)" % [cid, main.hospital.current_birth_scene(), want_scene])
		await _shot(shot_name)

	# 4. Continuar flujo en Florida para mantener las validaciones existentes.
	main.sim.set_country("florida")
	main.settings["country_id"] = "florida"
	main.show_intro()
	await _wait(0.6)
	if not main.hud.hospital_panel.visible:
		_fail("no se ve el panel del hospital")
	var hp: HospitalPanel = main.hud.hospital_panel
	var base := str(main.character_id)
	hp.pick("skin", 2)
	hp.pick("eyes", "4a78a8")
	hp.pick("name", "Alex")
	await _wait(0.4)
	main.hospital_confirm(hp.identity)
	await _until(func() -> bool: return main.intro_step == "done", 10.0)
	_metrics["intro"] = {"name": main._name(), "base": main.character_id, "locked": main.identity_locked,
		"room": main.room, "orig_base": base, "country_id": main.sim.country_id}
	if main.intro_step != "done":
		_fail("la transición del hospital no termina (paso %s)" % main.intro_step)
	if not main.identity_locked:
		_fail("la identidad no queda bloqueada tras confirmar")
	if main._name() != "Alex":
		_fail("no se guarda el nombre elegido")
	if main.mode != "main":
		_fail("tras el hospital no se da el control")
	await _wait(0.8)
	await _shot("00f_intro_hola")
