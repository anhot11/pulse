class_name WardrobePanel
extends PanelContainer
## Armario inmersivo: panel inferior compacto y translúcido sobre la escena, con
## categorías de icono, conjuntos y prendas como fichas; los cambios se ven en vivo en el
## personaje (main encuadra la zona de cada categoría). Sin rasgos permanentes: sexo,
## piel, ojos y modelo base se eligen al nacer en el hospital.

signal event(kind: String, value: Variant)

## Categorías: [id, icono, nombre].
const TABS := [["hair", "hair", "Peinado"], ["top", "shirt", "Arriba"], ["bottom", "pants", "Abajo"],
	["full_body", "dress", "Completo"], ["underwear", "underwear", "Interior"], ["socks", "socks", "Medias"],
	["footwear", "shoe", "Calzado"], ["accessories", "glasses", "Accesorios"], ["colors", "palette", "Colores"]]
## Eventos que nunca ofrece el armario (identidad fijada en el hospital).
const LOCKED := ["skin", "eyes", "gender", "base"]
const HEIGHT := 340.0
const GOLD := Color("ffc95c")

var _tab := "hair"
var _st := {}  # estado preparado por main (_wr_state)
var _tabs_row: HBoxContainer
var _head: HBoxContainer
var _body: VBoxContainer
var _scroll: ScrollContainer
## Tipos de evento que ofrece la vista actual (lo comprueba el autotest).
var offered := {}


func _ready() -> void:
	# Algo más opaco: el texto se lee bien también sobre el baño o el dormitorio oscuro.
	add_theme_stylebox_override("panel", UiKit.glass(0.84, 32, 12))
	custom_minimum_size.y = HEIGHT
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	add_child(col)
	# Fila de categorías completa (los 9 iconos caben sin recortar contra el botón cerrar).
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 4)
	_tabs_row = HBoxContainer.new()
	_tabs_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tabs_row.add_theme_constant_override("separation", 4)
	top.add_child(_tabs_row)
	var close := UiKit.icon_button(Catalog.icon("close"), 52)
	close.pressed.connect(func() -> void: event.emit("close", null))
	close.set_meta("kind", "close")
	top.add_child(close)
	col.add_child(top)
	# Nombre de la categoría y conjuntos (Diario, Baño, Dormir).
	_head = HBoxContainer.new()
	_head.add_theme_constant_override("separation", 6)
	col.add_child(_head)
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body = VBoxContainer.new()
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", 8)
	_scroll.add_child(_body)
	col.add_child(_scroll)
	var hint := UiKit.small("Desliza sobre el personaje para girarlo")
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_font_size_override("font_size", 20)
	hint.add_theme_color_override("font_color", Color(UiKit.INK, 0.72))
	col.add_child(hint)
	visible = false


func tab() -> String:
	return _tab


func show_state(st: Dictionary) -> void:
	_st = st.duplicate(true)
	_fill()


func select_tab(id: String) -> void:
	_tab = id
	event.emit("tab", id)
	if not _st.is_empty():
		_fill()
		_scroll.scroll_vertical = 0


func _emit(kind: String, value: Variant) -> Callable:
	offered[kind] = true
	return func() -> void: event.emit(kind, value)


func _fill() -> void:
	offered = {}
	UiKit.clear(_tabs_row)
	for t: Array in TABS:
		var id: String = t[0]
		var b := UiKit.icon_button(Catalog.icon(t[1]), 52, id == _tab)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.tooltip_text = t[2]
		b.pressed.connect(func() -> void: select_tab(id))
		_tabs_row.add_child(b)
	UiKit.clear(_head)
	var name_l := Label.new()
	for t: Array in TABS:
		if t[0] == _tab:
			name_l.text = t[2]
	name_l.add_theme_font_size_override("font_size", 28)
	name_l.add_theme_color_override("font_color", UiKit.INK)
	name_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_head.add_child(name_l)
	for sn: String in Wardrobe.SETS:
		var c := UiKit.chip(Wardrobe.SET_NAMES[sn], _st.get("set", "daily") == sn, _emit("set", sn), Color("7b8fe0"))
		c.size_flags_horizontal = Control.SIZE_FILL
		c.add_theme_font_size_override("font_size", 21)
		_head.add_child(c)
	var rnd := UiKit.chip("Sorpréndeme", true, _emit("random", null), GOLD)
	rnd.size_flags_horizontal = Control.SIZE_SHRINK_END
	rnd.tooltip_text = "Conjunto al azar"
	rnd.add_theme_font_size_override("font_size", 20)
	for k: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		rnd.add_theme_color_override(k, UiKit.INK)
	_head.add_child(rnd)
	UiKit.clear(_body)
	var style: Dictionary = _st.get("style", {})
	var g: String = _st.get("gender", "f")
	match _tab:
		"hair":
			var hr := UiKit.grid(3)
			for h: String in Wardrobe.HAIR[g]:
				hr.add_child(_tile(Wardrobe.HAIR_NAMES.get(h, h), str(style.get("hair", "")) == h, _emit("hair", h)))
			_body.add_child(hr)
			_body.add_child(_swatches(Wardrobe.HAIR_COLORS, str(style.get("hair_color", "natural")), "hair_color"))
			if g == "m":
				var br := UiKit.grid(3)
				for i in Wardrobe.BEARDS.size():
					br.add_child(_tile(Wardrobe.BEARDS[i], int(style.get("beard", 0)) == i, _emit("beard", i)))
				_body.add_child(br)
		"colors":
			var worn: Array = _st.get("worn", [])
			var any := false
			for id: String in worn:
				var it := Wardrobe.item(id)
				if it.is_empty() or it.get("kind", "") == "mh":
					continue
				any = true
				var cols: Array = _st.get("colors", {}).get(id, it["colors"])
				var nl := UiKit.small(str(it["name"]))
				nl.add_theme_color_override("font_color", UiKit.INK)
				_body.add_child(nl)
				_body.add_child(_swatches(Wardrobe.PALETTE, str(cols[0]), "color_a:" + id))
				_body.add_child(_swatches(Wardrobe.PALETTE, str(cols[1] if cols.size() > 1 else cols[0]), "color_b:" + id))
			if not any:
				_body.add_child(UiKit.small("No hay prendas con color editable."))
		_:
			var slot := _tab
			var worn2: Array = _st.get("worn_slot", {}).get(slot, [])
			var ids: Array[String] = Wardrobe.for_slot(slot, g)
			if slot == "full_body":
				# Los trajes MakeHuman reales van primero, en su sección y con distintivo.
				_body.add_child(_section("Trajes reales MH"))
				var mg := UiKit.grid(3)
				for id: String in ids:
					if str(Wardrobe.item(id)["kind"]) == "mh":
						mg.add_child(_mh_tile(id, id in worn2))
				_body.add_child(mg)
				_body.add_child(_section("Más conjuntos"))
			var gr := UiKit.grid(3)
			if slot != "underwear":
				gr.add_child(_tile("Nada", worn2.is_empty(), _emit("clear_slot", slot), Color("b9a79f")))
			for id: String in ids:
				if slot == "full_body" and str(Wardrobe.item(id)["kind"]) == "mh":
					continue
				gr.add_child(_tile(str(Wardrobe.item(id)["name"]), id in worn2, _emit("equip", id)))
			_body.add_child(gr)


## Ficha de prenda: chip compacto de dos líneas como máximo.
func _tile(text: String, on: bool, cb: Callable, color := UiKit.CORAL) -> Button:
	var b := UiKit.chip(text, on, cb, color)
	b.add_theme_font_size_override("font_size", 21)
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	b.custom_minimum_size = Vector2(0, 64)
	return b


func _section(text: String) -> Label:
	var l := UiKit.small(text)
	l.add_theme_font_size_override("font_size", 20)
	l.add_theme_color_override("font_color", Color(UiKit.INK, 0.8))
	return l


## Ficha de traje MakeHuman: fondo y filo dorados con la etiqueta «MH» en la esquina.
func _mh_tile(id: String, on: bool) -> Button:
	var title := str(Wardrobe.item(id)["name"]).replace(" MH", "")
	var b := _tile(title, on, _emit("equip", id))
	if not on:
		for st: String in ["normal", "pressed"]:
			var sb := b.get_theme_stylebox(st) as StyleBoxFlat
			sb.bg_color = Color("fff0cf") if st == "normal" else Color("ffe3a8")
			sb.set_border_width_all(2)
			sb.border_color = GOLD
	var tag := Label.new()
	tag.text = "MH"
	tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tag.add_theme_font_size_override("font_size", 14)
	tag.add_theme_color_override("font_color", UiKit.INK)
	var tsb := StyleBoxFlat.new()
	tsb.bg_color = GOLD
	tsb.set_corner_radius_all(8)
	tsb.content_margin_left = 6
	tsb.content_margin_right = 6
	tag.add_theme_stylebox_override("normal", tsb)
	tag.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	tag.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	tag.offset_left = -6
	tag.offset_right = -6
	tag.offset_top = 4
	b.add_child(tag)
	return b


func _swatches(list: Array, current: String, kind: String) -> GridContainer:
	var gr := UiKit.grid(8)
	for c: String in list:
		gr.add_child(UiKit.swatch(c, c == current, _emit(kind, c), Vector2(60, 48)))
	return gr
