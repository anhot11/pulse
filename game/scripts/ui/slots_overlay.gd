class_name SlotsOverlay
extends PanelContainer
## Máquina tragaperras inmersiva con palanca animada, 3 rodillos y 2 packs:
##  - Pack de Día: iconos diarios alegres (manzana, estrella, pelota, cupcake, sol, moneda).
##  - Pack de Noche: iconos nocturnos (panty `underwear`, luna, noche, vestido, estrella, moneda).
## 3 iguales pagan premio grande; 2 iguales devuelven premio menor.

signal bet_result(delta_coins: int, msg: String)
signal closed

const PACKS := {
	"day": {
		"name": "Día",
		"accent": Color("f0a038"),
		"bg": Color(1.0, 0.96, 0.89, 0.95),
		"icons": [
			{"id": "apple", "label": "Manzana", "mult": 8},
			{"id": "star", "label": "Estrella", "mult": 10},
			{"id": "ball", "label": "Pelota", "mult": 8},
			{"id": "cupcake", "label": "Cupcake", "mult": 10},
			{"id": "sun", "label": "Sol", "mult": 12},
			{"id": "coin", "label": "Moneda", "mult": 15},
		],
	},
	"night": {
		"name": "Noche",
		"accent": Color("b85ca8"),
		"bg": Color(0.14, 0.11, 0.24, 0.95),
		"icons": [
			{"id": "underwear", "label": "Panty", "mult": 15},
			{"id": "moon", "label": "Luna", "mult": 10},
			{"id": "night", "label": "Noche", "mult": 10},
			{"id": "dress", "label": "Vestido", "mult": 12},
			{"id": "star", "label": "Estrella", "mult": 8},
			{"id": "coin", "label": "Moneda", "mult": 15},
		],
	},
}

const BETS := [5, 10, 25]

var _pack := "day"
var _bet := 5
var _coins := 0
var _spinning := false
var _rng := RandomNumberGenerator.new()

var _coins_lbl: Label
var _pack_row: HBoxContainer
var _bet_row: HBoxContainer
var _reel_icons: Array[TextureRect] = []
var _reel_labels: Array[Label] = []
var _reel_frames: Array[PanelContainer] = []
var _status_lbl: Label
var _lever_btn: Button
var _lever_knob: Control
var _title_lbl: Label
var _current_ids: Array[String] = ["star", "star", "star"]


func _ready() -> void:
	_rng.randomize()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	offset_left = 24
	offset_right = -24
	offset_top = 34
	offset_bottom = -34
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 14)
	add_child(col)

	# Cabecera limpia con título, monedas y botón Salir.
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	_title_lbl = UiKit.title("Tragaperras", 32)
	_title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(_title_lbl)
	_coins_lbl = Label.new()
	_coins_lbl.add_theme_font_size_override("font_size", 28)
	_coins_lbl.add_theme_color_override("font_color", Color("e8a828"))
	head.add_child(_coins_lbl)
	var exit_btn := UiKit.chip("Salir", true, func() -> void:
		if not _spinning:
			closed.emit(), Color("d96b59"))
	exit_btn.size_flags_horizontal = Control.SIZE_SHRINK_END
	exit_btn.add_theme_font_size_override("font_size", 24)
	head.add_child(exit_btn)
	col.add_child(head)

	# Selector de Pack: Día / Noche.
	_pack_row = HBoxContainer.new()
	_pack_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_pack_row.add_theme_constant_override("separation", 12)
	col.add_child(_pack_row)

	# Máquina: 3 rodillos + palanca a la derecha.
	var machine_row := HBoxContainer.new()
	machine_row.alignment = BoxContainer.ALIGNMENT_CENTER
	machine_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	machine_row.add_theme_constant_override("separation", 14)
	col.add_child(machine_row)

	var reels_panel := PanelContainer.new()
	reels_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	reels_panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	reels_panel.add_theme_stylebox_override("panel", UiKit.glass(0.9, 28, 16))
	var reels_box := HBoxContainer.new()
	reels_box.alignment = BoxContainer.ALIGNMENT_CENTER
	reels_box.add_theme_constant_override("separation", 12)
	reels_panel.add_child(reels_box)
	for i in 3:
		var slot := PanelContainer.new()
		slot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slot.custom_minimum_size = Vector2(128, 180)
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(1, 1, 1, 0.96)
		sb.set_corner_radius_all(22)
		sb.border_color = Color("d8b98a")
		sb.set_border_width_all(4)
		sb.set_content_margin_all(12)
		slot.add_theme_stylebox_override("panel", sb)
		var vb := VBoxContainer.new()
		vb.alignment = BoxContainer.ALIGNMENT_CENTER
		vb.add_theme_constant_override("separation", 8)
		var icon := TextureRect.new()
		icon.custom_minimum_size = Vector2(96, 96)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		vb.add_child(icon)
		var lbl := Label.new()
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.add_theme_font_size_override("font_size", 21)
		lbl.add_theme_color_override("font_color", UiKit.INK)
		vb.add_child(lbl)
		slot.add_child(vb)
		reels_box.add_child(slot)
		_reel_frames.append(slot)
		_reel_icons.append(icon)
		_reel_labels.append(lbl)
	machine_row.add_child(reels_panel)

	# Palanca física a la derecha de los rodillos.
	var lever_col := VBoxContainer.new()
	lever_col.alignment = BoxContainer.ALIGNMENT_CENTER
	lever_col.custom_minimum_size = Vector2(90, 220)
	var track := ColorRect.new()
	track.color = Color(0.55, 0.55, 0.62, 0.55)
	track.custom_minimum_size = Vector2(14, 150)
	track.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	lever_col.add_child(track)
	var knob_wrap := Control.new()
	knob_wrap.custom_minimum_size = Vector2(68, 68)
	var knob := Panel.new()
	knob.custom_minimum_size = Vector2(64, 64)
	knob.size = Vector2(64, 64)
	knob.position = Vector2(2, -148)
	var ksb := StyleBoxFlat.new()
	ksb.bg_color = Color("e44848")
	ksb.set_corner_radius_all(32)
	ksb.border_color = Color.WHITE
	ksb.set_border_width_all(4)
	knob.add_theme_stylebox_override("panel", ksb)
	knob_wrap.add_child(knob)
	_lever_knob = knob
	lever_col.add_child(knob_wrap)
	machine_row.add_child(lever_col)

	# Mensaje de premio / estado.
	_status_lbl = Label.new()
	_status_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_lbl.add_theme_font_size_override("font_size", 28)
	_status_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_lbl.text = "¡Elige un pack y jala la palanca!"
	col.add_child(_status_lbl)

	# Apuesta.
	_bet_row = HBoxContainer.new()
	_bet_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_bet_row.add_theme_constant_override("separation", 10)
	col.add_child(_bet_row)

	# Botón principal para jalar la palanca.
	_lever_btn = Button.new()
	_lever_btn.text = "Jalar palanca"
	_lever_btn.custom_minimum_size = Vector2(320, 86)
	_lever_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_lever_btn.add_theme_font_size_override("font_size", 32)
	_lever_btn.pressed.connect(pull_lever)
	col.add_child(_lever_btn)

	# Tabla breve de premios.
	var info := UiKit.small("3 iguales: x8–x15 · 2 iguales: x2")
	info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	info.add_theme_font_size_override("font_size", 22)
	col.add_child(info)

	visible = false
	_apply_theme()


func open(coins: int, pack := "") -> void:
	_coins = coins
	if pack in PACKS:
		_pack = pack
	visible = true
	_status_lbl.text = "Pack %s · ¡Jala la palanca!" % PACKS[_pack]["name"]
	_apply_theme()
	_show_initial_reels()


func set_coins(coins: int) -> void:
	_coins = coins
	if _coins_lbl:
		_coins_lbl.text = "$ %d" % _coins


func set_pack(pack: String) -> void:
	if _spinning or not (pack in PACKS):
		return
	_pack = pack
	_status_lbl.text = "Pack %s listo" % PACKS[_pack]["name"]
	_apply_theme()
	_show_initial_reels()


func _apply_theme() -> void:
	var p: Dictionary = PACKS[_pack]
	var bg: Color = p["bg"]
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(34)
	sb.set_content_margin_all(20)
	sb.border_color = p["accent"]
	sb.set_border_width_all(4)
	add_theme_stylebox_override("panel", sb)

	var text_col := Color.WHITE if _pack == "night" else UiKit.INK
	_title_lbl.text = "Tragaperras · %s" % p["name"]
	_title_lbl.add_theme_color_override("font_color", text_col)
	_status_lbl.add_theme_color_override("font_color", text_col)
	_coins_lbl.text = "$ %d" % _coins

	UiKit.clear(_pack_row)
	for pk: String in ["day", "night"]:
		var pd: Dictionary = PACKS[pk]
		var b := UiKit.chip("Pack " + str(pd["name"]), _pack == pk, func() -> void: set_pack(pk), pd["accent"])
		b.add_theme_font_size_override("font_size", 24)
		_pack_row.add_child(b)

	UiKit.clear(_bet_row)
	var bl := Label.new()
	bl.text = "Apuesta:"
	bl.add_theme_font_size_override("font_size", 24)
	bl.add_theme_color_override("font_color", text_col)
	_bet_row.add_child(bl)
	for amt: int in BETS:
		var bt := amt
		var chip := UiKit.chip("%d" % bt, _bet == bt, func() -> void:
			if not _spinning:
				_bet = bt
				_apply_theme(), p["accent"])
		chip.add_theme_font_size_override("font_size", 23)
		_bet_row.add_child(chip)

	_lever_btn.disabled = _spinning or _coins < _bet


func _show_initial_reels() -> void:
	var list: Array = PACKS[_pack]["icons"]
	for i in 3:
		var entry: Dictionary = list[i % list.size()]
		_set_reel(i, entry)


func _set_reel(idx: int, entry: Dictionary) -> void:
	var id := str(entry["id"])
	_current_ids[idx] = id
	var icon := Catalog.icon(id)
	_reel_icons[idx].texture = icon
	_reel_labels[idx].text = str(entry["label"])


func pull_lever() -> void:
	if _spinning:
		return
	if _coins < _bet:
		_status_lbl.text = "No te alcanzan monedas (¡juega a la pelota!)"
		return
	_spinning = true
	_coins -= _bet
	bet_result.emit(-_bet, "")
	_coins_lbl.text = "$ %d" % _coins
	_lever_btn.disabled = true
	_status_lbl.text = "Girando…"

	# Animación de la palanca bajando y volviendo.
	if _lever_knob:
		var tw := create_tween()
		tw.tween_property(_lever_knob, "position:y", -36.0, 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.tween_property(_lever_knob, "position:y", -148.0, 0.28).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	Sfx.play("click", -2.0, 0.85)

	var list: Array = PACKS[_pack]["icons"]
	var final_entries: Array[Dictionary] = []
	for i in 3:
		final_entries.append(list[_rng.randi_range(0, list.size() - 1)])

	# 3 rodillos frenando en cascada (izquierdo -> centro -> derecho).
	var stop_steps := [8, 13, 18]
	for step in 19:
		for i in 3:
			if step < stop_steps[i]:
				_set_reel(i, list[_rng.randi_range(0, list.size() - 1)])
			elif step == stop_steps[i]:
				_set_reel(i, final_entries[i])
				Sfx.play("click_soft", -4.0, 0.95 + i * 0.16)
				var f := _reel_frames[i]
				f.pivot_offset = f.size * 0.5
				var ptw := create_tween()
				ptw.tween_property(f, "scale", Vector2(1.08, 1.08), 0.06)
				ptw.tween_property(f, "scale", Vector2.ONE, 0.1)
		await get_tree().create_timer(0.06).timeout

	var a := str(final_entries[0]["id"])
	var b := str(final_entries[1]["id"])
	var c := str(final_entries[2]["id"])
	var prize := 0
	var msg := ""
	if a == b and b == c:
		var mult := int(final_entries[0]["mult"])
		prize = _bet * mult
		msg = "¡JACKPOT x%d! +%d monedas" % [mult, prize]
		Sfx.play("ball", 0.0, 1.45)
	elif a == b or b == c or a == c:
		prize = _bet * 2
		msg = "¡Par! +%d monedas" % prize
		Sfx.play("ball", -2.0, 1.25)
	else:
		msg = "Sin premio esta vez · intenta otra vez"

	_spinning = false
	if prize > 0:
		_coins += prize
		_coins_lbl.text = "$ %d" % _coins
		bet_result.emit(prize, msg)
	_status_lbl.text = msg
	_lever_btn.disabled = _coins < _bet
