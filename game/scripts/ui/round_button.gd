class_name RoundButton
extends BaseButton
## Botón circular con icono y etiqueta; se hunde al pulsar.

var icon: Texture2D
var color := Color.WHITE
var label := ""
var diameter := 116.0
var _press := 0.0
var _highlight := 0.0
var _t := 0.0


func _init(p_icon: Texture2D, p_color: Color, p_label: String, p_diameter := 116.0) -> void:
	icon = p_icon
	color = p_color
	label = p_label
	diameter = p_diameter
	custom_minimum_size = Vector2(p_diameter + 24, p_diameter + 44)
	focus_mode = Control.FOCUS_NONE
	action_mode = BaseButton.ACTION_MODE_BUTTON_RELEASE


func set_highlight(on: bool) -> void:
	_highlight = 1.0 if on else 0.0


func _process(delta: float) -> void:
	_t += delta
	var target := 1.0 if is_pressed() or button_pressed else 0.0
	_press = lerpf(_press, target, clampf(delta * 18.0, 0.0, 1.0))
	queue_redraw()


func _draw() -> void:
	var r := diameter * 0.5
	var c := Vector2(size.x * 0.5, r + 6)
	var squash := 1.0 - _press * 0.08
	var glow := _highlight * (0.5 + 0.5 * sin(_t * 5.0))
	if glow > 0.0:
		draw_circle(c, r + 10 * glow, Color(color, 0.35 * glow))
	draw_circle(c + Vector2(0, 6 - _press * 4), r * squash, color.darkened(0.25))
	draw_circle(c + Vector2(0, _press * 2), r * squash, color if not disabled else color.lerp(Color.GRAY, 0.6))
	draw_circle(c + Vector2(-r * 0.28, -r * 0.32 + _press * 2), r * 0.32 * squash, Color(1, 1, 1, 0.22))
	if icon:
		var s := diameter * 0.56 * squash
		draw_texture_rect(icon, Rect2(c + Vector2(0, _press * 2) - Vector2(s, s) * 0.5, Vector2(s, s)), false)
	if label != "":
		var font := get_theme_default_font()
		var fs := 24
		var w := font.get_string_size(label, HORIZONTAL_ALIGNMENT_CENTER, -1, fs).x
		draw_string(font, Vector2(c.x - w * 0.5, diameter + 38), label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color("5b4a44"))
