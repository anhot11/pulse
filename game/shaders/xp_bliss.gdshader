shader_type canvas_item;
// Fondo estilo Windows XP Bliss (cielo azul, nubes suaves y colina verde luminosa).

float h21(vec2 p) {
	// Hash aritmético: fract(sin(x) * 43758) pierde precisión en Mali.
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1.0, 0.0)), f.x),
		mix(h21(i + vec2(0.0, 1.0)), h21(i + vec2(1.0, 1.0)), f.x), f.y);
}

void fragment() {
	vec2 uv = UV;
	// Cielo azul vibrante típico de Windows XP.
	vec3 sky = mix(vec3(0.14, 0.45, 0.89), vec3(0.55, 0.78, 0.99), clamp(uv.y * 1.45, 0.0, 1.0));
	// Nubes blancas suaves.
	vec2 cp = vec2(uv.x * 3.8 + TIME * 0.015, uv.y * 5.0);
	float cl = smoothstep(0.52, 0.82, vnoise(cp) * 0.65 + vnoise(cp * 2.2) * 0.35);
	cl *= (1.0 - smoothstep(0.32, 0.66, uv.y));
	sky = mix(sky, vec3(0.98, 0.99, 1.0), cl * 0.78);
	// Colina principal verde y loma lejana.
	float hill_far = 0.64 - 0.07 * sin(uv.x * 4.2 + 0.8);
	float hill_near = 0.69 + 0.08 * sin(uv.x * 3.4 + 2.1);
	vec3 col = sky;
	if (uv.y > hill_far) {
		col = mix(vec3(0.32, 0.66, 0.16), vec3(0.49, 0.82, 0.24), clamp((uv.y - hill_far) * 4.0, 0.0, 1.0));
	}
	if (uv.y > hill_near) {
		float g = clamp((uv.y - hill_near) * 3.2, 0.0, 1.0);
		col = mix(vec3(0.45, 0.81, 0.18), vec3(0.20, 0.56, 0.09), g);
	}
	COLOR = vec4(col, 1.0);
}
