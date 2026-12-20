shader_type spatial;
// Azulejos procedurales en espacio del mundo (paredes y suelos), con juntas y
// ligera variación por pieza. Sirve para el baño y el frente de la cocina.
uniform vec3 tile_a : source_color = vec3(0.86, 0.93, 0.96);
uniform vec3 tile_b : source_color = vec3(0.78, 0.89, 0.94);
uniform vec3 grout : source_color = vec3(0.93, 0.94, 0.95);
uniform float tile_size = 0.2;
uniform float grout_w = 0.035;
uniform float rough = 0.22;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

void fragment() {
	vec3 wp = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 wn = abs((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec2 p = wn.y > 0.5 ? wp.xz : (wn.x > 0.5 ? wp.zy : wp.xy);
	vec2 q = p / tile_size;
	vec2 id = floor(q);
	vec2 f = fract(q);
	float h = hash(id);
	vec3 c = mix(tile_a, tile_b, h);
	float e = min(min(f.x, 1.0 - f.x), min(f.y, 1.0 - f.y));
	float g = 1.0 - smoothstep(grout_w * 0.5, grout_w, e);
	ALBEDO = mix(c, grout, g);
	ROUGHNESS = mix(rough, 0.85, g);
	SPECULAR = 0.5;
}
