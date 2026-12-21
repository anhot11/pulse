class_name PcOverlay
extends PanelContainer
## Escritorio / navegador interno de la computadora en la Sala (modo inmersivo).
## Oculta el HUD principal y solo deja una barra de pestañas + botón discreto Salir.

signal buy_item(item_id: String, price: int)
signal launch_game(game_id: String)
signal closed

const TABS := [
	["shop", "Tienda"],
	["games", "Juegos"],
	["news", "Noticias"],
	["videos", "Videos"],
	["leisure", "Ocio"],
]

const SHOP_CATS := [
	["all", "Todo"],
	["ropa", "Ropa"],
	["telefono", "Teléfonos"],
	["mueble", "Muebles"],
	["deco", "Deco"],
]

const NEWS := [
	["Clima de la semana", "Se esperan tardes soleadas, alguna lluvia suave y tormentas breves el fin de semana. ¡Ideal para regar el patio!"],
	["Moda en casa", "Los tejidos con satén y algodón orgánico vuelven con fuerza esta temporada."],
	["Jardinería urbana", "Plantar margaritas y tulipanes en macetas ayuda a subir el ánimo cada mañana."],
	["Consejo técnico", "Activa el perfil Alto para ver reflejos cálidos por la ventana y sombras suaves."],
]

const VIDEOS := [
	["Cocina rápida: pizza casera", "12:04 · Canal Sabor"],
	["Lo-fi lluvia en la ventana", "58:20 · Estudio Pulse"],
	["Cómo cuidar tus macetas", "08:45 · Patio Verde"],
	["Tour por casas minimalistas", "15:10 · Diseño 3D"],
]

const LEISURE := [
	["Curiosidad del día", "Un poco de lluvia en el patio riega las plantas automáticamente."],
	["Reto rápido", "¿Cuántos toques seguidos haces con la pelota en el patio?"],
	["Frase motivadora", "Cada día en casa es una buena excusa para cambiar de estilo."],
]

var _tab := "shop"
var _cat := "all"
var _coins := 0
var _owned: Array[String] = []
var _tabs_row: HBoxContainer
var _body: VBoxContainer
var _coins_lbl: Label
var _reflex_score := 0
var _reflex_best := 0
var _reflex_lbl: Label


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	offset_left = 24
	offset_right = -24
	offset_top = 24
	offset_bottom = -24
	add_theme_stylebox_override("panel", UiKit.glass(0.95, 28, 16))
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 12)
	add_child(root)

	# Barra superior estilo navegador interno: título, monedas y botón Salir discreto.
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	var title := UiKit.title("Pulse PC · Navegador", 30)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	_coins_lbl = Label.new()
	_coins_lbl.add_theme_font_size_override("font_size", 26)
	_coins_lbl.add_theme_color_override("font_color", Color("b87400"))
	head.add_child(_coins_lbl)
	var exit_btn := UiKit.chip("Salir", true, func() -> void: closed.emit(), Color("d96b59"))
	exit_btn.size_flags_horizontal = Control.SIZE_SHRINK_END
	exit_btn.add_theme_font_size_override("font_size", 24)
	head.add_child(exit_btn)
	root.add_child(head)

	# Pestañas del navegador.
	_tabs_row = HBoxContainer.new()
	_tabs_row.add_theme_constant_override("separation", 6)
	root.add_child(_tabs_row)

	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body = VBoxContainer.new()
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", 10)
	scroll.add_child(_body)
	root.add_child(scroll)
	visible = false


func open(coins: int, owned: Array) -> void:
	_coins = coins
	_owned.clear()
	for x in owned:
		_owned.append(str(x))
	visible = true
	_fill()


func update_wallet(coins: int, owned: Array) -> void:
	_coins = coins
	_owned.clear()
	for x in owned:
		_owned.append(str(x))
	if visible:
		_fill()


func select_tab(tab: String) -> void:
	_tab = tab
	if visible:
		_fill()


func _fill() -> void:
	_coins_lbl.text = "%d monedas" % _coins
	UiKit.clear(_tabs_row)
	for t: Array in TABS:
		var id: String = t[0]
		_tabs_row.add_child(UiKit.chip(t[1], _tab == id, func() -> void: select_tab(id), Color("5b7fd6")))
	UiKit.clear(_body)
	match _tab:
		"shop":
			_fill_shop()
		"games":
			_fill_games()
		"news":
			for n: Array in NEWS:
				_add_card(str(n[0]), str(n[1]))
		"videos":
			for v: Array in VIDEOS:
				_add_card("▶  " + str(v[0]), str(v[1]))
		"leisure":
			for l: Array in LEISURE:
				_add_card(str(l[0]), str(l[1]))


func _fill_shop() -> void:
	var cr := HBoxContainer.new()
	cr.add_theme_constant_override("separation", 6)
	for c: Array in SHOP_CATS:
		var cid: String = c[0]
		cr.add_child(UiKit.chip(c[1], _cat == cid, func() -> void:
			_cat = cid
			_fill(), Color("6ea894")))
	_body.add_child(cr)
	var gr := UiKit.grid(2)
	for item: Dictionary in Catalog.SHOP_ITEMS:
		if _cat != "all" and str(item["category"]) != _cat:
			continue
		var iid := str(item["id"])
		var price := int(item["price"])
		var owned := iid in _owned
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", UiKit.glass(0.92, 20, 12))
		var vb := VBoxContainer.new()
		vb.add_theme_constant_override("separation", 6)
		var nm := Label.new()
		nm.text = str(item["name"])
		nm.add_theme_font_size_override("font_size", 24)
		vb.add_child(nm)
		var ds := UiKit.small(str(item["desc"]))
		ds.add_theme_font_size_override("font_size", 20)
		ds.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		vb.add_child(ds)
		var btn_txt := "Comprado" if owned else "Comprar · %d" % price
		var btn := UiKit.chip(btn_txt, not owned and _coins >= price, func() -> void:
			if not owned:
				buy_item.emit(iid, price), Color("4caf7a") if not owned else Color("9e9a96"))
		btn.disabled = owned or _coins < price
		vb.add_child(btn)
		card.add_child(vb)
		gr.add_child(card)
	_body.add_child(gr)


func _fill_games() -> void:
	_add_card("Tragaperras (Día y Noche)", "Jala la palanca con 3 rodillos y gana monedas en los packs de Día o Noche.")
	_body.add_child(UiKit.chip("¡Jugar Tragaperras!", true, func() -> void: launch_game.emit("slots"), Color("f0a038")))
	_add_card("Bailar en la sala", "Pon música junto a la compu y elige un estilo de baile (carga también clips .fbx importados).")
	_body.add_child(UiKit.chip("¡Bailar!", true, func() -> void: launch_game.emit("dance"), Color("e070a8")))
	_add_card("Pelota en el patio", "Sal al patio y consigue monedas dando toques sin dejar caer la pelota.")
	_body.add_child(UiKit.chip("Jugar en el patio", true, func() -> void: launch_game.emit("ball"), Color("4caf7a")))
	_add_card("Pulso rápido", "Toca el botón verde para sumar puntos mientras estás en la PC.")
	_reflex_lbl = UiKit.small("Puntos: %d · Récord: %d" % [_reflex_score, _reflex_best])
	_body.add_child(_reflex_lbl)
	_body.add_child(UiKit.chip("¡Pulsar!", true, func() -> void:
		_reflex_score += 1
		_reflex_best = maxi(_reflex_best, _reflex_score)
		if _reflex_lbl and is_instance_valid(_reflex_lbl):
			_reflex_lbl.text = "Puntos: %d · Récord: %d" % [_reflex_score, _reflex_best], Color("5b7fd6")))


func _add_card(title: String, desc: String) -> void:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", UiKit.glass(0.9, 20, 12))
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 4)
	var t := Label.new()
	t.text = title
	t.add_theme_font_size_override("font_size", 25)
	vb.add_child(t)
	var d := UiKit.small(desc)
	d.add_theme_font_size_override("font_size", 21)
	d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(d)
	card.add_child(vb)
	_body.add_child(card)
