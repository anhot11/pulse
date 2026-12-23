class_name Hud
extends CanvasLayer
## Interfaz principal construida por código: cabecera compacta con nombre/estado, botones
## de Clima, Estados y Ajustes (con paneles desplegables translúcidos), acciones, bandeja
## de comida, barra de modo, armario inmersivo e inicio en el hospital.

signal action(name: String)
signal food_chosen(id: String)
signal room_step(dir: int)
signal room_hold_changed(dir: int)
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
signal shop_buy(item_id: String, price: int)
signal buy_wallpaper(wp_id: String, price: int)
signal apply_wallpaper(wp_id: String)
signal order_food(item_id: String, price: int)
## Salir a la calle a por el pedido que ya está en la puerta.
signal go_outside
signal phone_app_installed(app_id: String)
signal pc_coins(amount: int, msg: String)
signal pc_game(game_id: String)
signal plant_action(slot: int, op: String)
signal decor_action(op: String, decor_id: String)
signal immersive_closed

const INK := UiKit.INK
const CARD := UiKit.CARD
## Lado de los botones redondos de la cabecera (caben 5 junto al nombre y las monedas).
const TOP_BTN := 56
const OVERLAY_MODES := ["pc", "tv", "slots", "origin", "intro"]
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
var eat_bite_button: Button
var mode_meter: ProgressBar
var score_label: Label
var food_tray: PanelContainer
var food_cards := {}
var food_price_labels := {}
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
var quests_button: Button
var quests_panel: PanelContainer
var _quests_count_lbl: Label
var _quests_foot: Label
var _quests_badge_lbl: Label
var _quests_badge_sb: StyleBoxFlat
## Misión -> {bar, fill, status, check, bg} para refrescar su fila sin reconstruir el panel.
var _quest_rows := {}
var _quests_tab := "objetivos"
var _quests_tab_obj_btn: Button
var _quests_tab_skills_btn: Button
var _quests_obj_box: VBoxContainer
var _quests_skills_box: VBoxContainer
var _milestones_box: VBoxContainer
var _milestones_empty_lbl: Label
## Habilidad -> {lvl, bar, fill, pct} para refrescar sin reconstruir.
var _skill_rows := {}
var _skills_data: Dictionary = {}
var _milestones_data: Array = []
## Aviso destacado (misión cumplida, bono): por encima de los overlays a pantalla completa.
var banner: PanelContainer
var _banner_title: Label
var _banner_sub: Label
var _banner_tween: Tween
var _banner_top := 0.0
## Avisos [título, subtítulo, segundos] llegados en la PC o la tele: salen al volver a casa.
var _banner_queue: Array[Array] = []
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
var _last_plants: Array = []
var dance_bar: PanelContainer
var patio_exit_bar: PanelContainer
var _patio_exit_lbl: Label
var _patio_exit_btn: Button
var _sofa_tv_btn: Button
var _gym_top_bar: PanelContainer
var _gym_reps_lbl: Label
var _gym_combo_val_lbl: Label
var _gym_goal_lbl: Label
var _gym_vignette: Control
var _gym_vig_tw: Tween
var _gym_scroll: ScrollContainer
var _gym_row: HBoxContainer
var _gym_meter_box: Control
var _gym_track: Panel
var _gym_cursor: ColorRect
var _gym_sweet: ColorRect
var _gym_shown := Vector2i(-1, -1)  # reps y combo ya escritos en la barra
var _gym_style := "workout"
var _has_phone := false
var _phone_btn: Button
var _phone_overlay: Control
var _phone_screen: String = "home"
var _phone_clock_lbl: Label
var _phone_coins_lbl: Label
var _phone_apps: Array[String] = []
var _phone_installing := ""
var _delivery_btn: Button
var _delivery_here := false
var _dialog: PanelContainer
var _dialog_name: Label
var _dialog_text: Label
var _dialog_opts: VBoxContainer
var _phone_frame: Panel
var _phone_rim: Panel
var _phone_wall: TextureRect
var _phone_signal: Control
var _phone_dock: PanelContainer
var _phone_nav: Button
var _phone_body: VBoxContainer
var _phone_status_msg := ""
var _phone_coins := 0
var _country_id := "florida"
var _outage_on := false
var _country_name_lbl: Label
var _country_sub_lbl: Label
var _country_effects_lbl: Label
var _health_data: Dictionary = {}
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
var _margin: MarginContainer
var _col: VBoxContainer
var _action_row: HBoxContainer
var _room_row: HBoxContainer
var _room_left_btn: Button
var _room_right_btn: Button
var _room_card_sb: StyleBoxFlat
var _nav_tex_cache := {}
var _nav_items := {}
var _nav_t := 0.0
var _nav_icon_size := 88.0
var _landscape := false
var _hold_dir := 0
var _top_insets := Vector2.ZERO
var _coin_tex_rect: TextureRect
var _coin_pill_sb: StyleBoxFlat
var _top_icon_btns: Array[Button] = []
var _top_row_hbox: BoxContainer
var _touch := 96.0  # 48 dp en unidades de lienzo
var _nav_box: BoxContainer
var _mode_box: BoxContainer
var _food_scroll: ScrollContainer
var _dance_exit_btn: Button
var _dance_box: BoxContainer
var _settings_col: VBoxContainer
var _room_lbl_min_w := 230.0


func _ready() -> void:
	layer = 10
	UiKit.sync_canvas(get_window())
	_touch = UiKit.touch_size(get_window())
	UiKit.touch_min = _touch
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
	_top_insets = insets
	_margin = margin
	margin.add_theme_constant_override("margin_left", 18)
	margin.add_theme_constant_override("margin_right", 18)
	margin.add_theme_constant_override("margin_top", 16 + int(insets.x))
	margin.add_theme_constant_override("margin_bottom", 18 + int(insets.y))
	root.add_child(margin)

	var col := VBoxContainer.new()
	_col = col
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_theme_constant_override("separation", 10)
	margin.add_child(col)

	top_row = _build_top_row()
	col.add_child(top_row)
	_gym_top_bar = _build_gym_top_bar()
	col.add_child(_gym_top_bar)
	stats_panel = _build_stats_panel()
	col.add_child(stats_panel)
	weather_panel = _build_weather_panel()
	col.add_child(weather_panel)
	quests_panel = _build_quests_panel()
	col.add_child(quests_panel)
	set_quests({}, {})
	set_progress_data({}, [])
	score_label = Label.new()
	score_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	score_label.add_theme_font_size_override("font_size", 84)
	score_label.add_theme_color_override("font_color", Color.WHITE)
	score_label.add_theme_color_override("font_outline_color", Color("4a3a35"))
	score_label.add_theme_constant_override("outline_size", 22)
	score_label.visible = false
	col.add_child(score_label)
	# El aviso flota bajo la fila superior sin ocupar sitio en la columna.
	var toast_slot := Control.new()
	toast_slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toast_slot.z_index = 1
	col.add_child(toast_slot)
	toast = _build_toast()
	toast_slot.add_child(toast)
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(spacer)
	food_tray = _build_food_tray()
	col.add_child(food_tray)
	dance_bar = _build_dance_bar()
	col.add_child(dance_bar)
	patio_exit_bar = _build_patio_exit_bar()
	col.add_child(patio_exit_bar)
	_nav_box = BoxContainer.new()
	_nav_box.vertical = true
	_nav_box.alignment = BoxContainer.ALIGNMENT_CENTER
	_nav_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(_nav_box)
	room_bar = _build_room_bar()
	_nav_box.add_child(room_bar)
	action_bar = _build_action_bar()
	_nav_box.add_child(action_bar)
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
	pc_overlay.buy_wallpaper.connect(func(id: String, price: int) -> void: buy_wallpaper.emit(id, price))
	pc_overlay.apply_wallpaper.connect(func(id: String) -> void: apply_wallpaper.emit(id))
	pc_overlay.decor_action.connect(func(op: String, id: String) -> void: decor_action.emit(op, id))
	pc_overlay.launch_game.connect(func(id: String) -> void: pc_game.emit(id))
	pc_overlay.earned_coins.connect(func(amount: int, msg: String) -> void: pc_coins.emit(amount, msg))
	pc_overlay.closed.connect(func() -> void: immersive_closed.emit())
	root.add_child(pc_overlay)
	_phone_btn = _build_phone_button(insets.x)
	root.add_child(_phone_btn)
	_phone_overlay = _build_phone_overlay()
	root.add_child(_phone_overlay)
	_build_street_ui()
	_gym_vignette = _build_gym_vignette()
	root.add_child(_gym_vignette)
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
	for panel: Control in [stats_panel, weather_panel, quests_panel]:
		panel.visibility_changed.connect(_sync_phone_btn)
	set_weather(_weather_kind)
	set_mode("main")
	get_viewport().size_changed.connect(_apply_responsive_layout)
	_apply_responsive_layout()


func _process(delta: float) -> void:
	fps_label.visible = Graphics.show_fps and _mode not in ["pc", "tv"]
	if fps_label.visible:
		fps_label.text = "%d FPS · %s" % [Engine.get_frames_per_second(), Graphics.q()["name"]]
	if _hold_dir == -1 and _room_left_btn and not _room_left_btn.is_pressed():
		_release_room_hold()
	elif _hold_dir == 1 and _room_right_btn and not _room_right_btn.is_pressed():
		_release_room_hold()
	if action_bar and action_bar.visible:
		_nav_t += delta
		var pulse: float = 0.5 + 0.5 * sin(_nav_t * 4.5)
		for id: String in _nav_items:
			var item: Dictionary = _nav_items[id]
			var btn: Button = item["btn"] as Button
			var ic: TextureRect = item["icon"] as TextureRect
			var sh: TextureRect = item["shadow"] as TextureRect
			var glow: TextureRect = item["glow"] as TextureRect
			var hi: bool = bool(item.get("highlight", false))
			var press_k: float = 0.90 if (btn != null and btn.is_pressed()) else 1.0
			var target_s: Vector2 = Vector2(press_k, press_k)
			if ic != null:
				ic.pivot_offset = ic.size * 0.5
				ic.scale = ic.scale.lerp(target_s, clampf(delta * 18.0, 0.0, 1.0))
			if sh != null:
				sh.pivot_offset = sh.size * 0.5
				sh.scale = ic.scale if ic != null else target_s
			if glow != null:
				glow.visible = hi
				if hi:
					glow.modulate.a = 0.28 + 0.36 * pulse


## El botón del celular se aparta mientras hay un panel abierto: tapaba su botón de cerrar.
func _sync_phone_btn() -> void:
	var covered := stats_panel.visible or weather_panel.visible or quests_panel.visible
	_phone_btn.visible = _has_phone and _mode in ["main", "food"] and not covered


func _safe_insets() -> Vector2:
	var screen := DisplayServer.screen_get_size()
	var safe := DisplayServer.get_display_safe_area()
	if screen.y <= 0 or safe.size.y <= 0:
		return Vector2.ZERO
	var k := get_viewport().get_visible_rect().size.y / float(screen.y)
	var top := float(safe.position.y) * k
	var bottom := float(screen.y - safe.end.y) * k
	return Vector2(clampf(top, 0.0, 120.0), clampf(bottom, 0.0, 120.0))


## Recorte de pantalla a izquierda y derecha (móvil en horizontal).
func _safe_sides() -> Vector2:
	var screen := DisplayServer.screen_get_size()
	var safe := DisplayServer.get_display_safe_area()
	if screen.x <= 0 or safe.size.x <= 0:
		return Vector2.ZERO
	var k := get_viewport().get_visible_rect().size.x / float(screen.x)
	return Vector2(clampf(float(safe.position.x) * k, 0.0, 120.0), clampf(float(screen.x - safe.end.x) * k, 0.0, 120.0))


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
	var bar := BoxContainer.new()
	_top_row_hbox = bar
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_theme_constant_override("separation", 6)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", 8)
	bar.add_child(row)
	var icons := HBoxContainer.new()
	icons.alignment = BoxContainer.ALIGNMENT_END
	icons.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icons.add_theme_constant_override("separation", 8)
	bar.add_child(icons)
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
	_coin_pill_sb = pill_sb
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
	_coin_tex_rect = coin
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
	quests_button = _build_quests_button()
	# Botón compacto de Estados (abre el panel con los 5 anillos).
	stats_button = UiKit.icon_button(Catalog.icon("stats"), TOP_BTN)
	stats_button.tooltip_text = "Estados"
	stats_button.pressed.connect(func() -> void: open_stats(not stats_panel.visible))
	gear_button = UiKit.icon_button(Catalog.icon("gear"), TOP_BTN)
	gear_button.tooltip_text = "Ajustes"
	gear_button.pressed.connect(func() -> void: open_settings(not settings_panel.visible))
	# Clima, Estados y Ajustes van juntos.
	_top_icon_btns = [quests_button, weather_button, stats_button, gear_button]
	for tb: Button in _top_icon_btns:
		icons.add_child(tb)
	return bar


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
	var ccard := PanelContainer.new()
	var ccsb := StyleBoxFlat.new()
	ccsb.bg_color = Color("fff6ec")
	ccsb.border_color = Color("e8d2be")
	ccsb.set_border_width_all(2)
	ccsb.set_corner_radius_all(20)
	ccsb.content_margin_left = 14
	ccsb.content_margin_right = 14
	ccsb.content_margin_top = 8
	ccsb.content_margin_bottom = 8
	ccard.add_theme_stylebox_override("panel", ccsb)
	var cvb := VBoxContainer.new()
	cvb.add_theme_constant_override("separation", 2)
	var ctop := HBoxContainer.new()
	_country_name_lbl = Label.new()
	_country_name_lbl.add_theme_font_size_override("font_size", 22)
	_country_name_lbl.add_theme_color_override("font_color", INK)
	_country_name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ctop.add_child(_country_name_lbl)
	_country_sub_lbl = UiKit.small("")
	_country_sub_lbl.add_theme_font_size_override("font_size", 18)
	ctop.add_child(_country_sub_lbl)
	cvb.add_child(ctop)
	_country_effects_lbl = UiKit.small("")
	_country_effects_lbl.add_theme_font_size_override("font_size", 18)
	_country_effects_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	cvb.add_child(_country_effects_lbl)
	ccard.add_child(cvb)
	col.add_child(ccard)
	_refresh_country_card()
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
		open_quests(false)
		settings_panel.visible = false


func open_weather(on: bool) -> void:
	weather_panel.visible = on
	UiKit.set_icon_button_on(weather_button, on)
	if on:
		open_stats(false)
		open_quests(false)
		settings_panel.visible = false


# --- Objetivos, Metas & Habilidades --------------------------------------------------

const GYM_EQUIPMENT_ROUTINES: Array[Dictionary] = [
	{"id": "curl", "name": "Curl"},
	{"id": "press", "name": "Press"},
	{"id": "squat", "name": "Sentadillas"},
	{"id": "pullup", "name": "Dominadas"},
	{"id": "bag", "name": "Saco"},
]

const QUESTS_FOOT := "El premio se cobra solo · mañana habrá misiones nuevas"


func open_quests(on: bool) -> void:
	if quests_panel == null:
		return
	quests_panel.visible = on
	UiKit.set_icon_button_on(quests_button, on)
	if on:
		open_stats(false)
		open_weather(false)
		settings_panel.visible = false
		_sync_quests_tab()


func set_quests_tab(tab: String) -> void:
	_quests_tab = "habilidades" if tab == "habilidades" else "objetivos"
	_sync_quests_tab()


func _sync_quests_tab() -> void:
	var show_skills: bool = (_quests_tab == "habilidades")
	if _quests_obj_box:
		_quests_obj_box.visible = not show_skills
	if _quests_skills_box:
		_quests_skills_box.visible = show_skills
	if _quests_tab_obj_btn:
		_style_quests_tab(_quests_tab_obj_btn, not show_skills, Color("d98b1c"))
	if _quests_tab_skills_btn:
		_style_quests_tab(_quests_tab_skills_btn, show_skills, Color("2e90d1"))


func _style_quests_tab(btn: Button, active: bool, accent: Color) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = accent if active else Color("f3e5d7")
	sb.set_corner_radius_all(18)
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	sb.border_width_bottom = 2 if active else 0
	sb.border_color = accent.darkened(0.2)
	for st: String in ["normal", "hover", "pressed", "focus"]:
		btn.add_theme_stylebox_override(st, sb)
	var fc: Color = Color.WHITE if active else Color("6e564c")
	btn.add_theme_color_override("font_color", fc)
	btn.add_theme_color_override("font_hover_color", fc)
	btn.add_theme_color_override("font_pressed_color", fc)


## Cierra lo que haya abierto sobre la casa (celular, ajustes o tarjetas). false si nada.
func close_top_panel() -> bool:
	if _phone_overlay and _phone_overlay.visible:
		open_phone(false)
	elif settings_panel.visible:
		open_settings(false)
	elif quests_panel.visible:
		open_quests(false)
	elif stats_panel.visible:
		open_stats(false)
	elif weather_panel.visible:
		open_weather(false)
	else:
		return false
	return true


## Botón redondo con un trofeo dibujado por código y contador discreto "k/5".
func _build_quests_button() -> Button:
	var b := UiKit.icon_button(null, TOP_BTN)
	b.tooltip_text = "Objetivos y habilidades"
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
	col.add_theme_constant_override("separation", 8)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	var t := UiKit.small("Objetivos & Habilidades")
	t.add_theme_font_size_override("font_size", 25)
	t.add_theme_color_override("font_color", INK)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(t)
	_quests_count_lbl = UiKit.small("")
	_quests_count_lbl.add_theme_font_size_override("font_size", 21)
	head.add_child(_quests_count_lbl)
	var x := UiKit.icon_button(Catalog.icon("close"), 44)
	x.pressed.connect(func() -> void: open_quests(false))
	head.add_child(x)
	col.add_child(head)

	# Dos pestañas limpias: Objetivos / Habilidades.
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 8)
	_quests_tab_obj_btn = Button.new()
	_quests_tab_obj_btn.text = "Objetivos"
	_quests_tab_obj_btn.focus_mode = Control.FOCUS_NONE
	_quests_tab_obj_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_quests_tab_obj_btn.add_theme_font_size_override("font_size", 20)
	_quests_tab_obj_btn.pressed.connect(func() -> void: set_quests_tab("objetivos"))
	tabs.add_child(_quests_tab_obj_btn)
	_quests_tab_skills_btn = Button.new()
	_quests_tab_skills_btn.text = "Habilidades"
	_quests_tab_skills_btn.focus_mode = Control.FOCUS_NONE
	_quests_tab_skills_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_quests_tab_skills_btn.add_theme_font_size_override("font_size", 20)
	_quests_tab_skills_btn.pressed.connect(func() -> void: set_quests_tab("habilidades"))
	tabs.add_child(_quests_tab_skills_btn)
	col.add_child(tabs)

	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.custom_minimum_size.y = 260
	var sc_inner := VBoxContainer.new()
	sc_inner.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc_inner.add_theme_constant_override("separation", 8)
	sc.add_child(sc_inner)
	col.add_child(sc)

	# Pestaña 1: Objetivos (misiones del día + metas a medio plazo).
	_quests_obj_box = VBoxContainer.new()
	_quests_obj_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_quests_obj_box.add_theme_constant_override("separation", 8)
	var daily_hdr := UiKit.small("Misiones del día")
	daily_hdr.add_theme_font_size_override("font_size", 19)
	daily_hdr.add_theme_color_override("font_color", Color("7a5f54"))
	_quests_obj_box.add_child(daily_hdr)
	for q: Dictionary in Catalog.DAILY_QUESTS:
		_quests_obj_box.add_child(_quest_row(q))
	var foot := UiKit.small(QUESTS_FOOT)
	_quests_foot = foot
	foot.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	foot.add_theme_font_size_override("font_size", 16)
	foot.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_quests_obj_box.add_child(foot)

	var meta_hdr := UiKit.small("Metas")
	meta_hdr.add_theme_font_size_override("font_size", 19)
	meta_hdr.add_theme_color_override("font_color", Color("7a5f54"))
	_quests_obj_box.add_child(meta_hdr)
	_milestones_box = VBoxContainer.new()
	_milestones_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_milestones_box.add_theme_constant_override("separation", 6)
	_quests_obj_box.add_child(_milestones_box)
	_milestones_empty_lbl = UiKit.small("Completa actividades para avanzar en tus metas.")
	_milestones_empty_lbl.add_theme_font_size_override("font_size", 17)
	_milestones_empty_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_milestones_box.add_child(_milestones_empty_lbl)
	sc_inner.add_child(_quests_obj_box)

	# Pestaña 2: Habilidades (Trabajo, Cocina, Físico, Jardinería).
	_quests_skills_box = VBoxContainer.new()
	_quests_skills_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_quests_skills_box.add_theme_constant_override("separation", 10)
	_quests_skills_box.visible = false
	for sid: String in Catalog.SKILL_IDS:
		var sinfo_raw: Variant = Catalog.SKILL_INFO.get(sid, {})
		var sinfo: Dictionary = sinfo_raw if sinfo_raw is Dictionary else {}
		_quests_skills_box.add_child(_skill_row(sid, sinfo))
	var sfoot := UiKit.small("Sube de nivel trabajando, cocinando, entrenando y cuidando el patio.")
	sfoot.add_theme_font_size_override("font_size", 16)
	sfoot.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sfoot.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_quests_skills_box.add_child(sfoot)
	sc_inner.add_child(_quests_skills_box)

	_sync_quests_tab()
	card.add_child(col)
	return card


func _skill_row(sid: String, info: Dictionary) -> PanelContainer:
	var box := PanelContainer.new()
	var bsb := StyleBoxFlat.new()
	bsb.bg_color = Color("fff6ec")
	bsb.set_corner_radius_all(20)
	bsb.content_margin_left = 12
	bsb.content_margin_right = 14
	bsb.content_margin_top = 10
	bsb.content_margin_bottom = 10
	box.add_theme_stylebox_override("panel", bsb)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	var accent: Color = info.get("color", GOLD) as Color
	var ic := TextureRect.new()
	ic.texture = Catalog.icon(str(info.get("icon", "star")))
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ic.custom_minimum_size = Vector2(38, 38)
	ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(ic)
	var mid := VBoxContainer.new()
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid.add_theme_constant_override("separation", 6)
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 8)
	var nm := Label.new()
	nm.text = str(info.get("label", sid))
	nm.add_theme_font_size_override("font_size", 22)
	nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(nm)
	var lvl_lbl := Label.new()
	lvl_lbl.text = "Nv. 1"
	lvl_lbl.add_theme_font_size_override("font_size", 19)
	lvl_lbl.add_theme_color_override("font_color", accent.darkened(0.28))
	line.add_child(lvl_lbl)
	var pct_lbl := UiKit.small("0%")
	pct_lbl.add_theme_font_size_override("font_size", 17)
	pct_lbl.custom_minimum_size.x = 54
	pct_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	line.add_child(pct_lbl)
	mid.add_child(line)
	var bar := ProgressBar.new()
	bar.min_value = 0.0
	bar.max_value = 1.0
	bar.step = 0.005
	bar.value = 0.0
	bar.show_percentage = false
	bar.custom_minimum_size.y = 12
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color("ecd9ca")
	bg.set_corner_radius_all(6)
	var fg := StyleBoxFlat.new()
	fg.bg_color = accent
	fg.set_corner_radius_all(6)
	bar.add_theme_stylebox_override("background", bg)
	bar.add_theme_stylebox_override("fill", fg)
	mid.add_child(bar)
	# Ventaja que da el nivel actual y la que llega con el siguiente.
	var perk_lbl := UiKit.small("")
	perk_lbl.add_theme_font_size_override("font_size", 16)
	perk_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	mid.add_child(perk_lbl)
	row.add_child(mid)
	box.add_child(row)
	_skill_rows[sid] = {"lvl": lvl_lbl, "bar": bar, "fill": fg, "pct": pct_lbl, "perk": perk_lbl}
	return box


func _milestone_row(m: Dictionary) -> PanelContainer:
	var title_txt: String = str(m.get("title", m.get("name", "Meta")))
	var icon_key: String = str(m.get("icon", "star"))
	var goal_val: float = maxf(1.0, float(m.get("goal", 1)))
	var prog_val: float = clampf(float(m.get("progress", 0)), 0.0, goal_val)
	var done: bool = bool(m.get("done", prog_val >= goal_val))
	if done:
		prog_val = goal_val
	var reward_val: int = int(m.get("reward", 0))
	var box := PanelContainer.new()
	var bsb := StyleBoxFlat.new()
	bsb.bg_color = Color("e8f5e6") if done else Color("fff6ec")
	bsb.set_corner_radius_all(18)
	bsb.content_margin_left = 12
	bsb.content_margin_right = 14
	bsb.content_margin_top = 8
	bsb.content_margin_bottom = 8
	box.add_theme_stylebox_override("panel", bsb)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	var ic := TextureRect.new()
	ic.texture = Catalog.icon(icon_key)
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ic.custom_minimum_size = Vector2(34, 34)
	ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(ic)
	var mid := VBoxContainer.new()
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid.add_theme_constant_override("separation", 4)
	var line := HBoxContainer.new()
	var nm := Label.new()
	nm.text = title_txt
	nm.add_theme_font_size_override("font_size", 20)
	nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nm.clip_text = true
	nm.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	line.add_child(nm)
	var status := UiKit.small("¡Hecha!" if done else "%d/%d" % [int(roundf(prog_val)), int(roundf(goal_val))])
	status.add_theme_font_size_override("font_size", 18)
	line.add_child(status)
	mid.add_child(line)
	var bar := ProgressBar.new()
	bar.min_value = 0.0
	bar.max_value = goal_val
	bar.step = 0.01
	bar.value = prog_val
	bar.show_percentage = false
	bar.custom_minimum_size.y = 8
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color("ecd9ca")
	bg.set_corner_radius_all(4)
	var fg := StyleBoxFlat.new()
	fg.bg_color = DONE_GREEN if done else Color("d98b1c")
	fg.set_corner_radius_all(4)
	bar.add_theme_stylebox_override("background", bg)
	bar.add_theme_stylebox_override("fill", fg)
	mid.add_child(bar)
	row.add_child(mid)
	if reward_val > 0:
		var prize := Label.new()
		prize.text = "$%d" % reward_val
		prize.add_theme_font_size_override("font_size", 21)
		prize.add_theme_color_override("font_color", Color("b87400"))
		prize.custom_minimum_size.x = 46
		prize.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		prize.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(prize)
	var check := Control.new()
	check.custom_minimum_size = Vector2(28, 28)
	check.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	check.mouse_filter = Control.MOUSE_FILTER_IGNORE
	check.draw.connect(func() -> void: _draw_check(check))
	check.visible = done
	row.add_child(check)
	box.add_child(row)
	return box


## Actualiza habilidades (Trabajo, Cocina, Físico, Jardinería) y lista de metas a medio plazo.
## Compatible con skills como Dictionary de XP cruda {work: float} o {work: {level, progress}}.
func set_progress_data(skills: Dictionary, milestones: Array) -> void:
	_skills_data = skills.duplicate(true)
	# Las filas de metas solo se rehacen si cambian (esto se llama con cada premio).
	var same_goals: bool = not milestones.is_empty() and milestones == _milestones_data
	_milestones_data = milestones.duplicate(true)
	for sid: String in Catalog.SKILL_IDS:
		if not _skill_rows.has(sid):
			continue
		var row: Dictionary = _skill_rows[sid]
		var entry: Variant = skills.get(sid, 0.0)
		var lvl := 1
		var frac := 0.0
		var is_max := false
		if entry is Dictionary:
			var ed: Dictionary = entry as Dictionary
			lvl = maxi(1, int(ed.get("level", 1)))
			if ed.has("progress"):
				frac = clampf(float(ed.get("progress", 0.0)), 0.0, 1.0)
				is_max = bool(ed.get("is_max", lvl >= Biosim.SKILL_MAX_LEVEL and frac >= 0.999))
			else:
				var xp_d: float = clampf(float(ed.get("xp", 0.0)), Biosim.SKILL_MIN_XP, Biosim.SKILL_MAX_XP)
				lvl = clampi(1 + int(xp_d / Biosim.SKILL_XP_PER_LEVEL), 1, Biosim.SKILL_MAX_LEVEL)
				is_max = xp_d >= Biosim.SKILL_MAX_XP
				frac = 1.0 if is_max else clampf(fmod(xp_d, Biosim.SKILL_XP_PER_LEVEL) / Biosim.SKILL_XP_PER_LEVEL, 0.0, 1.0)
		else:
			var xp_v: float = clampf(float(entry) if (entry is float or entry is int) else 0.0, Biosim.SKILL_MIN_XP, Biosim.SKILL_MAX_XP)
			lvl = clampi(1 + int(xp_v / Biosim.SKILL_XP_PER_LEVEL), 1, Biosim.SKILL_MAX_LEVEL)
			is_max = xp_v >= Biosim.SKILL_MAX_XP
			frac = 1.0 if is_max else clampf(fmod(xp_v, Biosim.SKILL_XP_PER_LEVEL) / Biosim.SKILL_XP_PER_LEVEL, 0.0, 1.0)
		(row["lvl"] as Label).text = "Nv. %d" % lvl
		(row["bar"] as ProgressBar).value = frac
		(row["pct"] as Label).text = "MAX" if is_max else "%d%%" % roundi(frac * 100.0)
		var perk_now: String = "Ahora: %s" % Catalog.skill_perk_text(sid, lvl) if lvl > 1 else ""
		var perk_next: String = "Nv. %d: %s" % [lvl + 1, Catalog.skill_perk_text(sid, lvl + 1)] if lvl < Biosim.SKILL_MAX_LEVEL else ""
		(row["perk"] as Label).text = perk_now + ("\n" if perk_now != "" and perk_next != "" else "") + perk_next
	if _milestones_box != null and not same_goals:
		UiKit.clear(_milestones_box)
		var added := 0
		for mv: Variant in milestones:
			if mv is Dictionary:
				_milestones_box.add_child(_milestone_row(mv as Dictionary))
				added += 1
		if added == 0:
			var empty_l := UiKit.small("Completa actividades para avanzar en tus metas.")
			empty_l.add_theme_font_size_override("font_size", 17)
			empty_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			_milestones_box.add_child(empty_l)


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
	_quest_rows[str(q["id"])] = {"bar": bar, "fill": fg, "status": status, "check": check, "bg": bsb, "box": box}
	return box


## Refleja el progreso de hoy: filas del panel y contador del botón. `ids` son las misiones
## del día (vacío = todas) y `note` sustituye al texto del pie.
func set_quests(progress: Dictionary, claimed: Dictionary, ids: Array[String] = [], note := "") -> void:
	var total: int = Catalog.DAILY_QUESTS.size() if ids.is_empty() else ids.size()
	var completed := 0
	_quests_foot.text = note if note != "" else QUESTS_FOOT
	for q: Dictionary in Catalog.DAILY_QUESTS:
		var qid: String = str(q["id"])
		var today: bool = ids.is_empty() or qid in ids
		(_quest_rows[qid]["box"] as Control).visible = today
		if not today:
			continue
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
	if _mode in ["pc", "tv"]:
		# A pantalla completa no se ve nada del HUD: la barra de tareas lo avisa y sale luego.
		if _banner_queue.size() < 4:
			_banner_queue.append([title, subtitle, seconds])
		if _mode == "pc":
			pc_overlay.notice(title)
		return
	_banner_title.text = title
	_banner_sub.text = subtitle
	_banner_sub.visible = subtitle != ""
	var text_w := get_viewport().get_visible_rect().size.x - 190.0
	_wrap_label(_banner_title, text_w)
	_wrap_label(_banner_sub, text_w)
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
	_banner_tween.tween_callback(_next_banner)


func _next_banner() -> void:
	banner.hide()
	if _banner_queue.is_empty() or _mode in ["pc", "tv"]:
		return
	var b: Array = _banner_queue.pop_front()
	show_banner(str(b[0]), str(b[1]), float(b[2]))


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
	p.set_anchors_preset(Control.PRESET_CENTER_TOP)
	p.grow_horizontal = Control.GROW_DIRECTION_BOTH
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toast_label = Label.new()
	toast_label.add_theme_font_size_override("font_size", 30)
	toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	p.add_child(toast_label)
	p.modulate.a = 0.0
	return p


func _load_nav_icon(file_name: String, fallback_key: String) -> Texture2D:
	if _nav_tex_cache.has(file_name):
		return _nav_tex_cache[file_name] as Texture2D
	var path: String = "res://assets/ui/icons/" + file_name
	var tex: Texture2D = null
	if ResourceLoader.exists(path):
		tex = load(path) as Texture2D
	if tex == null and FileAccess.file_exists(path):
		var bytes: PackedByteArray = FileAccess.get_file_as_bytes(path)
		if not bytes.is_empty():
			var img := Image.new()
			if img.load_png_from_buffer(bytes) == OK:
				tex = ImageTexture.create_from_image(img)
	if tex == null:
		tex = Catalog.icon(fallback_key)
	if tex != null:
		_nav_tex_cache[file_name] = tex
	return tex


func _make_glow_tex(col: Color) -> GradientTexture2D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
	g.colors = PackedColorArray([Color(col.r, col.g, col.b, 0.72), Color(col.r, col.g, col.b, 0.25), Color(col.r, col.g, col.b, 0.0)])
	var gt := GradientTexture2D.new()
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(0.5, 0.0)
	gt.gradient = g
	gt.width = 96
	gt.height = 96
	return gt


func _set_nav_highlight(id: String, on: bool) -> void:
	if not _nav_items.has(id):
		return
	var item: Dictionary = _nav_items[id]
	item["highlight"] = on
	_nav_items[id] = item
	var glow: TextureRect = item["glow"] as TextureRect
	if glow != null and not on:
		glow.visible = false


func _build_action_bar() -> PanelContainer:
	var card := PanelContainer.new()
	# Barra completamente transparente: sin recuadro blanco detrás de los 5 botones.
	card.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var row := HBoxContainer.new()
	_action_row = row
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 4)
	var defs := [
		["eat", "nav_eat.png", "apple", Color("ff9a76"), "Comer"],
		["play", "nav_play.png", "ball", Color("8fd3a8"), "Jugar"],
		["bath", "nav_bath.png", "bath", Color("8fd0f5"), "Bañar"],
		["sleep", "nav_sleep.png", "moon", Color("9a9cf0"), "Dormir"],
		["style", "nav_dress.png", "shirt", Color("ffb7d0"), "Vestir"],
	]
	for d: Array in defs:
		var id: String = str(d[0])
		var icon_file: String = str(d[1])
		var fallback_key: String = str(d[2])
		var col: Color = d[3] as Color
		var label_txt: String = str(d[4])
		var tex: Texture2D = _load_nav_icon(icon_file, fallback_key)
		var b := Button.new()
		b.focus_mode = Control.FOCUS_NONE
		b.action_mode = BaseButton.ACTION_MODE_BUTTON_RELEASE
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var empty_sb := StyleBoxEmpty.new()
		for st: String in ["normal", "hover", "pressed", "focus", "disabled"]:
			b.add_theme_stylebox_override(st, empty_sb)
		var vb := VBoxContainer.new()
		vb.alignment = BoxContainer.ALIGNMENT_CENTER
		vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vb.set_anchors_preset(Control.PRESET_FULL_RECT)
		vb.add_theme_constant_override("separation", 2)
		var wrap := Control.new()
		wrap.custom_minimum_size = Vector2(_nav_icon_size, _nav_icon_size)
		wrap.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var glow := TextureRect.new()
		glow.texture = _make_glow_tex(col)
		glow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		glow.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		glow.set_anchors_preset(Control.PRESET_FULL_RECT)
		glow.offset_left = -12
		glow.offset_right = 12
		glow.offset_top = -12
		glow.offset_bottom = 12
		glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
		glow.visible = false
		wrap.add_child(glow)
		var sh := TextureRect.new()
		sh.texture = tex
		sh.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		sh.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		sh.set_anchors_preset(Control.PRESET_FULL_RECT)
		sh.offset_top = 5
		sh.offset_bottom = 5
		sh.modulate = Color(0.06, 0.03, 0.01, 0.42)
		sh.mouse_filter = Control.MOUSE_FILTER_IGNORE
		wrap.add_child(sh)
		var ic := TextureRect.new()
		ic.texture = tex
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ic.set_anchors_preset(Control.PRESET_FULL_RECT)
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		wrap.add_child(ic)
		vb.add_child(wrap)
		var lbl := Label.new()
		lbl.text = label_txt
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lbl.add_theme_font_size_override("font_size", 24)
		lbl.add_theme_color_override("font_color", Color("fffaf5"))
		lbl.add_theme_color_override("font_outline_color", Color(0.16, 0.09, 0.05, 0.88))
		lbl.add_theme_constant_override("outline_size", 6)
		lbl.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.50))
		lbl.add_theme_constant_override("shadow_offset_x", 0)
		lbl.add_theme_constant_override("shadow_offset_y", 2)
		lbl.add_theme_constant_override("shadow_outline_size", 4)
		vb.add_child(lbl)
		b.add_child(vb)
		b.custom_minimum_size = Vector2(_nav_icon_size + 12, _nav_icon_size + 34)
		b.pressed.connect(func() -> void: action.emit(id))
		buttons[id] = b
		_nav_items[id] = {
			"btn": b,
			"icon_wrap": wrap,
			"icon": ic,
			"shadow": sh,
			"glow": glow,
			"label": lbl,
			"color": col,
			"highlight": false,
		}
		row.add_child(b)
	card.add_child(row)
	return card


func _build_mode_bar() -> PanelContainer:
	var card := PanelContainer.new()
	var bar := BoxContainer.new()
	_mode_box = bar
	bar.vertical = true
	bar.add_theme_constant_override("separation", 12)
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 12)
	bar.add_child(box)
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
	eat_bite_button = UiKit.chip("Comer bocado", true, func() -> void: action.emit("eat_bite"), Color("22a35a"))
	eat_bite_button.add_theme_font_size_override("font_size", 24)
	eat_bite_button.visible = false
	btns.add_child(eat_bite_button)
	mode_button = Button.new()
	mode_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	mode_button.focus_mode = Control.FOCUS_NONE
	mode_button.pressed.connect(func() -> void: action.emit("done"))
	btns.add_child(mode_button)
	mode_alt_button = UiKit.chip("Dormir rápido $1", true, func() -> void: action.emit("sleep_fast"), Color("6e78d6"))
	mode_alt_button.add_theme_font_size_override("font_size", 22)
	mode_alt_button.visible = false
	btns.add_child(mode_alt_button)
	bar.add_child(btns)
	card.add_child(bar)
	return card


func _build_food_tray() -> PanelContainer:
	var card := PanelContainer.new()
	var scroll := ScrollContainer.new()
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size.y = 214
	_food_scroll = scroll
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
	b.mouse_filter = Control.MOUSE_FILTER_PASS  # deja arrastrar la bandeja con el dedo encima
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
	pl.text = str(CountriesConfig.scaled_price(_country_id, int(f["price"])))
	pl.add_theme_font_size_override("font_size", 24)
	pl.add_theme_color_override("font_color", Color("b87400"))
	food_price_labels[str(f["id"])] = pl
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


## Reduce la letra de la cabecera hasta que "Nombre · Estado" quepa entero.
func _fit_name() -> void:
	var room_w := name_label.size.x - 10.0
	if room_w < 40.0:
		return
	var max_fs := 36
	var min_fs := 22
	var w := UiKit.font().get_string_size(name_label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, max_fs).x
	var fs := clampi(int(float(max_fs) * room_w / maxf(w, 1.0)), min_fs, max_fs)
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
	_phone_coins = sim.coins
	if _phone_overlay and _phone_overlay.visible:
		_refresh_phone_header()
	for id: String in food_cards:
		var f: Dictionary = Catalog.food(id)
		var eff_price: int = CountriesConfig.scaled_price(_country_id, int(f.get("price", 1)))
		(food_cards[id] as Button).modulate.a = 1.0 if sim.coins >= eff_price else 0.45
		if food_price_labels.has(id):
			(food_price_labels[id] as Label).text = str(eff_price)
	_set_nav_highlight("eat", sim.get_need("hunger") < 0.3)
	_set_nav_highlight("play", sim.get_need("fun") < 0.3)
	_set_nav_highlight("bath", sim.get_need("hygiene") < 0.3)
	_set_nav_highlight("sleep", sim.get_need("energy") < 0.3 or sim.get_need("sleep") < 0.3)


## Modos: main, food, bath, play, sleep, wardrobe, origin, intro, pc, tv, dance, gym, stargaze, sofa, busy.
func set_mode(mode: String) -> void:
	_mode = mode
	var immersive := mode in ["pc", "tv", "slots", "dance", "gym", "stargaze", "sofa", "origin", "street"]
	_delivery_btn.visible = _delivery_here and mode == "main"
	if mode != "street":
		hide_dialog()
	action_bar.visible = mode == "main" or mode == "food"
	room_bar.visible = mode == "main"
	_nav_box.visible = action_bar.visible
	dance_bar.visible = mode == "dance"
	patio_exit_bar.visible = mode in ["gym", "stargaze", "sofa"]
	if _gym_top_bar:
		_gym_top_bar.visible = mode == "gym"
	if _phone_btn:
		_phone_btn.visible = _has_phone and mode in ["main", "food"]
	if _phone_overlay and mode not in ["main", "food"]:
		_phone_overlay.visible = false
	if mode == "gym":
		_patio_exit_lbl.text = "Gym exterior · ¡Sigue la zona verde!"
		if _patio_exit_btn:
			_patio_exit_btn.text = "Salir"
		if _sofa_tv_btn:
			_sofa_tv_btn.visible = false
		if _gym_scroll:
			_gym_scroll.visible = true
		if _gym_meter_box:
			_gym_meter_box.visible = true
	elif mode == "stargaze":
		_patio_exit_lbl.text = "Mirando las estrellas…"
		if _patio_exit_btn:
			_patio_exit_btn.text = "Salir"
		if _sofa_tv_btn:
			_sofa_tv_btn.visible = false
		if _gym_scroll:
			_gym_scroll.visible = false
		if _gym_meter_box:
			_gym_meter_box.visible = false
	elif mode == "sofa":
		_patio_exit_lbl.text = "Descansando en el sofá"
		if _patio_exit_btn:
			_patio_exit_btn.text = "Levantarse"
		if _sofa_tv_btn:
			_sofa_tv_btn.visible = true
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
	if mode in ["wardrobe", "origin", "intro", "pc", "tv", "slots", "dance", "gym", "stargaze", "sofa"]:
		hide_toast()
		open_stats(false)
		open_weather(false)
	if mode not in ["main", "food", "busy"]:
		open_quests(false)
	if mode in ["pc", "tv"]:
		settings_panel.visible = false
		if _banner_tween:
			_banner_tween.kill()
		banner.hide()
	elif mode == "main" and not banner.visible:
		_next_banner()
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
			mode_hint.text = "Toca Comer bocado para dar cada mordida"
			mode_button.text = "Terminar"
	if eat_bite_button:
		eat_bite_button.visible = mode == "eat"
	if mode_alt_button:
		mode_alt_button.visible = mode == "sleep"
	if mode_meter:
		mode_meter.visible = mode == "eat"
	# Al entrar o salir de un modo con lienzo propio, el cambio de tamaño recoloca todo.
	UiKit.sync_canvas(get_window(), overlay_canvas())


func mode() -> String:
	return _mode


func set_bath_step(hint: String, button: String) -> void:
	mode_hint.text = hint
	mode_button.text = button


func set_room(room_name: String, can_left: bool, can_right: bool, room_id := "") -> void:
	room_label.text = room_name
	if room_id != "":
		_room = room_id
	(room_bar.get_meta("left") as Button).disabled = not can_left
	(room_bar.get_meta("right") as Button).disabled = not can_right
	(room_bar.get_meta("left") as Button).modulate.a = 1.0 if can_left else 0.35
	(room_bar.get_meta("right") as Button).modulate.a = 1.0 if can_right else 0.35


## Guarda el último estado de las macetas (la barra flotante fue eliminada en v0.17.0).
func set_plant_states(plants: Array) -> void:
	_last_plants = plants


func set_score(n: int) -> void:
	score_label.text = str(n)
	score_label.pivot_offset = score_label.size * 0.5
	var tw := create_tween()
	tw.tween_property(score_label, "scale", Vector2(1.25, 1.25), 0.06)
	tw.tween_property(score_label, "scale", Vector2.ONE, 0.14)


func say(text: String, seconds := 2.2) -> void:
	if _mode in ["pc", "tv"]:
		if _mode == "pc":
			pc_overlay.notice(text)
		return
	toast_label.text = text
	_wrap_label(toast_label, get_viewport().get_visible_rect().size.x - 100.0)
	# Rectángulo nulo centrado: el tamaño sale del texto (y se encoge si el anterior era más largo).
	toast.offset_left = 0.0
	toast.offset_right = 0.0
	toast.offset_bottom = 0.0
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
	for c: Control in [room_bar, action_bar, dance_bar, patio_exit_bar, food_tray, mode_bar, wardrobe_panel, hospital_panel]:
		if c.visible:
			y = minf(y, c.get_global_rect().position.y)
	return y


func _build_dance_bar() -> PanelContainer:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", UiKit.glass(0.82, 28, 12))
	var col := BoxContainer.new()
	_dance_box = col
	col.vertical = true
	col.add_theme_constant_override("separation", 8)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 16)
	var t := UiKit.small("♪  Modo Baile")
	t.add_theme_font_size_override("font_size", 26)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(t)
	var out := UiKit.chip("Salir", true, func() -> void: immersive_closed.emit(), Color("d96b59"))
	out.size_flags_horizontal = Control.SIZE_SHRINK_END
	_dance_exit_btn = out
	head.add_child(out)
	col.add_child(head)
	var sc := ScrollContainer.new()
	sc.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	sc.custom_minimum_size.y = 66
	sc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_dance_row = HBoxContainer.new()
	_dance_row.add_theme_constant_override("separation", 8)
	_dance_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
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
	_sofa_tv_btn = UiKit.chip("Ver TV", true, func() -> void: enter_tv.emit(), Color("3a82c4"))
	_sofa_tv_btn.size_flags_horizontal = Control.SIZE_SHRINK_END
	_sofa_tv_btn.visible = false
	row.add_child(_sofa_tv_btn)
	_patio_exit_btn = UiKit.chip("Salir", true, func() -> void: immersive_closed.emit(), Color("d96b59"))
	_patio_exit_btn.size_flags_horizontal = Control.SIZE_SHRINK_END
	row.add_child(_patio_exit_btn)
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
	_gym_sweet = sweet
	_gym_cursor = ColorRect.new()
	_gym_cursor.color = Color.WHITE
	_gym_cursor.size = Vector2(12, 32)
	_gym_cursor.position = Vector2(104, 0)
	_gym_cursor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_gym_track.add_child(_gym_cursor)
	grow.add_child(_gym_track)
	var pulse_btn := UiKit.chip("¡IMPULSO!", true, func() -> void: gym_pulse.emit(), Color("e86b3a"))
	pulse_btn.add_theme_font_size_override("font_size", 21)
	# Cuenta al bajar el dedo: al soltar llegaba unos 100 ms tarde al ritmo.
	pulse_btn.action_mode = BaseButton.ACTION_MODE_BUTTON_PRESS
	grow.add_child(pulse_btn)
	gbox.add_child(grow)
	_gym_meter_box = gbox
	_gym_meter_box.visible = false
	col.add_child(_gym_meter_box)
	card.add_child(col)
	card.visible = false
	set_gym_style(_gym_style)
	return card


func _build_gym_top_bar() -> PanelContainer:
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.10, 0.12, 0.18, 0.86)
	sb.border_color = Color(1.0, 0.65, 0.35, 0.72)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(26)
	sb.content_margin_left = 20
	sb.content_margin_right = 20
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	card.add_theme_stylebox_override("panel", sb)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 24)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	_gym_reps_lbl = _add_gym_stat(row, "REPS", "0", Color("fff7ed"))
	_gym_combo_val_lbl = _add_gym_stat(row, "COMBO", "x0", Color("fde047"))
	_gym_goal_lbl = _add_gym_stat(row, "OBJETIVO", "5", Color("6ee7b7"))
	card.add_child(row)
	card.visible = false
	return card


func _add_gym_stat(parent: HBoxContainer, title_txt: String, val_txt: String, val_color: Color) -> Label:
	var vb := VBoxContainer.new()
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_theme_constant_override("separation", -2)
	var tl := Label.new()
	tl.text = title_txt
	tl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tl.add_theme_font_size_override("font_size", 14)
	tl.add_theme_color_override("font_color", Color(0.85, 0.88, 0.94, 0.85))
	vb.add_child(tl)
	var vl := Label.new()
	vl.text = val_txt
	vl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vl.add_theme_font_size_override("font_size", 30)
	vl.add_theme_color_override("font_color", val_color)
	vb.add_child(vl)
	parent.add_child(vb)
	return vl


func set_gym_unlocked(_on: bool) -> void:
	pass


## Viñeta de borde rojo oscuro suave alrededor de los 4 bordes de la pantalla.
func _build_gym_vignette() -> Control:
	var wrap := Control.new()
	wrap.set_anchors_preset(Control.PRESET_FULL_RECT)
	wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wrap.modulate.a = 0.0
	wrap.visible = false
	var c_edge := Color(0.55, 0.02, 0.04, 0.42)
	var c_mid := Color(0.55, 0.02, 0.04, 0.0)
	# Superior
	wrap.add_child(_vig_strip(0.0, 1.0, 0.0, 0.22, Vector2(0, 0), Vector2(0, 1), c_edge, c_mid))
	# Inferior
	wrap.add_child(_vig_strip(0.0, 1.0, 0.78, 1.0, Vector2(0, 1), Vector2(0, 0), c_edge, c_mid))
	# Izquierda
	wrap.add_child(_vig_strip(0.0, 0.20, 0.0, 1.0, Vector2(0, 0), Vector2(1, 0), c_edge, c_mid))
	# Derecha
	wrap.add_child(_vig_strip(0.80, 1.0, 0.0, 1.0, Vector2(1, 0), Vector2(0, 0), c_edge, c_mid))
	return wrap


func _vig_strip(al: float, ar: float, at: float, ab: float, ffrom: Vector2, fto: Vector2, c0: Color, c1: Color) -> TextureRect:
	var g := Gradient.new()
	g.set_color(0, c0)
	g.set_color(1, c1)
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill_from = ffrom
	gt.fill_to = fto
	gt.width = 64
	gt.height = 64
	var tr := TextureRect.new()
	tr.anchor_left = al
	tr.anchor_right = ar
	tr.anchor_top = at
	tr.anchor_bottom = ab
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_SCALE
	tr.texture = gt
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return tr


func flash_gym_miss() -> void:
	if _gym_vignette == null:
		return
	if _gym_vig_tw:
		_gym_vig_tw.kill()
	_gym_vignette.visible = true
	_gym_vignette.modulate.a = 0.0
	_gym_vig_tw = create_tween()
	_gym_vig_tw.tween_property(_gym_vignette, "modulate:a", 1.0, 0.07)
	_gym_vig_tw.tween_property(_gym_vignette, "modulate:a", 0.0, 0.38)
	_gym_vig_tw.tween_callback(_gym_vignette.hide)


# --- Celular Pulse & App ComidaYa ---------------------------------------------------

func _build_phone_button(top_inset: float) -> Button:
	var b := Button.new()
	b.icon = load("res://assets/ui/icons/phone.png")
	b.expand_icon = true
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.tooltip_text = "Celular Pulse"
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(68, 68)
	b.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	b.offset_right = -18
	b.offset_left = -86
	b.offset_top = 86 + top_inset
	b.offset_bottom = 154 + top_inset
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(1.0, 0.985, 0.965, 0.94)
	sb.set_corner_radius_all(60)
	sb.set_content_margin_all(12)
	sb.shadow_color = Color(0.35, 0.2, 0.12, 0.22)
	sb.shadow_size = 6
	sb.shadow_offset = Vector2(0, 3)
	for st: String in ["normal", "hover", "focus"]:
		b.add_theme_stylebox_override(st, sb)
	var sb_p := sb.duplicate() as StyleBoxFlat
	sb_p.bg_color = Color("f3e6dc")
	b.add_theme_stylebox_override("pressed", sb_p)
	b.pressed.connect(func() -> void: open_phone(true))
	b.visible = false
	return b


## Aviso de que el repartidor está en la puerta y cuadro de diálogo de la calle.
func _build_street_ui() -> void:
	_delivery_btn = UiKit.chip("¡Llegó tu pedido! · Salir a la calle", true, func() -> void: go_outside.emit(), Color("fa0050"))
	_delivery_btn.add_theme_font_size_override("font_size", 23)
	_delivery_btn.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_delivery_btn.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_delivery_btn.custom_minimum_size = Vector2(460, 72)
	_delivery_btn.visible = false
	root.add_child(_delivery_btn)
	_dialog = PanelContainer.new()
	_dialog.add_theme_stylebox_override("panel", UiKit.glass(0.96, 30, 20))
	_dialog.anchor_left = 0.0
	_dialog.anchor_right = 1.0
	_dialog.anchor_top = 1.0
	_dialog.anchor_bottom = 1.0
	_dialog.offset_left = 22
	_dialog.offset_right = -22
	_dialog.offset_top = -26
	_dialog.offset_bottom = -26
	_dialog.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_dialog.visible = false
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	_dialog.add_child(vb)
	_dialog_name = Label.new()
	_dialog_name.add_theme_font_size_override("font_size", 24)
	_dialog_name.add_theme_color_override("font_color", Color("fa0050"))
	vb.add_child(_dialog_name)
	_dialog_text = Label.new()
	_dialog_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_dialog_text.add_theme_font_size_override("font_size", 26)
	vb.add_child(_dialog_text)
	_dialog_opts = VBoxContainer.new()
	_dialog_opts.add_theme_constant_override("separation", 10)
	vb.add_child(_dialog_opts)
	root.add_child(_dialog)


## Aviso flotante con el pedido en la puerta (solo se ve en la pantalla principal).
func set_delivery_here(on: bool) -> void:
	_delivery_here = on
	_delivery_btn.visible = on and _mode == "main"
	_place_delivery_btn()


## Justo encima de la barra de cuartos: no tapa la cara.
func _place_delivery_btn() -> void:
	if _delivery_btn == null:
		return
	_delivery_btn.offset_bottom = minf(bottom_ui_top(), get_viewport().get_visible_rect().size.y) - 14.0
	_delivery_btn.offset_top = _delivery_btn.offset_bottom - 72.0


## Frase de un personaje con sus respuestas; `picked` recibe el número de la elegida.
func show_dialog(speaker: String, text: String, options: Array[String], picked: Callable) -> void:
	_dialog_name.text = speaker
	_dialog_text.text = text
	UiKit.clear(_dialog_opts)
	for i in options.size():
		var idx := i
		var b := UiKit.chip(options[i], i == 0, func() -> void:
			Sfx.play("click_soft")
			hide_dialog()
			picked.call(idx), Color("fa0050"))
		b.custom_minimum_size.y = maxf(66.0, _touch * 0.75)
		b.add_theme_font_size_override("font_size", 23)
		_dialog_opts.add_child(b)
	_dialog.visible = true


func hide_dialog() -> void:
	_dialog.visible = false


## Celular tipo smartphone real: fondo de pantalla, barra de estado, rejilla de apps y dock.
## Abajo, un único botón: apagar en el inicio y flecha atrás dentro de una app.
func _build_phone_overlay() -> Control:
	var shade := ColorRect.new()
	shade.color = Color(0.04, 0.06, 0.12, 0.55)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.visible = false
	shade.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and (e as InputEventMouseButton).pressed:
			open_phone(false))
	shade.resized.connect(_fit_phone)

	# El marco recorta el fondo con sus esquinas redondeadas.
	_phone_frame = Panel.new()
	var bsb := StyleBoxFlat.new()
	bsb.bg_color = Color("0b1020")
	bsb.set_corner_radius_all(54)
	_phone_frame.add_theme_stylebox_override("panel", bsb)
	_phone_frame.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
	_phone_frame.mouse_filter = Control.MOUSE_FILTER_STOP
	shade.add_child(_phone_frame)
	_phone_wall = TextureRect.new()
	_phone_wall.texture = load("res://assets/wallpapers/win11_abstract.jpg")
	_phone_wall.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_phone_wall.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_phone_wall.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_phone_frame.add_child(_phone_wall)
	_phone_wall.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# Borde del teléfono, fuera del recorte para que se vea entero.
	_phone_rim = Panel.new()
	var rsb := StyleBoxFlat.new()
	rsb.draw_center = false
	rsb.border_color = Color("111318")
	rsb.set_border_width_all(9)
	rsb.set_corner_radius_all(58)
	rsb.shadow_color = Color(0.0, 0.0, 0.0, 0.4)
	rsb.shadow_size = 20
	_phone_rim.add_theme_stylebox_override("panel", rsb)
	_phone_rim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shade.add_child(_phone_rim)

	var pad := MarginContainer.new()
	for side: String in ["left", "right"]:
		pad.add_theme_constant_override("margin_" + side, 22)
	pad.add_theme_constant_override("margin_top", 20)
	pad.add_theme_constant_override("margin_bottom", 16)
	_phone_frame.add_child(pad)
	pad.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 12)
	pad.add_child(col)

	# Barra de estado: hora a la izquierda; cobertura, wifi y batería a la derecha.
	var status := HBoxContainer.new()
	status.custom_minimum_size.y = 32
	_phone_clock_lbl = Label.new()
	_phone_clock_lbl.add_theme_font_size_override("font_size", 22)
	_phone_clock_lbl.add_theme_color_override("font_color", Color.WHITE)
	_phone_clock_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	status.add_child(_phone_clock_lbl)
	_phone_signal = Control.new()
	_phone_signal.custom_minimum_size = Vector2(112, 28)
	_phone_signal.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_phone_signal.draw.connect(_draw_phone_signal)
	status.add_child(_phone_signal)
	col.add_child(status)

	_phone_coins_lbl = Label.new()
	_phone_coins_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_phone_coins_lbl.add_theme_font_size_override("font_size", 20)
	_phone_coins_lbl.add_theme_color_override("font_color", Color("fde047"))
	col.add_child(_phone_coins_lbl)

	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_phone_body = VBoxContainer.new()
	_phone_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_phone_body.add_theme_constant_override("separation", 14)
	sc.add_child(_phone_body)
	col.add_child(sc)

	_phone_dock = PanelContainer.new()
	var dsb := StyleBoxFlat.new()
	dsb.bg_color = Color(1.0, 1.0, 1.0, 0.26)
	dsb.set_corner_radius_all(34)
	dsb.set_content_margin_all(12)
	_phone_dock.add_theme_stylebox_override("panel", dsb)
	col.add_child(_phone_dock)

	_phone_nav = Button.new()
	_phone_nav.flat = true
	_phone_nav.focus_mode = Control.FOCUS_NONE
	_phone_nav.custom_minimum_size = Vector2(UiKit.touch_min, 64)
	_phone_nav.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_phone_nav.draw.connect(_draw_phone_nav)
	_phone_nav.pressed.connect(_on_phone_nav)
	col.add_child(_phone_nav)
	return shade


## Tamaño del teléfono: proporción de móvil en vertical y todo el alto útil en horizontal.
func _fit_phone() -> void:
	if _phone_frame == null or _phone_overlay == null:
		return
	var area := _phone_overlay.size
	var h := minf(area.y - 70.0, 1040.0)
	var sz := Vector2(minf(area.x - 60.0, maxf(h * 0.5, 480.0)), h)
	var at := (area - sz) * 0.5
	_phone_frame.size = sz
	_phone_frame.position = at
	_phone_rim.size = sz + Vector2(12.0, 12.0)
	_phone_rim.position = at - Vector2(6.0, 6.0)


func _draw_phone_signal() -> void:
	var c := Color.WHITE
	var y := 23.0
	for i in 4:
		var bh := 6.0 + 4.0 * float(i)
		var on := i < (1 if _outage_on else 3)
		_phone_signal.draw_rect(Rect2(float(i) * 7.0, y - bh, 5.0, bh), c if on else Color(c, 0.35))
	var w := Vector2(48.0, y - 2.0)
	for i in 3:
		_phone_signal.draw_arc(w, 4.0 + 5.5 * float(i), -PI * 0.75, -PI * 0.25, 10, Color(c, 0.35 if _outage_on else 1.0), 3.2, true)
	_phone_signal.draw_rect(Rect2(70.0, 8.0, 34.0, 16.0), c, false, 2.0)
	_phone_signal.draw_rect(Rect2(73.0, 11.0, 24.0, 10.0), Color("ffd23f"))
	_phone_signal.draw_rect(Rect2(105.0, 13.0, 3.0, 6.0), c)


## Icono dibujado: apagado en la pantalla de inicio, flecha atrás dentro de una app.
func _draw_phone_nav() -> void:
	var c := _phone_nav.size * 0.5
	_phone_nav.draw_circle(c, 29.0, Color(0.0, 0.0, 0.0, 0.42))
	if _phone_screen == "home":
		var red := Color("ff6b5e")
		_phone_nav.draw_arc(c, 13.0, -PI * 0.5 + 0.62, PI * 1.5 - 0.62, 28, red, 4.2, true)
		_phone_nav.draw_line(c + Vector2(0.0, -17.0), c + Vector2(0.0, -3.0), red, 4.2, true)
	else:
		_phone_nav.draw_polyline(PackedVector2Array([c + Vector2(0.0, -12.0), c + Vector2(-12.0, 0.0), c + Vector2(0.0, 12.0)]), Color.WHITE, 4.2, true)
		_phone_nav.draw_line(c + Vector2(-11.0, 0.0), c + Vector2(14.0, 0.0), Color.WHITE, 4.2, true)


func _on_phone_nav() -> void:
	Sfx.play("click_soft")
	if _phone_screen == "home":
		open_phone(false)
	else:
		_open_phone_app("home")


func _open_phone_app(screen: String) -> void:
	_phone_screen = screen
	_phone_status_msg = ""
	_refresh_phone_header()
	_fill_phone()


## Icono de app: baldosa redondeada con su nombre. zoom > 1 amplía el dibujo del icono.
func _phone_app(label_txt: String, tex: Texture2D, bg: Color, action: Callable, zoom := 1.0, margin := 14.0) -> Button:
	var b := Button.new()
	b.flat = true
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(98, 128)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var vb := VBoxContainer.new()
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_theme_constant_override("separation", 5)
	b.add_child(vb)
	vb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var tile := Panel.new()
	tile.custom_minimum_size = Vector2(88, 88)
	tile.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	tile.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tile.clip_contents = true
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(22)
	tile.add_theme_stylebox_override("panel", sb)
	vb.add_child(tile)
	var ic := TextureRect.new()
	ic.texture = tex
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var side := (88.0 - margin * 2.0) * zoom
	ic.size = Vector2(side, side)
	ic.position = Vector2.ONE * (88.0 - side) * 0.5
	tile.add_child(ic)
	var l := Label.new()
	l.text = label_txt
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.clip_text = true
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_size_override("font_size", 17)
	l.add_theme_color_override("font_color", Color.WHITE)
	l.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.6))
	vb.add_child(l)
	b.pressed.connect(func() -> void:
		Sfx.play("click_soft")
		action.call())
	return b


## App del celular que abre un panel del juego.
func _phone_shortcut(opener: Callable) -> Callable:
	return func() -> void:
		open_phone(false)
		opener.call(true)


func set_phone_unlocked(on: bool) -> void:
	_has_phone = on
	if _phone_btn:
		_phone_btn.visible = _has_phone and _mode in ["main", "food"]
	if not _has_phone and _phone_overlay:
		_phone_overlay.visible = false


func set_country(country_id: String) -> void:
	_country_id = CountriesConfig.normalize_id(country_id)
	_refresh_country_card()
	if pc_overlay:
		pc_overlay.set_country(_country_id)
	if tv_overlay:
		tv_overlay.set_country(_country_id)
	for id: String in food_price_labels:
		var f: Dictionary = Catalog.food(id)
		if not f.is_empty():
			(food_price_labels[id] as Label).text = str(CountriesConfig.scaled_price(_country_id, int(f.get("price", 1))))
	if _phone_overlay and _phone_overlay.visible:
		_fill_phone()


func set_power_outage(on: bool) -> void:
	_outage_on = on
	if pc_overlay:
		pc_overlay.set_power_outage(on)
	if tv_overlay:
		tv_overlay.set_outage(on)
	if _phone_overlay and _phone_overlay.visible:
		_fill_phone()


func _refresh_country_card() -> void:
	if _country_name_lbl == null:
		return
	var c: Dictionary = CountriesConfig.get_country(_country_id)
	var cname: String = str(c.get("name", "Florida, EE. UU."))
	var sub: String = str(c.get("subtitle", ""))
	var st: Dictionary = c.get("periodic_stipend", {})
	var rat: Dictionary = c.get("free_rations", {})
	var parts: Array[String] = []
	var s_amt: int = int(st.get("amount", 0))
	if s_amt > 0:
		parts.append("%s: +$%d" % [str(st.get("label", "Estipendio")), s_amt])
	if bool(rat.get("enabled", false)):
		parts.append("%s gratis" % str(rat.get("label", "Ración")))
	var h_mult: float = float(c.get("harvest_mult", 1.0))
	if absf(h_mult - 1.0) > 0.01:
		parts.append("Huerta x%.2f" % h_mult)
	var ck_mult: float = float(c.get("cook_bonus", 1.0))
	if ck_mult > 1.01:
		parts.append("Cocina +%d%%" % roundi((ck_mult - 1.0) * 100.0))
	var p_mult: float = float(c.get("price_multiplier", 1.0))
	parts.append("Precios x%.2f" % p_mult)
	if not CountriesConfig.app_enabled(_country_id, "phone_comidaya"):
		parts.append("Sin ComidaYa")
	if not CountriesConfig.app_enabled(_country_id, "shop"):
		parts.append("Sin Tienda")
	elif str(c.get("catalog_filter", "all")) == "regulated":
		parts.append("Catálogo básico")
	if float(c.get("outage_chance", 0.0)) >= 0.1:
		parts.append("Luz/señal intermitente")
	_country_name_lbl.text = "Lugar: %s" % cname
	_country_sub_lbl.text = sub
	_country_effects_lbl.text = " · ".join(parts)


func open_phone(on: bool) -> void:
	if _phone_overlay == null:
		return
	if on and not _has_phone:
		return
	_phone_overlay.visible = on
	if on:
		open_stats(false)
		open_weather(false)
		open_quests(false)
		settings_panel.visible = false
		_open_phone_app("home")
		_fit_phone()
		Sfx.play("click_soft")


func set_phone_status(msg: String) -> void:
	_phone_status_msg = msg
	if _phone_overlay and _phone_overlay.visible:
		_refresh_phone_header()
		_fill_phone()


func set_health_data(data: Dictionary) -> void:
	_health_data = data.duplicate(true)
	if pc_overlay:
		pc_overlay.set_health_data(_health_data)
	if _phone_overlay and _phone_overlay.visible and _phone_screen == "health":
		_refresh_phone_header()
		_fill_phone()


func _refresh_phone_header() -> void:
	if _phone_clock_lbl:
		var t: Dictionary = Time.get_time_dict_from_system()
		_phone_clock_lbl.text = "%02d:%02d" % [int(t.get("hour", 12)), int(t.get("minute", 0))]
	if _phone_coins_lbl:
		_phone_coins_lbl.text = "Saldo Pulse: $%d" % _phone_coins


func _fill_phone() -> void:
	if _phone_body == null:
		return
	UiKit.clear(_phone_body)
	var home := _phone_screen not in ["comidaya", "health", "store"]
	if home:
		_phone_screen = "home"
	_phone_wall.visible = home
	_phone_dock.visible = home
	_phone_coins_lbl.visible = _phone_screen == "comidaya"
	_phone_signal.queue_redraw()
	_phone_nav.queue_redraw()
	if home:
		_fill_phone_home()
	elif _phone_screen == "store":
		_fill_phone_store()
	elif _phone_screen == "comidaya":
		_fill_phone_comidaya()
	else:
		_fill_phone_health()


func _fill_phone_home() -> void:
	if _outage_on:
		var ob := Label.new()
		ob.text = "Corte breve de energía / señal"
		ob.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		ob.add_theme_font_size_override("font_size", 17)
		ob.add_theme_color_override("font_color", Color("fde047"))
		_phone_body.add_child(ob)
	var gr := UiKit.grid(4)
	gr.add_child(_phone_app("Clima", Catalog.icon("sun"), Color("3d8bf2"), _phone_shortcut(open_weather)))
	# Como en un móvil real: las demás solo salen cuando se instalan desde Play Store.
	for app: Dictionary in PHONE_APPS:
		var aid := str(app["id"])
		if aid in _phone_apps and _phone_app_allowed(app):
			gr.add_child(_phone_app(str(app["name"]), _phone_app_icon(app), app["bg"] as Color,
				func() -> void: _launch_phone_app(aid), float(app["zoom"]), float(app["margin"])))
	_phone_body.add_child(gr)
	UiKit.clear(_phone_dock)
	var dock := HBoxContainer.new()
	dock.add_child(_phone_app("Play Store", load("res://assets/ui/os/playstore.png"), Color("ffffff"),
		func() -> void: _open_phone_app("store")))
	dock.add_child(_phone_app("Estados", Catalog.icon("stats"), Color("ffffff"), _phone_shortcut(open_stats)))
	dock.add_child(_phone_app("Ajustes", Catalog.icon("gear"), Color("c9ced6"), _phone_shortcut(open_settings)))
	_phone_dock.add_child(dock)


## Apps que se descargan en Play Store. key: permiso del país ("" = en todos).
const PHONE_APPS: Array[Dictionary] = [
	{"id": "comidaya", "name": "ComidaYa", "icon": "res://assets/ui/icons/comidaya.png", "bg": Color(0, 0, 0, 0), "zoom": 1.0, "margin": 0.0,
		"key": "phone_comidaya", "size": "24 MB", "desc": "Pide comida y un repartidor te la lleva a la puerta."},
	{"id": "health", "name": "Salud", "icon": "res://assets/ui/xp_icons/health.png", "bg": Color("fff5f5"), "zoom": 1.5, "margin": 0.0,
		"key": "", "size": "11 MB", "desc": "Peso, calorías, ánimo y repeticiones del gym."},
	{"id": "quests", "name": "Objetivos", "icon": "res://ui/icons/star.svg", "bg": Color("6d4bd8"), "zoom": 1.0, "margin": 14.0,
		"key": "", "size": "7 MB", "desc": "Misiones del día, metas de vida y habilidades."},
	{"id": "casino", "name": "Casino XP", "icon": "res://assets/ui/xp_icons/slots.png", "bg": Color("fff3d6"), "zoom": 1.0, "margin": 8.0,
		"key": "slots", "size": "38 MB", "desc": "La tragaperras de día y el club de noche, en el bolsillo."},
]


static func _phone_app_icon(app: Dictionary) -> Texture2D:
	return load(str(app["icon"])) as Texture2D


func _phone_app_allowed(app: Dictionary) -> bool:
	return str(app["key"]) == "" or CountriesConfig.app_enabled(_country_id, str(app["key"]))


func set_phone_apps(ids: Array) -> void:
	_phone_apps.clear()
	for x: Variant in ids:
		_phone_apps.append(str(x))


func _launch_phone_app(aid: String) -> void:
	match aid:
		"quests":
			open_phone(false)
			open_quests(true)
		"casino":
			open_phone(false)
			enter_slots.emit()
		_:
			_open_phone_app(aid)


func _fill_phone_store() -> void:
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 12)
	head.add_child(TorBrowser._pic(load("res://assets/ui/os/playstore.png"), 48.0))
	var ht := Label.new()
	ht.text = "Play Store"
	ht.add_theme_font_size_override("font_size", 28)
	ht.add_theme_color_override("font_color", Color.WHITE)
	head.add_child(ht)
	_phone_body.add_child(head)
	for app: Dictionary in PHONE_APPS:
		if not _phone_app_allowed(app):
			continue
		var aid := str(app["id"])
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 14)
		var tile := Panel.new()
		tile.custom_minimum_size = Vector2(76, 76)
		tile.clip_contents = true
		tile.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var tsb := StyleBoxFlat.new()
		tsb.bg_color = app["bg"]
		tsb.set_corner_radius_all(18)
		tile.add_theme_stylebox_override("panel", tsb)
		var side := (76.0 - float(app["margin"]) * 1.7) * float(app["zoom"])
		var ic := TorBrowser._pic(_phone_app_icon(app), 0.0)
		ic.size = Vector2(side, side)
		ic.position = Vector2.ONE * (76.0 - side) * 0.5
		tile.add_child(ic)
		row.add_child(tile)
		var vb := VBoxContainer.new()
		vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		vb.add_theme_constant_override("separation", 1)
		for part: Array in [[str(app["name"]), 21, Color.WHITE], [str(app["desc"]), 15, Color("cbd5e1")], [str(app["size"]), 13, Color("94a3b8")]]:
			var l := Label.new()
			l.text = str(part[0])
			l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			l.add_theme_font_size_override("font_size", int(part[1]))
			l.add_theme_color_override("font_color", part[2] as Color)
			vb.add_child(l)
		row.add_child(vb)
		var have := aid in _phone_apps
		var b := UiKit.chip("Abrir" if have else ("…" if _phone_installing == aid else "Instalar"), true, func() -> void:
			if aid in _phone_apps:
				_launch_phone_app(aid)
			else:
				_install_phone_app(aid), Color("334155") if have else Color("01875f"))
		b.size_flags_horizontal = Control.SIZE_SHRINK_END
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		b.custom_minimum_size = Vector2(112, 58)
		b.disabled = _phone_installing != "" and not have
		row.add_child(b)
		_phone_body.add_child(row)
		if _phone_installing == aid:
			var bar := _phone_bar(0.0, Color("01875f"))
			_phone_body.add_child(bar)
			bar.create_tween().tween_property(bar, "value", 1.0, PHONE_INSTALL_TIME)


const PHONE_INSTALL_TIME := 1.8

func _install_phone_app(aid: String) -> void:
	if _phone_installing != "" or aid in _phone_apps:
		return
	_phone_installing = aid
	Sfx.play("click_soft")
	_fill_phone()
	await get_tree().create_timer(PHONE_INSTALL_TIME).timeout
	_phone_installing = ""
	_phone_apps.append(aid)
	phone_app_installed.emit(aid)
	Sfx.play("coin", -4.0, 1.15)
	if _phone_overlay.visible and _phone_screen in ["store", "home"]:
		_fill_phone()


func _fill_phone_health() -> void:
	var h: Dictionary = _health_data
	var char_name: String = str(h.get("name", "Pulse"))
	var weight_kg: float = float(h.get("weight_kg", 62.0))
	var bw: float = float(h.get("body_weight", 0.0))
	var bmi: float = float(h.get("bmi", 22.5))
	var physique: String = str(h.get("physique", "Equilibrado"))
	var health_pct: int = int(h.get("health_pct", 80))
	var energy: float = clampf(float(h.get("energy", 0.8)), 0.0, 1.0)
	var hunger: float = clampf(float(h.get("hunger", 0.8)), 0.0, 1.0)
	var mood_pct: int = clampi(int(h.get("mood_pct", 70)), 0, 100)
	var mood_txt: String = str(h.get("mood_text", "Contento"))
	var gym_reps: int = int(h.get("gym_reps", 0))
	var cal_in: float = float(h.get("calories_in", 0.0))
	var cal_out: float = float(h.get("calories_burned", 0.0))
	var meals: int = int(h.get("total_meals", 0))
	var gym_unlocked: bool = bool(h.get("gym_unlocked", false))

	var head := PanelContainer.new()
	var hsb := StyleBoxFlat.new()
	hsb.bg_color = Color("0f766e")
	hsb.set_corner_radius_all(14)
	hsb.set_content_margin_all(10)
	head.add_theme_stylebox_override("panel", hsb)
	var hcol := VBoxContainer.new()
	hcol.add_theme_constant_override("separation", 2)
	var ht := Label.new()
	ht.text = "Salud & Gym · %s" % char_name
	ht.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ht.add_theme_font_size_override("font_size", 22)
	ht.add_theme_color_override("font_color", Color.WHITE)
	hcol.add_child(ht)
	var hs := Label.new()
	hs.text = "%s · IMC %.1f" % [physique, bmi]
	hs.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hs.add_theme_font_size_override("font_size", 16)
	hs.add_theme_color_override("font_color", Color("ccfbf1"))
	hcol.add_child(hs)
	head.add_child(hcol)
	_phone_body.add_child(head)

	var main_box := PanelContainer.new()
	var mbsb := StyleBoxFlat.new()
	mbsb.bg_color = Color("1e293b")
	mbsb.border_color = Color("38bdf8")
	mbsb.set_border_width_all(2)
	mbsb.set_corner_radius_all(16)
	mbsb.set_content_margin_all(12)
	main_box.add_theme_stylebox_override("panel", mbsb)
	var mvb := VBoxContainer.new()
	mvb.add_theme_constant_override("separation", 6)
	var krow := HBoxContainer.new()
	krow.add_theme_constant_override("separation", 10)
	krow.add_child(_phone_kpi("PESO", "%.1f kg" % weight_kg, physique, Color("38bdf8")))
	krow.add_child(_phone_kpi("SALUD", "%d%%" % health_pct, mood_txt, Color("4ade80") if health_pct >= 65 else Color("fbbf24")))
	mvb.add_child(krow)
	var bal_lbl := Label.new()
	bal_lbl.text = "Balance corporal: %+.2f" % bw
	bal_lbl.add_theme_font_size_override("font_size", 14)
	bal_lbl.add_theme_color_override("font_color", Color("cbd5e1"))
	mvb.add_child(bal_lbl)
	mvb.add_child(_phone_bar((bw + 1.0) * 0.5, Color("38bdf8")))
	main_box.add_child(mvb)
	_phone_body.add_child(main_box)

	var bars_box := PanelContainer.new()
	var bbsb := StyleBoxFlat.new()
	bbsb.bg_color = Color("1e293b")
	bbsb.border_color = Color("334155")
	bbsb.set_border_width_all(2)
	bbsb.set_corner_radius_all(16)
	bbsb.set_content_margin_all(12)
	bars_box.add_theme_stylebox_override("panel", bbsb)
	var bvb := VBoxContainer.new()
	bvb.add_theme_constant_override("separation", 6)
	bvb.add_child(_phone_bar_row("Energía", energy, "%d%%" % roundi(energy * 100.0), Color("fbbf24")))
	bvb.add_child(_phone_bar_row("Saciedad", hunger, "%d%%" % roundi(hunger * 100.0), Color("fb923c")))
	bvb.add_child(_phone_bar_row("Ánimo", float(mood_pct) / 100.0, "%d%%" % mood_pct, Color("a78bfa")))
	bars_box.add_child(bvb)
	_phone_body.add_child(bars_box)

	var stats_box := PanelContainer.new()
	stats_box.add_theme_stylebox_override("panel", bbsb.duplicate() as StyleBoxFlat)
	var svb := VBoxContainer.new()
	svb.add_theme_constant_override("separation", 6)
	var s1 := Label.new()
	s1.text = "Reps totales de Gym: %d" % gym_reps
	s1.add_theme_font_size_override("font_size", 17)
	s1.add_theme_color_override("font_color", Color("fed7aa"))
	svb.add_child(s1)
	var s2 := Label.new()
	s2.text = "Calorías: %d in · %d quemadas" % [roundi(cal_in), roundi(cal_out)]
	s2.add_theme_font_size_override("font_size", 16)
	s2.add_theme_color_override("font_color", Color("fca5a5"))
	svb.add_child(s2)
	var s3 := Label.new()
	s3.text = "Comidas tomadas: %d" % meals
	s3.add_theme_font_size_override("font_size", 16)
	s3.add_theme_color_override("font_color", Color("93c5fd"))
	svb.add_child(s3)
	stats_box.add_child(svb)
	_phone_body.add_child(stats_box)

	if gym_unlocked:
		var gym_b := UiKit.chip("Ir al Gym", true, func() -> void:
			open_phone(false)
			enter_gym.emit(), Color("ea580c"))
		gym_b.add_theme_font_size_override("font_size", 19)
		_phone_body.add_child(gym_b)
	else:
		var lock_l := Label.new()
		lock_l.text = "Compra el Pase Gym en la PC para entrenar"
		lock_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lock_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lock_l.add_theme_font_size_override("font_size", 15)
		lock_l.add_theme_color_override("font_color", Color("94a3b8"))
		_phone_body.add_child(lock_l)


func _phone_kpi(title_txt: String, val_txt: String, sub_txt: String, col: Color) -> VBoxContainer:
	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 1)
	var tl := Label.new()
	tl.text = title_txt
	tl.add_theme_font_size_override("font_size", 13)
	tl.add_theme_color_override("font_color", Color("94a3b8"))
	vb.add_child(tl)
	var vl := Label.new()
	vl.text = val_txt
	vl.add_theme_font_size_override("font_size", 24)
	vl.add_theme_color_override("font_color", col)
	vb.add_child(vl)
	var sl := Label.new()
	sl.text = sub_txt
	sl.add_theme_font_size_override("font_size", 14)
	sl.add_theme_color_override("font_color", Color("e2e8f0"))
	vb.add_child(sl)
	return vb


func _phone_bar_row(label_txt: String, norm_val: float, pct_txt: String, fill_col: Color) -> VBoxContainer:
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 2)
	var row := HBoxContainer.new()
	var nl := Label.new()
	nl.text = label_txt
	nl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nl.add_theme_font_size_override("font_size", 16)
	nl.add_theme_color_override("font_color", Color.WHITE)
	row.add_child(nl)
	var pl := Label.new()
	pl.text = pct_txt
	pl.add_theme_font_size_override("font_size", 16)
	pl.add_theme_color_override("font_color", fill_col)
	row.add_child(pl)
	vb.add_child(row)
	vb.add_child(_phone_bar(norm_val, fill_col))
	return vb


func _phone_bar(norm_val: float, fill_col: Color) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.min_value = 0.0
	bar.max_value = 1.0
	bar.value = clampf(norm_val, 0.0, 1.0)
	bar.show_percentage = false
	bar.custom_minimum_size.y = 11
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color("0f172a")
	bg.set_corner_radius_all(6)
	var fg := StyleBoxFlat.new()
	fg.bg_color = fill_col
	fg.set_corner_radius_all(6)
	bar.add_theme_stylebox_override("background", bg)
	bar.add_theme_stylebox_override("fill", fg)
	return bar


func _fill_phone_comidaya() -> void:
	var head := PanelContainer.new()
	var hsb := StyleBoxFlat.new()
	hsb.bg_color = Color("fa0050")
	hsb.set_corner_radius_all(14)
	hsb.set_content_margin_all(10)
	head.add_theme_stylebox_override("panel", hsb)
	var ht := Label.new()
	ht.text = "ComidaYa · Express"
	ht.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ht.add_theme_font_size_override("font_size", 23)
	ht.add_theme_color_override("font_color", Color.WHITE)
	head.add_child(ht)
	_phone_body.add_child(head)

	if _phone_status_msg != "":
		var st_box := PanelContainer.new()
		var stsb := StyleBoxFlat.new()
		stsb.bg_color = Color("14532d")
		stsb.border_color = Color("4ade80")
		stsb.set_border_width_all(2)
		stsb.set_corner_radius_all(12)
		stsb.set_content_margin_all(8)
		st_box.add_theme_stylebox_override("panel", stsb)
		var st_lbl := Label.new()
		st_lbl.text = _phone_status_msg
		st_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		st_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		st_lbl.add_theme_font_size_override("font_size", 17)
		st_lbl.add_theme_color_override("font_color", Color("bbf7d0"))
		st_box.add_child(st_lbl)
		_phone_body.add_child(st_box)

	if not CountriesConfig.app_enabled(_country_id, "phone_comidaya"):
		var na_l := Label.new()
		na_l.text = "No disponible en esta zona"
		na_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		na_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		na_l.add_theme_font_size_override("font_size", 19)
		na_l.add_theme_color_override("font_color", Color("cbd5e1"))
		_phone_body.add_child(na_l)
		return

	for item: Dictionary in Catalog.COMIDAYA_ITEMS:
		var fid: String = str(item["id"])
		var fname: String = str(item["name"])
		var price: int = CountriesConfig.scaled_price(_country_id, int(item["price"]))
		var fdesc: String = str(item["desc"])
		var can_buy: bool = _phone_coins >= price
		var card := PanelContainer.new()
		var csb := StyleBoxFlat.new()
		csb.bg_color = Color("1e293b")
		csb.border_color = Color("fb923c")
		csb.set_border_width_all(2)
		csb.set_corner_radius_all(16)
		csb.set_content_margin_all(10)
		card.add_theme_stylebox_override("panel", csb)
		var vb := VBoxContainer.new()
		vb.add_theme_constant_override("separation", 4)
		var top_line := HBoxContainer.new()
		top_line.add_theme_constant_override("separation", 12)
		var pic := TextureRect.new()
		pic.texture = Catalog.icon(str(item["icon"]))
		pic.custom_minimum_size = Vector2(76, 76)
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		top_line.add_child(pic)
		var nl := Label.new()
		nl.text = fname
		nl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		nl.add_theme_font_size_override("font_size", 21)
		nl.add_theme_color_override("font_color", Color.WHITE)
		top_line.add_child(nl)
		var pl := Label.new()
		pl.text = "$%d" % price
		pl.add_theme_font_size_override("font_size", 21)
		pl.add_theme_color_override("font_color", Color("fde047"))
		top_line.add_child(pl)
		vb.add_child(top_line)
		var dl := Label.new()
		dl.text = fdesc
		dl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		dl.add_theme_font_size_override("font_size", 15)
		dl.add_theme_color_override("font_color", Color("cbd5e1"))
		vb.add_child(dl)
		var order_b := UiKit.chip("Pedir %s · $%d" % [fname, price], can_buy, func() -> void:
			order_food.emit(fid, price), Color("16a34a"))
		order_b.disabled = not can_buy
		order_b.add_theme_font_size_override("font_size", 18)
		vb.add_child(order_b)
		card.add_child(vb)
		_phone_body.add_child(card)


func set_gym_style(id: String) -> void:
	_gym_style = id
	if _gym_row == null:
		return
	UiKit.clear(_gym_row)
	var seen := {}
	for eq: Dictionary in GYM_EQUIPMENT_ROUTINES:
		var eid: String = str(eq["id"])
		seen[eid] = true
		var eb := UiKit.chip(str(eq["name"]), eid == id, func() -> void: gym_picked.emit(eid), Color("e07b5a"))
		eb.size_flags_horizontal = Control.SIZE_FILL
		eb.mouse_filter = Control.MOUSE_FILTER_PASS
		eb.add_theme_font_size_override("font_size", 21)
		_gym_row.add_child(eb)
	for g: Dictionary in DanceLibrary.list_gym():
		var gid: String = str(g["id"])
		if seen.has(gid):
			continue
		seen[gid] = true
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


func set_eat_state(remaining: int, total: int, stage: String) -> void:
	var rem := maxi(0, remaining)
	var tot := maxi(1, total)
	var done := tot - rem
	set_eat_meter(float(done) / float(tot), stage == "hold")
	if eat_bite_button == null:
		return
	match stage:
		"reach":
			mode_hint.text = "Tomando la comida del plato…"
			eat_bite_button.text = "Preparando…"
			eat_bite_button.disabled = true
		"hold":
			mode_hint.text = "Sosteniendo la comida · %d/%d bocados restantes" % [rem, tot]
			eat_bite_button.text = "Comer bocado (%d/%d)" % [rem, tot]
			eat_bite_button.disabled = rem <= 0
		"lift", "bite":
			mode_hint.text = "¡Bocado! (%d/%d restantes)" % [rem, tot]
			eat_bite_button.text = "Mordiendo…"
			eat_bite_button.disabled = true
		"chew":
			if rem > 0:
				mode_hint.text = "Masticando… (%d/%d restantes)" % [rem, tot]
				eat_bite_button.text = "Comer bocado (%d/%d)" % [rem, tot]
				eat_bite_button.disabled = false
			else:
				mode_hint.text = "¡Último bocado! Masticando…"
				eat_bite_button.text = "Terminando…"
				eat_bite_button.disabled = true
		_:
			mode_hint.text = "Bocados: %d/%d" % [rem, tot]
			eat_bite_button.text = "Comer bocado (%d/%d)" % [rem, tot]
			eat_bite_button.disabled = rem <= 0


## Zona verde = ventana de acierto real: `half` en la misma escala 0..1 que el cursor. El
## desfase de píxeles compensa el ancho del cursor (acierta cuando su centro está en verde).
func set_gym_zone(half: float) -> void:
	if _gym_sweet == null or _gym_cursor == null:
		return
	var h := clampf(half, 0.03, 0.45)
	if absf(h - (_gym_sweet.anchor_right - 0.5)) < 0.0005 and _gym_sweet.offset_left > 0.0:
		return
	var pad := h * _gym_cursor.size.x
	_gym_sweet.anchor_left = 0.5 - h
	_gym_sweet.anchor_right = 0.5 + h
	_gym_sweet.offset_left = pad
	_gym_sweet.offset_right = -pad


func set_gym_cursor(u: float, reps: int, combo: int) -> void:
	if _gym_cursor and _gym_track and _gym_track.size.x > 16.0:
		_gym_cursor.position.x = clampf(u, 0.0, 1.0) * (_gym_track.size.x - _gym_cursor.size.x)
		_gym_cursor.size.y = _gym_track.size.y
	if _gym_shown == Vector2i(reps, combo):
		return
	_gym_shown = Vector2i(reps, combo)
	if _gym_reps_lbl:
		_gym_reps_lbl.text = str(reps)
	if _gym_combo_val_lbl:
		_gym_combo_val_lbl.text = "x%d" % combo
	if _gym_goal_lbl:
		var next_goal: int = (int(reps / 5) + 1) * 5
		_gym_goal_lbl.text = str(next_goal)


# --- Barra de cuartos --------------------------------------------------------------

func _start_room_hold(dir: int) -> void:
	_hold_dir = dir
	room_hold_changed.emit(dir)


func _release_room_hold() -> void:
	if _hold_dir == 0:
		return
	_hold_dir = 0
	room_hold_changed.emit(0)


func is_landscape() -> bool:
	return _landscape


func nav_button_label(id: String) -> String:
	if not _nav_items.has(id):
		return ""
	var item: Dictionary = _nav_items[id]
	var lbl: Label = item["label"] as Label
	return lbl.text if lbl != null else ""


func nav_button_texture(id: String) -> Texture2D:
	if not _nav_items.has(id):
		return null
	var item: Dictionary = _nav_items[id]
	var ic: TextureRect = item["icon"] as TextureRect
	return ic.texture if ic != null else null


func _apply_responsive_layout() -> void:
	if root == null or _margin == null:
		return
	UiKit.sync_canvas(get_window(), overlay_canvas())
	_touch = UiKit.touch_size(get_window())
	UiKit.touch_min = _touch
	var vp: Vector2 = get_viewport().get_visible_rect().size
	_landscape = vp.x > vp.y
	var insets: Vector2 = _safe_insets()
	var sides: Vector2 = _safe_sides()
	_top_insets = insets
	# El recorte de la cámara queda a un lado con el móvil tumbado.
	var side_m: float = clampf(vp.x * 0.02, 20.0, 40.0) if _landscape else 18.0
	var m_left: float = side_m + sides.x
	var m_right: float = side_m + sides.y
	var m_top: float = (8.0 if _landscape else 16.0) + insets.x
	_margin.add_theme_constant_override("margin_left", int(m_left))
	_margin.add_theme_constant_override("margin_right", int(m_right))
	_margin.add_theme_constant_override("margin_top", int(m_top))
	_margin.add_theme_constant_override("margin_bottom", (8 if _landscape else 18) + int(insets.y))
	var avail: float = vp.x - m_left - m_right
	if _col:
		_col.add_theme_constant_override("separation", 4 if _landscape else 10)
	# Fila superior: una línea si caben nombre, monedas y botones de 48 dp; si no, dos.
	var tb_sz: float = maxf(float(TOP_BTN), _touch)
	for tb: Button in _top_icon_btns:
		if tb != null:
			tb.custom_minimum_size = Vector2(tb_sz, tb_sz)
			UiKit.set_icon_button_on(tb, tb == stats_button and stats_panel.visible
				or tb == weather_button and weather_panel.visible
				or tb == quests_button and quests_panel.visible)
	if _top_row_hbox:
		var icons_w: float = tb_sz * _top_icon_btns.size() + 8.0 * (_top_icon_btns.size() - 1)
		_top_row_hbox.vertical = avail - icons_w < 400.0
	var under_top: float = m_top + top_row.get_combined_minimum_size().y + 10.0
	fps_label.position = Vector2(m_left + 2.0, under_top)
	_banner_top = 12.0 + insets.x
	banner.offset_top = _banner_top
	if _phone_btn:
		var ph: float = maxf(62.0, _touch)
		_phone_btn.custom_minimum_size = Vector2(ph, ph)
		_phone_btn.offset_right = -m_right
		_phone_btn.offset_left = -m_right - ph
		_phone_btn.offset_top = under_top
		_phone_btn.offset_bottom = under_top + ph
	_place_delivery_btn.call_deferred()
	# Cuartos y acciones: apilados en vertical; en horizontal comparten una sola fila.
	_nav_box.vertical = not _landscape
	_nav_box.add_theme_constant_override("separation", 12 if _landscape else 8)
	_nav_icon_size = 80.0 if _landscape else 88.0
	_action_row.add_theme_constant_override("separation", 8 if _landscape else 4)
	_room_row.add_theme_constant_override("separation", 8 if _landscape else 18)
	var arrow_sz := Vector2(maxf(76.0, _touch), maxf(64.0, _touch))
	_room_left_btn.custom_minimum_size = arrow_sz
	_room_right_btn.custom_minimum_size = arrow_sz
	_room_lbl_min_w = 176.0 if _landscape else 230.0
	room_label.custom_minimum_size.x = _room_lbl_min_w
	room_label.add_theme_font_size_override("font_size", 28 if _landscape else 32)
	var lbl_fs: int = 22 if _landscape else 24
	var btn_h_pad: float = 32.0 if _landscape else 35.0
	for id: String in _nav_items:
		var item: Dictionary = _nav_items[id]
		var wrap: Control = item["icon_wrap"] as Control
		var lbl: Label = item["label"] as Label
		var b: Button = item["btn"] as Button
		if wrap != null:
			wrap.custom_minimum_size = Vector2(_nav_icon_size, _nav_icon_size)
		if lbl != null:
			lbl.add_theme_font_size_override("font_size", lbl_fs)
		if b != null:
			b.custom_minimum_size = Vector2(maxf(_nav_icon_size + 12.0, _touch), _nav_icon_size + btn_h_pad)
	# Paneles y barras de modo: a todo el ancho en vertical; en horizontal, compactos.
	for panel: Control in [stats_panel, weather_panel, quests_panel]:
		_dock(panel, minf(avail, 684.0), Control.SIZE_SHRINK_END)
	_dock(mode_bar, minf(avail, 1120.0), Control.SIZE_SHRINK_CENTER)
	_dock(dance_bar, minf(avail, 1120.0), Control.SIZE_SHRINK_CENTER)
	_dock(patio_exit_bar, minf(avail, 900.0), Control.SIZE_SHRINK_CENTER)
	_dock(food_tray, minf(avail, food_cards.size() * 160.0 + 18.0), Control.SIZE_SHRINK_CENTER)
	_mode_box.vertical = not _landscape
	_dance_box.vertical = not _landscape
	for mb: Button in [mode_button, eat_bite_button, mode_alt_button, _patio_exit_btn, _sofa_tv_btn, _dance_exit_btn]:
		mb.custom_minimum_size.y = _touch
	(_dance_row.get_parent() as Control).custom_minimum_size.y = _touch
	var food_h: float = 156.0 if _landscape else 206.0
	_food_scroll.custom_minimum_size.y = food_h + 8.0
	for fid: String in food_cards:
		var fb: Button = food_cards[fid] as Button
		fb.custom_minimum_size.y = food_h
		(fb.get_child(0).get_child(0) as Control).custom_minimum_size = Vector2(64, 64) if _landscape else Vector2(96, 96)
	if settings_panel.visible:
		_fill_settings()
	if toast.modulate.a > 0.0:
		_wrap_label(toast_label, avail - 32.0)
	_fit_name()


## Panel a todo el ancho en vertical; en horizontal, de ancho fijo y arrimado según `flags`.
func _dock(c: Control, w: float, flags: int) -> void:
	c.size_flags_horizontal = flags if _landscape else Control.SIZE_FILL
	c.custom_minimum_size.x = w if _landscape else 0.0


## Etiqueta de una línea que solo salta de línea si no cabe en `max_w` (nunca se sale).
func _wrap_label(l: Label, max_w: float) -> void:
	var w := l.get_theme_font("font").get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, l.get_theme_font_size("font_size")).x
	var long := w > max_w
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if long else TextServer.AUTOWRAP_OFF
	l.custom_minimum_size.x = max_w if long else 0.0


## Modos con maquetación propia sobre el lienzo vertical (PC, TV, tragaperras e inicio).
func overlay_canvas() -> bool:
	return _mode in OVERLAY_MODES


## Franja vertical (y inicial, y final) que la interfaz de un modo deja libre. Sale de los
## tamaños mínimos, no de la posición actual: vale aunque el modo no esté activo, con
## paneles abiertos o antes de que los contenedores se coloquen.
func free_zone(for_mode: String) -> Vector2:
	var bottom := get_viewport().get_visible_rect().size.y - float(_margin.get_theme_constant("margin_bottom"))
	var top := float(_margin.get_theme_constant("margin_top"))
	match for_mode:
		"gym":
			top += _gym_top_bar.get_combined_minimum_size().y
			bottom -= maxf(patio_exit_bar.get_combined_minimum_size().y, 214.0)
		"bath", "eat", "play", "sleep":
			top += top_row.get_combined_minimum_size().y
			var row_h := maxf(_touch, 84.0)
			if _landscape:
				bottom -= 28.0 + maxf(row_h, 100.0)
			else:
				bottom -= 28.0 + 38.0 + 12.0 + row_h + (30.0 if for_mode == "eat" else 0.0)
		_:
			top += top_row.get_combined_minimum_size().y
			var rooms_h := room_bar.get_combined_minimum_size().y
			var actions_h := action_bar.get_combined_minimum_size().y
			bottom -= maxf(rooms_h, actions_h) if _landscape else rooms_h + 8.0 + actions_h
	return Vector2(top, bottom)


func _build_room_bar() -> PanelContainer:
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	card.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_room_card_sb = StyleBoxFlat.new()
	_room_card_sb.bg_color = Color(1.0, 0.958, 0.925, 0.88)
	_room_card_sb.set_corner_radius_all(34)
	_room_card_sb.set_border_width_all(2)
	_room_card_sb.border_color = Color(0.93, 0.82, 0.73, 0.88)
	_room_card_sb.shadow_color = Color(0.16, 0.08, 0.04, 0.22)
	_room_card_sb.shadow_size = 12
	_room_card_sb.shadow_offset = Vector2(0, 5)
	_room_card_sb.content_margin_left = 8
	_room_card_sb.content_margin_right = 8
	_room_card_sb.content_margin_top = 6
	_room_card_sb.content_margin_bottom = 6
	card.add_theme_stylebox_override("panel", _room_card_sb)
	var row := HBoxContainer.new()
	_room_row = row
	row.add_theme_constant_override("separation", 18)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	var arrow: Texture2D = load("res://ui/icons/arrow.svg")
	var left := _arrow_button(arrow, false)
	left.button_down.connect(func() -> void: _start_room_hold(-1))
	left.button_up.connect(func() -> void: _release_room_hold())
	var right := _arrow_button(arrow, true)
	right.button_down.connect(func() -> void: _start_room_hold(1))
	right.button_up.connect(func() -> void: _release_room_hold())
	_room_left_btn = left
	_room_right_btn = right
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
	_settings_scroll.scroll_deadzone = 14
	_settings_col = VBoxContainer.new()
	_settings_col.add_theme_constant_override("separation", 12)
	card.add_child(_settings_col)
	_settings_col.add_child(_settings_scroll)
	_settings_box = VBoxContainer.new()
	_settings_box.add_theme_constant_override("separation", 12)
	_settings_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_settings_scroll.add_child(_settings_box)
	# Cerrar queda siempre a la vista, fuera de la lista desplazable.
	var close := Button.new()
	close.text = "Cerrar"
	close.focus_mode = Control.FOCUS_NONE
	close.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	close.custom_minimum_size.y = _touch
	close.pressed.connect(func() -> void: open_settings(false))
	_settings_col.add_child(close)
	return shade


func _fit_settings() -> void:
	if _settings_scroll == null:
		return
	var h := _settings_box.get_combined_minimum_size().y
	var insets := _safe_insets()
	var room_h := get_viewport().get_visible_rect().size.y - 2.0 * maxf(insets.x, insets.y) - 80.0
	_settings_scroll.custom_minimum_size.y = minf(h, room_h - maxf(_touch, 84.0))


func open_settings(on: bool) -> void:
	settings_panel.visible = on
	_confirm_new = false
	if on:
		open_stats(false)
		open_weather(false)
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
	var detail := UiKit.small("Escala 3D %d%% · MSAA %s · Sombras %s · Piel %s" % [
		int(float(d["scale"]) * 100), ("%dx" % d["msaa"]) if int(d["msaa"]) > 0 else "no",
		str(d["shadow"]) if int(d["shadow"]) > 0 else "blob", d["skin"]])
	detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_settings_box.add_child(detail)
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
	var swim := bool(_settings.get("bath_swimsuit", true))
	var br := UiKit.grid(1)
	br.add_child(UiKit.chip("Ducha: " + ("con bañador" if swim else "con tu ropa"), swim, func() -> void:
		_settings["bath_swimsuit"] = not swim
		setting.emit("bath_swimsuit", not swim)
		_fill_settings.call_deferred()))
	_settings_box.add_child(br)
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
		var warn := UiKit.small("Se borrará la partida guardada y podrás empezar de nuevo.")
		warn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_settings_box.add_child(warn)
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
	# 48 dp por opción; dejan pasar el arrastre para poder desplazar la lista.
	for b: Node in _settings_box.find_children("*", "Button", true, false):
		(b as Button).custom_minimum_size.y = _touch
		(b as Button).mouse_filter = Control.MOUSE_FILTER_PASS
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
