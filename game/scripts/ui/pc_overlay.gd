class_name PcOverlay
extends Control
## Pantalla estilo Windows XP Professional (Luna Blue) en la MITAD SUPERIOR de la pantalla,
## dejando visible abajo al personaje sentado frente a su escritorio.
## Incluye fondo Bliss procedural, iconos de escritorio XP, barra de tareas azul con botón
## verde "Inicio", bandeja del sistema con reloj/monedas y ventanas biseladas XP.

signal buy_item(item_id: String, price: int)
signal launch_game(game_id: String)
signal earned_coins(amount: int, msg: String)
signal closed

const XP_BLISS := preload("res://shaders/xp_bliss.gdshader")
const XP_BLUE := Color("0054e3")
const XP_BLUE_LIGHT := Color("3b84f0")
const XP_TASK := Color("245edc")
const XP_GREEN := Color("3c9a2e")
const XP_FACE := Color("ece9d8")

const APPS := [
	{"id": "shop", "name": "Tienda", "icon": "coin"},
	{"id": "slots", "name": "Tragaperras", "icon": "star"},
	{"id": "games", "name": "Juegos", "icon": "ball"},
	{"id": "news", "name": "Noticias", "icon": "sun"},
	{"id": "videos", "name": "Media Player", "icon": "moon"},
	{"id": "leisure", "name": "Bloc / Ocio", "icon": "cupcake"},
]

const SHOP_CATS := [
	["all", "Todo"],
	["ropa", "Ropa"],
	["telefono", "Teléfonos"],
	["mueble", "Muebles"],
	["deco", "Deco"],
]

const NEWS := [
	["Clima de la semana", "Lluvia suave y tormentas breves. ¡Observa las ventanas!"],
	["Moda en casa", "Algodón suave, satén sin cuadros y bordes cosidos."],
	["Patio renovado", "Gym exterior con rack, saco y fogata cálida."],
]

const VIDEOS := [
	["Pizza casera rápida", "12:04 · Canal Sabor"],
	["Lo-fi lluvia en la ventana", "58:20 · Estudio Pulse"],
	["Cuidar tus macetas", "08:45 · Patio Verde"],
]

const LEISURE := [
	["Dato del día", "Cuando llueve el gato se resguarda y tu ropa se oscurece."],
	["Tip XP", "Toca directamente la PC o la TV en la Sala para usarlas."],
]

var _app := ""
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
## Pista de Media Player sonando (bucle dance_beat).
var _track_on := false


func _ready() -> void:
	# Ocupa solo la MITAD SUPERIOR (50%) como monitor XP mientras abajo se ve el personaje sentado.
	anchor_left = 0.0
	anchor_right = 1.0
	anchor_top = 0.0
	anchor_bottom = 0.50
	offset_left = 10
	offset_right = -10
	offset_top = 12
	offset_bottom = 0
	mouse_filter = Control.MOUSE_FILTER_STOP

	var bezel := PanelContainer.new()
	bezel.set_anchors_preset(Control.PRESET_FULL_RECT)
	var bsb := StyleBoxFlat.new()
	bsb.bg_color = Color("1f242e")
	bsb.border_color = Color("444d5e")
	bsb.set_border_width_all(6)
	bsb.set_corner_radius_all(18)
	bsb.set_content_margin_all(8)
	bezel.add_theme_stylebox_override("panel", bsb)
	add_child(bezel)

	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 0)
	bezel.add_child(outer)

	# Área de escritorio Bliss (Windows XP).
	var screen := Control.new()
	screen.size_flags_vertical = Control.SIZE_EXPAND_FILL
	screen.clip_contents = true
	outer.add_child(screen)

	var bliss := ColorRect.new()
	bliss.set_anchors_preset(Control.PRESET_FULL_RECT)
	var bm := ShaderMaterial.new()
	bm.shader = XP_BLISS
	bliss.material = bm
	screen.add_child(bliss)

	# Cuadrícula de iconos clásicos XP sobre Bliss.
	var desk_margin := MarginContainer.new()
	desk_margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	desk_margin.add_theme_constant_override("margin_left", 12)
	desk_margin.add_theme_constant_override("margin_right", 12)
	desk_margin.add_theme_constant_override("margin_top", 12)
	desk_margin.add_theme_constant_override("margin_bottom", 12)
	screen.add_child(desk_margin)
	_desktop = desk_margin

	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 10)
	for app: Dictionary in APPS:
		var aid: String = app["id"]
		var btn := Button.new()
		btn.flat = true
		btn.focus_mode = Control.FOCUS_NONE
		btn.custom_minimum_size = Vector2(108, 96)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var vb := VBoxContainer.new()
		vb.set_anchors_preset(Control.PRESET_FULL_RECT)
		vb.alignment = BoxContainer.ALIGNMENT_CENTER
		vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vb.add_theme_constant_override("separation", 6)
		var ic := TextureRect.new()
		ic.texture = Catalog.icon(str(app["icon"]))
		ic.custom_minimum_size = Vector2(50, 50)
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vb.add_child(ic)
		var lbl := Label.new()
		lbl.text = str(app["name"])
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.add_theme_font_size_override("font_size", 20)
		lbl.add_theme_color_override("font_color", Color.WHITE)
		lbl.add_theme_color_override("font_outline_color", Color(0.05, 0.14, 0.35, 0.95))
		lbl.add_theme_constant_override("outline_size", 5)
		lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vb.add_child(lbl)
		btn.add_child(vb)
		btn.pressed.connect(func() -> void: _open_app(aid))
		grid.add_child(btn)
	desk_margin.add_child(grid)

	# Ventana clásica biselada Windows XP Luna Blue.
	_window = PanelContainer.new()
	_window.set_anchors_preset(Control.PRESET_FULL_RECT)
	_window.offset_left = 10
	_window.offset_right = -10
	_window.offset_top = 10
	_window.offset_bottom = -10
	var wsb := StyleBoxFlat.new()
	wsb.bg_color = XP_FACE
	wsb.border_color = XP_BLUE
	wsb.set_border_width_all(4)
	wsb.corner_radius_top_left = 10
	wsb.corner_radius_top_right = 10
	_window.add_theme_stylebox_override("panel", wsb)
	var wcol := VBoxContainer.new()
	wcol.add_theme_constant_override("separation", 0)
	_window.add_child(wcol)

	var tbar := PanelContainer.new()
	var tsb := StyleBoxFlat.new()
	tsb.bg_color = XP_BLUE
	tsb.set_content_margin_all(6)
	tsb.corner_radius_top_left = 6
	tsb.corner_radius_top_right = 6
	tbar.add_theme_stylebox_override("panel", tsb)
	var trow := HBoxContainer.new()
	_win_title = Label.new()
	_win_title.add_theme_font_size_override("font_size", 21)
	_win_title.add_theme_color_override("font_color", Color.WHITE)
	_win_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	trow.add_child(_win_title)
	var xbtn := Button.new()
	xbtn.text = "X"
	xbtn.custom_minimum_size = Vector2(36, 32)
	xbtn.focus_mode = Control.FOCUS_NONE
	var xsb := StyleBoxFlat.new()
	xsb.bg_color = Color("d8412f")
	xsb.border_color = Color.WHITE
	xsb.set_border_width_all(2)
	xsb.set_corner_radius_all(4)
	xbtn.add_theme_stylebox_override("normal", xsb)
	xbtn.add_theme_stylebox_override("hover", xsb)
	xbtn.add_theme_color_override("font_color", Color.WHITE)
	xbtn.add_theme_font_size_override("font_size", 18)
	xbtn.pressed.connect(func() -> void:
		_app = ""
		_window.visible = false
		_desktop.visible = true)
	trow.add_child(xbtn)
	tbar.add_child(trow)
	wcol.add_child(tbar)

	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var wm := MarginContainer.new()
	wm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	wm.add_theme_constant_override("margin_left", 10)
	wm.add_theme_constant_override("margin_right", 10)
	wm.add_theme_constant_override("margin_top", 8)
	wm.add_theme_constant_override("margin_bottom", 8)
	_win_body = VBoxContainer.new()
	_win_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_win_body.add_theme_constant_override("separation", 8)
	wm.add_child(_win_body)
	sc.add_child(wm)
	wcol.add_child(sc)
	_window.visible = false
	screen.add_child(_window)

	# Barra de tareas azul Luna Blue + botón verde "Inicio" + reloj + "Apagar".
	var bar := PanelContainer.new()
	var barsb := StyleBoxFlat.new()
	barsb.bg_color = XP_TASK
	barsb.set_content_margin_all(4)
	bar.add_theme_stylebox_override("panel", barsb)
	var brow := HBoxContainer.new()
	brow.add_theme_constant_override("separation", 8)
	var start_b := Button.new()
	start_b.text = "Inicio"
	start_b.custom_minimum_size = Vector2(106, 42)
	start_b.focus_mode = Control.FOCUS_NONE
	var ssb := StyleBoxFlat.new()
	ssb.bg_color = XP_GREEN
	ssb.border_color = Color("a2e68c")
	ssb.set_border_width_all(2)
	ssb.set_corner_radius_all(10)
	start_b.add_theme_stylebox_override("normal", ssb)
	start_b.add_theme_stylebox_override("hover", ssb)
	start_b.add_theme_color_override("font_color", Color.WHITE)
	start_b.add_theme_font_size_override("font_size", 21)
	start_b.pressed.connect(func() -> void:
		_app = ""
		_window.visible = false
		_desktop.visible = true)
	brow.add_child(start_b)

	var mid := Label.new()
	mid.text = "Windows XP · Pulse"
	mid.add_theme_font_size_override("font_size", 18)
	mid.add_theme_color_override("font_color", Color("dce9ff"))
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	brow.add_child(mid)

	var tray := PanelContainer.new()
	var trsb := StyleBoxFlat.new()
	trsb.bg_color = Color("1184e8")
	trsb.set_content_margin_all(6)
	trsb.set_corner_radius_all(4)
	tray.add_theme_stylebox_override("panel", trsb)
	var trow2 := HBoxContainer.new()
	trow2.add_theme_constant_override("separation", 10)
	_coins_lbl = Label.new()
	_coins_lbl.add_theme_font_size_override("font_size", 18)
	_coins_lbl.add_theme_color_override("font_color", Color("ffe66d"))
	trow2.add_child(_coins_lbl)
	_clock_lbl = Label.new()
	_clock_lbl.add_theme_font_size_override("font_size", 18)
	_clock_lbl.add_theme_color_override("font_color", Color.WHITE)
	trow2.add_child(_clock_lbl)
	tray.add_child(trow2)
	brow.add_child(tray)

	var off := Button.new()
	off.text = "Salir"
	off.custom_minimum_size = Vector2(78, 40)
	off.focus_mode = Control.FOCUS_NONE
	var osb := StyleBoxFlat.new()
	osb.bg_color = Color("d8412f")
	osb.set_corner_radius_all(6)
	off.add_theme_stylebox_override("normal", osb)
	off.add_theme_stylebox_override("hover", osb)
	off.add_theme_color_override("font_color", Color.WHITE)
	off.add_theme_font_size_override("font_size", 18)
	off.pressed.connect(func() -> void:
		stop_track()
		closed.emit())
	brow.add_child(off)
	bar.add_child(brow)
	outer.add_child(bar)

	visible = false


func open(coins: int, owned: Array) -> void:
	_coins = coins
	_owned.clear()
	for x in owned:
		_owned.append(str(x))
	_app = ""
	_window.visible = false
	_desktop.visible = true
	_refresh_tray()
	visible = true
	Sfx.play("xp_startup", -3.0)


## Detiene la pista del Media Player (al salir de la PC o lanzar otro juego).
func stop_track() -> void:
	if _track_on:
		_track_on = false
		Sfx.set_loop("dance_beat", false)


func update_wallet(coins: int, owned: Array) -> void:
	_coins = coins
	_owned.clear()
	for x in owned:
		_owned.append(str(x))
	_refresh_tray()
	if visible and _app == "shop":
		_fill_app()


func select_tab(tab: String) -> void:
	_open_app(tab)


func _refresh_tray() -> void:
	if _coins_lbl:
		_coins_lbl.text = "$%d" % _coins
	if _clock_lbl:
		var t := Time.get_time_dict_from_system()
		_clock_lbl.text = "%02d:%02d" % [int(t["hour"]), int(t["minute"])]


func _open_app(aid: String) -> void:
	if aid == "slots":
		stop_track()
		launch_game.emit("slots")
		return
	_app = aid
	_desktop.visible = false
	_window.visible = true
	_fill_app()


func _fill_app() -> void:
	UiKit.clear(_win_body)
	_refresh_tray()
	for app: Dictionary in APPS:
		if str(app["id"]) == _app:
			_win_title.text = "%s - Windows XP" % app["name"]
	match _app:
		"shop":
			_fill_shop()
		"games":
			_fill_games()
		"news":
			for n: Array in NEWS:
				_add_card(n[0], n[1])
		"videos":
			_add_card("Reproductor", "Pista Lo-fi de la sala · pulsa para escucharla.")
			var track_btn := UiKit.chip("Parar pista" if _track_on else "Escuchar pista", _track_on, func() -> void:
				_track_on = not _track_on
				Sfx.set_loop("dance_beat", _track_on, -6.0)
				_fill_app(), Color("e070a8"))
			track_btn.add_theme_font_size_override("font_size", 18)
			_win_body.add_child(track_btn)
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
			_fill_app(), XP_BLUE_LIGHT)
		cb.add_theme_font_size_override("font_size", 18)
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
		var csb := StyleBoxFlat.new()
		csb.bg_color = Color.WHITE
		csb.border_color = Color("aca899")
		csb.set_border_width_all(2)
		csb.set_content_margin_all(8)
		card.add_theme_stylebox_override("panel", csb)
		var vb := VBoxContainer.new()
		vb.add_theme_constant_override("separation", 4)
		var nm := Label.new()
		nm.text = str(item["name"])
		nm.add_theme_font_size_override("font_size", 20)
		nm.add_theme_color_override("font_color", Color.BLACK)
		vb.add_child(nm)
		var btn_txt := "Comprado" if owned else "Comprar $%d" % price
		var btn := UiKit.chip(btn_txt, not owned and _coins >= price, func() -> void:
			if not owned and _coins >= price:
				Sfx.play("coin")
				buy_item.emit(iid, price), XP_GREEN if not owned else Color("8a8a8a"))
		btn.disabled = owned or _coins < price
		btn.add_theme_font_size_override("font_size", 18)
		vb.add_child(btn)
		card.add_child(vb)
		gr.add_child(card)
	_win_body.add_child(gr)


func _fill_games() -> void:
	_add_card("Tragaperras JACKPOT", "Máquina arcade real con palanca y packs Día/Noche.")
	_win_body.add_child(UiKit.chip("Abrir Tragaperras", true, func() -> void:
		stop_track()
		launch_game.emit("slots"), Color("d83838")))
	_add_card("Bailar en la sala", "Pon música y usa las 19 animaciones Mixamo.")
	_win_body.add_child(UiKit.chip("Bailar", true, func() -> void:
		stop_track()
		launch_game.emit("dance"), Color("e070a8")))
	_add_card("Pelota en el patio", "Suma monedas dando toques en el patio.")
	_win_body.add_child(UiKit.chip("Ir al patio", true, func() -> void:
		stop_track()
		launch_game.emit("ball"), XP_GREEN))
	_add_card("Pulso rápido", "Cada 10 pulsaciones ganas +$2.")
	_reflex_lbl = UiKit.small("Pulso rápido: %d (récord %d)" % [_reflex_score, _reflex_best])
	_win_body.add_child(_reflex_lbl)
	_win_body.add_child(UiKit.chip("Pulsar", true, func() -> void:
		_reflex_score += 1
		_reflex_best = maxi(_reflex_best, _reflex_score)
		if _reflex_lbl and is_instance_valid(_reflex_lbl):
			_reflex_lbl.text = "Pulso rápido: %d (récord %d)" % [_reflex_score, _reflex_best]
		if _reflex_score % 10 == 0:
			Sfx.play("coin")
			earned_coins.emit(2, "¡Pulso rápido! +$2"), XP_BLUE))


func _add_card(title: String, desc: String) -> void:
	var card := PanelContainer.new()
	var csb := StyleBoxFlat.new()
	csb.bg_color = Color.WHITE
	csb.border_color = Color("aca899")
	csb.set_border_width_all(2)
	csb.set_content_margin_all(8)
	card.add_theme_stylebox_override("panel", csb)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 2)
	var t := Label.new()
	t.text = title
	t.add_theme_font_size_override("font_size", 20)
	t.add_theme_color_override("font_color", Color.BLACK)
	vb.add_child(t)
	var d := Label.new()
	d.text = desc
	d.add_theme_font_size_override("font_size", 18)
	d.add_theme_color_override("font_color", Color("333333"))
	d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(d)
	card.add_child(vb)
	_win_body.add_child(card)
