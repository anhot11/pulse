class_name TvOverlay
extends PanelContainer
## Modo TV inmersivo: oculta el HUD principal y muestra canales ficticios con un botón
## discreto Salir y cambio de canal.

signal channel_changed(channel_id: String)
signal closed

const CHANNELS := [
	{"id": "news", "name": "1 · Noticias Pulse", "color": Color("27496d"), "text": "ÚLTIMA HORA: El barrio celebra la inauguración del nuevo patio con macetas."},
	{"id": "music", "name": "2 · Música Lo-Fi", "color": Color("4b3b6b"), "text": "♪  Suaves acordes para relajarse en la sala  ♪"},
	{"id": "weather", "name": "3 · El Clima", "color": Color("2c6e7f"), "text": "Consulta el botón de Clima para ver día, atardecer, noche, lluvia, tormenta o granizo."},
	{"id": "series", "name": "4 · Serie Favorita", "color": Color("7a3e48"), "text": "Capítulo 12: «La maceta secreta del patio» — ¡En emisión!"},
]

var _idx := 0
var _bg: ColorRect
var _ch_lbl: Label
var _text_lbl: Label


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

	var head := HBoxContainer.new()
	_ch_lbl = UiKit.title("", 30)
	_ch_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_ch_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(_ch_lbl)
	var exit_btn := UiKit.chip("Salir", true, func() -> void: closed.emit(), Color("d96b59"))
	exit_btn.size_flags_horizontal = Control.SIZE_SHRINK_END
	head.add_child(exit_btn)
	root.add_child(head)

	var screen := PanelContainer.new()
	screen.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_bg = ColorRect.new()
	_bg.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_bg.size_flags_vertical = Control.SIZE_EXPAND_FILL
	screen.add_child(_bg)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_bg.add_child(center)
	_text_lbl = Label.new()
	_text_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_text_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text_lbl.custom_minimum_size = Vector2(520, 0)
	_text_lbl.add_theme_font_size_override("font_size", 32)
	_text_lbl.add_theme_color_override("font_color", Color.WHITE)
	center.add_child(_text_lbl)
	root.add_child(screen)

	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 8)
	for i in CHANNELS.size():
		var idx := i
		bar.add_child(UiKit.chip("CH %d" % (i + 1), false, func() -> void: set_channel(idx), Color("5b7fd6")))
	root.add_child(bar)
	visible = false
	_apply()


func open() -> void:
	visible = true
	_apply()


func set_channel(idx: int) -> void:
	_idx = posmod(idx, CHANNELS.size())
	_apply()
	channel_changed.emit(str(CHANNELS[_idx]["id"]))


func current_channel() -> String:
	return str(CHANNELS[_idx]["id"])


func _apply() -> void:
	var ch: Dictionary = CHANNELS[_idx]
	_ch_lbl.text = str(ch["name"])
	_bg.color = ch["color"]
	_text_lbl.text = str(ch["text"])
