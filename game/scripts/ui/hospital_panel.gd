class_name HospitalPanel
extends PanelContainer
## Inicio en el hospital: se eligen los rasgos permanentes del bebé (sexo, tono de piel,
## modelo base, color de ojos y nombre). No se pueden cambiar después: el armario solo
## viste y peina.

signal changed(identity: Dictionary)
signal confirmed(identity: Dictionary)

var identity := {}
var _box: VBoxContainer
var _name: LineEdit


func _ready() -> void:
	# Tarjeta crema cálida con filo suave y sombra profunda, igual que las del HUD.
	var card := UiKit.glass(0.94, 34, 18)
	card.bg_color = Color(1.0, 0.958, 0.925, 0.94)
	card.set_border_width_all(2)
	card.border_color = Color(0.93, 0.82, 0.73, 0.9)
	card.shadow_color = Color(0.16, 0.08, 0.04, 0.26)
	card.shadow_size = 18
	card.shadow_offset = Vector2(0, 7)
	add_theme_stylebox_override("panel", card)
	_box = VBoxContainer.new()
	_box.add_theme_constant_override("separation", 9)
	add_child(_box)
	visible = false


## Muestra el panel con la identidad propuesta {gender, skin, base, eyes, name}.
func open(id: Dictionary) -> void:
	identity = id.duplicate()
	visible = true
	_fill()


## Cambia un rasgo (también lo usa el autotest). Al cambiar el sexo se elige el primer
## modelo base de ese sexo y su nombre propuesto, salvo que ya haya escrito uno propio.
func pick(key: String, value: Variant) -> void:
	_keep_typed_name()
	match key:
		"gender":
			identity["gender"] = str(value)
			if Catalog.gender_of(str(identity.get("base", ""))) != identity["gender"]:
				_set_base(bases(str(value))[0])
		"base":
			_set_base(str(value))
		"skin":
			identity["skin"] = int(value)
		"eyes":
			identity["eyes"] = str(value)
		"name":
			identity["name"] = str(value).strip_edges()
	changed.emit(identity.duplicate())
	_fill()


func confirm() -> void:
	_keep_typed_name()
	if str(identity.get("name", "")) == "":
		identity["name"] = str(Catalog.CHARACTERS.get(identity.get("base", "lia"), "Lía"))
	confirmed.emit(identity.duplicate())


## Modelos base disponibles para un sexo.
static func bases(g: String) -> Array[String]:
	var out: Array[String] = []
	for cid: String in Catalog.CHARACTERS:
		if Catalog.gender_of(cid) == g:
			out.append(cid)
	return out


func _set_base(cid: String) -> void:
	var old := str(identity.get("base", ""))
	identity["base"] = cid
	identity["gender"] = Catalog.gender_of(cid)
	var typed := str(identity.get("name", ""))
	if typed == "" or typed == str(Catalog.CHARACTERS.get(old, "")):
		identity["name"] = str(Catalog.CHARACTERS[cid])


func _keep_typed_name() -> void:
	if _name and is_instance_valid(_name):
		identity["name"] = _name.text.strip_edges()


## Chip con el relieve del HUD: base más oscura que se hunde al pulsar.
func _chip(text: String, on: bool, cb: Callable, color := UiKit.CORAL) -> Button:
	var b := UiKit.chip(text, on, cb, color)
	var sb := b.get_theme_stylebox("normal") as StyleBoxFlat
	var edge := color.darkened(0.22) if on else Color("dcc6b6")
	sb.set_border_width_all(0)
	sb.border_width_bottom = 4
	sb.border_color = edge
	sb.shadow_color = Color(0.35, 0.18, 0.08, 0.2)
	sb.shadow_size = 5
	sb.shadow_offset = Vector2(0, 3)
	var sp := b.get_theme_stylebox("pressed") as StyleBoxFlat
	sp.set_border_width_all(0)
	sp.border_width_bottom = 1
	sp.border_color = edge
	return b


## Rótulo de sección en tinta cacao (más legible que el gris sobre crema).
func _section(text: String) -> Label:
	var l := UiKit.small(text)
	l.add_theme_font_size_override("font_size", 22)
	l.add_theme_color_override("font_color", Color(UiKit.INK, 0.82))
	return l


func _fill() -> void:
	UiKit.clear(_box)
	_box.add_child(UiKit.title("¡Ha nacido!", 38))
	var sub := UiKit.small("Elige cómo es. Estos rasgos son para siempre.")
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_box.add_child(sub)
	var g := str(identity.get("gender", "f"))
	var gr := UiKit.grid(2)
	gr.add_child(_chip("Niña", g == "f", func() -> void: pick("gender", "f"), Color("f08aa8")))
	gr.add_child(_chip("Niño", g == "m", func() -> void: pick("gender", "m"), Color("6fa8dc")))
	_box.add_child(gr)
	_box.add_child(_section("Tono de piel"))
	var sk := UiKit.grid(6)
	for i in Wardrobe.SKIN_TONES.size():
		var b := UiKit.swatch(Wardrobe.skin_preview(i).to_html(false), int(identity.get("skin", 1)) == i,
			func() -> void: pick("skin", i), Vector2(86, 56))
		b.tooltip_text = str(Wardrobe.SKIN_TONES[i]["name"])
		sk.add_child(b)
	_box.add_child(sk)
	var opts := bases(g)
	if opts.size() > 1:
		_box.add_child(_section("Modelo"))
		var br := UiKit.grid(opts.size())
		for cid: String in opts:
			br.add_child(_chip(str(Catalog.CHARACTERS[cid]), identity.get("base", "") == cid,
				func() -> void: pick("base", cid)))
		_box.add_child(br)
	_box.add_child(_section("Ojos"))
	var ey := UiKit.grid(7)
	for c: String in Wardrobe.EYE_COLORS:
		ey.add_child(UiKit.swatch(c, str(identity.get("eyes", "natural")) == c, func() -> void: pick("eyes", c),
			Vector2(74, 52)))
	_box.add_child(ey)
	_box.add_child(_section("Nombre"))
	_name = UiKit.line_edit(str(identity.get("name", "")))
	_box.add_child(_name)
	var go := _chip("Confirmar", true, confirm, Color("4caf7a"))
	go.add_theme_font_size_override("font_size", 32)
	_box.add_child(go)
