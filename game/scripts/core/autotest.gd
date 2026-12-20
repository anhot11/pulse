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
const ARM_CLIP_MAX := 0.012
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
	_t += delta
	_sample_t += delta
	if _sample_t >= 0.5:
		_sample_t = 0.0
		_fps.append(Engine.get_frames_per_second())
	if _clip_phase != "" and main and main.human:
		_clip[_clip_phase] = maxf(float(_clip.get(_clip_phase, 0.0)), float(main.human.arm_clip))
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
	sim.needs = {"hunger": 0.38, "energy": 0.72, "hygiene": 0.3, "fun": 0.55}
	sim.coins = 60
	await _wait(3.0)
	_check_outfit("inicio")
	_check_feet("inicio")
	await _shot("01_sala")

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

	# Pelota en la sala: nunca en A-pose mientras juega.
	main.do_action("play")
	await _until(func() -> bool: return main.mode == "play", 8.0)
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
	# La pelota en el aire, dentro del plano.
	ball.start()
	await _wait(0.2)
	ball.kick(0.2)
	await _wait(0.2)
	await _shot("03_pelota")
	main.do_action("done")
	await _wait(1.2)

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
	await _until(func() -> bool: return main.mode == "main", 10.0)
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
	await _shot("09_armario_arriba")
	var g: String = main.human.gender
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
	await _shot("10_armario_cuerpo")
	main.hud.select_wardrobe_tab("full_body")
	var fulls := Wardrobe.for_slot("full_body", g)
	for id in fulls:
		main._on_wardrobe("equip", id)
		_check_outfit("full:" + id)
		await _wait(0.05)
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
	main.hud.select_wardrobe_tab("footwear")
	await _wait(1.0)
	await _shot("10b_armario_pies")
	main.hud.select_wardrobe_tab("hair")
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
	main.hud.select_wardrobe_tab("persona")
	await _wait(1.0)
	await _shot("12_armario_cara")
	main.hud.select_wardrobe_tab("bottom")
	for k in 30:
		main.rotate_wardrobe(9.0)
		await _wait(0.03)
	await _wait(0.4)
	await _shot("13_armario_giro")
	main._on_wardrobe("hair_color", "natural")
	main._on_wardrobe("close", null)
	await _wait(1.0)

	# Dormir: camina a la cama, se acuesta y se tapa.
	sim.needs["energy"] = 0.3
	main.do_action("sleep")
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
	await _until(func() -> bool: return main.mode == "main", 10.0)
	await _wait(1.2)
	await _shot("15_despierto")
	await _until(func() -> bool: return main.is_idle(), 10.0)
	_metrics["awake_set"] = main.human.current_set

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
	main.do_action("done")
	await _wait(0.9)
	await _shot("18_aclarado")
	await _until(func() -> bool: return main.bath_step == "dry", 6.0)
	await _wait(1.0)
	await _shot("19_secado")
	await _until(func() -> bool: return main.mode == "main", 6.0)
	await _wait(1.5)
	await _shot("20_baño")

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
	for i in 90:
		await get_tree().process_frame
		cpu.append((Performance.get_monitor(Performance.TIME_PROCESS)
			+ Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)) * 1000.0)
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
	_metrics["ultra_low_split_ms"] = {"process": Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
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
	main._on_setting("preset", Graphics.HIGH)
	await _wait(1.0)
	await _shot("22_alto")
	main._on_setting("show_fps", true)
	main.hud.open_settings(true)
	await _wait(0.5)
	await _shot("23_ajustes")
	main.hud.open_settings(false)
	_finish(_errors.is_empty(), "; ".join(_errors))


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
	var feet: Dictionary = _metrics.get("feet", {})
	feet[tag] = n
	_metrics["feet"] = feet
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
