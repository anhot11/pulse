shader_type spatial;
// Pared con degradado vertical suave y zócalo.
uniform vec3 top_color : source_color = vec3(0.99, 0.87, 0.80);
uniform vec3 bottom_color : source_color = vec3(0.96, 0.74, 0.66);
uniform vec3 trim_color : source_color = vec3(1.0, 0.97, 0.93);
uniform float trim_height = 0.16;

void fragment() {
	vec3 wp = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float t = clamp(wp.y / 3.2, 0.0, 1.0);
	vec3 c = mix(bottom_color, top_color, t);
	float trim = step(wp.y, trim_height);
	float line = smoothstep(0.012, 0.0, abs(wp.y - trim_height));
	c = mix(c, trim_color, trim);
	c *= 1.0 - line * 0.25;
	ALBEDO = c;
	ROUGHNESS = 0.9;
}
