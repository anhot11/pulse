class_name SlotsOverlay
extends Control
## Máquina tragaperras arcade real usando los sprites de `LyN7e.zip` (gabinete JACKPOT
## metálico, palanca roja animada y símbolos retro). Sin aspecto HTML.
##  - Pack Día: 7, Cerezas, Campana, BAR.
##  - Pack Noche: Panty (underwear.svg), Luna, 7, Cerezas.

signal bet_result(delta_coins: int, msg: String)
signal closed

const TEX_CABINET := preload("res://assets/ui/slots/cabinet.png")
const TEX_LEVER_UP := preload("res://assets/ui/slots/lever.png")
const TEX_LEVER_DOWN := preload("res://assets/ui/slots/lever_down.png")

const TEX_7 := preload("res://assets/ui/slots/sym_7.png")
const TEX_CHERRY := preload("res://assets/ui/slots/sym_cherry.png")
const TEX_BELL := preload("res://assets/ui/slots/sym_bell.png")
const TEX_BAR := preload("res://assets/ui/slots/sym_bar.png")

## Coordenadas normalizadas exactas de los 3 cristales en cabinet.png (816x624).
const REEL_X_CENTERS := [0.346, 0.505, 0.665]
const REEL_Y_CENTER := 0.562
const REEL_W_FRAC := 0.131
const REEL_H_FRAC := 0.287

const BETS := [5, 10, 25]

## Juice físico de los rodillos (px sobre el gabinete de 680x520):
##  - Al girar, cada símbolo nuevo entra deslizando desde arriba en SPIN_TICK s.
##  - Al frenar, el rodillo se pasa de largo y vuelve con un muelle amortiguado:
##    y(t) = A·e^(-d·t)·sin(ω·t)  (overshoot hacia abajo, rebote arriba y reposo).
const SPIN_TICK := 0.06
const SCROLL_PX := 34.0
const BOUNCE_PX := 22.0
const BOUNCE_DAMP := 7.5
const BOUNCE_W := 26.0
const BOUNCE_TIME := 0.75

var _packs := {}
var _pack := "day"
var _bet := 5
var _coins := 0
var _spinning := false
var _rng := RandomNumberGenerator.new()

var _machine_wrap: Control
var _lever_tex: TextureRect
var _reel_nodes: Array[TextureRect] = []
## Y de reposo de cada símbolo dentro de su cristal, y estado del juice por rodillo.
var _reel_base_y: Array[float] = []
var _reel_spinning: Array[bool] = [false, false, false]
var _reel_scroll_t: Array[float] = [0.0, 0.0, 0.0]
## Tiempo desde que frenó (-1 = sin rebote activo).
var _reel_bounce_t: Array[float] = [-1.0, -1.0, -1.0]
var _coins_lbl: Label
var _status_lbl: Label
var _pack_row: HBoxContainer
var _bet_row: HBoxContainer
var _spin_btn: Button


func _ready() -> void:
	_rng.randomize()
	_packs = {
		"day": {
			"name": "Día",
			"accent": Color("f09c2b"),
			"syms": [
				{"id": "7", "tex": TEX_7, "mult": 15, "name": "7"},
				{"id": "cherry", "tex": TEX_CHERRY, "mult": 8, "name": "Cerezas"},
				{"id": "bell", "tex": TEX_BELL, "mult": 10, "name": "Campana"},
				{"id": "bar", "tex": TEX_BAR, "mult": 12, "name": "BAR"},
			],
		},
		"night": {
			"name": "Noche",
			"accent": Color("c84ea4"),
			"syms": [
				{"id": "panty", "tex": Catalog.icon("underwear"), "mult": 15, "name": "Panty"},
				{"id": "moon", "tex": Catalog.icon("moon"), "mult": 10, "name": "Luna"},
				{"id": "7", "tex": TEX_7, "mult": 12, "name": "7"},
				{"id": "cherry", "tex": TEX_CHERRY, "mult": 8, "name": "Cerezas"},
			],
		},
	}

	# Anclas Y offsets a pantalla completa (solo las anclas dejaban el fondo sin cubrir).
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP

	# Fondo oscuro de salón arcade para destacar el gabinete metálico.
	var bg := ColorRect.new()
	bg.color = Color(0.06, 0.04, 0.12, 0.92)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var col := VBoxContainer.new()
	col.set_anchors_preset(Control.PRESET_FULL_RECT)
	col.offset_left = 14
	col.offset_right = -14
	col.offset_top = 34
	col.offset_bottom = -28
	col.add_theme_constant_override("separation", 12)
	add_child(col)

	# Fila superior mínima: monedas y botón Salir.
	var top := HBoxContainer.new()
	_coins_lbl = Label.new()
	_coins_lbl.add_theme_font_size_override("font_size", 32)
	_coins_lbl.add_theme_color_override("font_color", Color("ffd447"))
	_coins_lbl.add_theme_constant_override("outline_size", 5)
	_coins_lbl.add_theme_color_override("font_outline_color", Color(0.05, 0.03, 0.12, 0.95))
	_coins_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(_coins_lbl)
	var out := UiKit.chip("Salir", true, func() -> void:
		if not _spinning:
			closed.emit(), Color("d94c4c"))
	out.add_theme_font_size_override("font_size", 24)
	# Compacto a la derecha (chip() expande por defecto e invadía el centro).
	out.size_flags_horizontal = Control.SIZE_SHRINK_END
	out.custom_minimum_size = Vector2(116, 48)
	top.add_child(out)
	col.add_child(top)

	# Selector Día / Noche.
	_pack_row = HBoxContainer.new()
	_pack_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_pack_row.add_theme_constant_override("separation", 12)
	col.add_child(_pack_row)

	# Gabinete arcade real (816x624) con 3 rodillos incrustados y palanca roja interactiva.
	var center := CenterContainer.new()
	center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(center)

	_machine_wrap = Control.new()
	_machine_wrap.custom_minimum_size = Vector2(680, 520)
	_machine_wrap.size = Vector2(680, 520)
	center.add_child(_machine_wrap)

	var cab := TextureRect.new()
	cab.texture = TEX_CABINET
	cab.set_anchors_preset(Control.PRESET_FULL_RECT)
	cab.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	cab.stretch_mode = TextureRect.STRETCH_SCALE
	cab.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	cab.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_machine_wrap.add_child(cab)

	# Los 3 símbolos pixel-art / icono incrustados exactamente dentro de cada cristal.
	for i in 3:
		var sym := TextureRect.new()
		sym.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		sym.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		sym.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		sym.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var rw: float = 680.0 * REEL_W_FRAC
		var rh: float = 520.0 * REEL_H_FRAC
		var cx: float = 680.0 * float(REEL_X_CENTERS[i])
		var cy: float = 520.0 * REEL_Y_CENTER
		var pad := 10.0
		# Ventana recortada EXACTAMENTE al cristal: el símbolo puede deslizar/rebotar
		# dentro sin invadir el marco metálico del gabinete.
		var glass := Control.new()
		glass.clip_contents = true
		glass.mouse_filter = Control.MOUSE_FILTER_IGNORE
		glass.position = Vector2(cx - rw * 0.5, cy - rh * 0.5)
		glass.size = Vector2(rw, rh)
		_machine_wrap.add_child(glass)
		sym.position = Vector2(pad, pad)
		sym.size = Vector2(rw - pad * 2.0, rh - pad * 2.0)
		glass.add_child(sym)
		_reel_nodes.append(sym)
		_reel_base_y.append(pad)

	# Palanca física roja (superpuesta en la misma resolución 816x624).
	_lever_tex = TextureRect.new()
	_lever_tex.texture = TEX_LEVER_UP
	_lever_tex.set_anchors_preset(Control.PRESET_FULL_RECT)
	_lever_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_lever_tex.stretch_mode = TextureRect.STRETCH_SCALE
	_lever_tex.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_lever_tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_machine_wrap.add_child(_lever_tex)

	# Zona táctil invisible sobre la palanca para poder jalarla directo.
	var lever_hit := Button.new()
	lever_hit.flat = true
	lever_hit.focus_mode = Control.FOCUS_NONE
	lever_hit.position = Vector2(540, 220)
	lever_hit.size = Vector2(140, 300)
	lever_hit.pressed.connect(pull_lever)
	_machine_wrap.add_child(lever_hit)

	# Marcador de resultado + apuesta + botón dorado de giro.
	_status_lbl = Label.new()
	_status_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_lbl.add_theme_font_size_override("font_size", 28)
	_status_lbl.add_theme_color_override("font_color", Color("ffe788"))
	_status_lbl.add_theme_constant_override("outline_size", 5)
	_status_lbl.add_theme_color_override("font_outline_color", Color(0.05, 0.03, 0.12, 0.95))
	_status_lbl.text = "¡Jala la palanca roja!"
	col.add_child(_status_lbl)

	_bet_row = HBoxContainer.new()
	_bet_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_bet_row.add_theme_constant_override("separation", 10)
	col.add_child(_bet_row)

	_spin_btn = Button.new()
	_spin_btn.text = "JALAR PALANCA"
	_spin_btn.custom_minimum_size = Vector2(320, 82)
	_spin_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var gsb := StyleBoxFlat.new()
	gsb.bg_color = Color("d83838")
	gsb.border_color = Color("ffd447")
	gsb.set_border_width_all(4)
	gsb.set_corner_radius_all(18)
	_spin_btn.add_theme_stylebox_override("normal", gsb)
	_spin_btn.add_theme_stylebox_override("hover", gsb)
	var gsp := gsb.duplicate() as StyleBoxFlat
	gsp.bg_color = Color("a62020")
	_spin_btn.add_theme_stylebox_override("pressed", gsp)
	_spin_btn.add_theme_color_override("font_color", Color("fff4c2"))
	_spin_btn.add_theme_font_size_override("font_size", 28)
	_spin_btn.pressed.connect(pull_lever)
	col.add_child(_spin_btn)

	visible = false
	_refresh_ui()
	_show_initial()


func _process(delta: float) -> void:
	if not visible or _reel_nodes.size() < 3:
		return
	for i in 3:
		var off := 0.0
		if _reel_spinning[i]:
			# Símbolo nuevo deslizando desde arriba (ease-out) hasta su sitio.
			_reel_scroll_t[i] += delta
			var k := clampf(_reel_scroll_t[i] / SPIN_TICK, 0.0, 1.0)
			off = -SCROLL_PX * (1.0 - k) * (1.0 - k)
		elif _reel_bounce_t[i] >= 0.0:
			_reel_bounce_t[i] += delta
			var t: float = _reel_bounce_t[i]
			if t >= BOUNCE_TIME:
				_reel_bounce_t[i] = -1.0
			else:
				off = BOUNCE_PX * exp(-BOUNCE_DAMP * t) * sin(BOUNCE_W * t)
		_reel_nodes[i].position.y = _reel_base_y[i] + off


func _reset_reel_motion() -> void:
	for i in mini(3, _reel_nodes.size()):
		_reel_spinning[i] = false
		_reel_scroll_t[i] = 0.0
		_reel_bounce_t[i] = -1.0
		_reel_nodes[i].position.y = _reel_base_y[i]


func open(coins: int, pack := "") -> void:
	_coins = coins
	if pack in _packs:
		_pack = pack
	_status_lbl.text = "Pack %s · ¡Jala la palanca roja!" % _packs[_pack]["name"]
	visible = true
	_refresh_ui()
	_show_initial()


func set_coins(coins: int) -> void:
	_coins = coins
	if _coins_lbl:
		_coins_lbl.text = "$ %d" % _coins


func set_pack(pack: String) -> void:
	if _spinning or not (pack in _packs):
		return
	_pack = pack
	_status_lbl.text = "Pack %s listo" % _packs[_pack]["name"]
	_refresh_ui()
	_show_initial()


func _refresh_ui() -> void:
	var p: Dictionary = _packs[_pack]
	_coins_lbl.text = "$ %d" % _coins
	UiKit.clear(_pack_row)
	for pk: String in ["day", "night"]:
		var pd: Dictionary = _packs[pk]
		var b := UiKit.chip("Pack " + str(pd["name"]), _pack == pk, func() -> void: set_pack(pk), pd["accent"])
		b.add_theme_font_size_override("font_size", 23)
		_pack_row.add_child(b)
	UiKit.clear(_bet_row)
	for amt: int in BETS:
		var bt := amt
		var c := UiKit.chip("$%d" % bt, _bet == bt, func() -> void:
			if not _spinning:
				_bet = bt
				_refresh_ui(), p["accent"])
		c.add_theme_font_size_override("font_size", 22)
		_bet_row.add_child(c)
	_spin_btn.disabled = _spinning or _coins < _bet


func _show_initial() -> void:
	_reset_reel_motion()
	var syms: Array = _packs[_pack]["syms"]
	for i in 3:
		_reel_nodes[i].texture = syms[i % syms.size()]["tex"]


func pull_lever() -> void:
	if _spinning:
		return
	if _coins < _bet:
		_status_lbl.text = "Faltan monedas · ¡juega en el patio!"
		return
	_spinning = true
	_coins -= _bet
	bet_result.emit(-_bet, "")
	_coins_lbl.text = "$ %d" % _coins
	_spin_btn.disabled = true
	_status_lbl.text = "…"
	# Baja la palanca real y la vuelve a subir.
	_lever_tex.texture = TEX_LEVER_DOWN
	Sfx.play("slot_lever", -1.0)

	var syms: Array = _packs[_pack]["syms"]
	var finals: Array[Dictionary] = []
	for i in 3:
		finals.append(syms[_rng.randi_range(0, syms.size() - 1)])

	var stops: Array[int] = [8, 13, 18]
	for i in 3:
		_reel_spinning[i] = true
		_reel_bounce_t[i] = -1.0
	for step in 19:
		if step == 4:
			_lever_tex.texture = TEX_LEVER_UP
		for i in 3:
			if step < stops[i]:
				_reel_nodes[i].texture = syms[_rng.randi_range(0, syms.size() - 1)]["tex"]
				_reel_scroll_t[i] = 0.0
			elif step == stops[i]:
				_reel_nodes[i].texture = finals[i]["tex"]
				# Freno físico: se pasa de largo y rebota amortiguado hasta el reposo.
				_reel_spinning[i] = false
				_reel_bounce_t[i] = 0.0
				Sfx.play("slot_tick", -2.0, 0.94 + i * 0.08)
		await get_tree().create_timer(SPIN_TICK).timeout

	var a := str(finals[0]["id"])
	var b := str(finals[1]["id"])
	var c := str(finals[2]["id"])
	var prize := 0
	var msg := ""
	if a == b and b == c:
		var mult := int(finals[0]["mult"])
		prize = _bet * mult
		msg = "¡JACKPOT x%d! +$%d" % [mult, prize]
		Sfx.play("slot_jackpot", 0.0)
	elif a == b or b == c or a == c:
		prize = _bet * 2
		msg = "¡PAR! +$%d" % prize
		Sfx.play("slot_win", -1.0)
	else:
		msg = "Casi · ¡tira otra vez!"

	_spinning = false
	if prize > 0:
		_coins += prize
		_coins_lbl.text = "$ %d" % _coins
		bet_result.emit(prize, msg)
	_status_lbl.text = msg
	_spin_btn.disabled = _coins < _bet
