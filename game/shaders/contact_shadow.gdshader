shader_type spatial;
// Sombra de contacto falsa: disco con degradado bajo los pies.
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

uniform float strength : hint_range(0.0, 1.0) = 0.55;
uniform vec3 shadow_color : source_color = vec3(0.16, 0.10, 0.08);

void fragment() {
	float d = length(UV - vec2(0.5)) * 2.0;
	float a = 1.0 - smoothstep(0.0, 1.0, d);
	ALBEDO = shadow_color;
	ALPHA = a * a * strength;
}
