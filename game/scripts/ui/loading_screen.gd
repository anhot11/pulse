class_name LoadingScreen
extends CanvasLayer
## Pantalla de carga: aparece en el primer fotograma con el mismo color que el splash de
## arranque (sin destellos ni pantallas en blanco) mientras main construye el mundo por
## pasos, sobre un degradado cálido que nace de ese color. Icono con halo, nombre, barra
## redondeada con brillo y el paso en curso; al terminar se desvanece.

signal finished

const BG := Color("fff6ec")
const BAR_W := 320.0
const BAR_H := 14.0
const ICON := 176.0
const HALO := 460.0

var _root: Control
var _icon: TextureRect
var _halo: TextureRect
var _fill: Panel
var _step: Label
var _pct: Label
var _goal := 0.0
var _shown := 0.0
var _t := 0.0
var _closing := false


func _ready() -> void:
	layer = 100
	UiKit.sync_canvas(get_window())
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
	# Degradado vertical: arriba el color del splash (transición limpia), abajo melocotón.
	var grad := _gradient_rect([BG, BG, Color("ffe6d2"), Color("ffd6bd")], [0.0, 0.3, 0.8, 1.0])
	grad.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(grad)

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
	# El hueco reserva el tamaño del icono; el halo radial lo desborda por detrás.
	var slot := Control.new()
	slot.custom_minimum_size = Vector2(ICON, ICON)
	slot.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(slot)
	_halo = _gradient_rect([Color(1.0, 0.72, 0.5, 0.62), Color(1.0, 0.8, 0.62, 0.26), Color(1.0, 0.86, 0.72, 0.0)], [0.0, 0.5, 1.0], true)
	_halo.size = Vector2(HALO, HALO)
	_halo.position = Vector2(ICON - HALO, ICON - HALO) * 0.5
	_halo.pivot_offset = Vector2(HALO, HALO) * 0.5
	slot.add_child(_halo)
	_icon.size = Vector2(ICON, ICON)
	slot.add_child(_icon)
	var title := Label.new()
	title.text = "Pulse"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_override("font", _spaced(900, 3))
	title.add_theme_font_size_override("font_size", 82)
	title.add_theme_color_override("font_color", Color("f2634f"))
	title.add_theme_color_override("font_shadow_color", Color(0.72, 0.3, 0.16, 0.16))
	title.add_theme_constant_override("shadow_offset_x", 0)
	title.add_theme_constant_override("shadow_offset_y", 4)
	title.add_theme_constant_override("shadow_outline_size", 6)
	box.add_child(title)

	# Barra redondeada: carril crema con filo, relleno coral con resplandor y brillo.
	var track := Panel.new()
	track.custom_minimum_size = Vector2(BAR_W, BAR_H)
	track.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var tsb := StyleBoxFlat.new()
	tsb.bg_color = Color(1.0, 0.98, 0.95, 0.85)
	tsb.border_color = Color(0.85, 0.62, 0.5, 0.3)
	tsb.set_border_width_all(1)
	tsb.set_corner_radius_all(int(BAR_H * 0.5))
	track.add_theme_stylebox_override("panel", tsb)
	box.add_child(track)
	_fill = Panel.new()
	_fill.position = Vector2.ZERO
	_fill.size = Vector2(BAR_H, BAR_H)
	var fsb := StyleBoxFlat.new()
	fsb.bg_color = UiKit.CORAL
	fsb.set_corner_radius_all(int(BAR_H * 0.5))
	fsb.shadow_color = Color(1.0, 0.48, 0.35, 0.32)
	fsb.shadow_size = 8
	_fill.add_theme_stylebox_override("panel", fsb)
	track.add_child(_fill)
	# Reflejo claro en la mitad superior: sigue el ancho del relleno por anclas.
	var gloss := Panel.new()
	gloss.anchor_right = 1.0
	gloss.offset_left = 5.0
	gloss.offset_right = -5.0
	gloss.offset_top = 3.0
	gloss.offset_bottom = 6.0
	gloss.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var gsb := StyleBoxFlat.new()
	gsb.bg_color = Color(1.0, 0.93, 0.86, 0.55)
	gsb.set_corner_radius_all(2)
	gloss.add_theme_stylebox_override("panel", gsb)
	_fill.add_child(gloss)
	_step = Label.new()
	_step.custom_minimum_size = Vector2(BAR_W + 120.0, 0.0)
	_step.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_step.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_step.add_theme_font_override("font", _spaced(650, 1))
	_step.add_theme_font_size_override("font_size", 23)
	_step.add_theme_color_override("font_color", Color("94756a"))
	box.add_child(_step)
	_pct = Label.new()
	_pct.text = "0%"
	_pct.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_pct.add_theme_font_override("font", _spaced(650, 1))
	_pct.add_theme_font_size_override("font_size", 16)
	_pct.add_theme_color_override("font_color", Color("b3968b"))
	box.add_child(_pct)


## TextureRect con degradado (vertical o radial): una textura pequeña, sin shaders.
func _gradient_rect(colors: Array[Color], offsets: Array[float], radial := false) -> TextureRect:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array(offsets)
	g.colors = PackedColorArray(colors)
	var t := GradientTexture2D.new()
	t.gradient = g
	t.width = 128 if radial else 4
	t.height = 128 if radial else 256
	if radial:
		t.fill = GradientTexture2D.FILL_RADIAL
		t.fill_from = Vector2(0.5, 0.5)
		t.fill_to = Vector2(1.0, 0.5)
	else:
		t.fill_from = Vector2.ZERO
		t.fill_to = Vector2(0.0, 1.0)
	var r := TextureRect.new()
	r.texture = t
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_SCALE
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


## Nunito con otro peso y algo de aire entre letras.
func _spaced(weight: int, px: int) -> FontVariation:
	var f := FontVariation.new()
	f.base_font = UiKit.font().base_font
	f.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): weight}
	f.set_spacing(TextServer.SPACING_GLYPH, px)
	return f


func _process(delta: float) -> void:
	_t += delta
	# La barra avanza suave hacia el progreso real (nunca retrocede).
	var speed := maxf(2.5, absf(_goal - _shown) * 5.0)
	_shown = move_toward(_shown, _goal, delta * speed)
	_fill.size = Vector2(maxf(BAR_H, BAR_W * _shown), BAR_H)
	if _pct:
		_pct.text = "%d%%" % roundi(_shown * 100.0)
	_icon.pivot_offset = _icon.size * 0.5
	var beat := 1.0 + maxf(0.0, sin(_t * 5.0)) * 0.035
	_icon.scale = Vector2(beat, beat)
	var breathe := 0.5 + 0.5 * sin(_t * 1.8)
	_halo.scale = Vector2.ONE * lerpf(0.94, 1.05, breathe)
	_halo.modulate.a = lerpf(0.72, 1.0, breathe)


## p en [0, 1] y el texto del paso en curso.
func set_progress(p: float, text := "") -> void:
	_goal = maxf(_goal, clampf(p, 0.0, 1.0))
	if text != "":
		_step.text = text
	if _pct:
		_pct.text = "%d%%" % roundi(maxf(_shown, _goal) * 100.0)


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
