class_name TorBrowser
extends VBoxContainer
## Navegador TOR de la PC: webs raras de la «darkweb» (todo ficción y humor). La primera vez
## activa VPN y protecciones (~5 s) y cada web tarda varios segundos en cargar.

signal popup(kind: String)
## La web «No eres idiota» se adueña del escritorio y apaga la PC.
signal hijack

const START_TIME := 5.0
const LOAD_MIN := 2.6
const LOAD_MAX := 4.4
const INK := Color("c8d0d8")
const GREEN := Color("4ade80")
const RED := Color("ef4444")
const PANEL := Color("0b0d10")

const START_STEPS := ["Activando VPN…", "Saltando por Islandia, Panamá y la casa de tu tía…",
	"Cifrando capa 1, capa 2 y capa cebolla…", "Tapando la webcam con cinta…", "Conexión segura. Más o menos."]

## name: nombre en la lista; hash: dirección sin sentido; kind: plantilla de la página.
const SITES: Array[Dictionary] = [
	{"id": "index", "name": "Directorio de la Cebolla", "hash": "q7zk3vxw9rmt2bfh8ypd5ncj", "icon": "web", "kind": "page", "popups": [],
		"title": "EL DIRECTORIO", "text": "37 enlaces. 31 rotos. 4 son la misma persona.\n\nREGLA 1: no des tu nombre.\nREGLA 2: no preguntes por la regla 3."},
	{"id": "market", "name": "Mercado Medianoche", "hash": "x4mmnoch3tqz8vd2lwk9sgpa", "icon": "skull", "kind": "seized", "agency": "FBI", "popups": [],
		"title": "ESTE SITIO HA SIDO INCAUTADO", "text": "Operación «Croqueta Fría». Vendían croquetas sin factura y promesas de gimnasio ya caducadas."},
	{"id": "bank", "name": "Billetes Casi Reales", "hash": "b1ll3t3rrvq6kxn0zyw7hfcd", "icon": "spy", "kind": "seized", "agency": "FBI", "popups": [],
		"title": "ESTE SITIO HA SIDO INCAUTADO", "text": "Los billetes llevaban la cara de un gato. El gato colabora con la investigación."},
	{"id": "tickets", "name": "Boletos Truchos 305", "hash": "m1am1tk9wqv5zrj4xpl8nbgs", "icon": "padlock", "kind": "seized", "agency": "FLORIDA", "popups": [],
		"title": "DOMINIO CONFISCADO", "text": "Vendían entradas para ver un caimán en un estacionamiento. El caimán no cobraba su parte."},
	{"id": "camera", "name": "Cámara 7", "hash": "c4m7eeyq2zdx6wrk9hvt3lnp", "icon": "dark", "kind": "camera", "popups": ["virus"],
		"title": "CÁMARA 7 · EN VIVO", "text": "Se ve una sala. Un sofá color coral. Una planta.\nAlguien está sentado frente a una PC, de espaldas."},
	{"id": "numbers", "name": "Radio de Números", "hash": "uvb76n0s3qkzw8xr5tjm2ydf", "icon": "radio", "kind": "numbers", "popups": [],
		"title": "4625 kHz", "text": "Lleva emitiendo desde 1982. Nadie sabe quién lee los números. A veces tose."},
	{"id": "ducks", "name": "Patos Anónimos", "hash": "cu4ckk7vzxq9mwn3rlp6thby", "icon": "duck", "kind": "page", "popups": ["visitor"],
		"title": "PATOS ANÓNIMOS", "text": "Somos legión. Somos plumas.\nEl estanque recuerda quién trajo pan y quién solo miró.\n\nPróxima reunión: donde siempre. Trae pan integral."},
	{"id": "laura", "name": "Citas Cerca De Ti", "hash": "l4ur44kmxz8qvw2ntrj7dkhs", "icon": "web", "kind": "page", "popups": ["laura", "laura2", "laura3"],
		"title": "¡SOLTERAS A 4 KM!", "text": "Cargando a Laura…\nLaura está a 4 km de tu casa.\nLaura está a 3 km de tu casa.\nLaura solo quiere venderte un seguro de hogar."},
	{"id": "idiot", "name": "No Eres Idiota", "hash": "h4h4h4zq0xw6vnt9rkm1pljd", "icon": "ghost", "kind": "idiot", "popups": [],
		"title": "¿ESTÁS SEGURO?", "text": "Esta página es totalmente normal.\nNo pasa nada si pulsas el botón."},
	{"id": "ufo", "name": "Foro OVNI Hialeah", "hash": "0vn1h14l3ahq5zxw8krt7mvc", "icon": "ufo", "kind": "page", "popups": ["visitor"],
		"title": "FORO OVNI HIALEAH", "text": "ElPrimoDeYoel: aterrizó en mi patio y me pidió la clave del wifi.\nmod_317: ¿se la diste?\nElPrimoDeYoel: me puso 5 estrellas."},
	{"id": "last", "name": "El Último Usuario", "hash": "zzzzzz1ultm0qxkv7wrn4bpt", "icon": "plague", "kind": "last", "popups": [],
		"title": "HOLA, %s", "text": "Usuarios conectados: 2.\n\nTú.\n\nY el que está leyendo esto contigo."},
]

var user_name := "tú"
var ready_once := false
var has_list := false
var _site := ""
var _run := 0
var _rng := RandomNumberGenerator.new()


static func site(id: String) -> Dictionary:
	for s: Dictionary in SITES:
		if str(s["id"]) == id:
			return s
	return {}


static func url(s: Dictionary) -> String:
	return "http://%s.onion" % str(s["hash"])


static func icon(id: String) -> Texture2D:
	if id == "dark":
		return load("res://assets/ui/icons/darkweb.png")
	return Catalog.icon("dw_" + id)


func _ready() -> void:
	_rng.randomize()
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 10)


## Abre una web (o la portada con id vacío). Primero, las protecciones si aún no están activas.
func go(id: String, instant := false) -> void:
	_run += 1
	var run := _run
	_site = id
	if not ready_once and not instant:
		var bar := _loader("Iniciando TOR")
		var lbl: Label = bar[1]
		var t := 0.0
		while t < START_TIME:
			await get_tree().process_frame
			if run != _run or not is_inside_tree():
				return
			t += minf(get_process_delta_time(), 0.1)
			(bar[0] as ProgressBar).value = t / START_TIME
			lbl.text = START_STEPS[mini(int(t / START_TIME * START_STEPS.size()), START_STEPS.size() - 1)]
	ready_once = true
	if id == "":
		_home()
		return
	var s := site(id)
	if s.is_empty():
		_home()
		return
	if not instant:
		var bar2 := _loader(str(s["name"]))
		(bar2[1] as Label).text = "Buscando el nodo… paciencia, aquí todo va lento."
		var total := _rng.randf_range(LOAD_MIN, LOAD_MAX)
		var t2 := 0.0
		while t2 < total:
			await get_tree().process_frame
			if run != _run or not is_inside_tree():
				return
			t2 += minf(get_process_delta_time(), 0.1)
			# Avanza a tirones y se atasca, como una conexión mala.
			(bar2[0] as ProgressBar).value = clampf(floorf(t2 / total * 7.0) / 7.0 + 0.04, 0.0, 1.0)
	_render(s)
	for kind: String in s["popups"]:
		await get_tree().create_timer(0.1 if instant else 1.3).timeout
		if run != _run or not is_inside_tree():
			return
		popup.emit(kind)


## Corta la carga y lo que tenga en marcha la web abierta.
func stop() -> void:
	_run += 1


func _home() -> void:
	UiKit.clear(self)
	_bar("about:tor")
	var ic := _pic(load("res://assets/ui/xp_icons/tor.png"), 110.0)
	add_child(ic)
	add_child(_label("Conectado a la red TOR", 24, Color.WHITE))
	if has_list:
		_links()
		return
	add_child(_label("Aquí no hay buscador. Alguien tendría que pasarte una lista de direcciones…", 18, INK))


## Lista de sitios oscuros, igual que en el Notepad.
func _links() -> void:
	for s: Dictionary in SITES:
		var sid := str(s["id"])
		add_child(link_row(s, func() -> void: go(sid)))


## Fila de la lista: nombre encima y dirección cifrada debajo.
static func link_row(s: Dictionary, action: Callable) -> Button:
	var b := Button.new()
	b.flat = true
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size.y = 70
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 12)
	b.add_child(row)
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var ic := _pic(icon(str(s["icon"])), 44.0)
	ic.modulate = RED if str(s["kind"]) == "seized" else GREEN
	row.add_child(ic)
	var vb := VBoxContainer.new()
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 0)
	row.add_child(vb)
	for part: Array in [[str(s["name"]), 19, Color.WHITE], [url(s), 14, GREEN]]:
		var l := Label.new()
		l.text = str(part[0])
		l.clip_text = true
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		l.add_theme_font_size_override("font_size", int(part[1]))
		l.add_theme_color_override("font_color", part[2] as Color)
		vb.add_child(l)
	b.pressed.connect(func() -> void:
		Sfx.play("click_soft")
		action.call())
	return b


func _render(s: Dictionary) -> void:
	UiKit.clear(self)
	_bar(url(s))
	var kind := str(s["kind"])
	if kind == "seized":
		add_child(_seized(s))
		return
	var ic := _pic(icon(str(s["icon"])), 96.0)
	ic.modulate = RED
	add_child(ic)
	var title := str(s["title"])
	if "%s" in title:
		title = title % user_name.to_upper()
	add_child(_label(title, 27, RED))
	add_child(_label(str(s["text"]), 18, INK))
	match kind:
		"numbers":
			_numbers()
		"camera":
			_camera()
		"idiot":
			var b := UiKit.chip("Demostrar que no soy idiota", true, func() -> void: hijack.emit(), Color("b91c1c"))
			b.custom_minimum_size.y = 60
			b.add_theme_font_size_override("font_size", 20)
			add_child(b)


## Emisora: grupos de cinco cifras con un pitido por grupo.
func _numbers() -> void:
	var lbl := _label("— — — — —", 40, GREEN)
	add_child(lbl)
	var run := _run
	for i in 60:
		await get_tree().create_timer(1.5).timeout
		if run != _run or not is_inside_tree() or not is_instance_valid(lbl):
			return
		var txt := ""
		for d in 5:
			txt += str(_rng.randi_range(0, 9)) + " "
		lbl.text = txt.strip_edges()
		Sfx.play("slot_tick", -10.0, 0.7)


## Cámara: el pie de foto va cambiando hasta que saluda.
func _camera() -> void:
	var lbl := _label("REC ● 00:00", 22, GREEN)
	add_child(lbl)
	var lines: Array[String] = ["REC ● 00:04 · No se mueve.", "REC ● 00:09 · Está leyendo esto.",
		"REC ● 00:13 · Detrás hay un gato.", "REC ● 00:17 · El gato saluda. Tranquilo, solo es el gato."]
	var run := _run
	for line in lines:
		await get_tree().create_timer(2.6).timeout
		if run != _run or not is_inside_tree() or not is_instance_valid(lbl):
			return
		lbl.text = line


## Aviso de incautación, con un emblema inventado (no son los sellos oficiales).
func _seized(s: Dictionary) -> PanelContainer:
	var fbi := str(s["agency"]) == "FBI"
	var box := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("0a1a3a") if fbi else Color("0b3b2e")
	sb.border_color = Color("facc15")
	sb.set_border_width_all(4)
	sb.set_corner_radius_all(8)
	sb.set_content_margin_all(16)
	box.add_theme_stylebox_override("panel", sb)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	box.add_child(vb)
	var seal := Control.new()
	seal.custom_minimum_size = Vector2(0, 150)
	seal.draw.connect(func() -> void: _draw_seal(seal, fbi))
	vb.add_child(seal)
	vb.add_child(_label(str(s["title"]), 27, Color("fde047")))
	vb.add_child(_label("Por orden del FBI y la Unidad de Webs Raras" if fbi
		else "Policía de Florida · Unidad de Fraude Cibernético", 18, Color.WHITE))
	vb.add_child(_label(str(s["text"]), 17, INK))
	vb.add_child(_label("Tu visita ha sido registrada. Saluda.", 15, Color("94a3b8")))
	return box


func _draw_seal(c: Control, fbi: bool) -> void:
	var m := c.size * 0.5
	var gold := Color("facc15")
	c.draw_circle(m, 72.0, gold)
	c.draw_circle(m, 66.0, Color("12306b") if fbi else Color("14532d"))
	for i in 14:
		c.draw_circle(m + Vector2.from_angle(TAU * float(i) / 14.0) * 58.0, 3.2, gold)
	var pts := PackedVector2Array([m + Vector2(-32, -32), m + Vector2(32, -32), m + Vector2(32, 8), m + Vector2(0, 42), m + Vector2(-32, 8)])
	c.draw_colored_polygon(pts, Color("e5e7eb"))
	c.draw_string(UiKit.font(), Vector2(m.x - 40.0, m.y + 8.0), "FBI" if fbi else "FL", HORIZONTAL_ALIGNMENT_CENTER, 80.0, 30, Color("12306b") if fbi else Color("14532d"))


# --- Piezas ---------------------------------------------------------------------------

func _loader(title: String) -> Array:
	UiKit.clear(self)
	add_child(_pic(load("res://assets/ui/xp_icons/tor.png"), 120.0))
	add_child(_label(title, 24, Color.WHITE))
	var bar := ProgressBar.new()
	bar.max_value = 1.0
	bar.show_percentage = false
	bar.custom_minimum_size.y = 18
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color("1f2937")
	bg.set_corner_radius_all(9)
	var fg := StyleBoxFlat.new()
	fg.bg_color = Color("7d4698")
	fg.set_corner_radius_all(9)
	bar.add_theme_stylebox_override("background", bg)
	bar.add_theme_stylebox_override("fill", fg)
	add_child(bar)
	var lbl := _label("", 17, INK)
	add_child(lbl)
	return [bar, lbl]


func _bar(address: String) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var back := UiKit.chip("Lista", true, func() -> void: go(""), Color("7d4698"))
	back.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	back.custom_minimum_size = Vector2(92, 46)
	row.add_child(back)
	var p := PanelContainer.new()
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var sb := StyleBoxFlat.new()
	sb.bg_color = PANEL
	sb.border_color = Color("374151")
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(20)
	sb.content_margin_left = 14
	sb.content_margin_right = 10
	p.add_theme_stylebox_override("panel", sb)
	var l := Label.new()
	l.text = address
	l.clip_text = true
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", 16)
	l.add_theme_color_override("font_color", GREEN)
	p.add_child(l)
	row.add_child(p)
	add_child(row)


static func _pic(tex: Texture2D, side: float) -> TextureRect:
	var t := TextureRect.new()
	t.texture = tex
	t.custom_minimum_size = Vector2(side, side)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return t


static func _label(txt: String, px: int, col: Color) -> Label:
	var l := Label.new()
	l.text = txt
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", px)
	l.add_theme_color_override("font_color", col)
	return l
