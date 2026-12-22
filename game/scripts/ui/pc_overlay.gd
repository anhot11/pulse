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

## Distintivo de cada categoría en las tarjetas de la tienda: nombre y color.
const CAT_BADGES := {
	"ropa": ["Ropa", Color("d2578f")],
	"telefono": ["Teléfono", Color("2f7fd6")],
	"mueble": ["Mueble", Color("a5672c")],
	"deco": ["Deco", Color("2f9464")],
}
const TASK_IDLE := "Windows XP · Pulse"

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
## Texto central de la barra de tareas: avisa de las monedas ganadas y vuelve al reposo.
var _task_lbl: Label
var _task_tw: Tween
var _reflex_score := 0
var _reflex_best := 0
var _reflex_lbl: Label
## Pista de Media Player sonando (bucle dance_beat).
var _track_on := false
## Minijuego «Pulse Brick» de la app Juegos (se recrea al abrir la app).
var _brick: BrickGame
var _brick_btn: Button
var _brick_lbl: Label
var _brick_best := 0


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
		_stop_brick()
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
		_stop_brick()
		_app = ""
		_window.visible = false
		_desktop.visible = true)
	brow.add_child(start_b)

	var mid := Label.new()
	mid.text = TASK_IDLE
	mid.clip_text = true
	mid.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_task_lbl = mid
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
		_stop_brick()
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
	_stop_brick()
	_app = ""
	_window.visible = false
	_desktop.visible = true
	_refresh_tray()
	_task_reset()
	visible = true
	Sfx.play("xp_startup", -3.0)


## Detiene el minijuego Pulse Brick (al cerrar la PC desde fuera, p. ej. close_immersive).
func stop_games() -> void:
	_stop_brick()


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


## Ganancia de un juego de la PC: avisa a main y lo muestra en la barra de tareas (el
## toast del HUD queda tapado por el monitor).
func _pay(amount: int, msg: String) -> void:
	earned_coins.emit(amount, msg)
	_task_notice(msg)


func _task_notice(msg: String) -> void:
	if _task_tw:
		_task_tw.kill()
	_task_lbl.text = msg
	_task_lbl.add_theme_color_override("font_color", Color("ffe66d"))
	_task_tw = create_tween()
	for _i in 2:
		_task_tw.tween_property(_task_lbl, "modulate:a", 0.45, 0.12)
		_task_tw.tween_property(_task_lbl, "modulate:a", 1.0, 0.12)
	_task_tw.tween_interval(2.4)
	_task_tw.tween_callback(_task_reset)


func _task_reset() -> void:
	if _task_tw:
		_task_tw.kill()
	_task_lbl.text = TASK_IDLE
	_task_lbl.modulate.a = 1.0
	_task_lbl.add_theme_color_override("font_color", Color("dce9ff"))


func _open_app(aid: String) -> void:
	_stop_brick()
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
		var badge: Array = CAT_BADGES.get(str(item["category"]), ["Otros", Color("6b7280")])
		var accent: Color = badge[1]
		csb.bg_color = Color("eef8ec") if owned else Color.WHITE
		csb.border_color = Color("7fbf74") if owned else accent.lerp(Color("aca899"), 0.35)
		csb.set_border_width_all(2)
		csb.border_width_left = 6
		csb.set_content_margin_all(8)
		card.add_theme_stylebox_override("panel", csb)
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var vb := VBoxContainer.new()
		vb.add_theme_constant_override("separation", 4)
		vb.add_child(_cat_badge(str(badge[0]), accent))
		var nm := Label.new()
		nm.text = str(item["name"])
		nm.add_theme_font_size_override("font_size", 20)
		nm.add_theme_color_override("font_color", Color.BLACK)
		vb.add_child(nm)
		var btn_txt := "✓ Comprado" if owned else "Comprar $%d" % price
		var btn := UiKit.chip(btn_txt, not owned and _coins >= price, func() -> void:
			if not owned and _coins >= price:
				Sfx.play("coin")
				buy_item.emit(iid, price)
				_task_notice("¡Comprado! -$%d" % price), XP_GREEN)
		btn.disabled = owned or _coins < price
		btn.add_theme_font_size_override("font_size", 18)
		if owned:
			var done_sb := StyleBoxFlat.new()
			done_sb.bg_color = Color("cfeac8")
			done_sb.set_corner_radius_all(24)
			done_sb.set_content_margin_all(10)
			btn.add_theme_stylebox_override("disabled", done_sb)
			btn.add_theme_color_override("font_disabled_color", Color("25691a"))
		else:
			btn.add_theme_stylebox_override("disabled", btn.get_theme_stylebox("normal"))
			btn.add_theme_color_override("font_disabled_color", Color(UiKit.INK, 0.6))
		vb.add_child(btn)
		card.add_child(vb)
		gr.add_child(card)
	_win_body.add_child(gr)


## Etiqueta de color con el nombre de la categoría.
func _cat_badge(text: String, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	l.add_theme_font_size_override("font_size", 14)
	l.add_theme_color_override("font_color", Color.WHITE)
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.set_corner_radius_all(4)
	sb.content_margin_left = 8
	sb.content_margin_right = 8
	sb.content_margin_top = 1
	sb.content_margin_bottom = 1
	l.add_theme_stylebox_override("normal", sb)
	return l


func _fill_games() -> void:
	# «Pulse Brick»: arcade jugable de verdad dentro de la ventana XP.
	_add_card("Pulse Brick", "Rompe-ladrillos: arrastra la paleta. +$1 cada 4 ladrillos y premio por nivel: +$6, +$8 y +$10.")
	_brick = BrickGame.new()
	_brick.custom_minimum_size = Vector2(0, 290)
	_brick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_brick.best = _brick_best
	_brick.reward.connect(_pay)
	_brick.state_changed.connect(func(_st: String) -> void: _update_brick_ui())
	_win_body.add_child(_brick)
	var brow := HBoxContainer.new()
	brow.add_theme_constant_override("separation", 8)
	_brick_btn = UiKit.chip("Jugar", true, func() -> void:
		if _brick and is_instance_valid(_brick):
			_brick.start_game(), XP_GREEN)
	_brick_btn.add_theme_font_size_override("font_size", 18)
	brow.add_child(_brick_btn)
	_brick_lbl = UiKit.small("")
	_brick_lbl.add_theme_font_size_override("font_size", 18)
	_brick_lbl.add_theme_color_override("font_color", Color("333333"))
	_brick_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_brick_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	brow.add_child(_brick_lbl)
	_win_body.add_child(brow)
	_update_brick_ui()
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
			_pay(2, "¡Pulso rápido! +$2"), XP_BLUE))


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


func _stop_brick() -> void:
	if _brick and is_instance_valid(_brick):
		_brick.stop_game()


func _update_brick_ui() -> void:
	if _brick == null or not is_instance_valid(_brick):
		return
	_brick_best = maxi(_brick_best, _brick.best)
	if _brick_btn and is_instance_valid(_brick_btn):
		_brick_btn.text = "Jugar" if _brick.state == "idle" else "Reiniciar"
	if _brick_lbl and is_instance_valid(_brick_lbl):
		_brick_lbl.text = "Récord Pulse Brick: %d" % _brick_best


## «Pulse Brick»: rompe-ladrillos 2D compacto que cabe dentro de la ventana XP.
## Paleta por toque/arrastre horizontal (o ratón / flechas en escritorio), colisión exacta
## círculo-vs-AABB con normal de mínima penetración (o radial en las esquinas) y ángulo
## de salida según el punto de impacto en la paleta. 6 columnas, 3 vidas y tres niveles
## (muro 3x6, tablero y pirámide) que se repiten cada vez más rápidos.
class BrickGame extends Control:
	signal reward(amount: int, msg: String)
	signal state_changed(state: String)

	const COLS := 6
	## Dibujo de cada nivel ("#" = ladrillo), nombre y premio al despejarlo.
	const LEVELS := [
		{"name": "Muro", "reward": 6, "rows": ["######", "######", "######"]},
		{"name": "Tablero", "reward": 8, "rows": ["#.#.#.", ".#.#.#", "#.#.#.", ".#.#.#"]},
		{"name": "Pirámide", "reward": 10, "rows": ["..##..", ".####.", "######"]},
	]
	const HUD_H := 30.0
	const MARGIN := 10.0
	const GAP := 5.0
	const BALL_R := 7.0
	const PADDLE_H := 12.0
	const PADDLE_BOTTOM := 22.0
	## Ángulo máximo de salida respecto a la vertical al golpear el borde de la paleta (~62°).
	const MAX_BOUNCE := 1.08
	const LIVES := 3
	const SERVE_AUTO := 1.3
	const ROW_COLORS := [Color("ff5f6d"), Color("ffb347"), Color("4fd18b"), Color("5aa9ff")]
	const BG := Color("0b1530")

	var best := 0
	## idle (sin partida), serve (pelota en la paleta), play, clear (nivel despejado), over.
	var state := "idle"
	var score := 0
	var lives := LIVES
	var level := 1
	var broken_total := 0
	## Ladrillos rotos al empezar el nivel (para anunciarlo solo en el primer saque).
	var _level_start := 0
	var _rows := 3
	var _alive: Array[bool] = []
	var _flash: Array[float] = []
	var _ball := Vector2.ZERO
	var _vel := Vector2.ZERO
	var _speed := 300.0
	var _paddle_x := -1.0
	var _target_x := -1.0
	var _state_t := 0.0
	var _parts: Array[Dictionary] = []
	var _trail: Array[Vector2] = []

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP
		focus_mode = Control.FOCUS_NONE
		clip_contents = true
		_reset_bricks()

	func start_game() -> void:
		score = 0
		lives = LIVES
		level = 1
		broken_total = 0
		_level_start = 0
		_parts.clear()
		_reset_bricks()
		_serve()
		Sfx.play("click_soft")
		state_changed.emit(state)

	## Detiene la partida (ventana o PC cerrada): queda en reposo sin procesar física.
	func stop_game() -> void:
		if state != "idle":
			state = "idle"
			_vel = Vector2.ZERO
			_state_t = 0.0
			state_changed.emit(state)
		queue_redraw()

	## Nivel actual: a partir del 4 se repiten los tres dibujos (más rápidos).
	func level_info() -> Dictionary:
		return LEVELS[(level - 1) % LEVELS.size()]

	func bricks_left() -> int:
		return _alive.count(true)

	func _reset_bricks() -> void:
		_alive.clear()
		_flash.clear()
		var rows: Array = level_info()["rows"]
		_rows = rows.size()
		for row: String in rows:
			for c in COLS:
				_alive.append(row[c] == "#")
				_flash.append(0.0)

	func _paddle_w() -> float:
		return clampf(size.x * 0.2, 70.0, 140.0)

	func _paddle_y() -> float:
		return size.y - PADDLE_BOTTOM

	func _brick_h() -> float:
		return clampf(size.y * 0.065, 14.0, 24.0)

	func _brick_rect(idx: int) -> Rect2:
		var col := idx % COLS
		var row := floori(float(idx) / COLS)
		var bw := (size.x - MARGIN * 2.0 - GAP * (COLS - 1)) / COLS
		var bh := _brick_h()
		return Rect2(MARGIN + col * (bw + GAP), HUD_H + 10.0 + row * (bh + GAP), bw, bh)

	func _base_speed() -> float:
		return clampf(size.y * 1.05, 240.0, 480.0) * minf(1.0 + 0.16 * (level - 1), 1.6)

	func _serve() -> void:
		state = "serve"
		_state_t = 0.0
		_vel = Vector2.ZERO
		_trail.clear()
		if _paddle_x < 0.0:
			_paddle_x = size.x * 0.5
			_target_x = _paddle_x
		_ball = Vector2(_paddle_x, _paddle_y() - BALL_R - 1.0)

	func _launch() -> void:
		_speed = _base_speed()
		var a := randf_range(-0.35, 0.35)
		_vel = Vector2(sin(a), -cos(a)) * _speed
		state = "play"
		_state_t = 0.0
		Sfx.play("ball", -4.0, 1.25)
		state_changed.emit(state)

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton:
			var mb := event as InputEventMouseButton
			if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
				_pointer(mb.position.x, true)
			accept_event()
		elif event is InputEventMouseMotion:
			_pointer((event as InputEventMouseMotion).position.x, false)
			accept_event()
		elif event is InputEventScreenTouch:
			var st := event as InputEventScreenTouch
			if st.pressed:
				_pointer(st.position.x, true)
			accept_event()
		elif event is InputEventScreenDrag:
			_pointer((event as InputEventScreenDrag).position.x, false)
			accept_event()

	func _pointer(x: float, pressed: bool) -> void:
		_target_x = x
		if not pressed:
			return
		if state == "serve":
			_launch()
		elif (state == "idle" or state == "over") and _state_t > 0.8:
			start_game()

	func _process(delta: float) -> void:
		if not is_visible_in_tree() or size.x < 40.0 or size.y < 80.0:
			return
		var dt := minf(delta, 0.05)
		_state_t += dt
		# Teclado en escritorio (flechas / A-D).
		var kdir := 0.0
		if Input.is_key_pressed(KEY_LEFT) or Input.is_key_pressed(KEY_A):
			kdir -= 1.0
		if Input.is_key_pressed(KEY_RIGHT) or Input.is_key_pressed(KEY_D):
			kdir += 1.0
		if _paddle_x < 0.0:
			_paddle_x = size.x * 0.5
			_target_x = _paddle_x
		if kdir != 0.0:
			_target_x = _paddle_x + kdir * 40.0
		var half := _paddle_w() * 0.5
		_target_x = clampf(_target_x, half, size.x - half)
		# Seguimiento suave pero muy rápido (crítico ≈ 40 ms): responde al dedo sin tirones.
		_paddle_x = lerpf(_paddle_x, _target_x, 1.0 - exp(-28.0 * dt))
		_paddle_x = clampf(_paddle_x, half, size.x - half)
		for i in _flash.size():
			_flash[i] = maxf(0.0, _flash[i] - dt * 4.0)
		_update_parts(dt)
		match state:
			"serve":
				_ball = Vector2(_paddle_x, _paddle_y() - BALL_R - 1.0)
				if _state_t > SERVE_AUTO:
					_launch()
			"play":
				# Subpasos: la pelota nunca avanza más de medio radio por paso (sin túneles).
				var steps := clampi(ceili(_speed * dt / (BALL_R * 0.5)), 1, 24)
				var h := dt / float(steps)
				for _i in steps:
					if state != "play":
						break
					_step(h)
				_trail.push_front(_ball)
				if _trail.size() > 5:
					_trail.pop_back()
			"clear":
				if _state_t > 1.4:
					level += 1
					_level_start = broken_total
					_reset_bricks()
					_serve()
					state_changed.emit(state)
		queue_redraw()

	func _step(h: float) -> void:
		_ball += _vel * h
		# Paredes y techo (la franja del marcador hace de techo).
		if _ball.x < BALL_R:
			_ball.x = BALL_R
			_vel.x = absf(_vel.x)
		elif _ball.x > size.x - BALL_R:
			_ball.x = size.x - BALL_R
			_vel.x = -absf(_vel.x)
		if _ball.y < HUD_H + BALL_R:
			_ball.y = HUD_H + BALL_R
			_vel.y = absf(_vel.y)
		# Fondo: se pierde una vida.
		if _ball.y > size.y + BALL_R:
			lives -= 1
			Sfx.play("ball", -2.0, 0.7)
			if lives <= 0:
				state = "over"
				_state_t = 0.0
				best = maxi(best, score)
				state_changed.emit(state)
			else:
				_serve()
			return
		# Paleta: el ángulo de salida depende del punto de impacto (centro = vertical).
		var pw := _paddle_w()
		var prect := Rect2(_paddle_x - pw * 0.5, _paddle_y(), pw, PADDLE_H)
		var pc := _circle_vs_rect(_ball, BALL_R, prect)
		if not pc.is_empty() and _vel.y > 0.0:
			var n: Vector2 = pc["n"]
			if n.y < -0.3:
				var u := clampf((_ball.x - _paddle_x) / (pw * 0.5), -1.0, 1.0)
				var ang := u * MAX_BOUNCE
				_vel = Vector2(sin(ang), -cos(ang)) * _speed
				_ball.y = prect.position.y - BALL_R - 0.5
				Sfx.play("ball", -5.0, 1.15 + absf(u) * 0.15)
			else:
				_resolve(pc)
		# Ladrillos: como mucho uno por subpaso (evita doble reflexión en las juntas).
		for i in _alive.size():
			if not _alive[i]:
				continue
			var bc := _circle_vs_rect(_ball, BALL_R, _brick_rect(i))
			if bc.is_empty():
				continue
			_resolve(bc)
			_break_brick(i)
			break
		_keep_vertical()

	## Evita trayectorias casi horizontales eternas tras rebotes de esquina: al menos un
	## 30 % de la rapidez es vertical (conservando el módulo).
	func _keep_vertical() -> void:
		if _vel == Vector2.ZERO:
			return
		var min_vy := _speed * 0.3
		if absf(_vel.y) < min_vy:
			_vel.y = min_vy if _vel.y >= 0.0 else -min_vy
			_vel = _vel.normalized() * _speed

	## Saca la pelota a lo largo de la normal y refleja la velocidad (v' = v - 2(v·n)n)
	## solo si se acercaba a la superficie.
	func _resolve(col: Dictionary) -> void:
		var n: Vector2 = col["n"]
		var pen: float = col["pen"]
		_ball += n * (pen + 0.01)
		var vn := _vel.dot(n)
		if vn < 0.0:
			_vel -= n * (2.0 * vn)

	## Colisión círculo-vs-AABB exacta. Devuelve {} si no hay contacto, o {"n", "pen"}:
	## en las esquinas la normal es radial (punto más cercano); en las caras, el eje de
	## mínima penetración.
	func _circle_vs_rect(c: Vector2, r: float, rect: Rect2) -> Dictionary:
		var q := Vector2(clampf(c.x, rect.position.x, rect.end.x), clampf(c.y, rect.position.y, rect.end.y))
		var d := c - q
		var dist2 := d.length_squared()
		if dist2 > r * r:
			return {}
		var center := rect.get_center()
		var half := rect.size * 0.5
		var off := c - center
		var in_x := absf(off.x) <= half.x
		var in_y := absf(off.y) <= half.y
		if not in_x and not in_y and dist2 > 0.000001:
			var dist := sqrt(dist2)
			return {"n": d / dist, "pen": r - dist}
		var ox := half.x + r - absf(off.x)
		var oy := half.y + r - absf(off.y)
		if ox < oy:
			return {"n": Vector2(1.0 if off.x >= 0.0 else -1.0, 0.0), "pen": ox}
		return {"n": Vector2(0.0, 1.0 if off.y >= 0.0 else -1.0), "pen": oy}

	func _break_brick(i: int) -> void:
		_alive[i] = false
		_flash[i] = 1.0
		var row := floori(float(i) / COLS)
		score += 10 + 5 * (_rows - 1 - row)
		best = maxi(best, score)
		broken_total += 1
		var rect := _brick_rect(i)
		var col: Color = ROW_COLORS[row % ROW_COLORS.size()]
		for _k in 9:
			_parts.append({"p": rect.get_center() + Vector2(randf_range(-rect.size.x, rect.size.x) * 0.4, randf_range(-4.0, 4.0)),
				"v": Vector2(randf_range(-110.0, 110.0), randf_range(-150.0, 30.0)), "life": randf_range(0.35, 0.6), "c": col})
		# Cada ladrillo acelera un poco la pelota (tope +45%).
		_speed = minf(_speed * 1.015, _base_speed() * 1.45)
		if _vel.length_squared() > 0.0:
			_vel = _vel.normalized() * _speed
		Sfx.play("ball", -6.0, 1.0 + 0.12 * (_rows - 1 - row))
		if not _alive.has(true):
			state = "clear"
			_state_t = 0.0
			Sfx.play("slot_win", -1.0)
			var prize: int = int(level_info()["reward"])
			reward.emit(prize, "¡Nivel %d despejado! +$%d" % [level, prize])
			state_changed.emit(state)
		elif broken_total % 4 == 0:
			Sfx.play("coin", -3.0)
			reward.emit(1, "¡%d ladrillos! +$1" % broken_total)

	func _update_parts(dt: float) -> void:
		if _parts.is_empty():
			return
		var keep: Array[Dictionary] = []
		for pt: Dictionary in _parts:
			var life: float = float(pt["life"]) - dt
			if life <= 0.0:
				continue
			var v: Vector2 = pt["v"]
			v.y += 420.0 * dt
			var p: Vector2 = pt["p"]
			pt["p"] = p + v * dt
			pt["v"] = v
			pt["life"] = life
			keep.append(pt)
		_parts = keep

	func _draw() -> void:
		var w := size.x
		var hgt := size.y
		draw_rect(Rect2(Vector2.ZERO, size), BG)
		# Degradado vertical suave y rejilla tenue tipo arcade.
		for k in 6:
			draw_rect(Rect2(0.0, hgt * k / 6.0, w, hgt / 6.0), Color(0.15, 0.3, 0.75, 0.025 * k))
		for gx in range(1, 8):
			draw_line(Vector2(w * gx / 8.0, HUD_H), Vector2(w * gx / 8.0, hgt), Color(1, 1, 1, 0.03), 1.0)
		var font := get_theme_default_font()
		# Marcador.
		draw_rect(Rect2(0.0, 0.0, w, HUD_H), Color(0.0, 0.0, 0.0, 0.4))
		draw_string(font, Vector2(8.0, 21.0), "Puntos %d" % score, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color("ffe66d"))
		draw_string(font, Vector2(0.0, 21.0), "Nivel %d · %s · Récord %d" % [level, level_info()["name"], best], HORIZONTAL_ALIGNMENT_CENTER, w, 15, Color("dce9ff"))
		for l in LIVES:
			var on := l < lives
			draw_circle(Vector2(w - 16.0 - l * 18.0, HUD_H * 0.5), 6.0, Color("ff5f6d") if on else Color(1, 1, 1, 0.15))
		# Ladrillos con brillo superior y destello al romperse.
		for i in _alive.size():
			var rect := _brick_rect(i)
			var row := floori(float(i) / COLS)
			var col: Color = ROW_COLORS[row % ROW_COLORS.size()]
			if _alive[i]:
				draw_rect(rect, col)
				draw_rect(Rect2(rect.position, Vector2(rect.size.x, rect.size.y * 0.32)), col.lightened(0.35))
				draw_rect(Rect2(rect.position + Vector2(0.0, rect.size.y - 2.0), Vector2(rect.size.x, 2.0)), col.darkened(0.35))
			elif _flash[i] > 0.0:
				var f: float = _flash[i]
				draw_rect(rect.grow(4.0 * (1.0 - f)), Color(1.0, 1.0, 1.0, 0.5 * f), false, 2.0)
		for pt: Dictionary in _parts:
			var c: Color = pt["c"]
			c.a = clampf(float(pt["life"]) * 2.0, 0.0, 1.0)
			var pp: Vector2 = pt["p"]
			draw_rect(Rect2(pp - Vector2(2.5, 2.5), Vector2(5.0, 5.0)), c)
		# Paleta biselada estilo XP.
		var pw := _paddle_w()
		var px := _paddle_x if _paddle_x >= 0.0 else w * 0.5
		var prect := Rect2(px - pw * 0.5, _paddle_y(), pw, PADDLE_H)
		draw_rect(Rect2(prect.position + Vector2(PADDLE_H * 0.5, 0.0), Vector2(pw - PADDLE_H, PADDLE_H)), Color("3b84f0"))
		draw_circle(prect.position + Vector2(PADDLE_H * 0.5, PADDLE_H * 0.5), PADDLE_H * 0.5, Color("3b84f0"))
		draw_circle(prect.position + Vector2(pw - PADDLE_H * 0.5, PADDLE_H * 0.5), PADDLE_H * 0.5, Color("3b84f0"))
		draw_rect(Rect2(prect.position + Vector2(PADDLE_H * 0.5, 2.0), Vector2(pw - PADDLE_H, 3.0)), Color(1, 1, 1, 0.55))
		# Pelota con estela.
		if state == "serve" or state == "play":
			for k in _trail.size():
				draw_circle(_trail[k], BALL_R * (1.0 - 0.15 * k), Color(1.0, 0.95, 0.7, 0.18 - 0.03 * k))
			draw_circle(_ball, BALL_R, Color.WHITE)
			draw_circle(_ball + Vector2(-2.0, -2.0), BALL_R * 0.35, Color(1, 1, 1, 0.9))
		# Mensajes de estado.
		var msg := ""
		match state:
			"idle":
				msg = "Pulse Brick · Toca JUGAR"
			"serve":
				if level > 1 and broken_total == _level_start:
					msg = "Nivel %d · %s · ¡más rápido!" % [level, level_info()["name"]]
				elif score == 0:
					msg = "Arrastra la paleta · toca para sacar"
			"clear":
				msg = "¡Nivel %d despejado! +$%d" % [level, int(level_info()["reward"])]
			"over":
				msg = "¡Fin! %d puntos · Reiniciar" % score
		if msg != "":
			var my := hgt * 0.62
			draw_rect(Rect2(0.0, my - 24.0, w, 34.0), Color(0.0, 0.0, 0.0, 0.45))
			draw_string(font, Vector2(0.0, my), msg, HORIZONTAL_ALIGNMENT_CENTER, w, 18, Color.WHITE)
