class_name Autotest
extends Node
## Recorre todas las acciones del juego y guarda capturas e informe para CI.
## Se activa con `-- --autotest [--out=DIR] [--label=X] [--character=lia]` en escritorio
## o con el archivo user://autotest.json en Android (lo crea el script del emulador).

const CONFIG_FILE := "user://autotest.json"
const TIMEOUT := 120.0

var main  # main.gd (sin tipo para evitar dependencia cíclica)
var cfg := {}
var out_dir := ""
var _fps: Array[float] = []
var _shots: Array[String] = []
var _blank_shots: Array[String] = []
var _t := 0.0
var _sample_t := 0.0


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
	if _t > float(cfg.get("timeout", TIMEOUT)):
		_finish(false, "tiempo agotado")


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _shot(shot_name: String) -> void:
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
	sim.coins = 40
	await _wait(3.0)
	await _shot("01_inicio")

	main.tap(main.cam.unproject_position(main.human.chest_global_position()))
	await _wait(0.5)
	await _shot("02_cosquillas")

	main.do_action("eat")
	await _wait(1.2)
	await _shot("03_bandeja")
	main.eat("pizza")
	await _wait(0.75)
	await _shot("04_comiendo")
	await _wait(3.0)

	main.do_action("play")
	await _wait(1.0)
	var ball: BallGame = main.ball
	for i in 6:
		ball.kick(randf_range(-0.6, 0.6))
		await _wait(0.55 if i < 5 else 0.3)
	print("PULSE_DEBUG ball=%s screen=%s" % [main.ball.pos, main.cam.unproject_position(main.ball.pos)])
	await _shot("05_pelota")
	main.do_action("done")
	await _wait(1.5)

	main.do_action("bath")
	await _wait(1.2)
	var center: Vector2 = main.cam.unproject_position(main.human.chest_global_position())
	for i in 40:
		var p := center + Vector2(sin(i * 0.7) * 90.0, cos(i * 0.45) * 160.0)
		main.scrub(p, 30.0)
		await _wait(0.03)
	await _shot("06_baño")
	main.fx.bubbles.emitting = false
	main.do_action("done")
	await _wait(0.6)
	await _shot("07_ducha")
	await _wait(1.8)

	sim.needs["energy"] = 0.3
	main.do_action("sleep")
	await _wait(2.6)
	print("PULSE_DEBUG head_lying=%s bed_x0=%.2f" % [main.human.head_global_position(), main.fx.blanket_x0])
	await _shot("08_dormir")
	main.do_action("done")
	await _wait(2.4)
	await _shot("09_despierto")
	_finish(true, "")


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
	}
	var f := FileAccess.open(out_dir.path_join("report.json"), FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(report, "  "))
		f.close()
	print("PULSE_AUTOTEST_DONE ok=%s fps=%.1f %s" % [ok, avg, reason])
	get_tree().quit(0 if ok else 1)
