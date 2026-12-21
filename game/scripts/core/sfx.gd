class_name Sfx
extends Node
## Sonido del juego. Los .ogg se sintetizan en la CI (tools/gen/synth_sfx.py) y se
## reproducen por dos buses: "Efectos" (pasos, puerta, ducha, risas, clics…) y
## "Ambiente" (brisa y pájaros de día, grillos de noche, lluvia y truenos). Los ambientes se
## cambian con un fundido cruzado. Volúmenes y silencio desde Ajustes.

const DIR := "res://assets/gen/sfx/"
const NAMES := ["step_1", "step_2", "step_3", "key", "door_open", "door_close", "shower", "scrub",
	"dry", "chew", "ball", "click", "click_soft", "giggle_hi", "giggle_lo", "amb_day", "amb_night",
	"amb_rain", "thunder", "dance_beat", "slot_lever", "slot_tick", "slot_win", "slot_jackpot",
	"gym_rep", "spank", "plant_water", "xp_startup", "coin"]
const LOOPS := ["shower", "dry", "amb_day", "amb_night", "amb_rain", "dance_beat"]
const BUS_FX := "Efectos"
const BUS_AMB := "Ambiente"
const POOL := 8
## Duración (s) del fundido cruzado entre ambientes.
const AMB_FADE := 2.0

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
var _amb_name := ""
var _thunder: AudioStreamPlayer  # trueno de la tormenta (bus de ambiente)
var _last := {}
var _step_i := 0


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
	# Clic en todos los botones de la interfaz, también en los que se creen después.
	get_tree().node_added.connect(_on_node_added)
	apply()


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


## Fondo: "amb_day", "amb_night", "amb_rain" o "" para quitarlo. El anterior se
## apaga mientras entra el nuevo (fundido cruzado de potencia constante).
static func ambient(sound: String) -> void:
	if _inst == null or sound == _inst._amb_name:
		return
	_inst._amb_name = sound
	var s := _inst
	# El que sonaba pasa a apagarse; el otro reproductor recibe el nuevo ambiente.
	var old := s._amb
	s._amb = s._amb_out
	s._amb_out = old
	s._amb_fade(old, 0.0)
	if sound == "" or not s.streams.has(sound):
		s._amb_fade(s._amb, 0.0)
		return
	var p := s._amb
	_kill_fade(p)
	p.stream = s.streams[sound]
	p.volume_db = -60.0
	p.play()
	s._amb_fade(p, 1.0)
	s.counts[sound] = int(s.counts.get(sound, 0)) + 1


static func _kill_fade(p: AudioStreamPlayer) -> void:
	if p.has_meta("fade"):
		var old: Tween = p.get_meta("fade")
		if old and old.is_valid():
			old.kill()
		p.remove_meta("fade")


## Lleva la ganancia lineal de p hasta goal (0 = parar al terminar) en AMB_FADE s. La
## curva seno en amplitud mantiene casi constante la potencia de la mezcla.
func _amb_fade(p: AudioStreamPlayer, goal: float) -> void:
	_kill_fade(p)
	if not p.playing:
		return
	var from := db_to_linear(p.volume_db)
	var tw := p.create_tween()
	tw.tween_method(func(v: float) -> void: p.volume_db = linear_to_db(maxf(v, 0.001)), from, goal, AMB_FADE) \
			.set_trans(Tween.TRANS_SINE)
	if goal <= 0.0:
		tw.tween_callback(p.stop)
	p.set_meta("fade", tw)


static func ambient_name() -> String:
	return _inst._amb_name if _inst else ""


static func loaded() -> int:
	return _inst.streams.size() if _inst else 0
