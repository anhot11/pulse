class_name Hud
extends CanvasLayer
## Interfaz principal construida por código: estado, necesidades, acciones,
## bandeja de comida, barra de modo (baño, pelota, dormir) y bocadillo de texto.

signal action(name: String)
signal food_chosen(id: String)
signal room_step(dir: int)
signal setting(key: String, value: Variant)
signal wardrobe_event(kind: String, value: Variant)
signal intro_pick(id: String)
signal intro_start(player_name: String)

const INK := Color("4a3a35")
const CARD := Color(1.0, 0.985, 0.965, 0.92)

var theme_res: Theme
var root: Control
var name_label: Label
var mood_label: Label
var coins_label: Label
var rings := {}
var buttons := {}
var action_bar: PanelContainer
var needs_card: Control
var mode_bar: PanelContainer
var mode_hint: Label
var mode_button: Button
var score_label: Label
var food_tray: PanelContainer
var food_cards := {}
var toast: PanelContainer
var toast_label: Label
var _toast_tween: Tween
var _coins_shown := -1
var room_bar: PanelContainer
var room_label: Label
var gear_button: Button
var fps_label: Label
var settings_panel: Control
var wardrobe_sheet: PanelContainer
var _settings_box: VBoxContainer
var _settings_scroll: ScrollContainer
var _wr_box: VBoxContainer
var _wr := {}  # estado mostrado en el armario
var _wr_tab := "hair"
var _wr_slot := "top"
var _settings := {}
var _mode := "main"
var top_row: Control
var intro_panel: PanelContainer
var _intro_box: VBoxContainer
var _intro_sel := ""
var _intro_name: LineEdit
var _confirm_new := false


func _ready() -> void:
	layer = 10
	theme_res = _make_theme()
	root = Control.new()
	root.theme = theme_res
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var insets := _safe_insets()
	margin.add_theme_constant_override("margin_left", 18)
	margin.add_theme_constant_override("margin_right", 18)
	margin.add_theme_constant_override("margin_top", 16 + int(insets.x))
	margin.add_theme_constant_override("margin_bottom", 18 + int(insets.y))
	root.add_child(margin)

	var col := VBoxContainer.new()
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_theme_constant_override("separation", 12)
	margin.add_child(col)

	top_row = _build_top_row()
	col.add_child(top_row)
	needs_card = _build_needs()
	col.add_child(needs_card)
	score_label = Label.new()
	score_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	score_label.add_theme_font_size_override("font_size", 84)
	score_label.add_theme_color_override("font_color", Color.WHITE)
	score_label.add_theme_color_override("font_outline_color", Color("4a3a35"))
	score_label.add_theme_constant_override("outline_size", 22)
	score_label.visible = false
	col.add_child(score_label)
	toast = _build_toast()
	col.add_child(toast)
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(spacer)
	food_tray = _build_food_tray()
	col.add_child(food_tray)
	room_bar = _build_room_bar()
	col.add_child(room_bar)
	action_bar = _build_action_bar()
	col.add_child(action_bar)
	mode_bar = _build_mode_bar()
	col.add_child(mode_bar)
	wardrobe_sheet = _build_wardrobe()
	col.add_child(wardrobe_sheet)
	intro_panel = _build_intro()
	col.add_child(intro_panel)
	fps_label = Label.new()
	# Centrado arriba: no tapa el nombre ni las monedas.
	fps_label.position = Vector2(240, 4 + insets.x)
	fps_label.add_theme_font_size_override("font_size", 22)
	fps_label.add_theme_color_override("font_color", Color.WHITE)
	fps_label.add_theme_color_override("font_outline_color", Color("4a3a35"))
	fps_label.add_theme_constant_override("outline_size", 8)
	fps_label.visible = false
	root.add_child(fps_label)
	settings_panel = _build_settings()
	root.add_child(settings_panel)
	set_mode("main")


func _process(_delta: float) -> void:
	fps_label.visible = Graphics.show_fps
	if fps_label.visible:
		fps_label.text = "%d FPS · %s" % [Engine.get_frames_per_second(), Graphics.q()["name"]]


func _safe_insets() -> Vector2:
	# Márgenes superior/inferior del área segura, convertidos a unidades del viewport.
	var screen := DisplayServer.screen_get_size()
	var safe := DisplayServer.get_display_safe_area()
	if screen.y <= 0 or safe.size.y <= 0:
		return Vector2.ZERO
	var k := get_viewport().get_visible_rect().size.y / float(screen.y)
	var top := float(safe.position.y) * k
	var bottom := float(screen.y - safe.end.y) * k
	return Vector2(clampf(top, 0.0, 120.0), clampf(bottom, 0.0, 120.0))


func _make_theme() -> Theme:
	var t := Theme.new()
	var font := FontVariation.new()
	font.base_font = load("res://fonts/Nunito.ttf")
	var ts := TextServerManager.get_primary_interface()
	font.variation_opentype = {ts.name_to_tag("wght"): 800}
	t.default_font = font
	t.default_font_size = 28
	t.set_color("font_color", "Label", INK)
	var card := StyleBoxFlat.new()
	card.bg_color = CARD
	card.set_corner_radius_all(34)
	card.shadow_color = Color(0.35, 0.2, 0.12, 0.16)
	card.shadow_size = 14
	card.shadow_offset = Vector2(0, 6)
	card.set_content_margin_all(14)
	t.set_stylebox("panel", "PanelContainer", card)
	var btn := StyleBoxFlat.new()
	btn.bg_color = Color("ff7a59")
	btn.set_corner_radius_all(40)
	btn.set_content_margin_all(18)
	btn.content_margin_left = 44
	btn.content_margin_right = 44
	btn.shadow_color = Color(0.6, 0.25, 0.1, 0.3)
	btn.shadow_size = 6
	btn.shadow_offset = Vector2(0, 5)
	var btn_p := btn.duplicate() as StyleBoxFlat
	btn_p.bg_color = Color("e8603f")
	btn_p.shadow_offset = Vector2(0, 1)
	t.set_stylebox("normal", "Button", btn)
	t.set_stylebox("hover", "Button", btn)
	t.set_stylebox("pressed", "Button", btn_p)
	t.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	t.set_color("font_color", "Button", Color.WHITE)
	t.set_color("font_pressed_color", "Button", Color.WHITE)
	t.set_color("font_hover_color", "Button", Color.WHITE)
	t.set_font_size("font_size", "Button", 32)
	return t


func _build_top_row() -> Control:
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var names := VBoxContainer.new()
	names.add_theme_constant_override("separation", -6)
	name_label = Label.new()
	name_label.add_theme_font_size_override("font_size", 46)
	name_label.add_theme_color_override("font_color", Color.WHITE)
	name_label.add_theme_color_override("font_outline_color", Color("e0705a"))
	name_label.add_theme_constant_override("outline_size", 14)
	mood_label = Label.new()
	mood_label.add_theme_font_size_override("font_size", 26)
	mood_label.add_theme_color_override("font_color", Color("fff4ea"))
	mood_label.add_theme_color_override("font_outline_color", Color("c96b55"))
	mood_label.add_theme_constant_override("outline_size", 10)
	names.add_child(name_label)
	names.add_child(mood_label)
	row.add_child(names)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(spacer)
	var pill := PanelContainer.new()
	var pill_box := HBoxContainer.new()
	pill_box.add_theme_constant_override("separation", 8)
	var coin := TextureRect.new()
	coin.texture = Catalog.icon("coin")
	coin.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	coin.custom_minimum_size = Vector2(42, 42)
	coin.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	coins_label = Label.new()
	coins_label.add_theme_font_size_override("font_size", 34)
	coins_label.custom_minimum_size.x = 56
	pill_box.add_child(coin)
	pill_box.add_child(coins_label)
	pill.add_child(pill_box)
	pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(pill)
	gear_button = _icon_button(Catalog.icon("gear"), 64)
	gear_button.pressed.connect(func() -> void: open_settings(not settings_panel.visible))
	row.add_child(gear_button)
	return row


func _icon_button(tex: Texture2D, sz: int) -> Button:
	var b := Button.new()
	b.icon = tex
	b.expand_icon = true
	b.custom_minimum_size = Vector2(sz, sz)
	b.focus_mode = Control.FOCUS_NONE
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var sb := StyleBoxFlat.new()
	sb.bg_color = CARD
	sb.set_corner_radius_all(sz / 2)
	sb.set_content_margin_all(10)
	sb.shadow_color = Color(0.35, 0.2, 0.12, 0.16)
	sb.shadow_size = 8
	var sb_p := sb.duplicate() as StyleBoxFlat
	sb_p.bg_color = Color("ffe1cf")
	for st in ["normal", "hover", "focus"]:
		b.add_theme_stylebox_override(st, sb)
	b.add_theme_stylebox_override("pressed", sb_p)
	return b


func _build_needs() -> Control:
	var card := PanelContainer.new()
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 8)
	for need: String in Biosim.NEEDS:
		var info: Dictionary = Catalog.NEED_INFO[need]
		var ring := NeedRing.new(Catalog.icon(info["icon"]), info["color"], info["label"])
		ring.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		rings[need] = ring
		row.add_child(ring)
	card.add_child(row)
	return card


func _build_toast() -> PanelContainer:
	var p := PanelContainer.new()
	p.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toast_label = Label.new()
	toast_label.add_theme_font_size_override("font_size", 30)
	toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	p.add_child(toast_label)
	p.modulate.a = 0.0
	return p


func _build_action_bar() -> PanelContainer:
	var card := PanelContainer.new()
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 4)
	var defs := [
		["eat", "apple", Color("ff9a76"), "Comer"],
		["play", "ball", Color("8fd3a8"), "Jugar"],
		["bath", "bath", Color("8fd0f5"), "Bañar"],
		["sleep", "moon", Color("9a9cf0"), "Dormir"],
		["style", "shirt", Color("ffb7d0"), "Estilo"],
	]
	for d in defs:
		var b := RoundButton.new(Catalog.icon(d[1]), d[2], d[3], 98.0)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var id: String = d[0]
		b.pressed.connect(func() -> void: action.emit(id))
		buttons[id] = b
		row.add_child(b)
	card.add_child(row)
	return card


func _build_mode_bar() -> PanelContainer:
	var card := PanelContainer.new()
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	mode_hint = Label.new()
	mode_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mode_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	mode_hint.add_theme_font_size_override("font_size", 28)
	box.add_child(mode_hint)
	mode_button = Button.new()
	mode_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	mode_button.focus_mode = Control.FOCUS_NONE
	mode_button.pressed.connect(func() -> void: action.emit("done"))
	box.add_child(mode_button)
	card.add_child(box)
	return card


func _build_food_tray() -> PanelContainer:
	var card := PanelContainer.new()
	var scroll := ScrollContainer.new()
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size.y = 214
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	for f: Dictionary in Catalog.FOODS:
		var card_btn := _food_card(f)
		food_cards[f["id"]] = card_btn
		row.add_child(card_btn)
	scroll.add_child(row)
	card.add_child(scroll)
	card.visible = false
	return card


func _food_card(f: Dictionary) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(150, 206)
	b.focus_mode = Control.FOCUS_NONE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("fff1e4")
	sb.set_corner_radius_all(26)
	var sb_p := sb.duplicate() as StyleBoxFlat
	sb_p.bg_color = Color("ffd9bf")
	b.add_theme_stylebox_override("normal", sb)
	b.add_theme_stylebox_override("hover", sb)
	b.add_theme_stylebox_override("pressed", sb_p)
	b.add_theme_stylebox_override("disabled", sb)
	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_FULL_RECT)
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 2)
	var tex := TextureRect.new()
	tex.texture = Catalog.icon(f["id"])
	tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tex.custom_minimum_size = Vector2(96, 96)
	tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(tex)
	var name_l := Label.new()
	name_l.text = f["name"]
	name_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_l.add_theme_font_size_override("font_size", 23)
	box.add_child(name_l)
	var price := HBoxContainer.new()
	price.alignment = BoxContainer.ALIGNMENT_CENTER
	price.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var coin := TextureRect.new()
	coin.texture = Catalog.icon("coin")
	coin.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	coin.custom_minimum_size = Vector2(28, 28)
	coin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var pl := Label.new()
	pl.text = str(f["price"])
	pl.add_theme_font_size_override("font_size", 24)
	pl.add_theme_color_override("font_color", Color("b87400"))
	price.add_child(coin)
	price.add_child(pl)
	box.add_child(price)
	b.add_child(box)
	var id: String = f["id"]
	b.pressed.connect(func() -> void: food_chosen.emit(id))
	return b


# --- API -----------------------------------------------------------------------

func set_character_name(text: String) -> void:
	name_label.text = text


func update_state(sim: Biosim) -> void:
	for need: String in Biosim.NEEDS:
		(rings[need] as NeedRing).value = sim.get_need(need)
	var low := sim.lowest_need()
	mood_label.text = Catalog.mood_text(sim.mood(), sim.asleep, low, sim.get_need(low))
	if sim.coins != _coins_shown:
		if _coins_shown >= 0:
			var tw := create_tween()
			coins_label.pivot_offset = coins_label.size * 0.5
			tw.tween_property(coins_label, "scale", Vector2(1.3, 1.3), 0.08)
			tw.tween_property(coins_label, "scale", Vector2.ONE, 0.15)
		_coins_shown = sim.coins
		coins_label.text = str(sim.coins)
	for id: String in food_cards:
		var f := Catalog.food(id)
		(food_cards[id] as Button).modulate.a = 1.0 if sim.coins >= int(f["price"]) else 0.45
	(buttons["eat"] as RoundButton).set_highlight(sim.get_need("hunger") < 0.3)
	(buttons["play"] as RoundButton).set_highlight(sim.get_need("fun") < 0.3)
	(buttons["bath"] as RoundButton).set_highlight(sim.get_need("hygiene") < 0.3)
	(buttons["sleep"] as RoundButton).set_highlight(sim.get_need("energy") < 0.3)


## Modos: main, food, bath, play, sleep, wardrobe, busy (caminando o en transición).
func set_mode(mode: String) -> void:
	_mode = mode
	action_bar.visible = mode == "main" or mode == "food"
	room_bar.visible = mode == "main"
	food_tray.visible = mode == "food"
	mode_bar.visible = mode in ["bath", "play", "sleep", "eat"]
	wardrobe_sheet.visible = mode == "wardrobe"
	needs_card.visible = mode != "wardrobe" and mode != "intro"
	top_row.visible = mode != "intro"
	intro_panel.visible = mode == "intro" and _intro_sel != ""
	score_label.visible = mode == "play"
	match mode:
		"bath":
			mode_hint.text = "Frota con el dedo para enjabonar"
			mode_button.text = "Aclarar"
		"play":
			mode_hint.text = "Toca la pelota para que no caiga"
			mode_button.text = "Terminar"
			score_label.text = "0"
		"sleep":
			mode_hint.text = "Shhh… está durmiendo"
			mode_button.text = "Despertar"
		"eat":
			mode_hint.text = "¡Qué rico!"
			mode_button.text = "Parar"


func mode() -> String:
	return _mode


func set_bath_step(hint: String, button: String) -> void:
	mode_hint.text = hint
	mode_button.text = button


func set_room(room_name: String, can_left: bool, can_right: bool) -> void:
	room_label.text = room_name
	(room_bar.get_meta("left") as Button).disabled = not can_left
	(room_bar.get_meta("right") as Button).disabled = not can_right
	(room_bar.get_meta("left") as Button).modulate.a = 1.0 if can_left else 0.35
	(room_bar.get_meta("right") as Button).modulate.a = 1.0 if can_right else 0.35


func set_score(n: int) -> void:
	score_label.text = str(n)
	score_label.pivot_offset = score_label.size * 0.5
	var tw := create_tween()
	tw.tween_property(score_label, "scale", Vector2(1.25, 1.25), 0.06)
	tw.tween_property(score_label, "scale", Vector2.ONE, 0.14)


func say(text: String, seconds := 2.2) -> void:
	toast_label.text = text
	if _toast_tween:
		_toast_tween.kill()
	toast.pivot_offset = toast.size * 0.5
	toast.scale = Vector2(0.85, 0.85)
	_toast_tween = create_tween()
	_toast_tween.tween_property(toast, "modulate:a", 1.0, 0.15)
	_toast_tween.parallel().tween_property(toast, "scale", Vector2.ONE, 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_toast_tween.tween_interval(seconds)
	_toast_tween.tween_property(toast, "modulate:a", 0.0, 0.3)


## Rectángulo de pantalla ocupado por la UI inferior (para no capturar toques del juego).
func top_ui_bottom() -> float:
	return needs_card.get_global_rect().end.y


func bottom_ui_top() -> float:
	var y := 1e9
	for c: Control in [room_bar, action_bar, food_tray, mode_bar, wardrobe_sheet, intro_panel]:
		if c.visible:
			y = minf(y, c.get_global_rect().position.y)
	return y


# --- Barra de cuartos ------------------------------------------------------------

func _build_room_bar() -> PanelContainer:
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	var arrow: Texture2D = load("res://ui/icons/arrow.svg")
	var left := _arrow_button(arrow, false)
	left.pressed.connect(func() -> void: room_step.emit(-1))
	var right := _arrow_button(arrow, true)
	right.pressed.connect(func() -> void: room_step.emit(1))
	room_label = Label.new()
	room_label.custom_minimum_size.x = 230
	room_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	room_label.add_theme_font_size_override("font_size", 32)
	row.add_child(left)
	row.add_child(room_label)
	row.add_child(right)
	card.add_child(row)
	card.set_meta("left", left)
	card.set_meta("right", right)
	return card


func _arrow_button(tex: Texture2D, flip: bool) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(76, 64)
	b.focus_mode = Control.FOCUS_NONE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("ff9a76")
	sb.set_corner_radius_all(32)
	var sb_p := sb.duplicate() as StyleBoxFlat
	sb_p.bg_color = Color("e87a56")
	for st in ["normal", "hover", "focus", "disabled"]:
		b.add_theme_stylebox_override(st, sb)
	b.add_theme_stylebox_override("pressed", sb_p)
	var t := TextureRect.new()
	t.texture = tex
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.set_anchors_preset(Control.PRESET_FULL_RECT)
	t.offset_left = 14
	t.offset_right = -14
	t.offset_top = 10
	t.offset_bottom = -10
	t.flip_h = flip
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(t)
	return b


# --- Ajustes (engranaje) -----------------------------------------------------------

func _build_settings() -> Control:
	var shade := ColorRect.new()
	shade.color = Color(0.2, 0.12, 0.1, 0.35)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.visible = false
	shade.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.pressed:
			open_settings(false))
	var card := PanelContainer.new()
	card.set_anchors_preset(Control.PRESET_CENTER)
	card.custom_minimum_size = Vector2(620, 0)
	card.grow_horizontal = Control.GROW_DIRECTION_BOTH
	card.grow_vertical = Control.GROW_DIRECTION_BOTH
	shade.add_child(card)
	_settings_scroll = ScrollContainer.new()
	_settings_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	card.add_child(_settings_scroll)
	_settings_box = VBoxContainer.new()
	_settings_box.add_theme_constant_override("separation", 12)
	_settings_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_settings_scroll.add_child(_settings_box)
	return shade


## El panel de ajustes crece con su contenido hasta el 88 % del alto de la pantalla;
## a partir de ahí se desplaza.
func _fit_settings() -> void:
	if _settings_scroll == null:
		return
	var h := _settings_box.get_combined_minimum_size().y
	_settings_scroll.custom_minimum_size.y = minf(h, get_viewport().get_visible_rect().size.y * 0.88 - 40.0)


func open_settings(on: bool) -> void:
	settings_panel.visible = on
	_confirm_new = false
	if on:
		_fill_settings()


## Opciones no gráficas que muestra el panel (p. ej. pijama al dormir).
func set_settings(d: Dictionary) -> void:
	_settings = d.duplicate()
	if settings_panel and settings_panel.visible:
		_fill_settings()


func _title(text: String, size := 36) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return l


func _small(text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", 24)
	l.add_theme_color_override("font_color", Color("8a7670"))
	return l


func _chip(text: String, on: bool, cb: Callable, color := Color("ff7a59")) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 24)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var sb := StyleBoxFlat.new()
	sb.bg_color = color if on else Color("f3e6dc")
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


func _row(cols := 4) -> GridContainer:
	var g := GridContainer.new()
	g.columns = cols
	g.add_theme_constant_override("h_separation", 8)
	g.add_theme_constant_override("v_separation", 8)
	return g


func _fill_settings() -> void:
	for c in _settings_box.get_children():
		_settings_box.remove_child(c)
		c.queue_free()
	_settings_box.add_child(_title("Ajustes"))
	_settings_box.add_child(_small("Calidad gráfica"))
	var pr := _row(2)
	for p: String in Graphics.ORDER:
		var pd: Dictionary = Graphics.PRESETS[p]
		var label := "%s · %d FPS" % [pd["name"], pd["fps"]]
		pr.add_child(_chip(label, Graphics.preset == p, func() -> void:
			setting.emit("preset", p)
			_fill_settings.call_deferred()))
	_settings_box.add_child(pr)
	var d := Graphics.q()
	_settings_box.add_child(_small("Escala 3D %d%% · MSAA %s · Sombras %s · Piel %s" % [
		int(float(d["scale"]) * 100), ("%dx" % d["msaa"]) if int(d["msaa"]) > 0 else "no",
		str(d["shadow"]) if int(d["shadow"]) > 0 else "blob", d["skin"]]))
	_settings_box.add_child(_small("Límite de FPS"))
	var fr := _row(3)
	for f: int in Graphics.FPS_CHOICES:
		fr.add_child(_chip(str(f), Graphics.max_fps == f, func() -> void:
			setting.emit("max_fps", f)
			_fill_settings.call_deferred()))
	_settings_box.add_child(fr)
	var tr := _row(2)
	tr.add_child(_chip("Contador de FPS: " + ("sí" if Graphics.show_fps else "no"), Graphics.show_fps, func() -> void:
		setting.emit("show_fps", not Graphics.show_fps)
		_fill_settings.call_deferred()))
	var pj := bool(_settings.get("pajamas", true))
	tr.add_child(_chip("Pijama al dormir: " + ("sí" if pj else "no"), pj, func() -> void:
		_settings["pajamas"] = not pj
		setting.emit("pajamas", not pj)
		_fill_settings.call_deferred()))
	_settings_box.add_child(tr)
	# Sonido: volumen de efectos y de ambiente por pasos, y silencio total.
	var muted := bool(_settings.get("mute", false))
	for pair in [["vol_fx", "Efectos", 0.8], ["vol_amb", "Ambiente", 0.5]]:
		var key: String = pair[0]
		var cur := float(_settings.get(key, pair[2]))
		_settings_box.add_child(_small("%s: %d%%" % [pair[1], roundi(cur * 100.0)]))
		var vr := _row(5)
		for lvl: float in [0.0, 0.25, 0.5, 0.75, 1.0]:
			vr.add_child(_chip("%d" % roundi(lvl * 100.0), absf(cur - lvl) < 0.01 and not muted, func() -> void:
				_settings[key] = lvl
				setting.emit(key, lvl)
				_fill_settings.call_deferred()))
		_settings_box.add_child(vr)
	var mr := _row(1)
	mr.add_child(_chip("Silenciar todo: " + ("sí" if muted else "no"), muted, func() -> void:
		_settings["mute"] = not muted
		setting.emit("mute", not muted)
		_fill_settings.call_deferred()))
	_settings_box.add_child(mr)
	if _confirm_new:
		_settings_box.add_child(_small("Se borrará la partida guardada y podrás elegir otro personaje."))
		var cr := _row(2)
		cr.add_child(_chip("Cancelar", false, func() -> void:
			_confirm_new = false
			_fill_settings.call_deferred()))
		cr.add_child(_chip("Sí, empezar de nuevo", true, func() -> void:
			_confirm_new = false
			setting.emit("new_game", true), Color("d9534f")))
		_settings_box.add_child(cr)
	else:
		var nr := _row(1)
		nr.add_child(_chip("Nueva partida (cambiar de personaje)", false, func() -> void:
			_confirm_new = true
			_fill_settings.call_deferred()))
		_settings_box.add_child(nr)
	var close := Button.new()
	close.text = "Cerrar"
	close.focus_mode = Control.FOCUS_NONE
	close.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	close.pressed.connect(func() -> void: open_settings(false))
	_settings_box.add_child(close)
	_fit_settings.call_deferred()


# --- Armario -----------------------------------------------------------------------

const WR_TABS := [["hair", "Pelo y cara"], ["underwear", "Interior"], ["top", "Arriba"],
	["bottom", "Abajo"], ["full_body", "Completo"], ["socks", "Medias"], ["footwear", "Calzado"], ["accessories", "Accesorios"],
	["colors", "Colores"]]


func _build_wardrobe() -> PanelContainer:
	var card := PanelContainer.new()
	card.custom_minimum_size.y = 560
	_wr_box = VBoxContainer.new()
	_wr_box.add_theme_constant_override("separation", 10)
	card.add_child(_wr_box)
	card.visible = false
	return card


## st: {gender, name, character, set, style, worn:[ids]} preparado por main.
func show_wardrobe(st: Dictionary) -> void:
	_wr = st.duplicate(true)
	_fill_wardrobe()


func wardrobe_tab() -> String:
	return _wr_tab


func select_wardrobe_tab(tab: String) -> void:
	_wr_tab = tab
	wardrobe_event.emit("tab", tab)
	if not _wr.is_empty():
		_fill_wardrobe()


func _fill_wardrobe() -> void:
	for c in _wr_box.get_children():
		c.queue_free()
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	var title := _title("Armario de %s" % _wr.get("name", ""), 32)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	head.add_child(title)
	var done := Button.new()
	done.text = "Listo"
	done.focus_mode = Control.FOCUS_NONE
	done.add_theme_font_size_override("font_size", 26)
	done.pressed.connect(func() -> void: wardrobe_event.emit("close", null))
	head.add_child(done)
	_wr_box.add_child(head)
	# Conjuntos guardados.
	var sets := _row(3)
	for sn: String in Wardrobe.SETS:
		sets.add_child(_chip(Wardrobe.SET_NAMES[sn], _wr.get("set", "daily") == sn, func() -> void:
			wardrobe_event.emit("set", sn), Color("7b8fe0")))
	_wr_box.add_child(sets)
	# Pestañas (desplazables en horizontal).
	var tabs_scroll := ScrollContainer.new()
	tabs_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	tabs_scroll.custom_minimum_size.y = 62
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 6)
	for t: Array in WR_TABS:
		var id: String = t[0]
		var b := _chip(t[1], _wr_tab == id, func() -> void: select_wardrobe_tab(id))
		b.size_flags_horizontal = Control.SIZE_FILL
		tabs.add_child(b)
	tabs_scroll.add_child(tabs)
	_wr_box.add_child(tabs_scroll)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var body := VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 8)
	scroll.add_child(body)
	_wr_box.add_child(scroll)
	var style: Dictionary = _wr.get("style", {})
	var g: String = _wr.get("gender", "f")
	match _wr_tab:
		"hair":
			body.add_child(_small("Peinado"))
			var hr := _row(2)
			for h: String in Wardrobe.HAIR[g]:
				hr.add_child(_chip(Wardrobe.HAIR_NAMES.get(h, h), str(style.get("hair", "")) == h, func() -> void:
					wardrobe_event.emit("hair", h)))
			body.add_child(hr)
			body.add_child(_small("Color de pelo"))
			body.add_child(_swatches(Wardrobe.HAIR_COLORS, str(style.get("hair_color", "natural")), "hair_color"))
			body.add_child(_small("Tono de piel"))
			var sk := _row(3)
			for i in Wardrobe.SKIN_TONES.size():
				sk.add_child(_chip(Wardrobe.SKIN_TONES[i]["name"], int(style.get("skin", 1)) == i, func() -> void:
					wardrobe_event.emit("skin", i), Color("d9a27e")))
			body.add_child(sk)
			body.add_child(_small("Ojos"))
			body.add_child(_swatches(Wardrobe.EYE_COLORS, str(style.get("eyes", "natural")), "eyes"))
			if g == "m":
				body.add_child(_small("Barba"))
				var br := _row(3)
				for i in Wardrobe.BEARDS.size():
					br.add_child(_chip(Wardrobe.BEARDS[i], int(style.get("beard", 0)) == i, func() -> void:
						wardrobe_event.emit("beard", i)))
				body.add_child(br)
		"colors":
			var worn: Array = _wr.get("worn", [])
			if worn.is_empty():
				body.add_child(_small("No hay prendas con color editable."))
			for id: String in worn:
				var it := Wardrobe.item(id)
				if it.is_empty() or it.get("kind", "") == "mh":
					continue
				var cols: Array = _wr.get("colors", {}).get(id, it["colors"])
				body.add_child(_small("%s · primario" % it["name"]))
				body.add_child(_swatches(Wardrobe.PALETTE, str(cols[0]), "color_a:" + id))
				body.add_child(_small("%s · secundario" % it["name"]))
				body.add_child(_swatches(Wardrobe.PALETTE, str(cols[1] if cols.size() > 1 else cols[0]), "color_b:" + id))
		_:
			var slot := _wr_tab
			var worn2: Array = _wr.get("worn_slot", {}).get(slot, [])
			var gr := _row(2)
			if slot != "underwear":
				gr.add_child(_chip("Nada", worn2.is_empty(), func() -> void: wardrobe_event.emit("clear_slot", slot),
					Color("b9a79f")))
			for id: String in Wardrobe.for_slot(slot, g):
				var it2 := Wardrobe.item(id)
				gr.add_child(_chip(it2["name"], id in worn2, func() -> void: wardrobe_event.emit("equip", id)))
			body.add_child(gr)
	var hint := _small("Desliza sobre el personaje para girarlo 360°")
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_wr_box.add_child(hint)


func _swatches(list: Array, current: String, kind: String) -> GridContainer:
	var g := _row(8)
	for c: String in list:
		var b := Button.new()
		b.custom_minimum_size = Vector2(66, 54)
		b.focus_mode = Control.FOCUS_NONE
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color("e8d9cf") if c == "natural" else Color(c)
		sb.set_corner_radius_all(20)
		if c == current:
			sb.border_color = Color("ff7a59")
			sb.set_border_width_all(5)
		for st in ["normal", "hover", "focus", "pressed"]:
			b.add_theme_stylebox_override(st, sb)
		if c == "natural":
			b.text = "N"
			b.add_theme_font_size_override("font_size", 22)
			b.add_theme_color_override("font_color", INK)
		b.pressed.connect(func() -> void: wardrobe_event.emit(kind, c))
		g.add_child(b)
	return g


# --- Primera partida: elegir personaje y nombre -------------------------------------

func _build_intro() -> PanelContainer:
	var card := PanelContainer.new()
	_intro_box = VBoxContainer.new()
	_intro_box.add_theme_constant_override("separation", 12)
	card.add_child(_intro_box)
	card.visible = false
	return card


## Muestra la selección (selected = personaje en escena, player_name = nombre propuesto).
func show_intro(selected: String, player_name: String) -> void:
	_intro_sel = selected
	for c in _intro_box.get_children():
		c.queue_free()
	_intro_box.add_child(_title("¿Quién vive en esta casa?", 34))
	var cards := HBoxContainer.new()
	cards.add_theme_constant_override("separation", 8)
	for cid: String in Catalog.CHARACTERS:
		cards.add_child(_intro_card(cid, cid == selected))
	_intro_box.add_child(cards)
	_intro_box.add_child(_small("Nombre"))
	_intro_name = _line_edit(player_name)
	_intro_box.add_child(_intro_name)
	var go := _chip("Empezar", true, func() -> void:
		intro_start.emit(_intro_name.text.strip_edges()), Color("4caf7a"))
	go.add_theme_font_size_override("font_size", 32)
	_intro_box.add_child(go)
	set_mode("intro")


func intro_name() -> String:
	return _intro_name.text.strip_edges() if _intro_name else ""


func hide_intro() -> void:
	_intro_sel = ""
	intro_panel.visible = false


func _intro_card(cid: String, on: bool) -> Button:
	var info: Dictionary = Catalog.CHARACTER_INFO[cid]
	var b := _chip("", on, func() -> void:
		var typed := intro_name()
		# Si no ha escrito un nombre propio, se propone el del personaje elegido.
		var keep := typed if typed != "" and not Catalog.CHARACTERS.values().has(typed) else str(Catalog.CHARACTERS[cid])
		intro_pick.emit(cid)
		show_intro(cid, keep), Color("ff7a59"))
	b.custom_minimum_size = Vector2(0, 190)
	var v := VBoxContainer.new()
	v.set_anchors_preset(Control.PRESET_FULL_RECT)
	v.offset_left = 10
	v.offset_right = -10
	v.offset_top = 10
	v.offset_bottom = -10
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var n := Label.new()
	n.text = str(Catalog.CHARACTERS[cid])
	n.add_theme_font_size_override("font_size", 32)
	n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	n.add_theme_color_override("font_color", Color.WHITE if on else INK)
	n.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var d := Label.new()
	d.text = str(info["desc"])
	d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	d.add_theme_font_size_override("font_size", 19)
	d.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	d.add_theme_color_override("font_color", Color("fff4ea") if on else Color("8a7670"))
	d.size_flags_vertical = Control.SIZE_EXPAND_FILL
	d.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(n)
	v.add_child(d)
	b.add_child(v)
	return b


func _line_edit(text: String) -> LineEdit:
	var le := LineEdit.new()
	le.text = text
	le.max_length = 14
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
	lfs.border_color = Color("ff7a59")
	lfs.set_border_width_all(3)
	le.add_theme_stylebox_override("focus", lfs)
	le.add_theme_color_override("font_color", INK)
	le.add_theme_color_override("caret_color", Color("ff7a59"))
	return le
