class_name LoadingScreen
extends CanvasLayer
## Pantalla de carga: aparece en el primer fotograma con el mismo color que el splash de
## arranque (sin destellos ni pantallas en blanco) mientras main construye el mundo por
## pasos. Icono, nombre, una barra fina y el paso en curso; al terminar se desvanece.

signal finished

const BG := Color("fff6ec")
const BAR_W := 300.0

var _root: Control
var _icon: TextureRect
var _fill: Panel
var _step: Label
var _goal := 0.0
var _shown := 0.0
var _t := 0.0
var _closing := false


func _ready() -> void:
	layer = 100
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	# Bloquea los toques mientras carga.
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	var th := Theme.new()
	th.default_font = UiKit.font()
	_root.theme = th
	add_child(_root)
	var bg := ColorRect.new()
	bg.color = BG
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(bg)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(center)
	var box := VBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 18)
	center.add_child(box)
	_icon = TextureRect.new()
	_icon.texture = load("res://icon.svg")
	_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_icon.custom_minimum_size = Vector2(176, 176)
	_icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	box.add_child(_icon)
	var title := Label.new()
	title.text = "Pulse"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 78)
	title.add_theme_color_override("font_color", Color("ff6f5e"))
	box.add_child(title)

	# Barra de progreso sutil: carril crema y relleno coral, 8 px de alto.
	var track := Panel.new()
	track.custom_minimum_size = Vector2(BAR_W, 8)
	track.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var tsb := StyleBoxFlat.new()
	tsb.bg_color = Color("f1dccd")
	tsb.set_corner_radius_all(4)
	track.add_theme_stylebox_override("panel", tsb)
	box.add_child(track)
	_fill = Panel.new()
	_fill.position = Vector2.ZERO
	_fill.size = Vector2(0, 8)
	var fsb := tsb.duplicate() as StyleBoxFlat
	fsb.bg_color = UiKit.CORAL
	_fill.add_theme_stylebox_override("panel", fsb)
	track.add_child(_fill)
	_step = Label.new()
	_step.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_step.add_theme_font_size_override("font_size", 22)
	_step.add_theme_color_override("font_color", Color("b59d92"))
	box.add_child(_step)


func _process(delta: float) -> void:
	_t += delta
	# La barra avanza suave hacia el progreso real (nunca retrocede).
	_shown = move_toward(_shown, _goal, delta * 2.5)
	_fill.size = Vector2(maxf(8.0, BAR_W * _shown), 8.0)
	_icon.pivot_offset = _icon.size * 0.5
	var beat := 1.0 + maxf(0.0, sin(_t * 5.0)) * 0.035
	_icon.scale = Vector2(beat, beat)


## p en [0, 1] y el texto del paso en curso.
func set_progress(p: float, text := "") -> void:
	_goal = maxf(_goal, clampf(p, 0.0, 1.0))
	if text != "":
		_step.text = text


## Completa la barra y se desvanece; emite finished y se libera.
func finish(fade := 0.45) -> void:
	if _closing:
		return
	_closing = true
	_goal = 1.0
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tw := create_tween()
	tw.tween_property(self, "_shown", 1.0, 0.15)
	tw.tween_property(_root, "modulate:a", 0.0, fade).set_trans(Tween.TRANS_SINE)
	tw.tween_callback(func() -> void:
		finished.emit()
		queue_free())


func is_closing() -> bool:
	return _closing
