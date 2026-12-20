// Pelo, cejas y pestañas recoloreables: el color elegido se modula con la luminancia
// relativa de la textura original (en sRGB), así conserva mechones y brillos.
uniform sampler2D tex : source_color, filter_linear_mipmap, repeat_enable;
uniform vec4 hair_color : source_color = vec4(0.25, 0.15, 0.08, 1.0);
uniform bool natural = true;
uniform float lum_ref = 0.15;
uniform float scissor = 0.3;
uniform float rough = 0.6;
uniform float spec = 0.3;

void fragment() {
	vec4 t = texture(tex, UV);
	vec3 c = t.rgb;
	if (!natural) {
		vec3 s = pow(max(t.rgb, vec3(0.0)), vec3(1.0 / 2.2));
		float ratio = clamp(dot(s, vec3(0.299, 0.587, 0.114)) / lum_ref, 0.0, 2.2);
		c = hair_color.rgb * pow(ratio, 2.2);
	}
	ALBEDO = c;
	ROUGHNESS = rough;
	SPECULAR = spec;
	ALPHA = t.a;
#ifndef BLEND
	ALPHA_SCISSOR_THRESHOLD = scissor;
#endif
}
