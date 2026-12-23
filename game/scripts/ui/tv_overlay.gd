class_name TvOverlay
extends Control
## Modo TV inmersivo: Smart TV enmarcada en la MITAD SUPERIOR de la pantalla (chasis mate
## oscuro con LED verde), pantalla con shader animado por canal de 5 programas largos:
##   1 Noticias Pulse  · 2 Fit TV (rutina) · 3 El Clima (radar real)
##   4 Comiquita (episodio multi-escena)   · 5 Música Pulse (vinilo + audio lo-fi)
## La mitad inferior queda libre para ver al personaje sentado en el sofá.

signal channel_changed(channel_id: String)
signal closed

const TV_SHADER := preload("res://shaders/tv_screen.gdshader")

const CHANNELS := [
	{"id": "news", "name": "1 · Noticias Pulse", "color": Color("d23a3a"), "music": ""},
	{"id": "fit", "name": "2 · Fit TV", "color": Color("1fb59e"), "music": "music_fit"},
	{"id": "weather", "name": "3 · El Clima", "color": Color("2f9e74"), "music": ""},
	{"id": "cartoon", "name": "4 · Comiquita", "color": Color("ee8f2d"), "music": ""},
	{"id": "music", "name": "5 · Música Pulse", "color": Color("b04ad8"), "music": "music_lofi"},
]

const NEWS_HEADLINES := [
	"ÚLTIMA HORA: El barrio celebra la inauguración del nuevo patio con macetas y fuentes.",
	"MODA: Llegan los nuevos tonos pastel y vestidos de verano a la tienda Pulse.",
	"DEPORTE: Gran reto matinal de Fit TV en el canal 2 — ¡5 ejercicios para activar el día!",
	"CULTURA: Estreno hoy en el canal 4 de «La pelota viajera», episodio completo animado.",
	"MÚSICA: Sesión chill continua de Studio Pulse en el canal 5 con nuevos vinilos nocturnos.",
]

const OFFICIAL_HEADLINES := [
	"BOLETÍN OFICIAL: Horarios comunitarios de servicios y mantenimiento de la red local.",
	"AVISO VECINAL: Distribución periódica de productos básicos en la bodega de la zona.",
	"CULTURA: Encuentro local de música y lectura en el centro comunitario.",
	"PREVENCIÓN: Siga las actualizaciones meteorológicas oficiales para el resto de la semana.",
]

const LIMITED_HEADLINES := [
	"SEÑAL LOCAL: Resumen comunitario · transmisión intermitente según la energía disponible.",
	"ENTORNO RURAL: Recomendaciones de agua, huerta familiar y cuidado comunitario.",
	"MÚSICA REGIONAL: Selección de melodías locales en horario vespertino.",
	"AVISO TÉCNICO: Próximo boletín disponible al restablecerse el enlace.",
]

const FIT_ROUTINE := [
	{"name": "Jumping Jacks", "reps": 10, "tip": "Salta abriendo brazos y piernas con ritmo constante."},
	{"name": "Sentadillas", "reps": 8, "tip": "Baja despacio con la espalda recta y exhala al subir."},
	{"name": "Elevación de brazos", "reps": 10, "tip": "Eleva ambos brazos controlando la respiración."},
	{"name": "Zancadas", "reps": 8, "tip": "Alterna cada pierna manteniendo el equilibrio."},
	{"name": "Estiramientos", "reps": 6, "tip": "Inclínate suavemente a cada lado y relaja los hombros."},
]

const CARTOON_SCENES := [
	{"title": "Pradera soleada", "text": "Ep. 4 «La pelota viajera» · Escena 1/4: El gatito sale a jugar bajo el sol sonriente."},
	{"title": "Parque de la tarde", "text": "Ep. 4 «La pelota viajera» · Escena 2/4: Saltos alegres entre árboles y flores."},
	{"title": "Colina al atardecer", "text": "Ep. 4 «La pelota viajera» · Escena 3/4: La pelota rueda frente al cielo dorado."},
	{"title": "Noche mágica", "text": "Ep. 4 «La pelota viajera» · Escena 4/4: ¡Luciérnagas y una estrella fugaz iluminan el juego!"},
]

const MUSIC_TRACKS := [
	"♪  «Luces de lluvia» — Studio Pulse (Lo-Fi Nocturno)  ♪",
	"♪  «Atardecer en cinta» — DJ Nube (Synth Chill)  ♪",
	"♪  «Brisa de neón» — Los Eco (Ambient Wave)  ♪",
	"♪  «Vinilo tibio» — Luna Beat (Midnight Groove)  ♪",
]

const WEATHER_ORDER := ["day", "sunset", "night", "rain", "storm", "hail"]
const WEATHER_COPY := {
	"day": "Día despejado: cielo luminoso, brisa suave y visibilidad perfecta en la ciudad.",
	"sunset": "Atardecer cálido: tonos dorados en el horizonte y nubes altas tranquilas.",
	"night": "Noche serena: cielo despejado, temperaturas frescas y grillos en el patio.",
	"rain": "Lluvia moderada: radar activo con frentes húmedos cruzando de oeste a este.",
	"storm": "Tormenta eléctrica: ecos densos y posibles destellos — mejor quedarse en el sofá.",
	"hail": "Alerta de granizo: núcleos fríos en radar; evita salir al patio hasta que escampe.",
}
const WEATHER_SHORT := {
	"day": "Día",
	"sunset": "Atardecer",
	"night": "Noche",
	"rain": "Lluvia",
	"storm": "Tormenta",
	"hail": "Granizo",
}

const CHASSIS := Color("16181d")
const KEY_BG := Color("2a2e37")
const TICKER_SPEED := 88.0
const TICKER_PAD := 14.0
const TICKER_HOLD := 1.4
const NEWS_DUR := 14.0
const FIT_EX_DUR := 18.0
const CARTOON_SCENE_DUR := 20.0
const MUSIC_TRACK_DUR := 24.0

var _power: PowerFx
var _idx := 0
var _mat: ShaderMaterial
## Rectángulo de la pantalla: su proporción alimenta el uniform `aspect` del shader
## (el radar del canal Clima es un círculo perfecto en cualquier resolución).
var _screen_rect: ColorRect
var _badge: PanelContainer
var _badge_sb: StyleBoxFlat
var _ch_lbl: Label
var _status_badge: PanelContainer
var _status_lbl: Label
var _ticker_box: Control
var _ticker: Label
var _ticker_hold := 0.0
var _num_keys: Array[Button] = []
var _zap_tw: Tween
var _tv_time := 0.0
var _weather_kind := "day"
var _last_segment_key := ""
var _active_music := ""
var _country_id := "florida"
var _tv_mode := "commercial"
var _outage_on := false
var _last_flicker_step := -1


func _ready() -> void:
	# Ocupa solo el 50% superior: abajo se ve al personaje sentado en el sofá.
	anchor_left = 0.0
	anchor_right = 1.0
	anchor_top = 0.0
	anchor_bottom = 0.50
	offset_left = 12
	offset_right = -12
	offset_top = 14
	offset_bottom = 0
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	var col := VBoxContainer.new()
	col.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	col.add_theme_constant_override("separation", 8)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(col)

	# Chasis mate oscuro con marco fino y pie de marca + LED de encendido.
	var chassis := PanelContainer.new()
	chassis.size_flags_vertical = Control.SIZE_EXPAND_FILL
	chassis.mouse_filter = Control.MOUSE_FILTER_STOP
	var csb := StyleBoxFlat.new()
	csb.bg_color = CHASSIS
	csb.border_color = Color("2c3039")
	csb.set_border_width_all(3)
	csb.set_corner_radius_all(14)
	csb.set_content_margin_all(10)
	csb.content_margin_bottom = 6
	csb.shadow_color = Color(0.0, 0.0, 0.0, 0.45)
	csb.shadow_size = 10
	chassis.add_theme_stylebox_override("panel", csb)
	col.add_child(chassis)
	var inner := VBoxContainer.new()
	inner.add_theme_constant_override("separation", 4)
	chassis.add_child(inner)

	var screen := Control.new()
	screen.size_flags_vertical = Control.SIZE_EXPAND_FILL
	screen.clip_contents = true
	inner.add_child(screen)
	var emit_rect := ColorRect.new()
	emit_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	emit_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mat = ShaderMaterial.new()
	_mat.shader = TV_SHADER
	emit_rect.material = _mat
	screen.add_child(emit_rect)
	_screen_rect = emit_rect
	emit_rect.resized.connect(_update_aspect)

	# Insignia del canal (arriba a la izquierda).
	_badge = PanelContainer.new()
	_badge.position = Vector2(12, 12)
	_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_badge_sb = StyleBoxFlat.new()
	_badge_sb.bg_color = Color("d23a3a")
	_badge_sb.set_corner_radius_all(8)
	_badge_sb.content_margin_left = 12
	_badge_sb.content_margin_right = 12
	_badge_sb.content_margin_top = 4
	_badge_sb.content_margin_bottom = 4
	_badge.add_theme_stylebox_override("panel", _badge_sb)
	_ch_lbl = _outlined_label(20)
	_badge.add_child(_ch_lbl)
	screen.add_child(_badge)

	# Pastilla contextual (arriba a la derecha: EN VIVO / rep Fit TV / clima / escena / audio).
	_status_badge = PanelContainer.new()
	_status_badge.anchor_left = 1.0
	_status_badge.anchor_right = 1.0
	_status_badge.anchor_top = 0.0
	_status_badge.anchor_bottom = 0.0
	_status_badge.offset_left = -220
	_status_badge.offset_right = -12
	_status_badge.offset_top = 12
	_status_badge.offset_bottom = 44
	_status_badge.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_status_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ssb := StyleBoxFlat.new()
	ssb.bg_color = Color(0.04, 0.05, 0.08, 0.68)
	ssb.set_corner_radius_all(8)
	ssb.content_margin_left = 10
	ssb.content_margin_right = 10
	ssb.content_margin_top = 3
	ssb.content_margin_bottom = 3
	_status_badge.add_theme_stylebox_override("panel", ssb)
	_status_lbl = _outlined_label(16)
	_status_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_status_badge.add_child(_status_lbl)
	screen.add_child(_status_badge)

	# Ticker inferior con contorno oscuro legible sobre cualquier canal.
	var tbg := ColorRect.new()
	tbg.color = Color(0.0, 0.0, 0.0, 0.56)
	tbg.anchor_right = 1.0
	tbg.anchor_top = 1.0
	tbg.anchor_bottom = 1.0
	tbg.offset_top = -44
	tbg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	screen.add_child(tbg)
	_ticker_box = Control.new()
	_ticker_box.anchor_left = 0.0
	_ticker_box.anchor_right = 1.0
	_ticker_box.anchor_top = 1.0
	_ticker_box.anchor_bottom = 1.0
	_ticker_box.offset_left = TICKER_PAD
	_ticker_box.offset_right = -TICKER_PAD
	_ticker_box.offset_top = -44
	_ticker_box.clip_contents = true
	_ticker_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	screen.add_child(_ticker_box)
	_ticker = _outlined_label(22)
	_ticker.position = Vector2(4, 6)
	_ticker_box.add_child(_ticker)

	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 8)
	var brand := Label.new()
	brand.text = "PULSE · Smart TV"
	brand.add_theme_font_size_override("font_size", 14)
	brand.add_theme_color_override("font_color", Color("8b93a3"))
	brand.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	brand.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	foot.add_child(brand)
	var led := Panel.new()
	led.custom_minimum_size = Vector2(9, 9)
	led.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var lsb := StyleBoxFlat.new()
	lsb.bg_color = Color("39e46b")
	lsb.set_corner_radius_all(5)
	lsb.shadow_color = Color(0.22, 0.9, 0.42, 0.6)
	lsb.shadow_size = 4
	led.add_theme_stylebox_override("panel", lsb)
	foot.add_child(led)
	inner.add_child(foot)

	# Mando compacto debajo de la pantalla (CH-, 1..5, CH+, Salir).
	var remote := PanelContainer.new()
	remote.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	remote.mouse_filter = Control.MOUSE_FILTER_STOP
	var rsb := StyleBoxFlat.new()
	rsb.bg_color = Color(0.07, 0.08, 0.1, 0.92)
	rsb.set_corner_radius_all(26)
	rsb.set_content_margin_all(6)
	rsb.content_margin_left = 10
	rsb.content_margin_right = 10
	remote.add_theme_stylebox_override("panel", rsb)
	var keys := HBoxContainer.new()
	keys.add_theme_constant_override("separation", 5)
	remote.add_child(keys)
	var prev_btn := _key("CH-", KEY_BG, func() -> void: set_channel(_idx - 1))
	prev_btn.custom_minimum_size = Vector2(60, 44)
	keys.add_child(prev_btn)
	for i in CHANNELS.size():
		var idx := i
		var k := _key(str(i + 1), KEY_BG, func() -> void: set_channel(idx))
		k.custom_minimum_size = Vector2(46, 44)
		_num_keys.append(k)
		keys.add_child(k)
	var next_btn := _key("CH+", KEY_BG, func() -> void: set_channel(_idx + 1))
	next_btn.custom_minimum_size = Vector2(60, 44)
	keys.add_child(next_btn)
	var exit_btn := _key("Salir", Color("d96b59"), func() -> void: _on_exit_pressed())
	exit_btn.custom_minimum_size = Vector2(68, 44)
	keys.add_child(exit_btn)
	col.add_child(remote)

	visibility_changed.connect(_on_visibility_changed)
	visible = false
	_apply(true)
	_update_aspect.call_deferred()
	_power = PowerFx.new()
	_screen_rect.get_parent().add_child(_power)


func _exit_tree() -> void:
	_call_tv_music(false)


func _on_exit_pressed() -> void:
	request_close()


## Se apaga la imagen y después se levanta del sofá.
func request_close() -> void:
	if _power.busy():
		return
	_call_tv_music(false)
	_power.turn_off(false, func() -> void: closed.emit())


func _on_visibility_changed() -> void:
	if visible:
		_sync_weather_from_hud()
		_update_aspect()
		_update_aspect.call_deferred()
		_sync_music()
	else:
		_call_tv_music(false)
		if _power:
			_power.cancel()


func _process(delta: float) -> void:
	if not visible or _ticker == null:
		return
	_tv_time = fmod(_tv_time + delta, 3600.0)
	_sync_weather_from_hud()
	_update_program_state()
	# El ticker espera un instante y cruza la pantalla de derecha a izquierda en bucle.
	if _ticker_hold > 0.0:
		_ticker_hold -= delta
		return
	_ticker.position.x -= delta * TICKER_SPEED
	if _ticker.position.x < -_ticker.size.x:
		_ticker.position.x = _ticker_box.size.x


func open() -> void:
	visible = true
	_sync_weather_from_hud()
	_apply(true)
	_zap()
	_power.turn_on(false)
	_sync_music()
	# Al hacerse visible el layout se recalcula: se fija ya y otra vez tras el layout.
	_update_aspect()
	_update_aspect.call_deferred()


## Permite fijar el clima real desde fuera si se desea sincronización directa.
func set_weather(kind: String) -> void:
	if not WEATHER_COPY.has(kind):
		return
	_weather_kind = kind
	if visible and current_channel() == "weather":
		_update_program_state()


## Configura la programación según el país/zona de residencia.
func set_country(country_id: String, tv_mode := "") -> void:
	var cid: String = CountriesConfig.normalize_id(country_id)
	_country_id = cid
	if tv_mode != "":
		_tv_mode = tv_mode
	else:
		var c: Dictionary = CountriesConfig.get_country(cid)
		_tv_mode = str(c.get("tv_mode", "commercial"))
	_last_segment_key = ""
	if _ch_lbl != null:
		_ch_lbl.text = _channel_label(_idx)
	if visible:
		_update_program_state()


## Aviso discreto durante un corte breve de energía/señal.
func set_outage(on: bool) -> void:
	_outage_on = on
	_last_segment_key = ""
	if on and visible and _mat != null:
		_zap()
	if visible:
		_update_program_state()


func _channel_label(idx: int) -> String:
	var ch: Dictionary = CHANNELS[posmod(idx, CHANNELS.size())]
	if str(ch["id"]) == "news":
		if _tv_mode == "official":
			return "1 · Boletín Oficial"
		if _tv_mode == "limited":
			return "1 · Señal Local"
	return str(ch["name"])


## Ancho/alto real de la pantalla para el shader (uniform float aspect).
func _update_aspect() -> void:
	if _mat == null or _screen_rect == null or not is_instance_valid(_screen_rect):
		return
	var sz := _screen_rect.size
	_mat.set_shader_parameter("aspect", maxf(sz.x, 1.0) / maxf(sz.y, 1.0))


func set_channel(idx: int) -> void:
	_idx = posmod(idx, CHANNELS.size())
	_apply(true)
	_zap()
	_sync_music()
	Sfx.play("click_soft")
	var ch: Dictionary = CHANNELS[_idx]
	channel_changed.emit(str(ch["id"]))


func current_channel() -> String:
	var ch: Dictionary = CHANNELS[_idx]
	return str(ch["id"])


func _apply(reset_ticker: bool) -> void:
	var ch: Dictionary = CHANNELS[_idx]
	var accent: Color = ch["color"]
	_ch_lbl.text = _channel_label(_idx)
	_badge_sb.bg_color = accent
	_mat.set_shader_parameter("channel", _idx)
	for i in _num_keys.size():
		_style_key(_num_keys[i], accent if i == _idx else KEY_BG, i == _idx)
	_last_segment_key = ""
	_update_program_state()
	if reset_ticker:
		_reset_ticker()


func _reset_ticker() -> void:
	_ticker.reset_size()
	_ticker.position.x = 4.0
	_ticker_hold = TICKER_HOLD


func _update_program_state() -> void:
	if _mat == null:
		return
	_mat.set_shader_parameter("tv_time", _tv_time)
	var cid := current_channel()
	var seg_key := cid
	var ticker_txt := ""
	var badge_txt := ""

	if _outage_on:
		_mat.set_shader_parameter("zap", 0.35 + 0.25 * absf(sin(_tv_time * 9.0)))
		_status_lbl.text = "○ SIN SEÑAL"
		var okey := "outage_%s" % cid
		if okey != _last_segment_key:
			_last_segment_key = okey
			_ticker.text = "Corte breve de energía / señal — intentando restablecer conexión…"
			_reset_ticker()
		return

	if cid == "news":
		if _tv_mode == "official":
			var oi: int = int(floor(_tv_time / NEWS_DUR)) % OFFICIAL_HEADLINES.size()
			_mat.set_shader_parameter("news_idx", float(oi))
			ticker_txt = str(OFFICIAL_HEADLINES[oi])
			badge_txt = "● OFICIAL"
			seg_key = "news_off_%d" % oi
		elif _tv_mode == "limited":
			var li: int = int(floor(_tv_time / NEWS_DUR)) % LIMITED_HEADLINES.size()
			var flk_step: int = int(floor(_tv_time / 7.0))
			if flk_step != _last_flicker_step:
				_last_flicker_step = flk_step
				if flk_step % 3 == 2:
					_zap()
			_mat.set_shader_parameter("news_idx", float(li))
			ticker_txt = str(LIMITED_HEADLINES[li])
			badge_txt = "○ INTERMITENTE" if flk_step % 3 == 2 else "◐ SEÑAL DÉBIL"
			seg_key = "news_lim_%d_%d" % [li, flk_step % 3]
		else:
			var ni: int = int(floor(_tv_time / NEWS_DUR)) % NEWS_HEADLINES.size()
			_mat.set_shader_parameter("news_idx", float(ni))
			var headline: String = str(NEWS_HEADLINES[ni])
			ticker_txt = headline
			badge_txt = "● EN VIVO"
			seg_key = "news_%d" % ni
	elif cid == "fit":
		var total_ex := FIT_ROUTINE.size()
		var fi := int(floor(_tv_time / FIT_EX_DUR)) % total_ex
		var ex_t := fmod(_tv_time, FIT_EX_DUR)
		var prog := clampf(ex_t / FIT_EX_DUR, 0.0, 1.0)
		var ex: Dictionary = FIT_ROUTINE[fi]
		var reps: int = int(ex["reps"])
		var rep_pos := prog * float(reps)
		var rep_num := mini(int(floor(rep_pos)) + 1, reps)
		var rep_frac := fposmod(rep_pos, 1.0)
		_mat.set_shader_parameter("fit_exercise", float(fi))
		_mat.set_shader_parameter("fit_progress", prog)
		_mat.set_shader_parameter("fit_rep_frac", rep_frac)
		var ex_name: String = str(ex["name"])
		var ex_tip: String = str(ex["tip"])
		badge_txt = "%d/%d · Rep %d/%d" % [fi + 1, total_ex, rep_num, reps]
		ticker_txt = "RUTINA %d/%d: %s — %s" % [fi + 1, total_ex, ex_name, ex_tip]
		seg_key = "fit_%d" % fi
	elif cid == "weather":
		var w_idx := maxi(0, WEATHER_ORDER.find(_weather_kind))
		_mat.set_shader_parameter("weather_kind", float(w_idx))
		var short_lbl: String = str(WEATHER_SHORT.get(_weather_kind, "Día"))
		var w_copy: String = str(WEATHER_COPY.get(_weather_kind, WEATHER_COPY["day"]))
		badge_txt = "Radar · %s" % short_lbl
		ticker_txt = "CLIMA (%s): %s" % [short_lbl.to_upper(), w_copy]
		seg_key = "weather_%s" % _weather_kind
	elif cid == "cartoon":
		var total_sc := CARTOON_SCENES.size()
		var si := int(floor(_tv_time / CARTOON_SCENE_DUR)) % total_sc
		var sc_t := fmod(_tv_time, CARTOON_SCENE_DUR)
		var fade := 0.0
		if sc_t < 0.7:
			fade = 1.0 - (sc_t / 0.7)
		elif sc_t > CARTOON_SCENE_DUR - 0.7:
			fade = (sc_t - (CARTOON_SCENE_DUR - 0.7)) / 0.7
		_mat.set_shader_parameter("cartoon_scene", float(si))
		_mat.set_shader_parameter("cartoon_fade", clampf(fade, 0.0, 1.0))
		var sc: Dictionary = CARTOON_SCENES[si]
		badge_txt = "Escena %d/%d" % [si + 1, total_sc]
		ticker_txt = str(sc["text"])
		seg_key = "cartoon_%d" % si
	else: # music
		var mi := int(floor(_tv_time / MUSIC_TRACK_DUR)) % MUSIC_TRACKS.size()
		_mat.set_shader_parameter("music_theme", float(mi))
		var track: String = MUSIC_TRACKS[mi]
		badge_txt = "♪ En vivo"
		ticker_txt = track
		seg_key = "music_%d" % mi

	if _tv_mode == "limited" and cid != "news":
		badge_txt = "%s · señal baja" % badge_txt
	_status_lbl.text = badge_txt
	if seg_key != _last_segment_key:
		_last_segment_key = seg_key
		_ticker.text = ticker_txt
		_reset_ticker()


func _sync_weather_from_hud() -> void:
	var n: Node = get_parent()
	while n != null:
		var wk: Variant = n.get("_weather_kind")
		if wk is String and WEATHER_COPY.has(wk):
			_weather_kind = wk
			return
		n = n.get_parent()


func _sync_music() -> void:
	if not visible:
		_call_tv_music(false)
		return
	var ch: Dictionary = CHANNELS[_idx]
	var desired: String = str(ch["music"])
	if desired != "":
		_call_tv_music(true, desired)
	else:
		_call_tv_music(false)


func _call_tv_music(on: bool, track := "") -> void:
	var target := track if on else ""
	if target == _active_music:
		return
	var inst: Sfx = Sfx.instance()
	var invoked := false
	if inst != null and inst.has_method("set_tv_music"):
		if on and track != "":
			inst.call("set_tv_music", true, track)
		else:
			inst.call("set_tv_music", false)
		invoked = true
	else:
		var scr: Script = Sfx
		if scr != null:
			for m: Dictionary in scr.get_script_method_list():
				if str(m.get("name", "")) == "set_tv_music":
					if on and track != "":
						scr.call("set_tv_music", true, track)
					else:
						scr.call("set_tv_music", false)
					invoked = true
					break
	if invoked or not on:
		_active_music = target


## Estática breve de cambio de canal (zap 1 -> 0 en 0,18 s).
func _zap() -> void:
	if _zap_tw and _zap_tw.is_valid():
		_zap_tw.kill()
	_mat.set_shader_parameter("zap", 1.0)
	_zap_tw = create_tween()
	_zap_tw.tween_method(func(v: float) -> void: _mat.set_shader_parameter("zap", v), 1.0, 0.0, 0.18)


func _outlined_label(font_size: int) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", Color.WHITE)
	l.add_theme_color_override("font_outline_color", Color(0.02, 0.02, 0.05, 0.95))
	l.add_theme_constant_override("outline_size", 5)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _key(text: String, color: Color, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(64, 44)
	b.add_theme_font_size_override("font_size", 18)
	_style_key(b, color, false)
	b.pressed.connect(cb)
	return b


func _style_key(b: Button, color: Color, on: bool) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.set_corner_radius_all(14)
	sb.content_margin_left = 7
	sb.content_margin_right = 7
	sb.content_margin_top = 4
	sb.content_margin_bottom = 4
	if on:
		sb.border_color = Color.WHITE
		sb.set_border_width_all(2)
	var sp := sb.duplicate() as StyleBoxFlat
	sp.bg_color = color.darkened(0.2)
	for st: String in ["normal", "hover", "focus"]:
		b.add_theme_stylebox_override(st, sb)
	b.add_theme_stylebox_override("pressed", sp)
	for k: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(k, Color.WHITE)
