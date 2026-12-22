class_name TvOverlay
extends Control
## Modo TV inmersivo: Smart TV enmarcada en la MITAD SUPERIOR de la pantalla (chasis mate
## oscuro con LED verde), pantalla con shader animado por canal, insignia del canal,
## ticker inferior y mando compacto debajo (CH -, 1..4, CH +, Salir). La mitad inferior
## queda libre para ver al personaje sentado en el sofá.

signal channel_changed(channel_id: String)
signal closed

const TV_SHADER := preload("res://shaders/tv_screen.gdshader")

const CHANNELS := [
	{"id": "news", "name": "1 · Noticias Pulse", "color": Color("d23a3a"), "text": "ÚLTIMA HORA: El barrio celebra la inauguración del nuevo patio con macetas."},
	{"id": "music", "name": "2 · Música Lo-Fi", "color": Color("b04ad8"), "text": "♪  Suaves acordes para relajarse en la sala  ♪"},
	{"id": "weather", "name": "3 · El Clima", "color": Color("2f9e74"), "text": "Consulta el botón de Clima para ver día, atardecer, noche, lluvia, tormenta o granizo."},
	{"id": "series", "name": "4 · Serie Favorita", "color": Color("d08a3a"), "text": "Capítulo 12: «La maceta secreta del patio» — ¡En emisión!"},
]
const CHASSIS := Color("16181d")
const KEY_BG := Color("2a2e37")
## Velocidad del ticker (px/s).
const TICKER_SPEED := 90.0
## Margen lateral del texto del ticker y pausa (s) para leer el arranque antes de correr.
const TICKER_PAD := 14.0
const TICKER_HOLD := 1.6

var _idx := 0
var _mat: ShaderMaterial
## Rectángulo de la pantalla: su proporción alimenta el uniform `aspect` del shader
## (el radar del canal Clima es un círculo perfecto en cualquier resolución).
var _screen_rect: ColorRect
var _badge: PanelContainer
var _badge_sb: StyleBoxFlat
var _ch_lbl: Label
var _ticker_box: Control
var _ticker: Label
var _ticker_hold := 0.0
var _num_keys: Array[Button] = []
var _zap_tw: Tween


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
	_ch_lbl = _outlined_label(22)
	_badge.add_child(_ch_lbl)
	screen.add_child(_badge)

	# Ticker inferior con contorno oscuro legible sobre cualquier canal: banda a todo el
	# ancho y texto recortado con margen, para que no muera contra el marco de la tele.
	var tbg := ColorRect.new()
	tbg.color = Color(0.0, 0.0, 0.0, 0.5)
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
	_ticker = _outlined_label(24)
	_ticker.position = Vector2(4, 5)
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

	# Mando compacto debajo de la pantalla (no invade la mitad inferior).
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
	keys.add_theme_constant_override("separation", 6)
	remote.add_child(keys)
	keys.add_child(_key("CH -", KEY_BG, func() -> void: set_channel(_idx - 1)))
	for i in CHANNELS.size():
		var idx := i
		var k := _key(str(i + 1), KEY_BG, func() -> void: set_channel(idx))
		k.custom_minimum_size = Vector2(54, 46)
		_num_keys.append(k)
		keys.add_child(k)
	keys.add_child(_key("CH +", KEY_BG, func() -> void: set_channel(_idx + 1)))
	keys.add_child(_key("Salir", Color("d96b59"), func() -> void: closed.emit()))
	col.add_child(remote)

	visible = false
	_apply()
	_update_aspect.call_deferred()


func _process(delta: float) -> void:
	if not visible or _ticker == null:
		return
	# El ticker espera un instante y cruza la pantalla de derecha a izquierda en bucle.
	if _ticker_hold > 0.0:
		_ticker_hold -= delta
		return
	_ticker.position.x -= delta * TICKER_SPEED
	if _ticker.position.x < -_ticker.size.x:
		_ticker.position.x = _ticker_box.size.x


func open() -> void:
	visible = true
	_apply()
	_zap()
	# Al hacerse visible el layout se recalcula: se fija ya y otra vez tras el layout.
	_update_aspect()
	_update_aspect.call_deferred()


## Ancho/alto real de la pantalla para el shader (uniform float aspect).
func _update_aspect() -> void:
	if _mat == null or _screen_rect == null or not is_instance_valid(_screen_rect):
		return
	var sz := _screen_rect.size
	_mat.set_shader_parameter("aspect", maxf(sz.x, 1.0) / maxf(sz.y, 1.0))


func set_channel(idx: int) -> void:
	_idx = posmod(idx, CHANNELS.size())
	_apply()
	_zap()
	Sfx.play("click_soft")
	channel_changed.emit(str(CHANNELS[_idx]["id"]))


func current_channel() -> String:
	return str(CHANNELS[_idx]["id"])


func _apply() -> void:
	var ch: Dictionary = CHANNELS[_idx]
	var accent: Color = ch["color"]
	_ch_lbl.text = str(ch["name"])
	_badge_sb.bg_color = accent
	_ticker.text = str(ch["text"])
	# Al cambiar de texto el ancho anterior no debe retrasar el final del bucle.
	_ticker.reset_size()
	_ticker.position.x = 4.0
	_ticker_hold = TICKER_HOLD
	_mat.set_shader_parameter("channel", _idx)
	for i in _num_keys.size():
		_style_key(_num_keys[i], accent if i == _idx else KEY_BG, i == _idx)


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
	l.add_theme_constant_override("outline_size", 6)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _key(text: String, color: Color, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(70, 46)
	b.add_theme_font_size_override("font_size", 20)
	_style_key(b, color, false)
	b.pressed.connect(cb)
	return b


func _style_key(b: Button, color: Color, on: bool) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.set_corner_radius_all(14)
	sb.content_margin_left = 8
	sb.content_margin_right = 8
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
