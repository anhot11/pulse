class_name Hud
extends CanvasLayer
## Interfaz principal construida por código: cabecera compacta con nombre/estado, botones
## de Clima, Estados y Ajustes (con paneles desplegables translúcidos), acciones, bandeja
## de comida, barra de modo, armario inmersivo e inicio en el hospital.

signal action(name: String)
signal food_chosen(id: String)
signal room_step(dir: int)
signal setting(key: String, value: Variant)
signal wardrobe_event(kind: String, value: Variant)
signal intro_changed(identity: Dictionary)
signal intro_confirmed(identity: Dictionary)
signal enter_pc
signal enter_tv
signal enter_dance
signal enter_slots
signal enter_gym
signal enter_stargaze
signal slots_delta(delta_coins: int, msg: String)
signal dance_picked(style_id: String)
signal gym_picked(style_id: String)
signal gym_pulse
signal gesture_picked(id: String)
signal shop_buy(item_id: String, price: int)
signal pc_coins(amount: int, msg: String)
signal pc_game(game_id: String)
signal plant_action(slot: int, op: String)
signal immersive_closed

const INK := UiKit.INK
const CARD := UiKit.CARD
## Lado de los botones redondos de la cabecera (caben 5 junto al nombre y las monedas).
const TOP_BTN := 56
const GOLD := Color("f2a92c")
const DONE_GREEN := Color("4caf7a")

var theme_res: Theme
var root: Control
var name_label: Label
var mood_label: Label
var coins_label: Label
var rings := {}
var buttons := {}
var action_bar: PanelContainer
var mode_bar: PanelContainer
var mode_hint: Label
var mode_button: Button
var mode_alt_button: Button
var mode_meter: ProgressBar
var score_label: Label
var food_tray: PanelContainer
var food_cards := {}
var toast: PanelContainer
var toast_label: Label
var _toast_tween: Tween
var _coins_shown := -1
var room_bar: PanelContainer
var room_label: Label
var stats_button: Button
var stats_panel: PanelContainer
var weather_button: Button
var weather_panel: PanelContainer
var gestures_panel: PanelContainer
var quests_button: Button
var quests_panel: PanelContainer
var _quests_count_lbl: Label
var _quests_badge_lbl: Label
var _quests_badge_sb: StyleBoxFlat
## Misión -> {bar, fill, status, check, bg} para refrescar su fila sin reconstruir el panel.
var _quest_rows := {}
## Aviso destacado (misión cumplida, bono): por encima de los overlays a pantalla completa.
var banner: PanelContainer
var _banner_title: Label
var _banner_sub: Label
var _banner_tween: Tween
var _banner_top := 0.0
var _led_rect: ColorRect
var _weather_status_icon: TextureRect
var _weather_status_lbl: Label
var _weather_kind := "day"
var gear_button: Button
var fps_label: Label
var settings_panel: Control
var wardrobe_panel: WardrobePanel
var wardrobe_sheet: PanelContainer
var hospital_panel: HospitalPanel
var intro_panel: PanelContainer
var pc_overlay: PcOverlay
var tv_overlay: TvOverlay
var slots_overlay: SlotsOverlay
var living_bar: PanelContainer
var plant_bar: PanelContainer
var _plants_drawer: HBoxContainer
var _plants_open := false
## Botón "Regar N" de cada maceta: pasa a "Cosechar N" cuando la planta está madura.
var _plant_water_btns: Array[Button] = []
var dance_bar: PanelContainer
var patio_exit_bar: PanelContainer
var _patio_exit_lbl: Label
var _gym_scroll: ScrollContainer
var _gym_row: HBoxContainer
var _gym_meter_box: Control
var _gym_track: Panel
var _gym_cursor: ColorRect
var _gym_combo_lbl: Label
var _gym_style := "workout"
var _dance_row: HBoxContainer
var _dance_style := "pop"
var _room := "living"
var _settings_box: VBoxContainer
var _settings_scroll: ScrollContainer
var _settings := {}
var _mode := "main"
var _name_text := ""
var _mood_text := ""
var top_row: Control
var _confirm_new := false
var _transition: Control
var _transition_label: Label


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
	col.add_theme_constant_override("separation", 10)
	margin.add_child(col)

	top_row = _build_top_row()
	col.add_child(top_row)
	stats_panel = _build_stats_panel()
	col.add_child(stats_panel)
	weather_panel = _build_weather_panel()
	col.add_child(weather_panel)
	gestures_panel = _build_gestures_panel()
	col.add_child(gestures_panel)
	quests_panel = _build_quests_panel()
	col.add_child(quests_panel)
	set_quests({}, {})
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
	living_bar = _build_living_bar()
	col.add_child(living_bar)
	plant_bar = _build_plant_bar()
	col.add_child(plant_bar)
	dance_bar = _build_dance_bar()
	col.add_child(dance_bar)
	patio_exit_bar = _build_patio_exit_bar()
	col.add_child(patio_exit_bar)
	room_bar = _build_room_bar()
	col.add_child(room_bar)
	action_bar = _build_action_bar()
	col.add_child(action_bar)
	mode_bar = _build_mode_bar()
	col.add_child(mode_bar)
	wardrobe_panel = WardrobePanel.new()
	wardrobe_panel.event.connect(func(kind: String, value: Variant) -> void: wardrobe_event.emit(kind, value))
	wardrobe_sheet = wardrobe_panel
	col.add_child(wardrobe_panel)
	hospital_panel = HospitalPanel.new()
	hospital_panel.changed.connect(func(id: Dictionary) -> void: intro_changed.emit(id))
	hospital_panel.confirmed.connect(func(id: Dictionary) -> void: intro_confirmed.emit(id))
	intro_panel = hospital_panel
	col.add_child(hospital_panel)

	fps_label = Label.new()
	fps_label.position = Vector2(20, 92 + insets.x)
	fps_label.add_theme_font_size_override("font_size", 22)
	fps_label.add_theme_color_override("font_color", Color.WHITE)
	fps_label.add_theme_color_override("font_outline_color", Color("4a3a35"))
	fps_label.add_theme_constant_override("outline_size", 8)
	fps_label.visible = false
	root.add_child(fps_label)
	settings_panel = _build_settings()
	root.add_child(settings_panel)
	pc_overlay = PcOverlay.new()
	pc_overlay.buy_item.connect(func(id: String, price: int) -> void: shop_buy.emit(id, price))
	pc_overlay.launch_game.connect(func(id: String) -> void: pc_game.emit(id))
	pc_overlay.earned_coins.connect(func(amount: int, msg: String) -> void: pc_coins.emit(amount, msg))
	pc_overlay.closed.connect(func() -> void: immersive_closed.emit())
	root.add_child(pc_overlay)
	tv_overlay = TvOverlay.new()
	tv_overlay.closed.connect(func() -> void: immersive_closed.emit())
	root.add_child(tv_overlay)
	slots_overlay = SlotsOverlay.new()
	slots_overlay.bet_result.connect(func(d: int, msg: String) -> void: slots_delta.emit(d, msg))
	slots_overlay.closed.connect(func() -> void: immersive_closed.emit())
	root.add_child(slots_overlay)
	banner = _build_banner(insets.x)
	root.add_child(banner)
	_transition = _build_transition()
	root.add_child(_transition)
	_led_rect = _build_led_overlay()
	root.add_child(_led_rect)
	set_weather(_weather_kind)
	set_mode("main")


func _process(_delta: float) -> void:
	fps_label.visible = Graphics.show_fps
	if fps_label.visible:
		fps_label.text = "%d FPS · %s" % [Engine.get_frames_per_second(), Graphics.q()["name"]]


func _safe_insets() -> Vector2:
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
	t.default_font = UiKit.font()
	t.default_font_size = 28
	t.set_color("font_color", "Label", INK)
	# Tarjetas crema cálida (no blanco puro): armonizan con la luz rica de la Sala, con un
	# filo suave y sombra más profunda para despegarse de fondos cálidos oscuros.
	var card := StyleBoxFlat.new()
	card.bg_color = Color(1.0, 0.958, 0.925, 0.93)
	card.set_corner_radius_all(34)
	card.set_border_width_all(2)
	card.border_color = Color(0.93, 0.82, 0.73, 0.9)
	card.shadow_color = Color(0.16, 0.08, 0.04, 0.26)
	card.shadow_size = 18
	card.shadow_offset = Vector2(0, 7)
	card.set_content_margin_all(14)
	t.set_stylebox("panel", "PanelContainer", card)
	var btn := StyleBoxFlat.new()
	btn.bg_color = UiKit.CORAL
	btn.set_corner_radius_all(40)
	btn.set_content_margin_all(18)
	btn.content_margin_left = 44
	btn.content_margin_right = 44
	btn.border_width_bottom = 4
	btn.border_color = Color("d9532f")
	btn.shadow_color = Color(0.45, 0.16, 0.06, 0.34)
	btn.shadow_size = 7
	btn.shadow_offset = Vector2(0, 5)
	var btn_p := btn.duplicate() as StyleBoxFlat
	btn_p.bg_color = Color("e8603f")
	btn_p.border_width_bottom = 1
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
	row.add_theme_constant_override("separation", 6)
	# Texto único limpio: "Lía · Feliz" (sin la barra gigante de anillos).
	name_label = Label.new()
	name_label.add_theme_font_size_override("font_size", 36)
	# Blanco con contorno cacao y sombra suave: legible sobre paredes claras y sobre la Sala cálida.
	name_label.add_theme_color_override("font_color", Color("fffaf5"))
	name_label.add_theme_color_override("font_outline_color", Color(0.24, 0.14, 0.1, 0.82))
	name_label.add_theme_constant_override("outline_size", 10)
	name_label.add_theme_color_override("font_shadow_color", Color(0.1, 0.05, 0.02, 0.38))
	name_label.add_theme_constant_override("shadow_offset_x", 0)
	name_label.add_theme_constant_override("shadow_offset_y", 3)
	name_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	# Ocupa el hueco libre y ajusta la letra: un nombre largo nunca empuja los botones fuera.
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.clip_text = true
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_label.resized.connect(_fit_name)
	row.add_child(name_label)
	mood_label = Label.new()
	mood_label.visible = false
	row.add_child(mood_label)
	var pill := PanelContainer.new()
	# Chip de monedas: cristal cacao con filo dorado (contraste alto con cualquier fondo).
	var pill_sb := UiKit.glass(0.86, 26, 8)
	pill_sb.bg_color = Color(0.2, 0.13, 0.1, 0.72)
	pill_sb.set_border_width_all(2)
	pill_sb.border_color = Color(1.0, 0.8, 0.36, 0.6)
	pill_sb.shadow_color = Color(0.1, 0.05, 0.02, 0.3)
	pill_sb.content_margin_left = 12
	pill_sb.content_margin_right = 14
	pill.add_theme_stylebox_override("panel", pill_sb)
	var pill_box := HBoxContainer.new()
	pill_box.add_theme_constant_override("separation", 6)
	var coin := TextureRect.new()
	coin.texture = Catalog.icon("coin")
	coin.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	coin.custom_minimum_size = Vector2(34, 34)
	coin.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	coins_label = Label.new()
	coins_label.add_theme_font_size_override("font_size", 28)
	coins_label.add_theme_color_override("font_color", Color("ffe6a6"))
	coins_label.add_theme_color_override("font_outline_color", Color(0.16, 0.09, 0.05, 0.6))
	coins_label.add_theme_constant_override("outline_size", 4)
	coins_label.custom_minimum_size.x = 42
	pill_box.add_child(coin)
	pill_box.add_child(coins_label)
	pill.add_child(pill_box)
	pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(pill)
	# Botón de Clima (icono dinámico: día, atardecer, noche, lluvia, tormenta, granizo).
	weather_button = UiKit.icon_button(Catalog.icon("sun"), TOP_BTN)
	weather_button.tooltip_text = "Clima"
	weather_button.pressed.connect(func() -> void: open_weather(not weather_panel.visible))
	row.add_child(weather_button)
	quests_button = _build_quests_button()
	row.add_child(quests_button)
	# Botón compacto de Estados (abre el panel con los 5 anillos).
	stats_button = UiKit.icon_button(Catalog.icon("stats"), TOP_BTN)
	stats_button.tooltip_text = "Estados"
	stats_button.pressed.connect(func() -> void: open_stats(not stats_panel.visible))
	row.add_child(stats_button)
	var gest_btn := UiKit.icon_button(Catalog.icon("star"), TOP_BTN)
	gest_btn.tooltip_text = "Gestos"
	gest_btn.pressed.connect(func() -> void: open_gestures(not gestures_panel.visible))
	row.add_child(gest_btn)
	gear_button = UiKit.icon_button(Catalog.icon("gear"), TOP_BTN)
	gear_button.tooltip_text = "Ajustes"
	gear_button.pressed.connect(func() -> void: open_settings(not settings_panel.visible))
	row.add_child(gear_button)
	return row


func _build_stats_panel() -> PanelContainer:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", UiKit.glass(0.86, 30, 14))
	card.visible = false
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	var head := HBoxContainer.new()
	var t := UiKit.small("Estados")
	t.add_theme_font_size_override("font_size", 26)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(t)
	var x := UiKit.icon_button(Catalog.icon("close"), 44)
	x.pressed.connect(func() -> void: open_stats(false))
	head.add_child(x)
	col.add_child(head)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 6)
	for need: String in Biosim.NEEDS:
		var info: Dictionary = Catalog.NEED_INFO[need]
		var ring := NeedRing.new(Catalog.icon(info["icon"]), info["color"], info["label"])
		ring.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		rings[need] = ring
		row.add_child(ring)
	col.add_child(row)
	card.add_child(col)
	return card


func _build_weather_panel() -> PanelContainer:
	# Solo informativo: el clima es automático y el jugador no puede cambiarlo manualmente.
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", UiKit.glass(0.86, 30, 14))
	card.visible = false
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	_weather_status_icon = TextureRect.new()
	_weather_status_icon.texture = Catalog.icon("sun")
	_weather_status_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_weather_status_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_weather_status_icon.custom_minimum_size = Vector2(52, 52)
	row.add_child(_weather_status_icon)
	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_weather_status_lbl = UiKit.small("Día")
	_weather_status_lbl.add_theme_font_size_override("font_size", 26)
	_weather_status_lbl.add_theme_color_override("font_color", INK)
	vb.add_child(_weather_status_lbl)
	var sub := UiKit.small("Clima automático · cambia solo con el tiempo")
	sub.add_theme_font_size_override("font_size", 20)
	vb.add_child(sub)
	row.add_child(vb)
	var x := UiKit.icon_button(Catalog.icon("close"), 44)
	x.pressed.connect(func() -> void: open_weather(false))
	row.add_child(x)
	card.add_child(row)
	return card


func open_stats(on: bool) -> void:
	stats_panel.visible = on
	UiKit.set_icon_button_on(stats_button, on)
	if on:
		open_weather(false)
		open_gestures(false)
		open_quests(false)
		settings_panel.visible = false


func open_weather(on: bool) -> void:
	weather_panel.visible = on
	UiKit.set_icon_button_on(weather_button, on)
	if on:
		open_stats(false)
		open_gestures(false)
		open_quests(false)
		settings_panel.visible = false


func open_gestures(on: bool) -> void:
	if gestures_panel:
		gestures_panel.visible = on
	if on:
		open_stats(false)
		open_weather(false)
		open_quests(false)
		settings_panel.visible = false


# --- Misiones del día ----------------------------------------------------------------

func open_quests(on: bool) -> void:
	if quests_panel == null:
		return
	quests_panel.visible = on
	UiKit.set_icon_button_on(quests_button, on)
	if on:
		open_stats(false)
		open_weather(false)
		open_gestures(false)
		settings_panel.visible = false


## Botón redondo con un trofeo dibujado por código y contador discreto "k/4".
func _build_quests_button() -> Button:
	var b := UiKit.icon_button(null, TOP_BTN)
	b.tooltip_text = "Misiones del día"
	b.pressed.connect(func() -> void: open_quests(not quests_panel.visible))
	var art := Control.new()
	art.set_anchors_preset(Control.PRESET_FULL_RECT)
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	art.draw.connect(func() -> void: _draw_trophy(art, Vector2(art.size.x * 0.5, art.size.y * 0.44), art.size.x / 56.0))
	b.add_child(art)
	var badge := PanelContainer.new()
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	badge.grow_horizontal = Control.GROW_DIRECTION_BOTH
	badge.grow_vertical = Control.GROW_DIRECTION_BEGIN
	badge.offset_top = 4
	badge.offset_bottom = 4
	_quests_badge_sb = StyleBoxFlat.new()
	_quests_badge_sb.bg_color = GOLD
	_quests_badge_sb.set_corner_radius_all(9)
	_quests_badge_sb.content_margin_left = 7
	_quests_badge_sb.content_margin_right = 7
	badge.add_theme_stylebox_override("panel", _quests_badge_sb)
	_quests_badge_lbl = Label.new()
	_quests_badge_lbl.add_theme_font_size_override("font_size", 14)
	_quests_badge_lbl.add_theme_color_override("font_color", Color("3f2e29"))
	_quests_badge_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.add_child(_quests_badge_lbl)
	b.add_child(badge)
	return b


## Trofeo dorado centrado en `c` (escala 1 = unos 30 px de alto).
static func _draw_trophy(ci: Control, c: Vector2, k: float) -> void:
	var dark := Color("b8741a")
	ci.draw_arc(c + Vector2(-9.0, -7.0) * k, 5.0 * k, PI * 0.5, PI * 1.5, 12, dark, 2.6 * k, true)
	ci.draw_arc(c + Vector2(9.0, -7.0) * k, 5.0 * k, -PI * 0.5, PI * 0.5, 12, dark, 2.6 * k, true)
	var cup := PackedVector2Array()
	for p: Vector2 in [Vector2(-10, -14), Vector2(10, -14), Vector2(9, -4), Vector2(5, 2), Vector2(-5, 2), Vector2(-9, -4)]:
		cup.append(c + p * k)
	ci.draw_colored_polygon(cup, GOLD)
	ci.draw_rect(Rect2(c + Vector2(-11.0, -15.5) * k, Vector2(22.0, 3.5) * k), Color("ffc95c"))
	ci.draw_rect(Rect2(c + Vector2(-2.0, 2.0) * k, Vector2(4.0, 5.0) * k), dark)
	ci.draw_rect(Rect2(c + Vector2(-8.0, 7.0) * k, Vector2(16.0, 4.0) * k), dark)
	ci.draw_circle(c + Vector2(-4.5, -7.0) * k, 2.2 * k, Color(1, 1, 1, 0.6))


## Marca ✓ dentro de un círculo verde.
static func _draw_check(ci: Control) -> void:
	var c := ci.size * 0.5
	var r := minf(c.x, c.y)
	ci.draw_circle(c, r, DONE_GREEN)
	ci.draw_polyline(PackedVector2Array([c + Vector2(-0.42, 0.02) * r, c + Vector2(-0.1, 0.34) * r, c + Vector2(0.46, -0.32) * r]),
		Color.WHITE, maxf(3.0, r * 0.2), true)


func _build_quests_panel() -> PanelContainer:
	var card := PanelContainer.new()
	card.visible = false
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	var t := UiKit.small("Misiones del día")
	t.add_theme_font_size_override("font_size", 26)
	t.add_theme_color_override("font_color", INK)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(t)
	_quests_count_lbl = UiKit.small("")
	_quests_count_lbl.add_theme_font_size_override("font_size", 22)
	head.add_child(_quests_count_lbl)
	var x := UiKit.icon_button(Catalog.icon("close"), 44)
	x.pressed.connect(func() -> void: open_quests(false))
	head.add_child(x)
	col.add_child(head)
	for q: Dictionary in Catalog.DAILY_QUESTS:
		col.add_child(_quest_row(q))
	var foot := UiKit.small("El premio se cobra solo · mañana habrá misiones nuevas")
	foot.add_theme_font_size_override("font_size", 18)
	foot.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(foot)
	card.add_child(col)
	return card


func _quest_row(q: Dictionary) -> PanelContainer:
	var box := PanelContainer.new()
	var bsb := StyleBoxFlat.new()
	bsb.bg_color = Color("fff6ec")
	bsb.set_corner_radius_all(20)
	bsb.content_margin_left = 12
	bsb.content_margin_right = 14
	bsb.content_margin_top = 8
	bsb.content_margin_bottom = 8
	box.add_theme_stylebox_override("panel", bsb)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	var ic := TextureRect.new()
	ic.texture = Catalog.icon(str(q["icon"]))
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ic.custom_minimum_size = Vector2(40, 40)
	ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(ic)
	var mid := VBoxContainer.new()
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid.add_theme_constant_override("separation", 5)
	var line := HBoxContainer.new()
	var nm := Label.new()
	nm.text = str(q["name"])
	nm.add_theme_font_size_override("font_size", 23)
	nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(nm)
	var status := UiKit.small("")
	status.add_theme_font_size_override("font_size", 20)
	line.add_child(status)
	mid.add_child(line)
	var bar := ProgressBar.new()
	bar.min_value = 0.0
	bar.max_value = float(q["goal"])
	bar.step = 0.01
	bar.show_percentage = false
	bar.custom_minimum_size.y = 10
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color("ecd9ca")
	bg.set_corner_radius_all(5)
	var fg := StyleBoxFlat.new()
	fg.bg_color = GOLD
	fg.set_corner_radius_all(5)
	bar.add_theme_stylebox_override("background", bg)
	bar.add_theme_stylebox_override("fill", fg)
	mid.add_child(bar)
	row.add_child(mid)
	# A la derecha: premio y, al completarla, también la marca ✓.
	var prize := Label.new()
	prize.text = "$%d" % int(q["reward"])
	prize.add_theme_font_size_override("font_size", 25)
	prize.add_theme_color_override("font_color", Color("b87400"))
	prize.custom_minimum_size.x = 48
	prize.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	prize.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(prize)
	var check := Control.new()
	check.custom_minimum_size = Vector2(32, 32)
	check.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	check.mouse_filter = Control.MOUSE_FILTER_IGNORE
	check.draw.connect(func() -> void: _draw_check(check))
	check.visible = false
	row.add_child(check)
	box.add_child(row)
	_quest_rows[str(q["id"])] = {"bar": bar, "fill": fg, "status": status, "check": check, "bg": bsb}
	return box


## Refleja el progreso de hoy: filas del panel y contador del botón.
func set_quests(progress: Dictionary, claimed: Dictionary) -> void:
	var total: int = Catalog.DAILY_QUESTS.size()
	var completed := 0
	for q: Dictionary in Catalog.DAILY_QUESTS:
		var qid: String = str(q["id"])
		var goal: int = int(q["goal"])
		var done: bool = bool(claimed.get(qid, false))
		var n: int = goal if done else clampi(int(progress.get(qid, 0)), 0, goal)
		if done:
			completed += 1
		var r: Dictionary = _quest_rows[qid]
		(r["bar"] as ProgressBar).value = float(n)
		(r["fill"] as StyleBoxFlat).bg_color = DONE_GREEN if done else GOLD
		(r["bg"] as StyleBoxFlat).bg_color = Color("e8f5e6") if done else Color("fff6ec")
		(r["status"] as Label).text = "¡Hecha!" if done else "%d/%d" % [n, goal]
		(r["check"] as Control).visible = done
	_quests_count_lbl.text = "%d/%d" % [completed, total]
	_quests_badge_lbl.text = "%d/%d" % [completed, total]
	var all_done: bool = completed >= total
	_quests_badge_sb.bg_color = DONE_GREEN if all_done else GOLD
	_quests_badge_lbl.add_theme_color_override("font_color", Color.WHITE if all_done else Color("3f2e29"))


func _build_banner(top_inset: float) -> PanelContainer:
	var card := PanelContainer.new()
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.set_anchors_preset(Control.PRESET_CENTER_TOP)
	card.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_banner_top = 12.0 + top_inset
	card.offset_top = _banner_top
	card.offset_bottom = 0.0
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(1.0, 0.965, 0.88, 0.98)
	sb.set_corner_radius_all(30)
	sb.set_border_width_all(3)
	sb.border_color = GOLD
	sb.shadow_color = Color(0.16, 0.08, 0.04, 0.35)
	sb.shadow_size = 16
	sb.shadow_offset = Vector2(0, 6)
	sb.content_margin_left = 16
	sb.content_margin_right = 26
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	card.add_theme_stylebox_override("panel", sb)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 12)
	var art := Control.new()
	art.custom_minimum_size = Vector2(56, 56)
	art.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	art.draw.connect(func() -> void: _draw_trophy(art, art.size * Vector2(0.5, 0.54), art.size.x / 40.0))
	row.add_child(art)
	var vb := VBoxContainer.new()
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_theme_constant_override("separation", -2)
	_banner_title = Label.new()
	_banner_title.add_theme_font_size_override("font_size", 29)
	_banner_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(_banner_title)
	_banner_sub = UiKit.small("")
	_banner_sub.add_theme_font_size_override("font_size", 20)
	_banner_sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(_banner_sub)
	row.add_child(vb)
	card.add_child(row)
	card.visible = false
	return card


## Aviso destacado con trofeo que baja desde arriba. No bloquea toques ni pisa el toast.
func show_banner(title: String, subtitle := "", seconds := 2.4) -> void:
	_banner_title.text = title
	_banner_sub.text = subtitle
	_banner_sub.visible = subtitle != ""
	if _banner_tween:
		_banner_tween.kill()
	banner.visible = true
	# Rectángulo nulo centrado: el tamaño sale del texto y crece a ambos lados por igual.
	banner.offset_left = 0.0
	banner.offset_right = 0.0
	banner.modulate.a = 0.0
	banner.offset_top = _banner_top - 60.0
	_banner_tween = create_tween()
	_banner_tween.tween_property(banner, "modulate:a", 1.0, 0.15)
	_banner_tween.parallel().tween_property(banner, "offset_top", _banner_top, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_banner_tween.tween_interval(seconds)
	_banner_tween.tween_property(banner, "modulate:a", 0.0, 0.3)
	_banner_tween.tween_callback(banner.hide)


func _build_gestures_panel() -> PanelContainer:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", UiKit.glass(0.86, 30, 14))
	card.visible = false
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	var head := HBoxContainer.new()
	var t := UiKit.small("Gestos (Mixamo)")
	t.add_theme_font_size_override("font_size", 26)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(t)
	var x := UiKit.icon_button(Catalog.icon("close"), 44)
	x.pressed.connect(func() -> void: open_gestures(false))
	head.add_child(x)
	col.add_child(head)
	var gr := UiKit.grid(3)
	for g: Dictionary in DanceLibrary.list_gestures():
		var gid := str(g["id"])
		var b := UiKit.chip(str(g["name"]), false, func() -> void:
			gesture_picked.emit(gid)
			open_gestures(false), Color("8c78d4"))
		b.add_theme_font_size_override("font_size", 19)
		gr.add_child(b)
	col.add_child(gr)
	card.add_child(col)
	return card


func _build_led_overlay() -> ColorRect:
	var r := ColorRect.new()
	r.set_anchors_preset(Control.PRESET_FULL_RECT)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := load("res://shaders/led_screen.gdshader") as Shader
	if sh:
		var m := ShaderMaterial.new()
		m.shader = sh
		r.material = m
	r.visible = false
	return r


func set_led_fx(on: bool) -> void:
	if _led_rect:
		_led_rect.visible = on


func set_weather(kind: String) -> void:
	if not Catalog.WEATHER_INFO.has(kind):
		return
	_weather_kind = kind
	var info: Dictionary = Catalog.WEATHER_INFO[kind]
	var tex := Catalog.icon(str(info["icon"]))
	weather_button.icon = tex
	weather_button.tooltip_text = "Clima automático: %s" % info["label"]
	if _weather_status_icon:
		_weather_status_icon.texture = tex
	if _weather_status_lbl:
		_weather_status_lbl.text = str(info["label"])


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
	mode_meter = ProgressBar.new()
	mode_meter.min_value = 0.0
	mode_meter.max_value = 1.0
	mode_meter.value = 0.0
	mode_meter.show_percentage = false
	mode_meter.custom_minimum_size = Vector2(280, 18)
	mode_meter.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var mm_bg := StyleBoxFlat.new()
	mm_bg.bg_color = Color(0.2, 0.2, 0.25, 0.25)
	mm_bg.set_corner_radius_all(9)
	var mm_fg := StyleBoxFlat.new()
	mm_fg.bg_color = Color("52b76b")
	mm_fg.set_corner_radius_all(9)
	mode_meter.add_theme_stylebox_override("background", mm_bg)
	mode_meter.add_theme_stylebox_override("fill", mm_fg)
	mode_meter.visible = false
	box.add_child(mode_meter)
	var btns := HBoxContainer.new()
	btns.alignment = BoxContainer.ALIGNMENT_CENTER
	btns.add_theme_constant_override("separation", 10)
	mode_button = Button.new()
	mode_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	mode_button.focus_mode = Control.FOCUS_NONE
	mode_button.pressed.connect(func() -> void: action.emit("done"))
	btns.add_child(mode_button)
	mode_alt_button = UiKit.chip("Dormir rápido $1", true, func() -> void: action.emit("sleep_fast"), Color("6e78d6"))
	mode_alt_button.add_theme_font_size_override("font_size", 22)
	mode_alt_button.visible = false
	btns.add_child(mode_alt_button)
	box.add_child(btns)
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


# --- Transición de crecimiento (hospital -> casa) ----------------------------------

func _build_transition() -> Control:
	var shade := ColorRect.new()
	shade.color = Color(1.0, 0.96, 0.92, 0.0)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shade.visible = false
	var c := CenterContainer.new()
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.add_child(c)
	_transition_label = Label.new()
	_transition_label.add_theme_font_size_override("font_size", 52)
	_transition_label.add_theme_color_override("font_color", INK)
	_transition_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	c.add_child(_transition_label)
	return shade


func fade_transition(show_fade: bool, text := "", duration := 0.55) -> void:
	_transition.visible = true
	_transition.mouse_filter = Control.MOUSE_FILTER_STOP if show_fade else Control.MOUSE_FILTER_IGNORE
	if text != "":
		_transition_label.text = text
	var goal_a := 1.0 if show_fade else 0.0
	var tw := create_tween()
	tw.tween_property(_transition, "color:a", goal_a, duration).set_trans(Tween.TRANS_SINE)
	tw.parallel().tween_property(_transition_label, "modulate:a", goal_a, duration)
	await tw.finished
	if not show_fade:
		_transition.visible = false


# --- API ---------------------------------------------------------------------------

func _update_header_text() -> void:
	var text := "%s · %s" % [_name_text, _mood_text] if _mood_text != "" else _name_text
	if name_label.text != text:
		name_label.text = text
		_fit_name()
	mood_label.text = _mood_text


## Reduce la letra de la cabecera (36 -> 22) hasta que "Nombre · Estado" quepa entero.
func _fit_name() -> void:
	var room_w := name_label.size.x - 10.0
	if room_w < 40.0:
		return
	var w := UiKit.font().get_string_size(name_label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 36).x
	var fs := clampi(int(36.0 * room_w / maxf(w, 1.0)), 22, 36)
	if name_label.get_theme_font_size("font_size") != fs:
		name_label.add_theme_font_size_override("font_size", fs)


func set_character_name(text: String) -> void:
	_name_text = text
	_update_header_text()


func update_state(sim: Biosim) -> void:
	for need: String in Biosim.NEEDS:
		if rings.has(need):
			(rings[need] as NeedRing).value = sim.get_need(need)
	var low := sim.lowest_need()
	_mood_text = Catalog.mood_text(sim.mood(), sim.asleep, low, sim.get_need(low))
	_update_header_text()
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
	(buttons["sleep"] as RoundButton).set_highlight(sim.get_need("energy") < 0.3 or sim.get_need("sleep") < 0.3)


## Modos: main, food, bath, play, sleep, wardrobe, intro, pc, tv, dance, gym, stargaze, busy.
func set_mode(mode: String) -> void:
	_mode = mode
	var immersive := mode in ["pc", "tv", "slots", "dance", "gym", "stargaze"]
	action_bar.visible = mode == "main" or mode == "food"
	room_bar.visible = mode == "main"
	living_bar.visible = mode == "main" and _room == "living"
	plant_bar.visible = mode == "main" and _room == "patio"
	dance_bar.visible = mode == "dance"
	patio_exit_bar.visible = mode in ["gym", "stargaze"]
	if mode == "gym":
		_patio_exit_lbl.text = "Gym exterior · ¡Sigue la zona verde!"
		if _gym_scroll:
			_gym_scroll.visible = true
		if _gym_meter_box:
			_gym_meter_box.visible = true
	elif mode == "stargaze":
		_patio_exit_lbl.text = "Mirando las estrellas…"
		if _gym_scroll:
			_gym_scroll.visible = false
		if _gym_meter_box:
			_gym_meter_box.visible = false
	food_tray.visible = mode == "food"
	mode_bar.visible = mode in ["bath", "play", "sleep", "eat"]
	wardrobe_panel.visible = mode == "wardrobe"
	top_row.visible = mode != "intro" and not immersive
	hospital_panel.visible = mode == "intro" and hospital_panel.visible
	pc_overlay.visible = mode == "pc"
	tv_overlay.visible = mode == "tv"
	slots_overlay.visible = mode == "slots"
	if mode in ["wardrobe", "intro", "pc", "tv", "slots", "dance", "gym", "stargaze"]:
		open_stats(false)
		open_weather(false)
		open_gestures(false)
	if mode not in ["main", "food", "busy"]:
		open_quests(false)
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
			mode_hint.text = "Shhh… está durmiendo (o sal y vuelve luego)"
			mode_button.text = "Despertar"
		"eat":
			mode_hint.text = "Toca para dar el siguiente bocado"
			mode_button.text = "Parar"
	if mode_alt_button:
		mode_alt_button.visible = mode == "sleep"
	if mode_meter:
		mode_meter.visible = mode == "eat"


func mode() -> String:
	return _mode


func set_bath_step(hint: String, button: String) -> void:
	mode_hint.text = hint
	mode_button.text = button


func set_room(room_name: String, can_left: bool, can_right: bool, room_id := "") -> void:
	room_label.text = room_name
	if room_id != "":
		_room = room_id
	living_bar.visible = _mode == "main" and _room == "living"
	plant_bar.visible = _mode == "main" and _room == "patio"
	if _room != "patio" and _plants_drawer:
		_plants_open = false
		_plants_drawer.visible = false
	(room_bar.get_meta("left") as Button).disabled = not can_left
	(room_bar.get_meta("right") as Button).disabled = not can_right
	(room_bar.get_meta("left") as Button).modulate.a = 1.0 if can_left else 0.35
	(room_bar.get_meta("right") as Button).modulate.a = 1.0 if can_right else 0.35


## Refleja el estado de las macetas en el cajón: las maduras muestran "Cosechar N".
func set_plant_states(plants: Array) -> void:
	for i in mini(plants.size(), _plant_water_btns.size()):
		var b := _plant_water_btns[i]
		if not is_instance_valid(b):
			continue
		var d: Dictionary = plants[i]
		var ripe := int(d.get("stage", 0)) >= Catalog.PLANT_RIPE_STAGE
		b.text = ("Cosechar %d" if ripe else "Regar %d") % (i + 1)
		var col := Color("e0a92e") if ripe else Color("4fa3e0")
		for st: String in ["normal", "hover", "focus", "pressed"]:
			var sb := b.get_theme_stylebox(st) as StyleBoxFlat
			if sb:
				sb.bg_color = col.darkened(0.1) if st == "pressed" else col
				sb.border_color = col.darkened(0.25)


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


## Oculta al instante cualquier aviso activo (al abrir overlays a pantalla completa).
func hide_toast() -> void:
	if _toast_tween:
		_toast_tween.kill()
		_toast_tween = null
	toast.modulate.a = 0.0
	toast.scale = Vector2.ONE


func top_ui_bottom() -> float:
	if not top_row.visible:
		return 0.0
	var y := top_row.get_global_rect().end.y
	if stats_panel.visible:
		y = maxf(y, stats_panel.get_global_rect().end.y)
	if weather_panel.visible:
		y = maxf(y, weather_panel.get_global_rect().end.y)
	return y


func bottom_ui_top() -> float:
	var y := 1e9
	for c: Control in [room_bar, action_bar, living_bar, plant_bar, dance_bar, patio_exit_bar, food_tray, mode_bar, wardrobe_panel, hospital_panel]:
		if c.visible:
			y = minf(y, c.get_global_rect().position.y)
	return y


func _build_living_bar() -> PanelContainer:
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	card.add_theme_stylebox_override("panel", UiKit.glass(0.76, 24, 6))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	var b_da := UiKit.chip("Bailar", true, func() -> void: enter_dance.emit(), Color("e070a8"))
	b_da.add_theme_font_size_override("font_size", 21)
	var b_sl := UiKit.chip("Tragaperras", true, func() -> void: enter_slots.emit(), Color("f0a038"))
	b_sl.add_theme_font_size_override("font_size", 21)
	var hint := UiKit.small("Toca la PC o TV")
	hint.add_theme_font_size_override("font_size", 18)
	hint.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(b_da)
	row.add_child(b_sl)
	row.add_child(hint)
	card.add_child(row)
	card.visible = false
	return card


func _build_dance_bar() -> PanelContainer:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", UiKit.glass(0.82, 28, 12))
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	var head := HBoxContainer.new()
	var t := UiKit.small("♪  Modo Baile")
	t.add_theme_font_size_override("font_size", 26)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(t)
	var out := UiKit.chip("Salir", true, func() -> void: immersive_closed.emit(), Color("d96b59"))
	out.size_flags_horizontal = Control.SIZE_SHRINK_END
	head.add_child(out)
	col.add_child(head)
	var sc := ScrollContainer.new()
	sc.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	sc.custom_minimum_size.y = 66
	_dance_row = HBoxContainer.new()
	_dance_row.add_theme_constant_override("separation", 8)
	sc.add_child(_dance_row)
	col.add_child(sc)
	card.add_child(col)
	card.visible = false
	set_dance_style(_dance_style)
	return card


func set_dance_style(id: String) -> void:
	_dance_style = id
	if _dance_row == null:
		return
	UiKit.clear(_dance_row)
	for d: Dictionary in DanceLibrary.list_dances():
		var did := str(d["id"])
		var b := UiKit.chip(str(d["name"]), did == id, func() -> void: dance_picked.emit(did), Color("e070a8"))
		b.size_flags_horizontal = Control.SIZE_FILL
		b.mouse_filter = Control.MOUSE_FILTER_PASS
		b.add_theme_font_size_override("font_size", 22)
		_dance_row.add_child(b)


func _build_plant_bar() -> PanelContainer:
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	card.add_theme_stylebox_override("panel", UiKit.glass(0.78, 24, 6))
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	# Fila compacta única: deja despejado casi todo el patio.
	var act_row := HBoxContainer.new()
	act_row.add_theme_constant_override("separation", 6)
	var b_g := UiKit.chip("Gym", true, func() -> void: enter_gym.emit(), Color("e07b5a"))
	b_g.add_theme_font_size_override("font_size", 21)
	var b_s := UiKit.chip("Estrellas", true, func() -> void: enter_stargaze.emit(), Color("4a5ba8"))
	b_s.add_theme_font_size_override("font_size", 21)
	var b_pl := UiKit.chip("Macetas", false, func() -> void:
		_plants_open = not _plants_open
		if _plants_drawer:
			_plants_drawer.visible = _plants_open, Color("5da86b"))
	b_pl.add_theme_font_size_override("font_size", 21)
	act_row.add_child(b_g)
	act_row.add_child(b_s)
	act_row.add_child(b_pl)
	col.add_child(act_row)
	# Cajón plegable para plantar/regar solo cuando el jugador toca "Macetas".
	_plants_drawer = HBoxContainer.new()
	_plants_drawer.add_theme_constant_override("separation", 6)
	_plants_drawer.visible = false
	for i in 3:
		var slot := i
		var vb := VBoxContainer.new()
		vb.add_theme_constant_override("separation", 4)
		var b_p := UiKit.chip("Semilla %d" % (i + 1), false, func() -> void: plant_action.emit(slot, "plant"), Color("5da86b"))
		b_p.add_theme_font_size_override("font_size", 19)
		var b_w := UiKit.chip("Regar %d" % (i + 1), true, func() -> void: plant_action.emit(slot, "water"), Color("4fa3e0"))
		b_w.add_theme_font_size_override("font_size", 19)
		_plant_water_btns.append(b_w)
		vb.add_child(b_p)
		vb.add_child(b_w)
		_plants_drawer.add_child(vb)
	col.add_child(_plants_drawer)
	card.add_child(col)
	card.visible = false
	return card


func _build_patio_exit_bar() -> PanelContainer:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", UiKit.glass(0.82, 28, 12))
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	_patio_exit_lbl = UiKit.small("")
	_patio_exit_lbl.add_theme_font_size_override("font_size", 24)
	_patio_exit_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(_patio_exit_lbl)
	var out := UiKit.chip("Salir", true, func() -> void: immersive_closed.emit(), Color("d96b59"))
	out.size_flags_horizontal = Control.SIZE_SHRINK_END
	row.add_child(out)
	col.add_child(row)
	_gym_scroll = ScrollContainer.new()
	_gym_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_gym_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_gym_scroll.custom_minimum_size.y = 62
	_gym_row = HBoxContainer.new()
	_gym_row.add_theme_constant_override("separation", 8)
	_gym_scroll.add_child(_gym_row)
	col.add_child(_gym_scroll)
	# Medidor rítmico interactivo del gym (zona verde central + cursor móvil + ¡IMPULSO!).
	var gbox := VBoxContainer.new()
	gbox.add_theme_constant_override("separation", 6)
	var grow := HBoxContainer.new()
	grow.add_theme_constant_override("separation", 10)
	_gym_track = Panel.new()
	_gym_track.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_gym_track.custom_minimum_size = Vector2(220, 32)
	var tr_sb := StyleBoxFlat.new()
	tr_sb.bg_color = Color(0.14, 0.16, 0.22, 0.8)
	tr_sb.set_corner_radius_all(14)
	_gym_track.add_theme_stylebox_override("panel", tr_sb)
	var sweet := ColorRect.new()
	sweet.color = Color("4ccf6b")
	sweet.anchor_left = 0.36
	sweet.anchor_right = 0.64
	sweet.anchor_top = 0.12
	sweet.anchor_bottom = 0.88
	sweet.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_gym_track.add_child(sweet)
	_gym_cursor = ColorRect.new()
	_gym_cursor.color = Color.WHITE
	_gym_cursor.size = Vector2(12, 32)
	_gym_cursor.position = Vector2(104, 0)
	_gym_cursor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_gym_track.add_child(_gym_cursor)
	grow.add_child(_gym_track)
	var pulse_btn := UiKit.chip("¡IMPULSO!", true, func() -> void: gym_pulse.emit(), Color("e86b3a"))
	pulse_btn.add_theme_font_size_override("font_size", 21)
	grow.add_child(pulse_btn)
	gbox.add_child(grow)
	_gym_combo_lbl = UiKit.small("Reps: 0 · Combo: x0")
	_gym_combo_lbl.add_theme_font_size_override("font_size", 20)
	_gym_combo_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	gbox.add_child(_gym_combo_lbl)
	_gym_meter_box = gbox
	_gym_meter_box.visible = false
	col.add_child(_gym_meter_box)
	card.add_child(col)
	card.visible = false
	set_gym_style(_gym_style)
	return card


func set_gym_style(id: String) -> void:
	_gym_style = id
	if _gym_row == null:
		return
	UiKit.clear(_gym_row)
	for g: Dictionary in DanceLibrary.list_gym():
		var gid := str(g["id"])
		var b := UiKit.chip(str(g["name"]), gid == id, func() -> void: gym_picked.emit(gid), Color("e07b5a"))
		b.size_flags_horizontal = Control.SIZE_FILL
		b.mouse_filter = Control.MOUSE_FILTER_PASS
		b.add_theme_font_size_override("font_size", 21)
		_gym_row.add_child(b)


func set_eat_meter(progress: float, ready: bool) -> void:
	if mode_meter == null:
		return
	mode_meter.value = clampf(progress, 0.0, 1.0)
	var fg := mode_meter.get_theme_stylebox("fill") as StyleBoxFlat
	if fg:
		fg.bg_color = Color("ffb02e") if ready else Color("52b76b")


func set_gym_cursor(u: float, reps: int, combo: int) -> void:
	if _gym_cursor and _gym_track and _gym_track.size.x > 16.0:
		_gym_cursor.position.x = clampf(u, 0.0, 1.0) * (_gym_track.size.x - _gym_cursor.size.x)
		_gym_cursor.size.y = _gym_track.size.y
	if _gym_combo_lbl:
		_gym_combo_lbl.text = "Reps: %d · Combo: x%d" % [reps, combo]


# --- Barra de cuartos --------------------------------------------------------------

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
	room_label.add_theme_color_override("font_color", Color("3f2e29"))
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
	sb.bg_color = Color("ff8f68")
	sb.set_corner_radius_all(32)
	sb.border_width_bottom = 3
	sb.border_color = Color("d9623f")
	sb.shadow_color = Color(0.45, 0.16, 0.06, 0.28)
	sb.shadow_size = 5
	sb.shadow_offset = Vector2(0, 3)
	var sb_p := sb.duplicate() as StyleBoxFlat
	sb_p.bg_color = Color("e87a56")
	sb_p.border_width_bottom = 1
	sb_p.shadow_offset = Vector2(0, 1)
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


func _fit_settings() -> void:
	if _settings_scroll == null:
		return
	var h := _settings_box.get_combined_minimum_size().y
	_settings_scroll.custom_minimum_size.y = minf(h, get_viewport().get_visible_rect().size.y * 0.88 - 40.0)


func open_settings(on: bool) -> void:
	settings_panel.visible = on
	_confirm_new = false
	if on:
		open_stats(false)
		open_weather(false)
		open_gestures(false)
		open_quests(false)
		_fill_settings()


func set_settings(d: Dictionary) -> void:
	_settings = d.duplicate()
	if settings_panel and settings_panel.visible:
		_fill_settings()


func _fill_settings() -> void:
	UiKit.clear(_settings_box)
	_settings_box.add_child(UiKit.title("Ajustes"))
	_settings_box.add_child(UiKit.small("Calidad gráfica"))
	var pr := UiKit.grid(2)
	for p: String in Graphics.ORDER:
		var pd: Dictionary = Graphics.PRESETS[p]
		var label := "%s · %d FPS" % [pd["name"], pd["fps"]]
		pr.add_child(UiKit.chip(label, Graphics.preset == p, func() -> void:
			setting.emit("preset", p)
			_fill_settings.call_deferred()))
	_settings_box.add_child(pr)
	var d := Graphics.q()
	_settings_box.add_child(UiKit.small("Escala 3D %d%% · MSAA %s · Sombras %s · Piel %s" % [
		int(float(d["scale"]) * 100), ("%dx" % d["msaa"]) if int(d["msaa"]) > 0 else "no",
		str(d["shadow"]) if int(d["shadow"]) > 0 else "blob", d["skin"]]))
	_settings_box.add_child(UiKit.small("Límite de FPS"))
	var fr := UiKit.grid(3)
	for f: int in Graphics.FPS_CHOICES:
		fr.add_child(UiKit.chip(str(f), Graphics.max_fps == f, func() -> void:
			setting.emit("max_fps", f)
			_fill_settings.call_deferred()))
	_settings_box.add_child(fr)
	var tr := UiKit.grid(2)
	tr.add_child(UiKit.chip("Contador de FPS: " + ("sí" if Graphics.show_fps else "no"), Graphics.show_fps, func() -> void:
		setting.emit("show_fps", not Graphics.show_fps)
		_fill_settings.call_deferred()))
	var pj := bool(_settings.get("pajamas", true))
	tr.add_child(UiKit.chip("Pijama al dormir: " + ("sí" if pj else "no"), pj, func() -> void:
		_settings["pajamas"] = not pj
		setting.emit("pajamas", not pj)
		_fill_settings.call_deferred()))
	_settings_box.add_child(tr)
	var led := bool(_settings.get("led_fx", false))
	var lr := UiKit.grid(1)
	lr.add_child(UiKit.chip("Efecto pantalla LED: " + ("sí" if led else "no"), led, func() -> void:
		_settings["led_fx"] = not led
		setting.emit("led_fx", not led)
		_fill_settings.call_deferred(), Color("6d78c9")))
	_settings_box.add_child(lr)
	var muted := bool(_settings.get("mute", false))
	for pair in [["vol_fx", "Efectos", 0.8], ["vol_amb", "Ambiente", 0.5]]:
		var key: String = pair[0]
		var cur := float(_settings.get(key, pair[2]))
		_settings_box.add_child(UiKit.small("%s: %d%%" % [pair[1], roundi(cur * 100.0)]))
		var vr := UiKit.grid(5)
		for lvl: float in [0.0, 0.25, 0.5, 0.75, 1.0]:
			vr.add_child(UiKit.chip("%d" % roundi(lvl * 100.0), absf(cur - lvl) < 0.01 and not muted, func() -> void:
				_settings[key] = lvl
				setting.emit(key, lvl)
				_fill_settings.call_deferred()))
		_settings_box.add_child(vr)
	var mr := UiKit.grid(1)
	mr.add_child(UiKit.chip("Silenciar todo: " + ("sí" if muted else "no"), muted, func() -> void:
		_settings["mute"] = not muted
		setting.emit("mute", not muted)
		_fill_settings.call_deferred()))
	_settings_box.add_child(mr)
	if _confirm_new:
		_settings_box.add_child(UiKit.small("Se borrará la partida guardada y podrás empezar de nuevo."))
		var cr := UiKit.grid(2)
		cr.add_child(UiKit.chip("Cancelar", false, func() -> void:
			_confirm_new = false
			_fill_settings.call_deferred()))
		cr.add_child(UiKit.chip("Sí, empezar de nuevo", true, func() -> void:
			_confirm_new = false
			setting.emit("new_game", true), Color("d9534f")))
		_settings_box.add_child(cr)
	else:
		var nr := UiKit.grid(1)
		nr.add_child(UiKit.chip("Nueva partida (volver al hospital)", false, func() -> void:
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


# --- Armario (delegado a WardrobePanel) --------------------------------------------

func show_wardrobe(st: Dictionary) -> void:
	wardrobe_panel.show_state(st)


func wardrobe_tab() -> String:
	return wardrobe_panel.tab()


func select_wardrobe_tab(tab: String) -> void:
	wardrobe_panel.select_tab(tab)


# --- Inicio en el hospital (delegado a HospitalPanel) ------------------------------

func show_hospital(identity: Dictionary) -> void:
	set_mode("intro")
	hospital_panel.open(identity)


func hide_hospital() -> void:
	hospital_panel.visible = false
