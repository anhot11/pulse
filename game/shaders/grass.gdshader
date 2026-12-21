shader_type spatial;
// Césped procedural en espacio del mundo (cero repetición de mosaico/tiles).
// Se oscurece y gana brillo suave cuando llueve.

uniform float wet : hint_range(0.0, 1.0) = 0.0;

float g_hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float g_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = g_hash(i);
	float b = g_hash(i + vec2(1.0, 0.0));
	float c = g_hash(i + vec2(0.0, 1.0));
	float d = g_hash(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

void fragment() {
	vec3 wp = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec2 p = wp.xz;
	// Tres escalas orgánicas de color (manchas amplias, mechones medios y briznas finas).
	float macro = g_noise(p * 0.55) * 0.65 + g_noise(p * 1.18 + vec2(4.1, 2.3)) * 0.35;
	float mid = g_noise(p * 3.4 + vec2(7.2, 1.5)) * 0.6 + g_noise(p * 6.9) * 0.4;
	float fine = g_noise(p * 26.0 + vec2(1.9, 5.4));
	float fw = fwidth(p.x * 26.0) + fwidth(p.y * 26.0);
	float blade_k = clamp(1.0 - fw * 0.45, 0.0, 1.0);

	vec3 c_dry = vec3(0.39, 0.62, 0.25);
	vec3 c_lush = vec3(0.24, 0.49, 0.19);
	vec3 c_moss = vec3(0.32, 0.55, 0.22);
	vec3 col = mix(c_lush, c_dry, smoothstep(0.28, 0.78, macro));
	col = mix(col, c_moss, mid * 0.35);
	col *= 0.88 + 0.22 * mix(0.5, fine, blade_k);
	// Césped húmedo por la lluvia: más oscuro y ligeramente reflectante.
	col *= mix(1.0, 0.58, wet);
	ALBEDO = col;
	ROUGHNESS = mix(0.92, 0.32, wet);
	SPECULAR = mix(0.18, 0.65, wet);
}
