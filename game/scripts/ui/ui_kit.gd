class_name UiKit
extends RefCounted
## Piezas de interfaz compartidas (HUD, armario, hospital y pantalla de carga): fuente,
## chips, etiquetas, rejillas, botones de icono y tarjetas translúcidas. Todo por código,
## con la paleta de Pulse.

const INK := Color("4a3a35")
const CARD := Color(1.0, 0.985, 0.965, 0.92)
const CORAL := Color("ff7a59")
const MUTED := Color("8a7670")
const CHIP_OFF := Color("f3e6dc")

static var _font: FontVariation


## Nunito con peso 800 (la misma en toda la interfaz).
static func font() -> FontVariation:
	if _font == null:
		_font = FontVariation.new()
		_font.base_font = load("res://fonts/Nunito.ttf")
		var ts := TextServerManager.get_primary_interface()
		_font.variation_opentype = {ts.name_to_tag("wght"): 800}
	return _font


## Tarjeta translúcida (paneles flotantes sobre la escena).
static func glass(alpha := 0.8, radius := 30, margin := 14) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(CARD.r, CARD.g, CARD.b, alpha)
	sb.set_corner_radius_all(radius)
	sb.set_content_margin_all(margin)
	sb.shadow_color = Color(0.35, 0.2, 0.12, 0.1)
	sb.shadow_size = 10
	sb.shadow_offset = Vector2(0, 4)
	return sb


static func title(text: String, size := 36) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return l


static func small(text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", 24)
	l.add_theme_color_override("font_color", MUTED)
	return l


static func chip(text: String, on: bool, cb: Callable, color := CORAL) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 24)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var sb := StyleBoxFlat.new()
	sb.bg_color = color if on else CHIP_OFF
	sb.set_corner_radius_all(24)
	sb.set_content_margin_all(10)
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	if on:
		sb.border_color = color.darkened(0.25)
		sb.set_border_width_all(3)
	var sb_p := sb.duplicate() as StyleBoxFlat
	sb_p.bg_color = sb.bg_color.darkened(0.1)
	for st in ["normal", "hover", "focus"]:
		b.add_theme_stylebox_override(st, sb)
	b.add_theme_stylebox_override("pressed", sb_p)
	var fc := Color.WHITE if on else INK
	for k in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(k, fc)
	b.pressed.connect(cb)
	return b


static func grid(cols := 4) -> GridContainer:
	var g := GridContainer.new()
	g.columns = cols
	g.add_theme_constant_override("h_separation", 8)
	g.add_theme_constant_override("v_separation", 8)
	return g


## Botón redondo con icono. on: resaltado (pestaña o panel abierto).
static func icon_button(tex: Texture2D, sz: int, on := false) -> Button:
	var b := Button.new()
	b.icon = tex
	b.expand_icon = true
	b.custom_minimum_size = Vector2(sz, sz)
	b.focus_mode = Control.FOCUS_NONE
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	set_icon_button_on(b, on)
	return b


static func set_icon_button_on(b: Button, on: bool) -> void:
	var sz := int(b.custom_minimum_size.x)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("ffd9c7") if on else CARD
	sb.set_corner_radius_all(sz / 2)
	sb.set_content_margin_all(maxi(8, sz / 6))
	sb.shadow_color = Color(0.35, 0.2, 0.12, 0.16)
	sb.shadow_size = 8
	if on:
		sb.border_color = CORAL
		sb.set_border_width_all(3)
	var sb_p := sb.duplicate() as StyleBoxFlat
	sb_p.bg_color = Color("ffe1cf")
	for st in ["normal", "hover", "focus"]:
		b.add_theme_stylebox_override(st, sb)
	b.add_theme_stylebox_override("pressed", sb_p)


## Muestra de color redonda ("natural" se dibuja neutra con una N).
static func swatch(hex: String, on: bool, cb: Callable, sz := Vector2(62, 54)) -> Button:
	var b := Button.new()
	b.custom_minimum_size = sz
	b.focus_mode = Control.FOCUS_NONE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("e8d9cf") if hex == "natural" else Color(hex)
	sb.set_corner_radius_all(int(sz.y / 2.0))
	if on:
		sb.border_color = CORAL
		sb.set_border_width_all(5)
	for st in ["normal", "hover", "focus", "pressed"]:
		b.add_theme_stylebox_override(st, sb)
	if hex == "natural":
		b.text = "N"
		b.add_theme_font_size_override("font_size", 22)
		for k in ["font_color", "font_hover_color", "font_pressed_color"]:
			b.add_theme_color_override(k, INK)
	b.pressed.connect(cb)
	return b


static func line_edit(text: String, max_len := 14) -> LineEdit:
	var le := LineEdit.new()
	le.text = text
	le.max_length = max_len
	le.add_theme_font_size_override("font_size", 30)
	var lsb := StyleBoxFlat.new()
	lsb.bg_color = Color("f1e6dd")
	lsb.set_corner_radius_all(14)
	lsb.content_margin_left = 16
	lsb.content_margin_right = 16
	lsb.content_margin_top = 8
	lsb.content_margin_bottom = 8
	le.add_theme_stylebox_override("normal", lsb)
	var lfs := lsb.duplicate() as StyleBoxFlat
	lfs.border_color = CORAL
	lfs.set_border_width_all(3)
	le.add_theme_stylebox_override("focus", lfs)
	le.add_theme_color_override("font_color", INK)
	le.add_theme_color_override("caret_color", CORAL)
	return le


## Vacía un contenedor (los hijos se liberan al final del fotograma).
static func clear(c: Node) -> void:
	for ch in c.get_children():
		c.remove_child(ch)
		ch.queue_free()
