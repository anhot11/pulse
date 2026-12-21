class_name PcOverlay
extends PanelContainer
## Escritorio Pulse OS (modo inmersivo de la computadora en la Sala):
## marco de monitor oscuro, fondo de pantalla con iconos de apps en cuadrícula,
## barra de tareas inferior (hora, Wi-Fi, monedas, Apagar) y ventanas con barra
## de título y controles de ventana (en vez de un formulario HTML plano).

signal buy_item(item_id: String, price: int)
signal launch_game(game_id: String)
signal closed

const APPS := [
	{"id": "shop", "name": "Tienda", "icon": "coin", "col": Color("48b07b")},
	{"id": "slots", "name": "Tragaperras", "icon": "star", "col": Color("f0a038")},
	{"id": "games", "name": "Juegos", "icon": "ball", "col": Color("5b7fd6")},
	{"id": "news", "name": "Noticias", "icon": "sun", "col": Color("e07b5a")},
	{"id": "videos", "name": "Videos", "icon": "moon", "col": Color("9b6ad9")},
	{"id": "leisure", "name": "Ocio", "icon": "cupcake", "col": Color("e070a8")},
]

const SHOP_CATS := [
	["all", "Todo"],
	["ropa", "Ropa"],
	["telefono", "Teléfonos"],
	["mueble", "Muebles"],
	["deco", "Deco"],
]

const NEWS := [
	["Clima de la semana", "Tardes soleadas, lluvias suaves y tormentas breves. ¡Observa las ventanas!"],
	["Moda en casa", "Algodón suave, satén sin cuadros y bordes cosidos de verdad."],
	["Patio renovado", "Nuevo gym exterior con rack, saco de boxeo y fogata cálida."],
	["Tragaperras", "Prueba los packs de Día y Noche desde el escritorio o la Sala."],
]

const VIDEOS := [
	["Cocina rápida: pizza casera", "12:04 · Canal Sabor"],
	["Lo-fi lluvia en la ventana", "58:20 · Estudio Pulse"],
	["Cuidar tus macetas", "08:45 · Patio Verde"],
	["Tour casas minimalistas", "15:10 · Diseño 3D"],
]

const LEISURE := [
	["Dato del día", "Cuando llueve, el gato se resguarda y tu ropa se oscurece al mojarse."],
	["Reto", "¿Cuántos toques seguidos haces con la pelota en el patio?"],
	["Tip de la Sala", "Toca directamente la PC o la TV en la habitación para abrirlas."],
]

var _app := ""  # "" = escritorio principal
var _cat := "all"
var _coins := 0
var _owned: Array[String] = []
var _desktop: Control
var _window: PanelContainer
var _win_title: Label
var _win_body: VBoxContainer
var _coins_lbl: Label
var _clock_lbl: Label
var _reflex_score := 0
var _reflex_best := 0
var _reflex_lbl: Label


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	offset_left = 18
	offset_right = -18
	offset_top = 28
	offset_bottom = -28
	# Marco físico del monitor oscuro.
	var bezel := StyleBoxFlat.new()
	bezel.bg_color = Color("131722")
	bezel.border_color = Color("2d3548")
	bezel.set_border_width_all(6)
	bezel.set_corner_radius_all(30)
	bezel.set_content_margin_all(12)
	add_theme_stylebox_override("panel", bezel)

	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 0)
	add_child(outer)

	# Pantalla del sistema operativo (degradado nocturno moderno).
	var screen := PanelContainer.new()
	screen.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var wp := StyleBoxFlat.new()
	wp.bg_color = Color("1e2c4f")
	wp.set_corner_radius_all(18)
	wp.set_content_margin_all(16)
	screen.add_theme_stylebox_override("panel", wp)
	outer.add_child(screen)

	var stack := Control.new()
	stack.set_anchors_preset(Control.PRESET_FULL_RECT)
	stack.size_flags_vertical = Control.SIZE_EXPAND_FILL
	screen.add_child(stack)

	# --- Escritorio: iconos grandes estilo app OS ---
	var desk_v := VBoxContainer.new()
	desk_v.set_anchors_preset(Control.PRESET_FULL_RECT)
	desk_v.add_theme_constant_override("separation", 18)
	stack.add_child(desk_v)
	_desktop = desk_v

	var top_bar := HBoxContainer.new()
	var os_name := Label.new()
	os_name.text = "Pulse OS · Escritorio"
	os_name.add_theme_font_size_override("font_size", 24)
	os_name.add_theme_color_override("font_color", Color("d8e6ff"))
	os_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_bar.add_child(os_name)
	var net := Label.new()
	net.text = "Wi-Fi  ●  100%"
	net.add_theme_font_size_override("font_size", 20)
	net.add_theme_color_override("font_color", Color("9cc4ff"))
	top_bar.add_child(net)
	desk_v.add_child(top_bar)

	var grid := GridContainer.new()
	grid.columns = 2
	grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 18)
	grid.add_theme_constant_override("v_separation", 18)
	for app: Dictionary in APPS:
		var aid: String = app["id"]
		var btn := Button.new()
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(0, 148)
		btn.focus_mode = Control.FOCUS_NONE
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(1.0, 1.0, 1.0, 0.12)
		sb.border_color = Color(1.0, 1.0, 1.0, 0.22)
		sb.set_border_width_all(2)
		sb.set_corner_radius_all(24)
		btn.add_theme_stylebox_override("normal", sb)
		btn.add_theme_stylebox_override("hover", sb)
		var sbp := sb.duplicate() as StyleBoxFlat
		sbp.bg_color = (app["col"] as Color)
		sbp.bg_color.a = 0.45
		btn.add_theme_stylebox_override("pressed", sbp)
		var vb := VBoxContainer.new()
		vb.set_anchors_preset(Control.PRESET_FULL_RECT)
		vb.alignment = BoxContainer.ALIGNMENT_CENTER
		vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vb.add_theme_constant_override("separation", 8)
		var badge := PanelContainer.new()
		badge.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var bsb := StyleBoxFlat.new()
		bsb.bg_color = app["col"]
		bsb.set_corner_radius_all(22)
		bsb.set_content_margin_all(12)
		badge.add_theme_stylebox_override("panel", bsb)
		var ic := TextureRect.new()
		ic.texture = Catalog.icon(str(app["icon"]))
		ic.custom_minimum_size = Vector2(54, 54)
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		badge.add_child(ic)
		vb.add_child(badge)
		var lbl := Label.new()
		lbl.text = str(app["name"])
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.add_theme_font_size_override("font_size", 24)
		lbl.add_theme_color_override("font_color", Color.WHITE)
		lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vb.add_child(lbl)
		btn.add_child(vb)
		btn.pressed.connect(func() -> void: _open_app(aid))
		grid.add_child(btn)
	desk_v.add_child(grid)

	# --- Ventana flotante de aplicación (con puntos de título OS) ---
	_window = PanelContainer.new()
	_window.set_anchors_preset(Control.PRESET_FULL_RECT)
	var win_sb := StyleBoxFlat.new()
	win_sb.bg_color = Color("f6f8fc")
	win_sb.set_corner_radius_all(20)
	win_sb.set_content_margin_all(12)
	_window.add_theme_stylebox_override("panel", win_sb)
	var win_v := VBoxContainer.new()
	win_v.add_theme_constant_override("separation", 10)
	_window.add_child(win_v)
	var title_bar := HBoxContainer.new()
	title_bar.add_theme_constant_override("separation", 8)
	for dc: Color in [Color("ff5f57"), Color("febc2e"), Color("28c840")]:
		var dot := ColorRect.new()
		dot.color = dc
		dot.custom_minimum_size = Vector2(16, 16)
		dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		title_bar.add_child(dot)
	_win_title = Label.new()
	_win_title.add_theme_font_size_override("font_size", 24)
	_win_title.add_theme_color_override("font_color", UiKit.INK)
	_win_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_bar.add_child(_win_title)
	var back_btn := UiKit.chip("Inicio", false, func() -> void:
		_app = ""
		_window.visible = false
		_desktop.visible = true, Color("5b7fd6"))
	back_btn.add_theme_font_size_override("font_size", 20)
	title_bar.add_child(back_btn)
	win_v.add_child(title_bar)
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_win_body = VBoxContainer.new()
	_win_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_win_body.add_theme_constant_override("separation", 10)
	sc.add_child(_win_body)
	win_v.add_child(sc)
	_window.visible = false
	stack.add_child(_window)

	# --- Barra de tareas / Dock inferior ---
	var dock := PanelContainer.new()
	var dsb := StyleBoxFlat.new()
	dsb.bg_color = Color("0c101a")
	dsb.set_content_margin_all(10)
	dock.add_theme_stylebox_override("panel", dsb)
	var dock_row := HBoxContainer.new()
	dock_row.add_theme_constant_override("separation", 10)
	var home_chip := UiKit.chip("Escritorio", true, func() -> void:
		_app = ""
		_window.visible = false
		_desktop.visible = true, Color("3c62b5"))
	home_chip.add_theme_font_size_override("font_size", 21)
	dock_row.add_child(home_chip)
	_coins_lbl = Label.new()
	_coins_lbl.add_theme_font_size_override("font_size", 24)
	_coins_lbl.add_theme_color_override("font_color", Color("ffd257"))
	_coins_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_coins_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	dock_row.add_child(_coins_lbl)
	_clock_lbl = Label.new()
	_clock_lbl.add_theme_font_size_override("font_size", 21)
	_clock_lbl.add_theme_color_override("font_color", Color("b8c7e0"))
	dock_row.add_child(_clock_lbl)
	var power_btn := UiKit.chip("Salir", true, func() -> void: closed.emit(), Color("d9534f"))
	power_btn.add_theme_font_size_override("font_size", 21)
	dock_row.add_child(power_btn)
	dock.add_child(dock_row)
	outer.add_child(dock)

	visible = false


func open(coins: int, owned: Array) -> void:
	_coins = coins
	_owned.clear()
	for x in owned:
		_owned.append(str(x))
	_app = ""
	_window.visible = false
	_desktop.visible = true
	_refresh_dock()
	visible = true


func update_wallet(coins: int, owned: Array) -> void:
	_coins = coins
	_owned.clear()
	for x in owned:
		_owned.append(str(x))
	_refresh_dock()
	if visible and _app == "shop":
		_fill_app()


func select_tab(tab: String) -> void:
	_open_app(tab)


func _refresh_dock() -> void:
	if _coins_lbl:
		_coins_lbl.text = "$ %d" % _coins
	if _clock_lbl:
		var t := Time.get_time_dict_from_system()
		_clock_lbl.text = "%02d:%02d" % [int(t["hour"]), int(t["minute"])]


func _open_app(aid: String) -> void:
	if aid == "slots":
		launch_game.emit("slots")
		return
	_app = aid
	_desktop.visible = false
	_window.visible = true
	_fill_app()


func _fill_app() -> void:
	UiKit.clear(_win_body)
	_refresh_dock()
	for app: Dictionary in APPS:
		if str(app["id"]) == _app:
			_win_title.text = str(app["name"])
	match _app:
		"shop":
			_fill_shop()
		"games":
			_fill_games()
		"news":
			for n: Array in NEWS:
				_add_card(n[0], n[1])
		"videos":
			for v: Array in VIDEOS:
				_add_card(v[0], v[1])
		"leisure":
			for l: Array in LEISURE:
				_add_card(l[0], l[1])


func _fill_shop() -> void:
	var cr := UiKit.grid(3)
	for c: Array in SHOP_CATS:
		var cid: String = c[0]
		var cb := UiKit.chip(c[1], _cat == cid, func() -> void:
			_cat = cid
			_fill_app(), Color("48b07b"))
		cb.add_theme_font_size_override("font_size", 20)
		cr.add_child(cb)
	_win_body.add_child(cr)
	var gr := UiKit.grid(2)
	for item: Dictionary in Catalog.SHOP_ITEMS:
		if _cat != "all" and str(item["category"]) != _cat:
			continue
		var iid := str(item["id"])
		var price := int(item["price"])
		var owned := iid in _owned
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", UiKit.glass(0.95, 18, 10))
		var vb := VBoxContainer.new()
		vb.add_theme_constant_override("separation", 6)
		var nm := Label.new()
		nm.text = str(item["name"])
		nm.add_theme_font_size_override("font_size", 22)
		vb.add_child(nm)
		var ds := UiKit.small(str(item["desc"]))
		ds.add_theme_font_size_override("font_size", 19)
		ds.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		vb.add_child(ds)
		var btn_txt := "Comprado" if owned else "Comprar · %d" % price
		var btn := UiKit.chip(btn_txt, not owned and _coins >= price, func() -> void:
			if not owned:
				buy_item.emit(iid, price), Color("4caf7a") if not owned else Color("9e9a96"))
		btn.disabled = owned or _coins < price
		btn.add_theme_font_size_override("font_size", 20)
		vb.add_child(btn)
		card.add_child(vb)
		gr.add_child(card)
	_win_body.add_child(gr)


func _fill_games() -> void:
	_add_card("Tragaperras (Día y Noche)", "3 rodillos con palanca. ¡Gana monedas en los packs Día y Noche!")
	_win_body.add_child(UiKit.chip("¡Jugar Tragaperras!", true, func() -> void: launch_game.emit("slots"), Color("f0a038")))
	_add_card("Bailar en la sala", "Pon música y usa las animaciones importadas.")
	_win_body.add_child(UiKit.chip("¡Bailar!", true, func() -> void: launch_game.emit("dance"), Color("e070a8")))
	_add_card("Pelota en el patio", "Sal al patio y suma monedas tocando la pelota.")
	_win_body.add_child(UiKit.chip("Jugar en el patio", true, func() -> void: launch_game.emit("ball"), Color("4caf7a")))
	_add_card("Pulso rápido", "Toca rápido para sumar puntos.")
	_reflex_lbl = UiKit.small("Puntos: %d · Récord: %d" % [_reflex_score, _reflex_best])
	_win_body.add_child(_reflex_lbl)
	_win_body.add_child(UiKit.chip("¡Pulsar!", true, func() -> void:
		_reflex_score += 1
		_reflex_best = maxi(_reflex_best, _reflex_score)
		if _reflex_lbl and is_instance_valid(_reflex_lbl):
			_reflex_lbl.text = "Puntos: %d · Récord: %d" % [_reflex_score, _reflex_best], Color("5b7fd6")))


func _add_card(title: String, desc: String) -> void:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", UiKit.glass(0.95, 18, 12))
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 4)
	var t := Label.new()
	t.text = title
	t.add_theme_font_size_override("font_size", 23)
	vb.add_child(t)
	var d := UiKit.small(desc)
	d.add_theme_font_size_override("font_size", 20)
	d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(d)
	card.add_child(vb)
	_win_body.add_child(card)
