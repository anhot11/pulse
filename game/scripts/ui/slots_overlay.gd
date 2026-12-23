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
const GOLD := Color("ffd447")
## Tiradas seguidas del botón «x3» y duración (s) del resaltado de la línea ganadora.
const TRIPLE := 3
const WIN_TIME := 2.6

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
var _triple_btn: Button
## Tiradas rápidas que quedan por hacer (0 = tirada normal).
var _auto_left := 0
## Serie en curso: invalida a la anterior si se para y se lanza otra enseguida.
var _auto_run := 0
## Resaltado de la línea ganadora: rodillos premiados y tiempo transcurrido (-1 = nada).
var _win_fx: Control
var _win_reels: Array[int] = []
var _win_t := -1.0
var _glass_rects: Array[Rect2] = []
var _pay_btn: Button
var _pay_panel: PanelContainer
var _pay_body: HBoxContainer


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
	top.add_theme_constant_override("separation", 10)
	_pay_btn = UiKit.chip("?", true, func() -> void: show_paytable(not _pay_panel.visible), Color("4a3f7a"))
	_pay_btn.tooltip_text = "Tabla de premios"
	_pay_btn.add_theme_font_size_override("font_size", 24)
	_pay_btn.size_flags_horizontal = Control.SIZE_SHRINK_END
	_pay_btn.custom_minimum_size = Vector2(56, 48)
	top.add_child(_pay_btn)
	var out := UiKit.chip("Salir", true, func() -> void:
		if not _spinning:
			_auto_left = 0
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
		_glass_rects.append(Rect2(glass.position, glass.size))
		_machine_wrap.add_child(glass)
		sym.position = Vector2(pad, pad)
		sym.size = Vector2(rw - pad * 2.0, rh - pad * 2.0)
		sym.pivot_offset = sym.size * 0.5
		glass.add_child(sym)
		_reel_nodes.append(sym)
		_reel_base_y.append(pad)

	# Línea ganadora: marcos dorados que laten sobre los rodillos premiados.
	_win_fx = Control.new()
	_win_fx.set_anchors_preset(Control.PRESET_FULL_RECT)
	_win_fx.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_win_fx.draw.connect(_draw_win)
	_machine_wrap.add_child(_win_fx)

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
	_status_lbl.resized.connect(func() -> void: _status_lbl.pivot_offset = _status_lbl.size * 0.5)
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
	# Giro normal y, al lado, tres tiradas rápidas seguidas (se puede parar tocando otra vez).
	var play_row := HBoxContainer.new()
	play_row.alignment = BoxContainer.ALIGNMENT_CENTER
	play_row.add_theme_constant_override("separation", 12)
	col.add_child(play_row)
	play_row.add_child(_spin_btn)
	_triple_btn = UiKit.chip("x3", true, pull_triple, Color("e08a1e"))
	_triple_btn.tooltip_text = "Tres tiradas rápidas"
	_triple_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_triple_btn.custom_minimum_size = Vector2(108, 82)
	_triple_btn.add_theme_font_size_override("font_size", 26)
	_triple_btn.add_theme_stylebox_override("disabled", _triple_btn.get_theme_stylebox("normal"))
	play_row.add_child(_triple_btn)

	_pay_panel = _build_paytable()
	add_child(_pay_panel)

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
	if _win_t >= 0.0:
		_win_t += delta
		if _win_t >= WIN_TIME:
			_clear_win()
		else:
			var beat := absf(sin(_win_t * 7.0)) * (1.0 - _win_t / WIN_TIME)
			for i: int in _win_reels:
				_reel_nodes[i].scale = Vector2.ONE * (1.0 + 0.12 * beat)
			_win_fx.queue_redraw()


# --- Línea ganadora -----------------------------------------------------------------

func _show_win(reels: Array[int]) -> void:
	_clear_win()
	_win_reels = reels
	_win_t = 0.0
	_win_fx.queue_redraw()


func _clear_win() -> void:
	_win_t = -1.0
	_win_reels = []
	for n in _reel_nodes:
		n.scale = Vector2.ONE
	if _win_fx:
		_win_fx.queue_redraw()


## Marco dorado por rodillo premiado y, con los tres, uno común que abraza toda la línea.
func _draw_win() -> void:
	if _win_t < 0.0 or _win_reels.is_empty():
		return
	var fade := clampf((WIN_TIME - _win_t) / 0.4, 0.0, 1.0)
	var beat := 0.5 + 0.5 * sin(_win_t * 14.0)
	var sb := StyleBoxFlat.new()
	sb.draw_center = false
	sb.set_corner_radius_all(10)
	sb.set_border_width_all(5)
	sb.border_color = Color(GOLD.lerp(Color.WHITE, 0.45 * beat), fade)
	sb.shadow_color = Color(1.0, 0.75, 0.15, (0.25 + 0.35 * beat) * fade)
	sb.shadow_size = 6 + int(8.0 * beat)
	var line := _glass_rects[_win_reels[0]]
	for i: int in _win_reels:
		line = line.merge(_glass_rects[i])
		_win_fx.draw_style_box(sb, _glass_rects[i].grow(3.0))
	if _win_reels.size() == 3:
		_win_fx.draw_style_box(sb, line.grow(12.0 + 3.0 * beat))


# --- Tabla de premios ---------------------------------------------------------------

func _build_paytable() -> PanelContainer:
	var card := PanelContainer.new()
	card.set_anchors_preset(Control.PRESET_CENTER_TOP)
	card.grow_horizontal = Control.GROW_DIRECTION_BOTH
	card.offset_top = 94
	card.offset_bottom = 94
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.13, 0.09, 0.24, 0.98)
	sb.set_corner_radius_all(26)
	sb.set_border_width_all(3)
	sb.border_color = GOLD
	sb.shadow_color = Color(0.0, 0.0, 0.0, 0.5)
	sb.shadow_size = 18
	sb.set_content_margin_all(18)
	card.add_theme_stylebox_override("panel", sb)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	card.add_child(box)
	var t := UiKit.title("Tabla de premios", 28)
	t.add_theme_color_override("font_color", GOLD)
	box.add_child(t)
	_pay_body = HBoxContainer.new()
	_pay_body.add_theme_constant_override("separation", 14)
	box.add_child(_pay_body)
	var pair := UiKit.small("Par (dos iguales) = x2 · El premio multiplica tu apuesta")
	pair.add_theme_font_size_override("font_size", 20)
	pair.add_theme_color_override("font_color", Color("fff4c2"))
	pair.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(pair)
	var fair := UiKit.small("Solo monedas del juego: sin valor real ni compras con dinero")
	fair.add_theme_font_size_override("font_size", 17)
	fair.add_theme_color_override("font_color", Color("cfc4ea"))
	fair.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(fair)
	box.add_child(UiKit.chip("Entendido", true, func() -> void: show_paytable(false), Color("d83838")))
	card.visible = false
	return card


## Abre o cierra la tabla con los premios reales de los dos packs.
func show_paytable(on: bool) -> void:
	_pay_panel.visible = on
	if not on:
		return
	UiKit.clear(_pay_body)
	for pk: String in ["day", "night"]:
		var pd: Dictionary = _packs[pk]
		var accent: Color = pd["accent"]
		var colbox := PanelContainer.new()
		var csb := StyleBoxFlat.new()
		csb.bg_color = Color(1.0, 1.0, 1.0, 0.1 if pk == _pack else 0.04)
		csb.set_corner_radius_all(18)
		csb.set_content_margin_all(12)
		if pk == _pack:
			csb.set_border_width_all(2)
			csb.border_color = accent
		colbox.add_theme_stylebox_override("panel", csb)
		var vb := VBoxContainer.new()
		vb.add_theme_constant_override("separation", 8)
		colbox.add_child(vb)
		var head := UiKit.title("Pack " + str(pd["name"]), 24)
		head.add_theme_color_override("font_color", accent.lightened(0.35))
		vb.add_child(head)
		var syms: Array = (pd["syms"] as Array).duplicate()
		syms.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["mult"]) > int(b["mult"]))
		for s: Dictionary in syms:
			vb.add_child(_pay_line(s))
		_pay_body.add_child(colbox)


func _pay_line(s: Dictionary) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var ic := TextureRect.new()
	ic.texture = s["tex"]
	ic.custom_minimum_size = Vector2(38, 38)
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	row.add_child(ic)
	var nm := UiKit.small("%s ×3" % str(s["name"]))
	nm.add_theme_font_size_override("font_size", 22)
	nm.add_theme_color_override("font_color", Color.WHITE)
	nm.custom_minimum_size.x = 142
	nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(nm)
	var mult := UiKit.small("x%d" % int(s["mult"]))
	mult.add_theme_font_size_override("font_size", 26)
	mult.add_theme_color_override("font_color", GOLD)
	row.add_child(mult)
	return row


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
	_auto_left = 0
	show_paytable(false)
	visible = true
	_refresh_ui()
	_show_initial()


func set_coins(coins: int) -> void:
	_coins = coins
	if _coins_lbl:
		_coins_lbl.text = "$ %d" % _coins
		_refresh_buttons()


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
	_refresh_buttons()


func _refresh_buttons() -> void:
	_spin_btn.disabled = _spinning or _auto_left > 0 or _coins < _bet
	_triple_btn.text = "Parar" if _auto_left > 0 else "x3"
	_triple_btn.disabled = _auto_left <= 0 and (_spinning or _coins < _bet * TRIPLE)
	_triple_btn.modulate.a = 0.5 if _triple_btn.disabled else 1.0


func _show_initial() -> void:
	_reset_reel_motion()
	_clear_win()
	var syms: Array = _packs[_pack]["syms"]
	for i in 3:
		_reel_nodes[i].texture = syms[i % syms.size()]["tex"]


## Tres tiradas rápidas seguidas con la apuesta actual; tocar otra vez las detiene.
func pull_triple() -> void:
	if _auto_left > 0:
		_auto_left = 0
		_refresh_buttons()
		return
	if _spinning or _coins < _bet * TRIPLE:
		return
	_auto_left = TRIPLE
	_auto_run += 1
	var run := _auto_run
	while _auto_left > 0 and visible and _coins >= _bet:
		await _spin(true)
		if run != _auto_run:
			return
		_auto_left = maxi(0, _auto_left - 1)
		_refresh_buttons()
		if _auto_left > 0:
			# Un respiro para leer el resultado (más largo si hubo premio).
			await get_tree().create_timer(1.1 if _win_t >= 0.0 else 0.35).timeout
			if run != _auto_run:
				return
	_auto_left = 0
	_refresh_buttons()


func pull_lever() -> void:
	if _auto_left > 0:
		return
	_spin(false)


func _spin(fast: bool) -> void:
	if _spinning:
		return
	show_paytable(false)
	_clear_win()
	if _coins < _bet:
		_status_lbl.text = "Faltan monedas · ¡juega en el patio!"
		return
	_spinning = true
	_coins -= _bet
	bet_result.emit(-_bet, "")
	_coins_lbl.text = "$ %d" % _coins
	_refresh_buttons()
	_status_lbl.text = "Tirada %d de %d…" % [TRIPLE - _auto_left + 1, TRIPLE] if fast else "…"
	# Baja la palanca real y la vuelve a subir.
	_lever_tex.texture = TEX_LEVER_DOWN
	Sfx.play("slot_lever", -1.0)

	var syms: Array = _packs[_pack]["syms"]
	var finals: Array[Dictionary] = []
	for i in 3:
		finals.append(syms[_rng.randi_range(0, syms.size() - 1)])

	var stops: Array[int] = [8, 13, 18]
	if fast:
		stops = [5, 8, 11]
	for i in 3:
		_reel_spinning[i] = true
		_reel_bounce_t[i] = -1.0
	for step in stops[2] + 1:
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
	var win: Array[int] = []
	if a == b and b == c:
		var mult := int(finals[0]["mult"])
		prize = _bet * mult
		msg = "¡JACKPOT x%d! +$%d" % [mult, prize]
		win = [0, 1, 2]
		Sfx.play("slot_jackpot", 0.0)
	elif a == b or b == c or a == c:
		prize = _bet * 2
		msg = "¡PAR! +$%d" % prize
		win = [0, 1]
		if b == c:
			win = [1, 2]
		elif a == c:
			win = [0, 2]
		Sfx.play("slot_win", -1.0)
	else:
		msg = "Casi · ¡tira otra vez!"

	_spinning = false
	if prize > 0:
		_coins += prize
		_coins_lbl.text = "$ %d" % _coins
		_show_win(win)
		bet_result.emit(prize, msg)
		var tw := create_tween()
		tw.tween_property(_status_lbl, "scale", Vector2(1.3, 1.3), 0.08)
		tw.tween_property(_status_lbl, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_status_lbl.text = msg
	_refresh_buttons()
