class_name SlotsOverlay
extends Control
## Máquina tragaperras arcade real usando los sprites de `LyN7e.zip` (gabinete JACKPOT
## metálico, palanca roja animada y símbolos retro), dentro de la web casino-xp.xp.
##  - Día: web clara; 7, Cerezas, Campana, BAR.
##  - Noche: web AMOLED de club con la máquina más grande, neones, fichas VIP, premios por
##    hora del reloj, medidor de euforia (Happy Hour), lluvia de billetes y premios de club.
## Solo monedas del juego: sin valor real ni compras con dinero.

signal bet_result(delta_coins: int, msg: String)
## Premio que no es dinero: "drink" (bebida de la casa), "vip" (sala VIP) o "dj" (sesión).
signal perk(kind: String)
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

const TEX_HEELS := preload("res://assets/ui/slots/sym_heels.png")

const BETS := {"day": [5, 10, 25], "night": [50, 100, 250]}
const VIP_BET := 500  # solo con el pase de la sala VIP
## Euforia: tiradas para llenar el medidor, duración (s) y multiplicador de la Happy Hour.
const EUPHORIA_SPINS := 30
const HAPPY_TIME := 30.0
const HAPPY_MULT := 2
## Lluvia de billetes: duración (s), extra por billete y tope de billetes que cuentan.
const RAIN_TIME := 6.0
const RAIN_STEP := 0.1
const RAIN_MAX := 10
const RAIN_BILLS := 12
const PARTY_TIME := 6.0
const MACHINE := Vector2(680, 520)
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
var _pay_rule: Label

## Web: fondo, barra del navegador, escenario con la máquina y textos que cambian de tema.
var _bg: ColorRect
var _chrome: PanelContainer
var _addr: PanelContainer
var _addr_lbl: Label
var _brand_lbl: Label
var _hour_lbl: Label
var _fair_lbl: Label
var _stage: Panel
var _glow: ColorRect
var _back: Control
var _crowd: Control
var _meter: Control
var _sparks: CPUParticles2D
var _bills_fx: CPUParticles2D

var _vip := false
var _euphoria := 0
var _happy_left := 0.0
var _party_t := -1.0
var _phase := 0.0
## Premio de la tirada en curso: se cobra aunque se cierre la web a mitad.
var _pending := 0
var _spin_id := 0
var _rain: Control
var _rain_t := 0.0
var _rain_hits := 0
var _rain_pos: PackedVector2Array = []
var _rain_vel: PackedFloat32Array = []

const GLOW_SHADER := """
shader_type canvas_item;
// Neones del club: tres focos suaves (magenta, cian y morado) sobre negro puro.
uniform float phase = 0.0;
uniform float party = 0.0;
uniform float aspect = 1.0;
float spot(vec2 p, vec2 c, float r) {
	vec2 d = p - c;
	return exp(-dot(d, d) * r);
}
void fragment() {
	vec2 p = vec2((UV.x - 0.5) * aspect, UV.y - 0.5);
	float sway = 0.10 * sin(phase);
	vec3 a = mix(vec3(1.0, 0.10, 0.62), vec3(1.0, 0.75, 0.15), party * (0.5 + 0.5 * sin(phase * 2.0)));
	vec3 b = mix(vec3(0.05, 0.75, 1.0), vec3(0.20, 1.0, 0.45), party * (0.5 + 0.5 * sin(phase * 2.0 + 2.1)));
	vec3 v = mix(vec3(0.48, 0.16, 1.0), vec3(1.0, 0.20, 0.25), party * (0.5 + 0.5 * sin(phase * 2.0 + 4.2)));
	vec3 c = a * spot(p, vec2(-0.36 * aspect + sway, -0.18), 7.0);
	c += b * spot(p, vec2(0.36 * aspect - sway, -0.10), 7.0);
	c += v * spot(p, vec2(0.0, 0.34 + sway * 0.4), 5.0);
	COLOR = vec4(c * (0.34 + 0.30 * party), 1.0);
}
"""


func _ready() -> void:
	_rng.randomize()
	_packs = {
		"day": {
			"name": "Día",
			"accent": Color("f09c2b"),
			"syms": [
				{"id": "7", "tex": TEX_7, "mult": 8, "name": "7"},
				{"id": "cherry", "tex": TEX_CHERRY, "mult": 4, "name": "Cerezas"},
				{"id": "bell", "tex": TEX_BELL, "mult": 5, "name": "Campana"},
				{"id": "bar", "tex": TEX_BAR, "mult": 6, "name": "BAR"},
			],
		},
		"night": {
			"name": "Noche",
			"accent": Color("c84ea4"),
			"syms": [
				{"id": "7", "tex": Catalog.icon("slot_seven"), "mult": 16, "name": "7", "smooth": true},
				{"id": "cash", "tex": Catalog.icon("slot_cash"), "mult": 9, "name": "Billetes", "smooth": true},
				{"id": "heels", "tex": TEX_HEELS, "mult": 7, "name": "Tacones", "smooth": true},
				{"id": "diamond", "tex": load("res://assets/ui/slots/sym3d_diamond.png"), "mult": 13, "name": "Diamante", "smooth": true, "perk": "vip"},
				{"id": "cocktail", "tex": load("res://assets/ui/slots/sym3d_wine.png"), "mult": 5, "name": "Copa de vino", "smooth": true, "perk": "drink"},
				{"id": "moon", "tex": load("res://assets/ui/slots/sym3d_moon.png"), "mult": 5, "name": "Luna", "smooth": true, "perk": "dj"},
				{"id": "cherry", "tex": load("res://assets/ui/slots/sym3d_cherry.png"), "mult": 4, "name": "Cerezas", "smooth": true},
				{"id": "panty", "tex": Catalog.icon("underwear"), "mult": 6, "name": "Panty", "smooth": true},
			],
		},
	}

	# Anclas Y offsets a pantalla completa (solo las anclas dejaban el fondo sin cubrir).
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP

	_bg = ColorRect.new()
	_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_bg)
	_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var web := VBoxContainer.new()
	web.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	web.add_theme_constant_override("separation", 0)
	add_child(web)

	# Barra del navegador: dirección de la web y Salir (vuelve al escritorio).
	_chrome = PanelContainer.new()
	web.add_child(_chrome)
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 10)
	_chrome.add_child(bar)
	_addr = PanelContainer.new()
	_addr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(_addr)
	_addr_lbl = Label.new()
	_addr_lbl.add_theme_font_size_override("font_size", 22)
	_addr_lbl.clip_text = true
	_addr_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_addr.add_child(_addr_lbl)
	var out := UiKit.chip("Salir", true, func() -> void: closed.emit(), Color("d94c4c"))
	out.add_theme_font_size_override("font_size", 24)
	out.size_flags_horizontal = Control.SIZE_SHRINK_END
	out.custom_minimum_size = Vector2(116, 64)
	bar.add_child(out)

	var page := MarginContainer.new()
	page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	for side: String in ["left", "right"]:
		page.add_theme_constant_override("margin_" + side, 14)
	page.add_theme_constant_override("margin_top", 12)
	page.add_theme_constant_override("margin_bottom", 22)
	web.add_child(page)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	page.add_child(col)

	# Cabecera de la página: marca, saldo y tabla de premios.
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 12)
	_brand_lbl = Label.new()
	_brand_lbl.add_theme_font_size_override("font_size", 30)
	_brand_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_brand_lbl.clip_text = true
	top.add_child(_brand_lbl)
	_coins_lbl = Label.new()
	_coins_lbl.add_theme_font_size_override("font_size", 32)
	top.add_child(_coins_lbl)
	_pay_btn = UiKit.chip("?", true, func() -> void: show_paytable(not _pay_panel.visible), Color("4a3f7a"))
	_pay_btn.tooltip_text = "Tabla de premios"
	_pay_btn.add_theme_font_size_override("font_size", 26)
	_pay_btn.size_flags_horizontal = Control.SIZE_SHRINK_END
	_pay_btn.custom_minimum_size = Vector2(64, 60)
	top.add_child(_pay_btn)
	col.add_child(top)

	# Selector Día / Noche.
	_pack_row = HBoxContainer.new()
	_pack_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_pack_row.add_theme_constant_override("separation", 12)
	col.add_child(_pack_row)

	# Recuadro del juego dentro de la página: la máquina se apoya en su base, no flota.
	_stage = Panel.new()
	_stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_stage.clip_contents = true
	_stage.resized.connect(_layout_stage)
	col.add_child(_stage)
	_glow = ColorRect.new()
	_glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var gsh := Shader.new()
	gsh.code = GLOW_SHADER
	var gmat := ShaderMaterial.new()
	gmat.shader = gsh
	_glow.material = gmat
	_stage.add_child(_glow)
	_glow.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 4)
	_back = Control.new()
	_back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_back.draw.connect(_draw_back)
	_stage.add_child(_back)
	_back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_machine_wrap = Control.new()
	_machine_wrap.size = MACHINE
	_machine_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage.add_child(_machine_wrap)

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

	_crowd = Control.new()
	_crowd.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_crowd.draw.connect(_draw_crowd)
	_stage.add_child(_crowd)
	_crowd.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_meter = Control.new()
	_meter.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_meter.draw.connect(_draw_meter)
	_stage.add_child(_meter)
	_sparks = _make_burst(null, 46)
	_bills_fx = _make_burst(Catalog.icon("bill"), 22)
	_rain = Control.new()
	_rain.visible = false
	_rain.draw.connect(_draw_rain)
	_rain.gui_input.connect(_on_rain_input)
	_stage.add_child(_rain)
	_rain.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	# Marcador de resultado + apuesta + botón dorado de giro.
	_status_lbl = Label.new()
	_status_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_lbl.add_theme_font_size_override("font_size", 28)
	_status_lbl.text = "¡Jala la palanca roja!"
	_status_lbl.resized.connect(func() -> void: _status_lbl.pivot_offset = _status_lbl.size * 0.5)
	_status_lbl.clip_text = true
	col.add_child(_status_lbl)
	_hour_lbl = Label.new()
	_hour_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hour_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hour_lbl.add_theme_font_size_override("font_size", 20)
	col.add_child(_hour_lbl)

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
	_fair_lbl = Label.new()
	_fair_lbl.text = "Solo monedas del juego: sin valor real ni compras con dinero"
	_fair_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_fair_lbl.add_theme_font_size_override("font_size", 17)
	col.add_child(_fair_lbl)

	_pay_panel = _build_paytable()
	add_child(_pay_panel)

	visible = false
	visibility_changed.connect(func() -> void:
		if not visible:
			_abort())
	_refresh_ui()
	_show_initial()


func _process(delta: float) -> void:
	if not visible or _reel_nodes.size() < 3:
		return
	if _pack == "night":
		_process_night(minf(delta, 0.1))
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
	card.offset_top = 130
	card.offset_bottom = 130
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
	_pay_body.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(_pay_body)
	var pair := UiKit.small("Par (dos iguales) = recuperas la apuesta · Tres iguales la multiplican")
	_pay_rule = pair
	pair.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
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
	_pay_rule.text = "Par (dos iguales) = recuperas la apuesta · Tres iguales la multiplican"
	if _pack == "night":
		_pay_rule.text += "\nDe 22:00 a 05:00 los tríos pagan x2, y x3 de 00:00 a 03:00" \
				+ "\nHappy Hour: todo x2 durante %d s · 3 Billetes: lluvia de billetes" % int(HAPPY_TIME) \
				+ "\n3 Copas: bebida de la casa · 3 Diamantes: sala VIP · 3 Lunas: sesión de DJ"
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
	if _bet not in _bets():
		_bet = _bets()[0]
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
	_bet = _bets()[0]
	_stop_party()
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
	for amt: int in _bets():
		var bt := amt
		var c := UiKit.chip(("Ficha $%d" if _pack == "night" else "$%d") % bt, _bet == bt, func() -> void:
			if not _spinning:
				_bet = bt
				_refresh_ui(), p["accent"])
		c.add_theme_font_size_override("font_size", 22)
		_bet_row.add_child(c)
	_apply_theme()
	_layout_stage()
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
		_set_symbol(i, syms[i % syms.size()])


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
	_spin_id += 1
	var sid := _spin_id
	var night := _pack == "night"
	var bet := _bet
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
	var hour_m := hour_mult(int(Time.get_time_dict_from_system().get("hour", 12))) if night else 1
	var prize := spin_prize(finals, bet, hour_m, night and _happy_left > 0.0)
	_pending = prize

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
				_set_symbol(i, syms[_rng.randi_range(0, syms.size() - 1)])
				_reel_scroll_t[i] = 0.0
			elif step == stops[i]:
				_set_symbol(i, finals[i])
				# Freno físico: se pasa de largo y rebota amortiguado hasta el reposo.
				_reel_spinning[i] = false
				_reel_bounce_t[i] = 0.0
				Sfx.play("slot_tick", -2.0, 0.94 + i * 0.08)
		await get_tree().create_timer(SPIN_TICK).timeout
		if sid != _spin_id:
			return

	var a := str(finals[0]["id"])
	var b := str(finals[1]["id"])
	var c := str(finals[2]["id"])
	var msg := ""
	var win: Array[int] = []
	if a == b and b == c:
		msg = "¡JACKPOT x%d! +$%d" % [int(float(prize) / float(bet)), prize]
		win = [0, 1, 2]
		Sfx.play("slot_jackpot", 0.0)
	elif a == b or b == c or a == c:
		msg = "¡PAR! +$%d" % prize
		win = [0, 1]
		if b == c:
			win = [1, 2]
		elif a == c:
			win = [0, 2]
		Sfx.play("slot_win", -1.0)
	else:
		msg = "Casi · ¡tira otra vez!"

	if night:
		_add_euphoria()
	if win.size() == 3:
		_burst()
		if night:
			var extra := str(finals[0].get("perk", ""))
			if a == "7":
				_start_party()
			elif a == "cash":
				_show_win(win)
				await _bill_rain(prize, sid)
				if sid != _spin_id:
					return
				msg = "¡%d billetes! +$%d" % [_rain_hits, _pending]
				prize = _pending
			elif extra != "":
				if extra == "vip":
					set_vip(true)
				elif extra == "dj":
					_start_party()
				perk.emit(extra)
	_pending = 0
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


# --- Web, tema y colocación ---------------------------------------------------------

func _bets() -> Array[int]:
	var out: Array[int] = []
	out.assign(BETS[_pack] as Array)
	if _pack == "night" and _vip:
		out.append(VIP_BET)
	return out


func _set_symbol(i: int, sym: Dictionary) -> void:
	_reel_nodes[i].texture = sym["tex"]
	# Los sprites retro van en píxel puro; las fotos e iconos, suavizados.
	_reel_nodes[i].texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR if sym.get("smooth", false) else CanvasItem.TEXTURE_FILTER_NEAREST


## Pase de la sala VIP (premio de tres diamantes): ficha de $500 y rótulo dorado.
func set_vip(on: bool) -> void:
	if _vip == on:
		return
	_vip = on
	if is_node_ready():
		_refresh_ui()


func _apply_theme() -> void:
	var night := _pack == "night"
	var ink := Color("f5e9ff") if night else Color("3b2a1a")
	_bg.color = Color.BLACK if night else Color("fff8ec")
	var cs := StyleBoxFlat.new()
	cs.bg_color = Color("08080c") if night else Color("dfe6f0")
	cs.content_margin_left = 14
	cs.content_margin_right = 14
	cs.content_margin_top = 40
	cs.content_margin_bottom = 10
	cs.border_width_bottom = 2
	cs.border_color = Color("3a1457") if night else Color("b8c4d6")
	_chrome.add_theme_stylebox_override("panel", cs)
	var ad := StyleBoxFlat.new()
	ad.bg_color = Color("15121d") if night else Color.WHITE
	ad.set_corner_radius_all(30)
	ad.content_margin_left = 22
	ad.content_margin_right = 14
	_addr.add_theme_stylebox_override("panel", ad)
	_addr_lbl.text = "https://casino-xp.xp/%s" % ("club-noche" if night else "tragaperras")
	_addr_lbl.add_theme_color_override("font_color", Color("cdb7ea") if night else Color("4b5563"))
	_brand_lbl.text = ("SALA VIP" if _vip else "CLUB NOCHE") if night else "CASINO XP"
	_brand_lbl.add_theme_color_override("font_color", (GOLD if _vip else Color("ff5fc4")) if night else Color("c2410c"))
	_coins_lbl.add_theme_color_override("font_color", GOLD if night else Color("a16207"))
	_status_lbl.add_theme_color_override("font_color", Color("ffe788") if night else Color("b45309"))
	_hour_lbl.add_theme_color_override("font_color", Color("7fe7ff") if night else Color("92765a"))
	_fair_lbl.add_theme_color_override("font_color", Color(ink, 0.6))
	var st := StyleBoxFlat.new()
	st.bg_color = Color.BLACK if night else Color("ffe9c7")
	st.set_corner_radius_all(6 if night else 22)
	st.set_border_width_all(4)
	st.border_color = Color("d946ef") if night else Color("f0b45c")
	if night:
		st.shadow_color = Color(0.85, 0.27, 0.94, 0.35)
		st.shadow_size = 12
	_stage.add_theme_stylebox_override("panel", st)
	_glow.visible = night
	_meter.visible = night
	_refresh_hour()
	_back.queue_redraw()
	_crowd.queue_redraw()
	_meter.queue_redraw()


func _refresh_hour() -> void:
	if _pack != "night":
		_hour_lbl.text = "Tres iguales multiplican tu apuesta · Dos iguales la devuelven"
		return
	if _happy_left > 0.0:
		_hour_lbl.text = "¡HAPPY HOUR! Todos los premios x%d · %d s" % [HAPPY_MULT, ceili(_happy_left)]
		return
	var m := hour_mult(int(Time.get_time_dict_from_system().get("hour", 12)))
	_hour_lbl.text = "Hora de club: los tríos pagan x%d" % m if m > 1 else "De 22:00 a 05:00 los tríos pagan el doble o el triple"


## La máquina se apoya en la base del recuadro; de noche crece hasta llenar el ancho.
func _layout_stage() -> void:
	if _machine_wrap == null or _meter == null or _stage.size.x < 10.0:
		return
	var night := _pack == "night"
	var room := _stage.size - Vector2(20.0, 44.0)
	var k := minf(room.x / (MACHINE.x * 0.87), room.y / MACHINE.y)
	k = minf(k, 1.6 if night else 1.0)
	_machine_wrap.scale = Vector2.ONE * k
	# El dibujo (con la palanca) está centrado al 51,5 % del ancho del sprite.
	_machine_wrap.position = Vector2(_stage.size.x * 0.5 - MACHINE.x * 0.515 * k, _stage.size.y - 26.0 - MACHINE.y * k)
	_meter.position = Vector2(14.0, 14.0)
	_meter.size = Vector2(_stage.size.x - 28.0, 34.0)
	var mid := Vector2(_stage.size.x * 0.5, _machine_wrap.position.y + MACHINE.y * 0.5 * k)
	_sparks.position = mid
	_bills_fx.position = mid
	(_glow.material as ShaderMaterial).set_shader_parameter("aspect", _stage.size.x / maxf(_stage.size.y, 1.0))
	_back.queue_redraw()


## Día: rayos suaves de cartel. Noche: solo la base iluminada.
func _draw_back() -> void:
	var sz := _back.size
	var night := _pack == "night"
	var base := Rect2(4.0, sz.y - 30.0, sz.x - 8.0, 26.0)
	if not night:
		var c := Vector2(sz.x * 0.5, sz.y * 0.62)
		for i in 12:
			var a := TAU * float(i) / 12.0
			var far := sz.length()
			_back.draw_colored_polygon(PackedVector2Array([c, c + Vector2.from_angle(a) * far,
				c + Vector2.from_angle(a + TAU / 24.0) * far]), Color(1.0, 0.80, 0.45, 0.28))
		_back.draw_rect(base, Color("e08a1e"))
		return
	_back.draw_rect(base, Color("1a0b2b"))
	_back.draw_line(base.position, base.position + Vector2(base.size.x, 0.0), Color("22d3ee"), 3.0)


## Público del club, en silueta delante de la máquina: salta con los brazos en alto en la fiesta.
func _draw_crowd() -> void:
	if _pack != "night":
		return
	var sz := _crowd.size
	var floor_y := sz.y - 5.0
	var party := _party_t >= 0.0
	for i in 11:
		var x := sz.x * (float(i) + 0.5) / 11.0
		var jump := absf(sin(_phase * 3.0 + float(i) * 1.7)) * 26.0 if party else 0.0
		var y := sz.y - 62.0 - float(i % 3) * 10.0 - jump
		var tint := Color("3a1a5c") if i % 2 == 0 else Color("16365e")
		if party:
			_crowd.draw_line(Vector2(x - 17.0, y + 28.0), Vector2(x - 28.0, y - 26.0), tint, 10.0)
			_crowd.draw_line(Vector2(x + 17.0, y + 28.0), Vector2(x + 28.0, y - 26.0), tint, 10.0)
		_crowd.draw_circle(Vector2(x, y), 16.0, tint)
		_crowd.draw_rect(Rect2(x - 21.0, y + 17.0, 42.0, floor_y - y - 17.0), tint)


## Medidor de euforia: se llena con cada tirada y se vacía durante la Happy Hour.
func _draw_meter() -> void:
	var r := Rect2(Vector2.ZERO, _meter.size)
	var happy := _happy_left > 0.0
	var k := _happy_left / HAPPY_TIME if happy else float(_euphoria) / float(EUPHORIA_SPINS)
	var sb := StyleBoxFlat.new()
	sb.set_corner_radius_all(17)
	sb.bg_color = Color(0.0, 0.0, 0.0, 0.75)
	sb.set_border_width_all(2)
	sb.border_color = GOLD if happy else Color("a855f7")
	_meter.draw_style_box(sb, r)
	if k > 0.0:
		var fill := StyleBoxFlat.new()
		fill.set_corner_radius_all(14)
		fill.bg_color = GOLD if happy else Color("ff3fa4")
		_meter.draw_style_box(fill, Rect2(4.0, 4.0, maxf(28.0, (r.size.x - 8.0) * clampf(k, 0.0, 1.0)), r.size.y - 8.0))
	var txt := "HAPPY HOUR x%d" % HAPPY_MULT if happy else "EUFORIA %d/%d" % [_euphoria, EUPHORIA_SPINS]
	_meter.draw_string_outline(UiKit.font(), Vector2(0.0, 25.0), txt, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 20, 6, Color(0, 0, 0, 0.9))
	_meter.draw_string(UiKit.font(), Vector2(0.0, 25.0), txt, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 20, Color.WHITE)


# --- Premios ------------------------------------------------------------------------

## Multiplicador de los tríos de noche según el reloj: x2 de 22:00 a 05:00 y x3 de 00:00 a 03:00.
static func hour_mult(hour: int) -> int:
	if hour >= 0 and hour < 3:
		return 3
	return 2 if hour >= 22 or hour < 5 else 1


## Premio de una tirada: el trío multiplica la apuesta (y la hora de club); el par la devuelve.
static func spin_prize(reels: Array[Dictionary], bet: int, hour_m: int, happy: bool) -> int:
	var a := str(reels[0]["id"])
	var b := str(reels[1]["id"])
	var c := str(reels[2]["id"])
	var k := HAPPY_MULT if happy else 1
	if a == b and b == c:
		return bet * int(reels[0]["mult"]) * hour_m * k
	return bet * k if a == b or b == c or a == c else 0


func symbols(pack: String) -> Array:
	return _packs[pack]["syms"]


func _add_euphoria() -> void:
	if _happy_left > 0.0:
		return
	_euphoria += 1
	if _euphoria >= EUPHORIA_SPINS:
		_euphoria = 0
		_happy_left = HAPPY_TIME
		Sfx.play("slot_win", 0.0, 1.2)
	_refresh_hour()
	_meter.queue_redraw()


func _process_night(dt: float) -> void:
	_phase = fmod(_phase + dt * 1.4, TAU * 10.0)
	var mat := _glow.material as ShaderMaterial
	mat.set_shader_parameter("phase", _phase)
	if _happy_left > 0.0:
		var before := ceili(_happy_left)
		_happy_left = maxf(0.0, _happy_left - dt)
		if ceili(_happy_left) != before:
			_refresh_hour()
		_meter.queue_redraw()
	if _party_t >= 0.0:
		_party_t += dt
		mat.set_shader_parameter("party", clampf(minf(_party_t * 3.0, (PARTY_TIME - _party_t) * 2.0), 0.0, 1.0))
		_crowd.queue_redraw()
		if _party_t >= PARTY_TIME:
			_stop_party()
	if _rain.visible:
		_process_rain(dt)


## Premio mayor o sesión de DJ: las luces cambian de color, suena la música y el público salta.
func _start_party() -> void:
	_party_t = 0.0
	_burst()
	Sfx.set_loop("dance_beat", true, -4.0)


func _stop_party() -> void:
	if _party_t < 0.0:
		return
	_party_t = -1.0
	Sfx.set_loop("dance_beat", false)
	(_glow.material as ShaderMaterial).set_shader_parameter("party", 0.0)
	_crowd.queue_redraw()


## Chispas (y billetes, de noche) que saltan de la máquina con un trío.
func _burst() -> void:
	_sparks.restart()
	if _pack == "night":
		_bills_fx.restart()


func _make_burst(tex: Texture2D, amount: int) -> CPUParticles2D:
	var p := CPUParticles2D.new()
	p.emitting = false
	p.one_shot = true
	p.explosiveness = 0.9
	p.amount = maxi(6, int(float(amount) * float(Graphics.q()["particles"])))
	p.lifetime = 1.6
	p.direction = Vector2(0.0, -1.0)
	p.spread = 70.0
	p.gravity = Vector2(0.0, 760.0)
	p.initial_velocity_min = 380.0
	p.initial_velocity_max = 760.0
	if tex != null:
		p.texture = tex
		p.scale_amount_min = 0.22
		p.scale_amount_max = 0.36
		p.angular_velocity_min = -260.0
		p.angular_velocity_max = 260.0
	else:
		p.scale_amount_min = 5.0
		p.scale_amount_max = 10.0
		p.color = GOLD
	_stage.add_child(p)
	return p


# --- Lluvia de billetes (tres billetes) ---------------------------------------------

## Minijuego: tocar o deslizar sobre los billetes que caen. Cada uno suma un 10 % al bote.
func _bill_rain(prize: int, sid: int) -> void:
	_rain_hits = 0
	_rain_t = RAIN_TIME
	_rain_pos.resize(RAIN_BILLS)
	_rain_vel.resize(RAIN_BILLS)
	for i in RAIN_BILLS:
		_drop_bill(i, _rng.randf_range(-_stage.size.y, 0.0))
	_rain.visible = true
	while _rain_t > 0.0 and sid == _spin_id:
		_pending = prize + roundi(float(prize) * RAIN_STEP * float(mini(_rain_hits, RAIN_MAX)))
		_status_lbl.text = "¡Atrapa billetes! %d · +$%d" % [_rain_hits, _pending]
		await get_tree().process_frame
	_rain.visible = false


func _drop_bill(i: int, y: float) -> void:
	_rain_pos[i] = Vector2(_rng.randf_range(50.0, maxf(60.0, _stage.size.x - 50.0)), y)
	_rain_vel[i] = _rng.randf_range(260.0, 460.0)


func _process_rain(dt: float) -> void:
	_rain_t -= dt
	for i in _rain_pos.size():
		_rain_pos[i] += Vector2(0.0, _rain_vel[i] * dt)
		if _rain_pos[i].y > _stage.size.y + 60.0:
			_drop_bill(i, -60.0)
	_rain.queue_redraw()


func _draw_rain() -> void:
	_rain.draw_rect(Rect2(Vector2.ZERO, _rain.size), Color(0.0, 0.0, 0.0, 0.45))
	var tex := Catalog.icon("bill")
	for p in _rain_pos:
		_rain.draw_texture_rect(tex, Rect2(p - Vector2(56.0, 56.0), Vector2(112.0, 112.0)), false)


func _on_rain_input(e: InputEvent) -> void:
	var at := Vector2.INF
	if e is InputEventMouseButton and (e as InputEventMouseButton).pressed:
		at = (e as InputEventMouseButton).position
	elif e is InputEventMouseMotion and (e as InputEventMouseMotion).button_mask != 0:
		at = (e as InputEventMouseMotion).position
	if at == Vector2.INF:
		return
	for i in _rain_pos.size():
		if absf(_rain_pos[i].x - at.x) < 62.0 and absf(_rain_pos[i].y - at.y) < 46.0:
			_rain_hits += 1
			Sfx.play("coin", -6.0, 1.0 + 0.02 * float(mini(_rain_hits, 20)))
			_drop_bill(i, -60.0)
	_rain.accept_event()


## Al cerrar la web a mitad de una tirada se corta la animación y se cobra el premio.
func _abort() -> void:
	_spin_id += 1
	_auto_run += 1
	_auto_left = 0
	_spinning = false
	_rain.visible = false
	_rain_t = 0.0
	_stop_party()
	_lever_tex.texture = TEX_LEVER_UP
	if _pending > 0:
		var due := _pending
		_pending = 0
		bet_result.emit(due, "¡Premio cobrado! +$%d" % due)
