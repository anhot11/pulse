shader_type spatial;
// Suelo de tablones de madera procedural (sin texturas).
uniform vec3 wood_a : source_color = vec3(0.78, 0.56, 0.38);
uniform vec3 wood_b : source_color = vec3(0.66, 0.44, 0.28);
uniform float plank_width = 0.22;
uniform float plank_length = 1.4;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

void fragment() {
	vec3 wp = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float row = floor(wp.x / plank_width);
	float off = hash(vec2(row, 3.0)) * plank_length;
	float col = floor((wp.z + off) / plank_length);
	float id = hash(vec2(row, col));
	vec2 f = vec2(fract(wp.x / plank_width), fract((wp.z + off) / plank_length));
	float grain = sin(wp.z * 38.0 + sin(wp.x * 9.0 + id * 6.0) * 2.0) * 0.5 + 0.5;
	vec3 c = mix(wood_a, wood_b, id * 0.7 + grain * 0.3);
	float seam = smoothstep(0.0, 0.04, f.x) * smoothstep(1.0, 0.96, f.x) * smoothstep(0.0, 0.01, f.y) * smoothstep(1.0, 0.99, f.y);
	ALBEDO = c * mix(0.6, 1.0, seam);
	ROUGHNESS = mix(0.45, 0.7, grain);
	SPECULAR = 0.4;
}
