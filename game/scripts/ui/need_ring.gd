class_name NeedRing
extends Control
## Medidor circular con icono: verde/amarillo/rojo según el nivel, late cuando es crítico.

var icon: Texture2D
var color := Color.WHITE
var value := 1.0
var label := ""
var _shown := 1.0
var _t := 0.0


func _init(p_icon: Texture2D, p_color: Color, p_label: String) -> void:
	icon = p_icon
	color = p_color
	label = p_label
	custom_minimum_size = Vector2(118, 132)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return  # con el panel de Estados cerrado no cuesta nada
	_t += delta
	_shown = lerpf(_shown, value, 1.0 - exp(-delta * 6.0))
	queue_redraw()


func _draw() -> void:
	var r := 44.0
	var c := Vector2(size.x * 0.5, 50.0)
	var pulse := 1.0
	if value < 0.25:
		pulse = 1.0 + sin(_t * 8.0) * 0.06
	draw_circle(c + Vector2(0, 3), r + 4, Color(0.2, 0.1, 0.05, 0.10))
	draw_circle(c, r + 4, Color("fffaf4"))
	draw_arc(c, r - 3, 0, TAU, 64, Color(0, 0, 0, 0.07), 9.0, true)
	var level_color := color
	if _shown < 0.25:
		level_color = Color("ff5e5b")
	elif _shown < 0.5:
		level_color = color.lerp(Color("ffb547"), 0.5)
	var start := -PI * 0.5
	draw_arc(c, r - 3, start, start + TAU * clampf(_shown, 0.0, 1.0), 64, level_color, 9.0, true)
	if icon:
		var s := 46.0 * pulse
		draw_texture_rect(icon, Rect2(c - Vector2(s, s) * 0.5, Vector2(s, s)), false)
	var font := get_theme_default_font()
	var text := "%d%%" % roundi(_shown * 100.0)
	var fs := 22
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, -1, fs).x
	draw_string(font, Vector2(c.x - w * 0.5, 124), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color("5b4a44"))
