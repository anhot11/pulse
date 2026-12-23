class_name WardrobePanel
extends PanelContainer
## Armario minimalista a pantalla casi libre: un degradado ahumado que nace de la escena,
## migas «ARMARIO / COMPLETO», pestañas de texto con subrayado, una sola tira horizontal de
## tarjetas cuadradas (borde blanco en la activa y ✓ en la puesta) y un pie de acciones en
## texto. Los cambios se ven en vivo (main encuadra la zona de cada categoría). Sin rasgos
## permanentes: sexo, piel, ojos y modelo base se eligen al nacer en el hospital.

signal event(kind: String, value: Variant)

## Categorías: [id, nombre en las migas, texto de la pestaña].
const TABS := [["full_body", "COMPLETO", "COMPLETO"], ["top", "ARRIBA", "ARRIBA"], ["bottom", "ABAJO", "ABAJO"],
	["underwear", "INTERIOR", "INTERIOR"], ["socks", "MEDIAS", "MEDIAS"], ["footwear", "CALZADO", "CALZADO"],
	["hair", "PEINADO", "PEINADO"], ["accessories", "ACCESORIOS", "ACCES."], ["colors", "COLOR", "COLOR"]]
## Eventos que nunca ofrece el armario (identidad fijada en el hospital).
const LOCKED := ["skin", "eyes", "gender", "base"]
const HEIGHT := 288.0
const CARD := 104.0
const SWATCH := 49.0
const SMOKE := Color(0.03, 0.04, 0.06, 0.86)
const SOFT := Color("9aa1b2")
const WARM := Color("e6b95c")
const ZOOM_STEP := 0.2

const KIND_NAMES := {"full_body": "CONJUNTO", "top": "ARRIBA", "bottom": "ABAJO",
	"underwear": "CONJUNTO", "uw_top": "INT. ARRIBA", "uw_bottom": "INT. ABAJO",
	"socks": "MEDIAS", "footwear": "CALZADO", "accessories": "ACCESORIO"}
const FABRIC_NAMES := {"cotton": "ALGODÓN", "denim": "VAQUERO", "lycra": "LICRA", "satin": "SATÉN",
	"lace": "ENCAJE", "mesh": "TUL", "knit": "PUNTO"}
const HAIR_TONES := ["Natural", "Negro", "Castaño oscuro", "Castaño", "Caramelo", "Rubio", "Platino",
	"Cobrizo", "Gris", "Blanco", "Rosa", "Azul"]
## Tono aproximado de la muestra «natural».
const HAIR_NATURAL := Color("5a3a28")

var _tab := "full_body"
var _st := {}  # estado preparado por main (_wr_state)
var _hair_sub := "hair"  # hair, hair_color o beard
var _uw_sub := "underwear"  # underwear (conjunto), uw_top (arriba), o uw_bottom (abajo)
var _color_id := ""  # prenda cuyo color se edita
var _last := ""  # último accesorio tocado (lleva el borde aunque haya varios puestos)
var _built := ""  # vista construida: si no cambia, solo se sincronizan las tarjetas
var _cards: Array[Card] = []

var _crumb: Label
var _count: Label
var _tab_btns := {}
var _tab_scroll: ScrollContainer
var _title: Label
var _sub: Label
var _links_scroll: ScrollContainer
var _links: HBoxContainer
var _scroll: ScrollContainer
var _strip: HBoxContainer
var _bar: ScrollLine
var _set_btns := {}
var _zoom_l: Label
## Tipos de evento que ofrece la vista actual (lo comprueba el autotest).
var offered := {}


func _ready() -> void:
	add_theme_stylebox_override("panel", _fade_box())
	custom_minimum_size.y = HEIGHT
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 5)
	add_child(col)
	col.add_child(_build_head())
	col.add_child(_build_tabs())
	col.add_child(_build_title())
	_scroll = _h_scroll()
	_scroll.custom_minimum_size.y = CARD
	_strip = HBoxContainer.new()
	_strip.add_theme_constant_override("separation", 8)
	_scroll.add_child(_strip)
	col.add_child(_scroll)
	_bar = ScrollLine.new()
	_bar.target = _scroll
	col.add_child(_bar)
	col.add_child(_build_foot())
	visible = false


## Degradado vertical transparente -> negro ahumado. Sangra hasta los bordes de la pantalla
## (fuera de los márgenes del HUD) y empieza por encima del texto: no se ve ninguna caja.
static func _fade_box() -> StyleBoxTexture:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.1, 0.24, 0.5, 1.0])
	g.colors = PackedColorArray([Color(SMOKE, 0.0), Color(SMOKE, 0.2), Color(SMOKE, 0.6), Color(SMOKE, 0.8), SMOKE])
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.width = 4
	tex.height = 256
	tex.fill_from = Vector2(0, 0)
	tex.fill_to = Vector2(0, 1)
	var sb := StyleBoxTexture.new()
	sb.texture = tex
	sb.expand_margin_left = 40
	sb.expand_margin_right = 40
	sb.expand_margin_top = 96
	sb.expand_margin_bottom = 140
	return sb


# --- Construcción fija ----------------------------------------------------------------

func _build_head() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.add_child(_label("ARMARIO /", 22, SOFT))
	_crumb = _label("", 27, Color.WHITE)
	row.add_child(_crumb)
	row.add_child(_spacer())
	_count = _label("", 21, Color(1, 1, 1, 0.8))
	row.add_child(_count)
	var close := Glyph.new()
	close.shape = "close"
	close.custom_minimum_size = Vector2(48, 40)
	close.tooltip_text = "Cerrar"
	close.set_meta("kind", "close")
	close.pressed.connect(func() -> void: event.emit("close", null))
	row.add_child(close)
	return row


func _build_tabs() -> ScrollContainer:
	_tab_scroll = _h_scroll()
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 20)
	_tab_scroll.add_child(row)
	for t: Array in TABS:
		var id: String = t[0]
		var b := TextTab.make(str(t[2]), 20, 42.0)
		b.pressed.connect(func() -> void: select_tab(id))
		row.add_child(b)
		_tab_btns[id] = b
	return _tab_scroll


func _build_title() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.custom_minimum_size.y = 35  # igual con título que solo con enlaces: el panel no salta
	row.add_theme_constant_override("separation", 10)
	_title = _label("", 25, Color.WHITE)
	row.add_child(_title)
	_sub = _label("", 17, SOFT)
	_sub.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sub.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	row.add_child(_sub)
	# Subvistas (corte, tono y barba) o prendas a las que se les cambia el color.
	_links_scroll = _h_scroll()
	_links = HBoxContainer.new()
	_links.add_theme_constant_override("separation", 18)
	_links_scroll.add_child(_links)
	row.add_child(_links_scroll)
	return row


func _build_foot() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	for sn: String in Wardrobe.SETS:
		var b := TextTab.make(str(Wardrobe.SET_NAMES[sn]).to_upper(), 20, 42.0)
		b.pressed.connect(func() -> void: event.emit("set", sn))
		row.add_child(b)
		_set_btns[sn] = b
	row.add_child(_spacer())
	var zoom := HBoxContainer.new()
	zoom.add_theme_constant_override("separation", 0)
	zoom.add_child(_zoom_btn("minus", -ZOOM_STEP))
	_zoom_l = _label("1.0×", 19, Color(1, 1, 1, 0.85))
	_zoom_l.custom_minimum_size.x = 46
	_zoom_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	zoom.add_child(_zoom_l)
	zoom.add_child(_zoom_btn("plus", ZOOM_STEP))
	row.add_child(zoom)
	row.add_child(_spacer())
	var rnd := TextTab.make("ALEATORIO", 20, 42.0, WARM)
	rnd.tooltip_text = "Conjunto al azar"
	rnd.pressed.connect(func() -> void: event.emit("random", null))
	row.add_child(rnd)
	var out := TextTab.make("SALIR", 20, 42.0, Color.WHITE)
	out.set_meta("kind", "close")
	out.pressed.connect(func() -> void: event.emit("close", null))
	row.add_child(out)
	return row


func _zoom_btn(shape: String, step: float) -> Glyph:
	var b := Glyph.new()
	b.shape = shape
	b.custom_minimum_size = Vector2(42, 42)
	b.tooltip_text = "Acercar" if step > 0.0 else "Alejar"
	b.pressed.connect(func() -> void: event.emit("zoom", step))
	return b


# --- API para el HUD y main -------------------------------------------------------------

func tab() -> String:
	return _tab


func show_state(st: Dictionary) -> void:
	_st = st.duplicate(true)
	_fill()


func select_tab(id: String) -> void:
	_tab = id
	_last = ""
	event.emit("tab", id)
	if not _st.is_empty():
		_fill()


# --- Contenido --------------------------------------------------------------------------

func _fill() -> void:
	for id: String in _tab_btns:
		(_tab_btns[id] as TextTab).set_on(id == _tab)
	for t: Array in TABS:
		if t[0] == _tab:
			_crumb.text = t[1]
	for sn: String in _set_btns:
		(_set_btns[sn] as TextTab).set_on(str(_st.get("set", "daily")) == sn)
	_zoom_l.text = "%.1f×" % float(_st.get("zoom", 1.0))
	var g := str(_st.get("gender", "f"))
	if g != "m" and _hair_sub == "beard":
		_hair_sub = "hair"
	var editable := _editable()
	if _color_id not in editable:
		_color_id = editable[0] if not editable.is_empty() else ""
	var key := "%s|%s" % [_tab, g]
	if _tab == "hair":
		key += "|" + _hair_sub
	elif _tab == "underwear":
		key += "|" + _uw_sub
	elif _tab == "colors":
		key += "|%s|%s" % [_color_id, ",".join(editable)]
	var fresh := key != _built
	if fresh:
		_built = key
		offered = {"set": true, "random": true, "zoom": true, "close": true}
		_cards.clear()
		UiKit.clear(_strip)
		UiKit.clear(_links)
		match _tab:
			"hair":
				_build_hair(g)
			"underwear":
				_build_underwear(g)
			"colors":
				_build_colors(editable)
			_:
				_build_slot(g)
	_sync()
	if fresh:
		_reveal()


## Prendas puestas con color editable (los trajes MakeHuman llevan su textura real).
func _editable() -> Array[String]:
	var out: Array[String] = []
	for id: String in _st.get("worn", []):
		var it := Wardrobe.item(id)
		if not it.is_empty() and str(it.get("kind", "")) != "mh":
			out.append(id)
	return out


func _active_slot() -> String:
	return _uw_sub if _tab == "underwear" else _tab


func _build_slot(g: String, slot_id := "") -> void:
	var slot := slot_id if slot_id != "" else _tab
	var ids: Array[String] = Wardrobe.for_slot(slot, g)
	if slot == "full_body":
		# Los trajes MakeHuman reales van primero.
		var mh: Array[String] = []
		var rest: Array[String] = []
		for id: String in ids:
			(mh if str(Wardrobe.item(id)["kind"]) == "mh" else rest).append(id)
		ids = mh + rest
	if slot != "underwear":
		_add_card("none", "Nada", "clear_slot", slot)
	if ids.is_empty():
		var empty := _label("Sin prendas en esta sección.", 19, SOFT)
		empty.custom_minimum_size = Vector2(360, CARD)
		_strip.add_child(empty)
		return
	for id: String in ids:
		var it := Wardrobe.item(id)
		var c := _add_card("mh" if str(it["kind"]) == "mh" and slot == "full_body" else "item", _name_of(id), "equip", id)
		c.shapes = Card.shapes_for(it)
		c.real = str(it["kind"]) == "mh"


func _build_underwear(g: String) -> void:
	var views := [["underwear", "CONJUNTO"], ["uw_top", "ARRIBA"], ["uw_bottom", "ABAJO"]]
	for v: Array in views:
		var id: String = v[0]
		_link(str(v[1]), id == _uw_sub, func() -> void:
			_uw_sub = id
			_fill())
	_build_slot(g, _uw_sub)


func _build_hair(g: String) -> void:
	var views := [["hair", "CORTE"], ["hair_color", "TONO"]]
	if g == "m":
		views.append(["beard", "BARBA"])
	for v: Array in views:
		var id: String = v[0]
		_link(str(v[1]), id == _hair_sub, func() -> void:
			_hair_sub = id
			_fill())
	match _hair_sub:
		"hair":
			for h: String in Wardrobe.HAIR[g]:
				_add_card("hair", str(Wardrobe.HAIR_NAMES.get(h, h)), "hair", h)
		"hair_color":
			for i in Wardrobe.HAIR_COLORS.size():
				var hex: String = Wardrobe.HAIR_COLORS[i]
				var c := _add_card("tone", str(HAIR_TONES[i]) if i < HAIR_TONES.size() else hex, "hair_color", hex)
				c.col_a = HAIR_NATURAL if hex == "natural" else Color(hex)
		"beard":
			for i in Wardrobe.BEARDS.size():
				_add_card("beard", str(Wardrobe.BEARDS[i]), "beard", i)


## Dos filas de muestras cuadradas: color principal y color de detalle de la prenda.
func _build_colors(editable: Array[String]) -> void:
	if editable.is_empty():
		var empty := _label("Los trajes MakeHuman llevan su tejido real: ponte otra prenda para teñirla.", 19, SOFT)
		empty.custom_minimum_size = Vector2(640, CARD)
		empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_strip.add_child(empty)
		return
	for id: String in editable:
		_link(_name_of(id).to_upper(), id == _color_id, func() -> void:
			_color_id = id
			_fill())
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", int(CARD - SWATCH * 2.0))
	_strip.add_child(rows)
	for part: String in ["color_a:", "color_b:"]:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		rows.add_child(row)
		# Primero el color de fábrica, si no está en la paleta: siempre se puede volver a él.
		var tones: Array = Wardrobe.PALETTE.duplicate()
		var made: Array = Wardrobe.item(_color_id).get("colors", [])
		var own := str(made[mini(0 if part == "color_a:" else 1, made.size() - 1)]) if not made.is_empty() else ""
		if own != "" and own not in tones:
			tones.push_front(own)
		for hex: String in tones:
			var c := _add_card("swatch", "", part + _color_id, hex, row)
			c.col_a = Color(hex)


func _add_card(mode: String, text: String, kind: String, value: Variant, parent: Node = null) -> Card:
	offered[kind] = true
	var c := Card.new()
	c.mode = mode
	c.caption = text
	c.kind = kind
	c.value = value
	var side := SWATCH if mode == "swatch" else CARD
	c.custom_minimum_size = Vector2(side, side)
	c.pressed.connect(func() -> void:
		if kind == "equip" and _tab == "accessories":
			_last = str(value)
		elif kind == "clear_slot":
			_last = ""
		event.emit(kind, value))
	(parent if parent != null else _strip).add_child(c)
	_cards.append(c)
	return c


func _link(text: String, on: bool, cb: Callable) -> void:
	var b := TextTab.make(text, 19, 32.0)
	b.set_on(on)
	b.pressed.connect(cb)
	_links.add_child(b)


## Lleva el estado a las tarjetas ya construidas (sin reconstruir ni perder el desplazamiento).
func _sync() -> void:
	var style: Dictionary = _st.get("style", {})
	var worn: Array = _st.get("worn_slot", {}).get(_active_slot(), [])
	var cols: Dictionary = _st.get("colors", {})
	var tone := str(style.get("hair_color", "natural"))
	var focus := ""
	if _tab not in ["hair", "colors"] and not worn.is_empty():
		focus = _last if _last in worn else str(worn[0])
	var edit: Array = cols.get(_color_id, Wardrobe.item(_color_id).get("colors", ["ffffff", "ffffff"]))
	for c: Card in _cards:
		match c.kind:
			"clear_slot":
				c.worn = worn.is_empty()
				c.active = c.worn
			"equip":
				var id := str(c.value)
				c.worn = id in worn
				c.active = id == focus
				var pair: Array = cols.get(id, Wardrobe.item(id)["colors"])
				c.col_a = Color(str(pair[0]))
				c.col_b = Color(str(pair[1] if pair.size() > 1 else pair[0]))
			"hair", "hair_color", "beard":
				c.worn = str(c.value) == str(style.get(c.kind, "natural" if c.kind == "hair_color" else "0"))
				c.active = c.worn
				if c.kind != "hair_color":
					c.col_a = HAIR_NATURAL if tone == "natural" else Color(tone)
			_:
				var i := 0 if c.kind.begins_with("color_a:") else 1
				c.worn = str(edit[mini(i, edit.size() - 1)]) == str(c.value)
				c.active = c.worn
		c.queue_redraw()
	_sync_title(focus)


func _sync_title(focus: String) -> void:
	var title := ""
	var sub := ""
	var n := 0
	var k := 0
	if _tab == "colors":
		var editable := _editable()
		n = editable.size()
		k = editable.find(_color_id) + 1
		title = "" if n > 0 else "SIN TINTE"
	else:
		for c: Card in _cards:
			if c.kind != "clear_slot":
				n += 1
				if c.active:
					k = n
			if c.active:
				title = c.caption.to_upper()
	if _tab == "hair":
		sub = {"hair": "", "hair_color": "TONO DE PELO", "beard": "VELLO FACIAL"}[_hair_sub]
	elif _tab == "underwear" and focus == "":
		sub = "SIN PRENDA" if _uw_sub == "underwear" else ("SOLO ARRIBA" if _uw_sub == "uw_top" else "SOLO ABAJO")
	elif _tab != "colors":
		sub = _describe(focus) if focus != "" else "SIN PRENDA"
	_title.text = title
	_sub.text = sub
	_title.visible = title != ""
	_sub.visible = title != ""
	_links_scroll.visible = _links.get_child_count() > 0
	# Con el color, los nombres de las prendas ocupan toda la fila; en el pelo van a la derecha.
	_links_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL if _tab == "colors" else Control.SIZE_SHRINK_END
	_links_scroll.custom_minimum_size.x = 0.0 if _tab == "colors" else _links.get_combined_minimum_size().x
	_count.text = "%d / %d" % [k, n]


static func _name_of(id: String) -> String:
	return str(Wardrobe.item(id).get("name", id)).replace(" MH", "")


## «SATÉN · CONJUNTO», «MAKEHUMAN · REAL»…
static func _describe(id: String) -> String:
	var it := Wardrobe.item(id)
	if str(it.get("kind", "")) == "mh":
		return "MAKEHUMAN · REAL"
	var slot := str(KIND_NAMES.get(str(it.get("slot", "")), ""))
	var parts: Array = it.get("parts", [])
	if parts.is_empty():
		return slot
	var part: Dictionary = parts[0]
	var fabric: Variant = Wardrobe.FABRIC.find_key(int(part.get("fabric", 0)))
	return "%s · %s" % [str(FABRIC_NAMES.get(fabric, "TEJIDO")), slot]


## Tras construir una vista, deja a la vista la pestaña y la tarjeta activas.
func _reveal() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	if not is_inside_tree() or not visible:
		return
	_center_on(_tab_scroll, _tab_btns[_tab] as Control)
	var at: Control = null
	for c: Card in _cards:
		if c.active and at == null:
			at = c
	if at != null:
		_center_on(_scroll, at)
	else:
		_scroll.scroll_horizontal = 0
	_bar.queue_redraw()


static func _center_on(sc: ScrollContainer, c: Control) -> void:
	var x := c.global_position.x - (sc.get_child(0) as Control).global_position.x
	sc.scroll_horizontal = int(x + c.size.x * 0.5 - sc.size.x * 0.5)


# --- Piezas -------------------------------------------------------------------------------

static func _label(text: String, size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	# Sombra suave: se lee aunque el degradado aún sea ligero.
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.55))
	l.add_theme_constant_override("shadow_offset_x", 0)
	l.add_theme_constant_override("shadow_offset_y", 1)
	l.add_theme_constant_override("shadow_outline_size", 4)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.size_flags_vertical = Control.SIZE_FILL
	return l


static func _spacer() -> Control:
	var c := Control.new()
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


static func _h_scroll() -> ScrollContainer:
	var s := ScrollContainer.new()
	s.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	s.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	s.scroll_deadzone = 12
	return s


## Quita la caja por defecto de un botón (ni normal ni pulsado): solo queda su dibujo o texto.
## (Usar una función en vez de una clase intermedia `class Bare extends Button` evita un
## leak de refcount en Godot 4.7 al heredar una subclase interna de otra subclase interna.)
static func _setup_bare(b: Button) -> void:
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_filter = Control.MOUSE_FILTER_PASS  # deja pasar el arrastre a la tira
	var none := StyleBoxEmpty.new()
	for st: String in ["normal", "hover", "pressed", "focus", "disabled", "hover_pressed"]:
		b.add_theme_stylebox_override(st, none)
	b.button_down.connect(b.queue_redraw)
	b.button_up.connect(b.queue_redraw)


## Texto en mayúsculas; activo = blanco puro con un subrayado blanco de 2 px.
class TextTab extends Button:
	var on := false
	var tint := Color(1, 1, 1, 0.62)

	func _init() -> void:
		WardrobePanel._setup_bare(self)

	static func make(label: String, font_px: int, height: float, color := Color(1, 1, 1, 0.62)) -> TextTab:
		var b := TextTab.new()
		b.text = label
		b.tint = color
		b.custom_minimum_size.y = height
		b.add_theme_font_size_override("font_size", font_px)
		b.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.3))
		b.add_theme_constant_override("outline_size", 4)
		b.set_on(false)
		return b

	func set_on(v: bool) -> void:
		on = v
		var c := Color.WHITE if on else tint
		for k: String in ["font_color", "font_hover_color", "font_focus_color"]:
			add_theme_color_override(k, c)
		for k: String in ["font_pressed_color", "font_hover_pressed_color"]:
			add_theme_color_override(k, c.darkened(0.2))
		queue_redraw()

	func _draw() -> void:
		if on:
			draw_rect(Rect2(0, size.y - 4.0, size.x, 2.0), Color.WHITE)


## Icono de trazo fino: ✕, − y +.
class Glyph extends Button:
	var shape := "close"

	func _init() -> void:
		WardrobePanel._setup_bare(self)

	func _draw() -> void:
		var c := size * 0.5
		var col := Color(1, 1, 1, 0.6 if is_pressed() else 0.92)
		if shape == "close":
			var r := 8.0
			draw_line(c + Vector2(-r, -r), c + Vector2(r, r), col, 2.5, true)
			draw_line(c + Vector2(-r, r), c + Vector2(r, -r), col, 2.5, true)
			return
		draw_line(c + Vector2(-8, 0), c + Vector2(8, 0), col, 2.5, true)
		if shape == "plus":
			draw_line(c + Vector2(0, -8), c + Vector2(0, 8), col, 2.5, true)


## Línea fina bajo la tira: separador y posición del desplazamiento a la vez.
class ScrollLine extends Control:
	var target: ScrollContainer

	func _ready() -> void:
		custom_minimum_size.y = 4
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		var sb := target.get_h_scroll_bar()
		sb.value_changed.connect(func(_v: float) -> void: queue_redraw())
		sb.changed.connect(queue_redraw)

	func _draw() -> void:
		var y := size.y * 0.5
		draw_line(Vector2(0, y), Vector2(size.x, y), Color(1, 1, 1, 0.16), 1.0)
		var sb := target.get_h_scroll_bar()
		if sb.max_value > sb.page + 1.0:
			var k := size.x / sb.max_value
			draw_rect(Rect2(sb.value * k, y - 1.5, sb.page * k, 3.0), Color(1, 1, 1, 0.5))


## Tarjeta cuadrada: muestra de la prenda (silueta con sus dos colores reales), nombre
## corto, borde blanco si está activa y ✓ si está puesta.
class Card extends Button:
	const PAD := 3.0
	const CAPTION_H := 25.0

	func _init() -> void:
		WardrobePanel._setup_bare(self)

	var mode := "item"  # item, mh, none, hair, tone, beard, swatch
	var caption := ""
	var kind := ""
	var value: Variant
	var col_a := Color.WHITE
	var col_b := Color.WHITE
	var shapes: Array[PackedVector2Array] = []  # siluetas en 0..1
	var real := false  # prenda MakeHuman con textura real
	var active := false
	var worn := false

	func _draw() -> void:
		var full := Rect2(Vector2.ZERO, size)
		if mode == "swatch":
			draw_rect(full, col_a)
			draw_rect(full.grow(-0.5), Color(1, 1, 1, 0.16), false, 1.0)
		else:
			draw_rect(full, Color(0.5, 0.54, 0.62, 0.34 if active else 0.24))
			draw_rect(Rect2(0, size.y - CAPTION_H, size.x, CAPTION_H), Color(0.03, 0.04, 0.06, 0.42))
			var art := Rect2(size.x * 0.5 - 34.0, 6.0, 68.0, size.y - CAPTION_H - 12.0)
			match mode:
				"none":
					_draw_none(art)
				"mh":
					_draw_mh(art)
				"hair":
					_draw_hair(art, str(value))
				"beard":
					_draw_beard(art, int(value))
				"tone":
					_dot(art.get_center(), 28.0, col_a)
					draw_arc(art.get_center(), 28.0, 0.0, TAU, 40, Color(1, 1, 1, 0.35), 1.5, true)
				_:
					_draw_item(art)
			_draw_caption()
		if is_pressed():
			draw_rect(full, Color(1, 1, 1, 0.12))
		if active:
			draw_rect(full.grow(-1.0), Color.WHITE, false, 2.0)
			if mode == "swatch":
				draw_rect(full.grow(-2.5), Color(0.03, 0.04, 0.06, 0.7), false, 1.0)  # se ve también en los claros
		if worn:
			_draw_check()

	func _dot(c: Vector2, r: float, col: Color) -> void:
		draw_circle(c, r, col, true, -1.0, true)

	func _draw_check() -> void:
		var r := 8.5 if mode == "swatch" else 11.0
		var c := size - Vector2(r + 5.0, r + 5.0)
		if mode != "swatch":
			c.y -= CAPTION_H  # encima del nombre, sin taparlo
		_dot(c, r + 1.5, Color(0, 0, 0, 0.25))
		_dot(c, r, Color.WHITE)
		var k := r / 11.0
		draw_polyline(PackedVector2Array([c + Vector2(-5, 0.5) * k, c + Vector2(-1.5, 4) * k, c + Vector2(5, -4) * k]),
			Color("14171d"), 2.4 * k, true)

	func _draw_caption() -> void:
		var font := get_theme_font("font")
		var w := size.x - PAD * 2.0
		var px := 15
		while px > 12 and font.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > w:
			px -= 1
		var line := TextLine.new()
		line.add_string(caption, font, px)
		line.width = w
		line.alignment = HORIZONTAL_ALIGNMENT_CENTER
		line.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		line.draw(get_canvas_item(), Vector2(PAD, size.y - CAPTION_H * 0.5 - line.get_size().y * 0.5),
			Color.WHITE if active else Color(1, 1, 1, 0.82))

	func _draw_none(art: Rect2) -> void:
		var c := art.get_center()
		var col := Color(1, 1, 1, 0.75)
		draw_arc(c, 19.0, 0.0, TAU, 40, col, 2.5, true)
		draw_line(c + Vector2(-13.4, 13.4), c + Vector2(13.4, -13.4), col, 2.5, true)

	## Silueta rellena con el color principal y una franja diagonal del de detalle.
	func _draw_item(art: Rect2) -> void:
		var a := WARM if real else col_a
		var b := Color("8a5f1f") if real else col_b
		var s := minf(art.size.x, art.size.y)
		var o := art.get_center() - Vector2(s, s) * 0.5
		var band := PackedVector2Array([Vector2(0.62, -0.1), Vector2(0.86, -0.1), Vector2(0.3, 1.1), Vector2(0.06, 1.1)])
		for sh: PackedVector2Array in shapes:
			draw_colored_polygon(_fit(sh, o, s), a)
			for piece: PackedVector2Array in Geometry2D.intersect_polygons(sh, band):
				if piece.size() >= 3 and not Geometry2D.triangulate_polygon(piece).is_empty():
					draw_colored_polygon(_fit(piece, o, s), b)
			# Filo claro: las prendas negras también se recortan sobre el ahumado.
			var edge := _fit(sh, o, s)
			edge.append(edge[0])
			draw_polyline(edge, Color(1, 1, 1, 0.5), 1.4, true)

	static func _fit(pts: PackedVector2Array, o: Vector2, s: float) -> PackedVector2Array:
		var out := PackedVector2Array()
		for p: Vector2 in pts:
			out.append(o + p * s)
		return out

	## Monograma dorado de los trajes MakeHuman (textura real, sin tinte).
	func _draw_mh(art: Rect2) -> void:
		var c := art.get_center()
		var r := Rect2(c - Vector2(31, 23), Vector2(62, 46))
		draw_rect(r, Color(WARM, 0.16))
		draw_rect(r, WARM, false, 1.5)
		var font := get_theme_font("font")
		var w := font.get_string_size("MH", HORIZONTAL_ALIGNMENT_LEFT, -1, 28).x
		draw_string(font, Vector2(c.x - w * 0.5, c.y + 10.0), "MH", HORIZONTAL_ALIGNMENT_LEFT, -1, 28, WARM)

	## Busto gris con la forma aproximada de cada peinado en el tono actual.
	func _draw_hair(art: Rect2, id: String) -> void:
		var c := art.get_center() + Vector2(0, 0)
		var skin := Color("b9bec9")
		var h := c + Vector2(0, -3)
		var length := 0.0
		match id:
			"long01":
				length = 40.0
			"bob01", "bob02":
				length = 23.0
			"braid01":
				length = 14.0
		if id == "afro01":
			_dot(h + Vector2(0, -6), 27.0, col_a)
		if id == "ponytail01":
			draw_line(h + Vector2(12, -14), h + Vector2(24, 2), col_a, 9.0, true)
			draw_line(h + Vector2(24, 2), h + Vector2(21, 24), col_a, 8.0, true)
		if length > 0.0:
			var flare := 4.0 if id == "bob02" else 1.0
			draw_colored_polygon(PackedVector2Array([h + Vector2(-19, -8), h + Vector2(19, -8),
				h + Vector2(19 + flare, length - 6), h + Vector2(-19 - flare, length - 6)]), col_a)
		# Hombros, cuello y cabeza.
		draw_colored_polygon(PackedVector2Array([c + Vector2(-26, 33), c + Vector2(-20, 24), c + Vector2(-6, 19),
			c + Vector2(6, 19), c + Vector2(20, 24), c + Vector2(26, 33)]), skin.darkened(0.12))
		draw_rect(Rect2(h + Vector2(-5, 8), Vector2(10, 16)), skin.darkened(0.2))
		_dot(h + Vector2(0, -4), 15.0, skin)
		_dot(h + Vector2(0, 3), 12.0, skin)
		# Casquete y flequillo.
		var cap := PackedVector2Array()
		for i in 17:
			var a := PI + PI * float(i) / 16.0
			cap.append(h + Vector2(cos(a) * 18.0, sin(a) * 18.0 - 5.0))
		var side := {"short03": 7.0, "short04": 9.0, "short02": 1.0}
		var dip := float(side.get(id, 3.0))
		cap.append(h + Vector2(14, -5))
		cap.append(h + Vector2(8, -11 - dip * 0.3))
		cap.append(h + Vector2(-6, -11 + dip * 0.5))
		cap.append(h + Vector2(-14, -5 + dip * 0.5))
		draw_colored_polygon(cap, col_a)
		if id == "short02":
			for i in 4:
				var x := -12.0 + float(i) * 8.0
				draw_line(h + Vector2(x, -19), h + Vector2(x + 4.0, -26), col_a, 5.0, true)
		if id == "braid01":
			for i in 5:
				_dot(h + Vector2(19, 4 + float(i) * 7.0), 5.5 - float(i) * 0.6, col_a.lightened(0.08 * float(i % 2)))

	func _draw_beard(art: Rect2, level: int) -> void:
		var h := art.get_center() + Vector2(0, -2)
		var skin := Color("b9bec9")
		_dot(h + Vector2(0, -5), 22.0, skin)
		_dot(h + Vector2(0, 7), 18.0, skin)
		if level > 0:
			var jaw := PackedVector2Array()
			var drop := 19.0 if level == 1 else 25.0
			for i in 17:
				var a := PI * float(i) / 16.0
				jaw.append(h + Vector2(cos(a) * 20.0, 4.0 + sin(a) * drop))
			for i in 9:
				var a := PI - PI * float(i) / 8.0
				jaw.append(h + Vector2(cos(a) * 14.0, 4.0 + sin(a) * (6.0 if level == 1 else 2.0)))
			draw_colored_polygon(jaw, Color(col_a, 0.65 if level == 1 else 1.0))
		draw_line(h + Vector2(-5, 10), h + Vector2(5, 10), Color("6d5550"), 2.0, true)

	# Siluetas (0..1) -----------------------------------------------------------------------

	## Silueta de una prenda según su slot e id (las prendas nuevas caen en la de su slot).
	static func shapes_for(it: Dictionary) -> Array[PackedVector2Array]:
		var id := str(it.get("id", ""))
		match str(it.get("slot", "")):
			"top":
				if _any(id, ["tank", "sporttop"]):
					return [_tank(0.72 if "sport" in id else 0.92)]
				if _any(id, ["hoodie", "shirt", "tulle"]):
					return [_tee(0.86)]
				return [_tee(0.46)]
			"bottom":
				if "skirt" in id:
					return [_poly([0.33, 0.12, 0.67, 0.12, 0.88, 0.86, 0.12, 0.86])]
				if "bermuda" in id:
					return [_pants(0.76, 0.0)]
				if "shorts" in id:
					return [_pants(0.62, 0.0)]
				return [_pants(0.98, 0.04 if _any(id, ["legging", "tights"]) else 0.0)]
			"underwear":
				if id.begins_with("m_"):
					if "brief" in id:
						return [_briefs(0.3, 0.76)]
					return [_pants(0.62, 0.0)]
				return [_bra(0.08), _briefs(0.56, 0.92)]
			"uw_top":
				if "undershirt" in id:
					return [_tank(0.92)]
				if _any(id, ["sport", "racer"]):
					return [_tank(0.68)]
				if _any(id, ["orange", "asym"]):
					return [_poly([0.22, 0.24, 0.62, 0.2, 0.68, 0.04, 0.74, 0.04, 0.74, 0.24, 0.8, 0.44, 0.76, 0.56, 0.24, 0.56, 0.2, 0.42])]
				if "black_lace" in id:
					return [_bra(0.14), _poly([0.26, 0.42, 0.74, 0.42, 0.76, 0.76, 0.24, 0.76])]
				return [_bra(0.26)]
			"uw_bottom":
				if _any(id, ["boxer", "short", "navy_satin"]):
					return [_pants(0.66, 0.0)]
				return [_briefs(0.24, 0.78)]
			"socks":
				var top := 0.28
				if "knee" in id:
					top = 0.12
				elif "tights" in id:
					return [_pants(0.98, 0.07)]
				return [_sock(0.06, top), _sock(0.5, top)]
			"footwear":
				return [_shoe()]
			"accessories":
				if "glasses" in id:
					return [_ring(0.25, 0.5, 0.19, 0.17), _ring(0.75, 0.5, 0.19, 0.17), _poly([0.42, 0.45, 0.58, 0.45, 0.58, 0.5, 0.42, 0.5])]
				if "beanie" in id:
					return [_dome(), _poly([0.12, 0.62, 0.88, 0.62, 0.88, 0.8, 0.12, 0.8])]
				return [_necklace(), _ring(0.5, 0.82, 0.09, 0.09)]
		if _any(id, ["bikini", "sunset"]):
			return [_bra(0.1), _briefs(0.58, 0.92)]
		if "trunks" in id:
			return [_pants(0.62, 0.0)]
		if "brief" in id:
			return [_briefs(0.3, 0.76)]
		if "swim" in id:
			return [_poly([0.3, 0.05, 0.37, 0.05, 0.42, 0.26, 0.58, 0.26, 0.63, 0.05, 0.7, 0.05, 0.73, 0.34, 0.68, 0.52,
				0.76, 0.72, 0.56, 0.95, 0.44, 0.95, 0.24, 0.72, 0.32, 0.52, 0.27, 0.34])]
		if _any(id, ["dress", "gown"]):
			return [_poly([0.32, 0.04, 0.38, 0.04, 0.43, 0.18, 0.57, 0.18, 0.62, 0.04, 0.68, 0.04, 0.7, 0.28, 0.64, 0.46,
				0.86, 0.94, 0.14, 0.94, 0.36, 0.46, 0.3, 0.28])]
		# Conjuntos de dos piezas (pijama, traje, jogger…).
		var upper := _tee(0.86) if _any(id, ["pajama", "blazer"]) else (_tank(0.72) if id.begins_with("f_") else _tee(0.46))
		var out: Array[PackedVector2Array] = [_scaled(upper, 0.5, 0.0), _scaled(_pants(0.62 if "athletic" in id else 0.98, 0.0), 0.5, 0.5)]
		return out

	static func _any(id: String, keys: Array) -> bool:
		for k: String in keys:
			if k in id:
				return true
		return false

	static func _poly(v: Array) -> PackedVector2Array:
		var out := PackedVector2Array()
		for i in range(0, v.size(), 2):
			out.append(Vector2(float(v[i]), float(v[i + 1])))
		return out

	## Encoge una silueta a media altura (conjuntos de dos piezas).
	static func _scaled(p: PackedVector2Array, k: float, y: float) -> PackedVector2Array:
		var out := PackedVector2Array()
		for v: Vector2 in p:
			out.append(Vector2(0.5 + (v.x - 0.5) * 0.66, y + v.y * k))
		return out

	## Camiseta con manga hasta la altura `cuff` (0..1).
	static func _tee(cuff: float) -> PackedVector2Array:
		var spread := lerpf(0.06, 0.02, cuff)
		return _poly([0.36, 0.06, 0.43, 0.13, 0.57, 0.13, 0.64, 0.06, 0.8, 0.13, 1.0 - spread, cuff - 0.05, 0.84, cuff,
			0.73, 0.32, 0.73, 0.94, 0.27, 0.94, 0.27, 0.32, 0.16, cuff, spread, cuff - 0.05, 0.2, 0.13])

	static func _tank(hem: float) -> PackedVector2Array:
		return _poly([0.31, 0.06, 0.4, 0.06, 0.43, 0.24, 0.57, 0.24, 0.6, 0.06, 0.69, 0.06, 0.7, 0.28, 0.77, 0.4,
			0.75, hem, 0.25, hem, 0.23, 0.4, 0.3, 0.28])

	static func _pants(hem: float, slim: float) -> PackedVector2Array:
		return _poly([0.28, 0.04, 0.72, 0.04, 0.8 - slim, hem, 0.57 + slim * 0.4, hem, 0.5, 0.34, 0.43 - slim * 0.4, hem, 0.2 + slim, hem])

	static func _bra(y: float) -> PackedVector2Array:
		return _poly([0.26, y, 0.31, y, 0.4, y + 0.16, 0.5, y + 0.23, 0.6, y + 0.16, 0.69, y, 0.74, y, 0.8, y + 0.26,
			0.74, y + 0.36, 0.26, y + 0.36, 0.2, y + 0.26])

	static func _briefs(y0: float, y1: float) -> PackedVector2Array:
		var m := lerpf(y0, y1, 0.42)
		return _poly([0.18, y0, 0.82, y0, 0.84, m, 0.6, y1, 0.4, y1, 0.16, m])

	static func _sock(x: float, top: float) -> PackedVector2Array:
		return _poly([x + 0.16, top, x + 0.36, top, x + 0.36, 0.74, x + 0.3, 0.92, x + 0.02, 0.92, x, 0.8, x + 0.16, 0.68])

	static func _shoe() -> PackedVector2Array:
		return _poly([0.06, 0.34, 0.3, 0.3, 0.38, 0.42, 0.62, 0.54, 0.88, 0.58, 0.96, 0.68, 0.96, 0.78, 0.05, 0.78])

	static func _ring(cx: float, cy: float, rx: float, ry: float) -> PackedVector2Array:
		var out := PackedVector2Array()
		for i in 20:
			var a := TAU * float(i) / 20.0
			out.append(Vector2(cx + cos(a) * rx, cy + sin(a) * ry))
		return out

	static func _dome() -> PackedVector2Array:
		var out := PackedVector2Array()
		for i in 13:
			var a := PI + PI * float(i) / 12.0
			out.append(Vector2(0.5 + cos(a) * 0.33, 0.62 + sin(a) * 0.5))
		return out

	static func _necklace() -> PackedVector2Array:
		var out := PackedVector2Array()
		for i in 15:
			var a := PI - PI * float(i) / 14.0
			out.append(Vector2(0.5 + cos(a) * 0.36, 0.2 + sin(a) * 0.56))
		for i in 15:
			var a := PI * float(i) / 14.0
			out.append(Vector2(0.5 + cos(a) * 0.3, 0.2 + sin(a) * 0.48))
		return out
