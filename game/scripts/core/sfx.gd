class_name Sfx
extends Node
## Sonido del juego. Los .ogg se sintetizan en la CI (tools/gen/synth_sfx.py) y se
## reproducen por dos buses: "Efectos" (pasos, puerta, ducha, risas, clics…) y
## "Ambiente" (brisa y pájaros de día, grillos de noche, lluvia y truenos). Los ambientes se
## cambian con un fundido cruzado. Volúmenes y silencio desde Ajustes.

const DIR := "res://assets/gen/sfx/"
const NAMES := ["step_1", "step_2", "step_3",
	"step_wood_1", "step_wood_2", "step_wood_3",
	"step_tile_1", "step_tile_2", "step_tile_3",
	"step_grass_1", "step_grass_2", "step_grass_3",
	"step_wet_1", "step_wet_2",
	"key", "door_open", "door_close", "shower", "scrub",
	"dry", "chew", "ball", "click", "click_soft", "giggle_hi", "giggle_lo", "amb_day", "amb_night",
	"amb_rain", "thunder", "dance_beat", "slot_lever", "slot_tick", "slot_win", "slot_jackpot",
	"gym_rep", "spank", "plant_water", "xp_startup", "coin",
	"bird_1", "bird_2", "amb_drizzle", "amb_storm", "music_lofi", "music_fit"]
const LOOPS := ["shower", "dry", "amb_day", "amb_night", "amb_rain", "amb_drizzle", "amb_storm",
	"dance_beat", "music_lofi", "music_fit"]
const BUS_FX := "Efectos"
const BUS_AMB := "Ambiente"
const POOL := 8
## Duración (s) del fundido cruzado entre ambientes.
const AMB_FADE := 2.0
## Duración (s) del fundido suave al pausar/reanudar ambiente natural.
const AMB_PAUSE_FADE := 2.5
## Volumen base de la música de TV y factor de atenuación del ambiente mientras suena.
const MUSIC_VOL_DB := -4.0
const MUSIC_FADE := 1.0
const AMB_DUCK_GAIN := 0.22

static var _inst: Sfx
static var vol_fx := 0.8
static var vol_amb := 0.5
static var muted := false

var streams := {}
## Veces que ha sonado cada efecto (lo comprueba el autotest).
var counts := {}
var _pool: Array[AudioStreamPlayer] = []
var _next := 0
var _loops := {}
var _amb: AudioStreamPlayer  # ambiente que entra (o suena)
var _amb_out: AudioStreamPlayer  # ambiente que se va apagando
var _amb_name := ""  # nombre lógico pedido por el juego (p.ej. "amb_day", "amb_rain")
var _amb_profile := ""  # archivo real sonando (p.ej. "amb_drizzle", "amb_storm")
var _amb_active := false  # false durante pausas reales de silencio en día/noche
var _amb_cycle_t := 0.0  # temporizador de ciclo sonido <-> silencio (o cambio de perfil de lluvia)
var _amb_env := 0.0  # envolvente de entrada/salida (0..1)
var _amb_mod := 1.0  # modulación orgánica de volumen (0.68..1.0)
var _amb_duck := 1.0  # atenuación por música de TV (1.0 normal, ~0.22 con música)
var _amb_env_tw: Tween
var _amb_mod_tw: Tween
var _amb_duck_tw: Tween
var _rain_mod_t := 0.0
var _last_weather := ""
var _bird: AudioStreamPlayer  # cantos sueltos de pájaros durante el día
var _bird_t := 8.0
var _thunder: AudioStreamPlayer  # trueno de la tormenta (bus de ambiente)
var _music: AudioStreamPlayer  # música real del canal de TV
var _music_on := false
var _music_track := ""
var _music_tw: Tween
var _last := {}
var _step_i := 0
var _last_step_name := ""


static func instance() -> Sfx:
	return _inst


func _enter_tree() -> void:
	_inst = self
	_setup_buses()
	for n: String in NAMES:
		var path := DIR + n + ".ogg"
		if ResourceLoader.exists(path):
			var st := load(path) as AudioStream
			if st is AudioStreamOggVorbis:
				(st as AudioStreamOggVorbis).loop = n in LOOPS
			streams[n] = st
	for i in POOL:
		var p := AudioStreamPlayer.new()
		p.bus = BUS_FX
		add_child(p)
		_pool.append(p)
	_amb = AudioStreamPlayer.new()
	_amb.bus = BUS_AMB
	add_child(_amb)
	_amb_out = AudioStreamPlayer.new()
	_amb_out.bus = BUS_AMB
	add_child(_amb_out)
	_thunder = AudioStreamPlayer.new()
	_thunder.bus = BUS_AMB
	add_child(_thunder)
	_bird = AudioStreamPlayer.new()
	_bird.bus = BUS_AMB
	add_child(_bird)
	_music = AudioStreamPlayer.new()
	_music.bus = BUS_AMB
	add_child(_music)
	_bird_t = randf_range(6.0, 16.0)
	# Clic en todos los botones de la interfaz, también en los que se creen después.
	get_tree().node_added.connect(_on_node_added)
	apply()


func _process(delta: float) -> void:
	if _amb_name == "":
		return
	if _is_rain_logical(_amb_name):
		_update_rain(delta)
	elif _amb_name == "amb_day" or _amb_name == "amb_night":
		_update_nature(delta)


func _is_rain_logical(sound: String) -> bool:
	return sound == "amb_rain" or sound == "amb_drizzle" or sound == "amb_storm"


func _current_weather() -> String:
	var p := get_parent()
	if p != null and p.has_method("weather_kind"):
		return str(p.call("weather_kind"))
	return ""


func _pick_available(preferred: String, fallback: String) -> String:
	if streams.has(preferred):
		return preferred
	if streams.has(fallback):
		return fallback
	return ""


func _pick_initial_rain_profile(logical: String) -> String:
	if logical == "amb_drizzle":
		return _pick_available("amb_drizzle", "amb_rain")
	if logical == "amb_storm":
		return _pick_available("amb_storm", "amb_rain")
	var w := _current_weather()
	if w == "storm" or w == "hail":
		return _pick_available("amb_storm", "amb_rain")
	return _pick_available("amb_rain", "amb_drizzle")


func _update_nature(delta: float) -> void:
	# Alternancia orgánica entre ambiente suave y pausas reales de silencio.
	_amb_cycle_t -= delta
	if _amb_cycle_t <= 0.0:
		if _amb_active:
			_amb_active = false
			_amb_fade_env(_amb, 0.0, AMB_PAUSE_FADE, true)
			_amb_cycle_t = randf_range(12.0, 28.0)
		else:
			_amb_active = true
			_amb_mod = randf_range(0.76, 1.0)
			_start_profile_on(_amb, _amb_name, randf_range(0.94, 1.06), true)
			_amb_fade_env(_amb, 1.0, AMB_PAUSE_FADE, false)
			_amb_cycle_t = randf_range(14.0, 32.0)

	# Llamadas individuales ocasionales de pájaros durante el día (incluso en pausas de brisa).
	if _amb_name == "amb_day":
		_bird_t -= delta
		if _bird_t <= 0.0:
			_bird_t = randf_range(9.0, 24.0)
			_play_occasional_bird()


func _play_occasional_bird() -> void:
	if muted or vol_amb <= 0.001 or _music_on:
		return
	var opts: Array[String] = []
	if streams.has("bird_1"):
		opts.append("bird_1")
	if streams.has("bird_2"):
		opts.append("bird_2")
	if opts.is_empty():
		return
	var pick: String = opts[randi() % opts.size()]
	var st: AudioStream = streams[pick]
	_bird.stream = st
	_bird.pitch_scale = randf_range(0.90, 1.12)
	_bird.volume_db = randf_range(-14.0, -6.5) + linear_to_db(maxf(_amb_duck, 0.01))
	_bird.play()
	counts[pick] = int(counts.get(pick, 0)) + 1


func _update_rain(delta: float) -> void:
	var w := _current_weather()
	# Si el clima cambia (ej. lluvia -> tormenta), acelera el cambio de perfil.
	if w != "" and w != _last_weather:
		_last_weather = w
		var want := _pick_initial_rain_profile(_amb_name)
		if want != "" and want != _amb_profile:
			_amb_cycle_t = randf_range(20.0, 38.0)
			_crossfade_to_profile(want, 2.2)

	# Modulación viva de volumen y tono para que la lluvia nunca suene monótona.
	_rain_mod_t -= delta
	if _rain_mod_t <= 0.0:
		_rain_mod_t = randf_range(5.0, 11.0)
		var p_lo := 0.99 if w == "hail" else 0.93
		var p_hi := 1.09 if w == "hail" else 1.06
		var g_lo := 0.72 if w == "storm" else 0.66
		var target_pitch := randf_range(p_lo, p_hi)
		var target_mod := randf_range(g_lo, 1.0)
		var dur := randf_range(3.2, 5.5)
		if _amb_mod_tw and _amb_mod_tw.is_valid():
			_amb_mod_tw.kill()
		if _amb.playing:
			_amb_mod_tw = create_tween()
			_amb_mod_tw.set_parallel(true)
			_amb_mod_tw.tween_method(func(v: float) -> void:
				_amb_mod = v
				_sync_amb_db(), _amb_mod, target_mod, dur).set_trans(Tween.TRANS_SINE)
			_amb_mod_tw.tween_property(_amb, "pitch_scale", target_pitch, dur).set_trans(Tween.TRANS_SINE)

	# Alterna suavemente entre llovizna / lluvia / tormenta según el clima actual.
	_amb_cycle_t -= delta
	if _amb_cycle_t <= 0.0:
		var next_profile := _amb_profile
		if _amb_name == "amb_drizzle":
			next_profile = _pick_available("amb_drizzle", "amb_rain")
			_amb_cycle_t = randf_range(20.0, 38.0)
		elif _amb_name == "amb_storm" or w == "storm":
			if _amb_profile == "amb_storm" and randf() < 0.30 and streams.has("amb_rain"):
				next_profile = "amb_rain"
				_amb_cycle_t = randf_range(12.0, 22.0)
			else:
				next_profile = _pick_available("amb_storm", "amb_rain")
				_amb_cycle_t = randf_range(22.0, 40.0)
		elif w == "hail":
			next_profile = _pick_available("amb_storm" if randf() < 0.65 else "amb_rain", "amb_rain")
			_amb_cycle_t = randf_range(18.0, 34.0)
		else:
			if _amb_profile == "amb_rain" and randf() < 0.38 and streams.has("amb_drizzle"):
				next_profile = "amb_drizzle"
				_amb_cycle_t = randf_range(14.0, 28.0)
			else:
				next_profile = _pick_available("amb_rain", "amb_drizzle")
				_amb_cycle_t = randf_range(20.0, 42.0)
		if next_profile != "" and next_profile != _amb_profile:
			_crossfade_to_profile(next_profile, 2.8)


func _exit_tree() -> void:
	if _inst == self:
		_inst = null


func _setup_buses() -> void:
	for bus_name in [BUS_FX, BUS_AMB]:
		if AudioServer.get_bus_index(bus_name) < 0:
			AudioServer.add_bus()
			var i := AudioServer.bus_count - 1
			AudioServer.set_bus_name(i, bus_name)
			AudioServer.set_bus_send(i, "Master")


func _on_node_added(n: Node) -> void:
	if n is BaseButton:
		(n as BaseButton).pressed.connect(func() -> void: Sfx.play("click", -4.0))


## Ajustes guardados: {"vol_fx": 0..1, "vol_amb": 0..1, "mute": bool}.
static func load_settings(s: Dictionary) -> void:
	vol_fx = clampf(float(s.get("vol_fx", vol_fx)), 0.0, 1.0)
	vol_amb = clampf(float(s.get("vol_amb", vol_amb)), 0.0, 1.0)
	muted = bool(s.get("mute", muted))
	if _inst:
		_inst.apply()


static func to_dict() -> Dictionary:
	return {"vol_fx": vol_fx, "vol_amb": vol_amb, "mute": muted}


func apply() -> void:
	for pair in [[BUS_FX, vol_fx], [BUS_AMB, vol_amb]]:
		var i := AudioServer.get_bus_index(pair[0])
		if i < 0:
			continue
		var v: float = pair[1]
		AudioServer.set_bus_volume_db(i, linear_to_db(maxf(v, 0.0001)))
		AudioServer.set_bus_mute(i, muted or v <= 0.001)


## Volumen efectivo de un bus (0 si está silenciado), para el autotest.
static func bus_level(bus_name: String) -> float:
	var i := AudioServer.get_bus_index(bus_name)
	if i < 0 or AudioServer.is_bus_mute(i):
		return 0.0
	return db_to_linear(AudioServer.get_bus_volume_db(i))


## Efecto suelto. Ignora repeticiones del mismo sonido en menos de gap_ms.
static func play(sound: String, volume_db := 0.0, pitch := 1.0, gap_ms := 60) -> void:
	if _inst == null or not _inst.streams.has(sound):
		return
	var now := Time.get_ticks_msec()
	if now - int(_inst._last.get(sound, -100000)) < gap_ms:
		return
	_inst._last[sound] = now
	_inst.counts[sound] = int(_inst.counts.get(sound, 0)) + 1
	var p := _inst._pool[_inst._next]
	_inst._next = (_inst._next + 1) % POOL
	p.stream = _inst.streams[sound]
	p.volume_db = volume_db
	p.pitch_scale = pitch
	p.play()


## Trueno sutil tras un relámpago (por el bus de ambiente, con variación de tono:
## cuanto más lejos, más grave y flojo).
static func thunder(distance := 0.5) -> void:
	if _inst == null or not _inst.streams.has("thunder"):
		return
	_inst.counts["thunder"] = int(_inst.counts.get("thunder", 0)) + 1
	var p := _inst._thunder
	p.stream = _inst.streams["thunder"]
	p.volume_db = lerpf(-3.0, -12.0, clampf(distance, 0.0, 1.0))
	p.pitch_scale = lerpf(1.05, 0.8, clampf(distance, 0.0, 1.0)) * randf_range(0.95, 1.05)
	p.play()


## Paso: alterna las tres variantes con un poco de variación de tono.
static func step() -> void:
	if _inst == null:
		return
	_inst._step_i = (_inst._step_i + 1 + randi() % 2) % 3
	play("step_%d" % (_inst._step_i + 1), -6.0, randf_range(0.92, 1.08))


## Paso por superficie ("wood", "tile", "grass", "wet") con fallback limpio a step_1/2/3.
## Nunca repite la misma variante dos veces seguidas y ajusta timbre/volumen según calzado.
static func play_step(surface: String, has_shoes := true, gain_db := 0.0) -> void:
	if _inst == null:
		return
	var wanted: Array[String] = []
	match surface:
		"wood":
			wanted = ["step_wood_1", "step_wood_2", "step_wood_3"]
		"tile":
			wanted = ["step_tile_1", "step_tile_2", "step_tile_3"]
		"grass":
			wanted = ["step_grass_1", "step_grass_2", "step_grass_3"]
		"wet":
			wanted = ["step_wet_1", "step_wet_2"]
	var avail: Array[String] = []
	for s_name: String in wanted:
		if _inst.streams.has(s_name):
			avail.append(s_name)
	if avail.is_empty():
		for s_name: String in ["step_1", "step_2", "step_3"]:
			if _inst.streams.has(s_name):
				avail.append(s_name)
	if avail.is_empty():
		return
	var pool: Array[String] = []
	for s_name: String in avail:
		if s_name != _inst._last_step_name:
			pool.append(s_name)
	if pool.is_empty():
		pool = avail
	var pick: String = pool[randi() % pool.size()]
	_inst._last_step_name = pick
	var vol_db: float = -6.0 + gain_db + randf_range(-1.5, 1.5)
	var pitch: float = randf_range(1.00, 1.10)
	if not has_shoes:
		vol_db -= 4.0
		pitch = randf_range(0.90, 1.02)
	play(pick, vol_db, pitch, 55)


static func giggle(gender: String) -> void:
	# Las dos risas comparten pausa: no se solapan ni se repiten sin parar al frotar.
	if _inst == null or Time.get_ticks_msec() - int(_inst._last.get("giggle", -100000)) < 1100:
		return
	_inst._last["giggle"] = Time.get_ticks_msec()
	play("giggle_lo" if gender == "m" else "giggle_hi", -2.0, randf_range(0.96, 1.06))


## Efecto en bucle (ducha, toalla): se enciende y apaga con un fundido corto.
static func set_loop(sound: String, on: bool, volume_db := 0.0) -> void:
	if _inst == null or not _inst.streams.has(sound):
		return
	var p: AudioStreamPlayer = _inst._loops.get(sound)
	if on:
		if p == null:
			p = AudioStreamPlayer.new()
			p.bus = BUS_FX
			p.stream = _inst.streams[sound]
			_inst.add_child(p)
			_inst._loops[sound] = p
		if p.has_meta("fade"):
			var old: Tween = p.get_meta("fade")
			if old and old.is_valid():
				old.kill()
			p.remove_meta("fade")
		p.volume_db = volume_db
		if not p.playing:
			p.play()
			_inst.counts[sound] = int(_inst.counts.get(sound, 0)) + 1
	elif p and p.playing:
		# Se llama cada fotograma: un solo fundido a la vez.
		if p.has_meta("fade") and (p.get_meta("fade") as Tween).is_valid():
			return
		var tw := p.create_tween()
		tw.tween_property(p, "volume_db", -40.0, 0.3)
		tw.tween_callback(p.stop)
		p.set_meta("fade", tw)


static func is_looping(sound: String) -> bool:
	if _inst == null:
		return false
	var p: AudioStreamPlayer = _inst._loops.get(sound)
	return p != null and p.playing


## Fondo: "amb_day", "amb_night", "amb_rain" ("amb_drizzle"/"amb_storm") o "" para quitarlo.
## El anterior se apaga mientras entra el nuevo (fundido cruzado de potencia constante).
static func ambient(sound: String) -> void:
	if _inst == null or sound == _inst._amb_name:
		return
	_inst._amb_name = sound
	var s := _inst
	if sound == "":
		if s._amb_mod_tw and s._amb_mod_tw.is_valid():
			s._amb_mod_tw.kill()
		s._amb_active = false
		s._amb_profile = ""
		s._amb_cycle_t = 0.0
		var old_empty := s._amb
		s._amb = s._amb_out
		s._amb_out = old_empty
		s._amb_fade_out_player(old_empty, AMB_FADE)
		s._amb_fade_env(s._amb, 0.0, AMB_FADE, true)
		return
	var profile := sound
	if s._is_rain_logical(sound):
		s._last_weather = s._current_weather()
		profile = s._pick_initial_rain_profile(sound)
		s._amb_cycle_t = randf_range(18.0, 36.0)
		s._rain_mod_t = randf_range(4.0, 9.0)
	else:
		s._amb_cycle_t = randf_range(14.0, 32.0)
		if sound == "amb_day":
			s._bird_t = randf_range(5.0, 14.0)
	if profile == "" or not s.streams.has(profile):
		s._amb_active = false
		s._amb_profile = ""
		s._amb_fade_out_player(s._amb, AMB_FADE)
		return
	s.counts[sound] = int(s.counts.get(sound, 0)) + 1
	if profile != sound:
		s.counts[profile] = int(s.counts.get(profile, 0)) + 1
	s._amb_active = true
	s._amb_mod = randf_range(0.80, 1.0)
	s._crossfade_to_profile(profile, AMB_FADE)


func _crossfade_to_profile(profile: String, fade_sec: float) -> void:
	if not streams.has(profile):
		return
	if _amb_mod_tw and _amb_mod_tw.is_valid():
		_amb_mod_tw.kill()
	var old := _amb
	_amb = _amb_out
	_amb_out = old
	_amb_fade_out_player(old, fade_sec)
	_amb_profile = profile
	_start_profile_on(_amb, profile, randf_range(0.95, 1.05), false)
	_amb_fade_env(_amb, 1.0, fade_sec, false)


func _start_profile_on(p: AudioStreamPlayer, profile: String, pitch: float, random_offset: bool) -> void:
	_kill_fade(p)
	var st: AudioStream = streams[profile]
	p.stream = st
	p.pitch_scale = pitch
	_amb_env = 0.0
	p.volume_db = -60.0
	var offset := 0.0
	if random_offset and st != null:
		offset = randf_range(0.0, maxf(0.0, st.get_length() - 1.5))
	p.play(offset)


func _sync_amb_db() -> void:
	if _amb == null:
		return
	var g := _amb_env * _amb_duck * _amb_mod
	_amb.volume_db = linear_to_db(maxf(g, 0.0001))


static func _kill_fade(p: AudioStreamPlayer) -> void:
	if p != null and p.has_meta("fade"):
		var old: Tween = p.get_meta("fade")
		if old and old.is_valid():
			old.kill()
		p.remove_meta("fade")


func _amb_fade_out_player(p: AudioStreamPlayer, fade_sec: float) -> void:
	_kill_fade(p)
	if p == null or not p.playing:
		return
	var from := db_to_linear(p.volume_db)
	var tw := p.create_tween()
	tw.tween_method(func(v: float) -> void: p.volume_db = linear_to_db(maxf(v, 0.0001)), from, 0.0, fade_sec) \
			.set_trans(Tween.TRANS_SINE)
	tw.tween_callback(p.stop)
	p.set_meta("fade", tw)


## Lleva la envolvente _amb_env de p hasta goal en fade_sec segundos (curva seno).
func _amb_fade_env(p: AudioStreamPlayer, goal: float, fade_sec: float, stop_on_zero: bool) -> void:
	if _amb_env_tw and _amb_env_tw.is_valid():
		_amb_env_tw.kill()
	if p == null or not p.playing:
		_amb_env = goal
		return
	var from := _amb_env
	_amb_env_tw = create_tween()
	_amb_env_tw.tween_method(func(v: float) -> void:
		_amb_env = v
		_sync_amb_db(), from, goal, fade_sec).set_trans(Tween.TRANS_SINE)
	if stop_on_zero and goal <= 0.0:
		_amb_env_tw.tween_callback(p.stop)


func _set_amb_duck(goal: float, dur: float) -> void:
	if _amb_duck_tw and _amb_duck_tw.is_valid():
		_amb_duck_tw.kill()
	var from := _amb_duck
	_amb_duck_tw = create_tween()
	_amb_duck_tw.tween_method(func(v: float) -> void:
		_amb_duck = v
		_sync_amb_db(), from, goal, dur).set_trans(Tween.TRANS_SINE)


## Música del canal de música / ejercicio de la TV. Fail-safe si track no existe o no está cargado.
## Mientras suena, atenúa suavemente el ambiente de fondo y respeta muted y vol_amb.
static func set_tv_music(on: bool, track := "music_lofi") -> void:
	if _inst == null:
		return
	var s := _inst
	if not on or not s.streams.has(track):
		if s._music_on or s._music.playing:
			s._music_on = false
			s._music_track = ""
			if s._music_tw and s._music_tw.is_valid():
				s._music_tw.kill()
			var from_m := db_to_linear(s._music.volume_db)
			s._music_tw = s.create_tween()
			s._music_tw.tween_method(func(v: float) -> void:
				s._music.volume_db = linear_to_db(maxf(v, 0.0001)), from_m, 0.0, MUSIC_FADE).set_trans(Tween.TRANS_SINE)
			s._music_tw.tween_callback(s._music.stop)
			s._set_amb_duck(1.0, 1.2)
		return
	if s._music_on and s._music_track == track and s._music.playing:
		return
	s._music_on = true
	s._music_track = track
	s.counts[track] = int(s.counts.get(track, 0)) + 1
	if s._music_tw and s._music_tw.is_valid():
		s._music_tw.kill()
	var target_lin := db_to_linear(MUSIC_VOL_DB)
	var st: AudioStream = s.streams[track]
	if s._music.playing and s._music.stream != st:
		# Cambio suave de pista (ej. de music_lofi a music_fit).
		var from_old := db_to_linear(s._music.volume_db)
		s._music_tw = s.create_tween()
		s._music_tw.tween_method(func(v: float) -> void:
			s._music.volume_db = linear_to_db(maxf(v, 0.0001)), from_old, 0.0, 0.45).set_trans(Tween.TRANS_SINE)
		s._music_tw.tween_callback(func() -> void:
			s._music.stream = st
			s._music.volume_db = -60.0
			s._music.play())
		s._music_tw.tween_method(func(v: float) -> void:
			s._music.volume_db = linear_to_db(maxf(v, 0.0001)), 0.0, target_lin, MUSIC_FADE).set_trans(Tween.TRANS_SINE)
	else:
		s._music.stream = st
		if not s._music.playing:
			s._music.volume_db = -60.0
			s._music.play()
		var from_cur := db_to_linear(s._music.volume_db)
		s._music_tw = s.create_tween()
		s._music_tw.tween_method(func(v: float) -> void:
			s._music.volume_db = linear_to_db(maxf(v, 0.0001)), from_cur, target_lin, MUSIC_FADE).set_trans(Tween.TRANS_SINE)
	s._set_amb_duck(AMB_DUCK_GAIN, MUSIC_FADE)


static func ambient_name() -> String:
	return _inst._amb_name if _inst else ""


static func loaded() -> int:
	return _inst.streams.size() if _inst else 0
