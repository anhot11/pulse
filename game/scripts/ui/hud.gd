class_name Hud
extends CanvasLayer
## Interfaz principal construida por código: estado, necesidades, acciones,
## bandeja de comida, barra de modo (baño, pelota, dormir) y bocadillo de texto.

signal action(name: String)
signal food_chosen(id: String)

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

	col.add_child(_build_top_row())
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
	action_bar = _build_action_bar()
	col.add_child(action_bar)
	mode_bar = _build_mode_bar()
	col.add_child(mode_bar)
	set_mode("main")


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
	return row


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
	]
	for d in defs:
		var b := RoundButton.new(Catalog.icon(d[1]), d[2], d[3])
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


## Modos: main, food, bath, play, sleep.
func set_mode(mode: String) -> void:
	action_bar.visible = mode == "main" or mode == "food"
	food_tray.visible = mode == "food"
	mode_bar.visible = mode in ["bath", "play", "sleep"]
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
	for c: Control in [action_bar, food_tray, mode_bar]:
		if c.visible:
			y = minf(y, c.get_global_rect().position.y)
	return y
