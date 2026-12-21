shader_type spatial;
render_mode unshaded, cull_disabled;
// Cielo exterior vivo visto por todas las ventanas y detrás del patio:
// degradado según la hora, nubes en movimiento, sol/luna, estrellas nocturnas,
// rayas finas de lluvia, granizo y destellos de relámpago.

uniform vec3 top_color : source_color = vec3(0.45, 0.70, 0.98);
uniform vec3 bottom_color : source_color = vec3(0.90, 0.96, 1.0);
uniform float rain = 0.0;
uniform float hail = 0.0;
uniform float flash = 0.0;
uniform float sky_bottom = 0.0;
uniform float sky_top = 4.6;

float sky_hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float sky_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = sky_hash(i);
	float b = sky_hash(i + vec2(1.0, 0.0));
	float c = sky_hash(i + vec2(0.0, 1.0));
	float d = sky_hash(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float clouds(vec2 p, float t) {
	vec2 q = vec2(p.x * 0.55 + t * 0.04, p.y * 0.9);
	float n = sky_noise(q) * 0.6 + sky_noise(q * 2.1 + vec2(4.2, 1.7)) * 0.3 + sky_noise(q * 4.3) * 0.1;
	return smoothstep(0.46, 0.78, n);
}

float rain_layer(vec2 p, float t, float density) {
	vec2 q = vec2(p.x * 22.0 + p.y * 2.2, p.y * 1.15 + t * 8.5);
	float col = floor(q.x);
	float h = sky_hash(vec2(col, 3.7));
	float y = q.y + h * 9.0;
	float cell = floor(y);
	float f = fract(y);
	float on = step(1.0 - density, sky_hash(vec2(col, cell)));
	float line = 1.0 - smoothstep(0.02, 0.12, abs(fract(q.x) - 0.5));
	float seg = smoothstep(0.0, 0.04, f) * (1.0 - smoothstep(0.06, 0.36, f));
	return line * seg * on;
}

float hail_layer(vec2 p, float t) {
	vec2 q = vec2(p.x * 10.0, p.y * 10.0 + t * 16.0);
	vec2 cell = floor(q);
	float h = sky_hash(cell);
	vec2 f = fract(q) - vec2(0.5 + (h - 0.5) * 0.5, 0.5);
	return (1.0 - smoothstep(0.06, 0.15, length(f))) * step(0.66, h);
}

void fragment() {
	vec3 wp = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float k = clamp((wp.y - sky_bottom) / max(sky_top - sky_bottom, 0.01), 0.0, 1.0);
	vec3 c = mix(bottom_color, top_color, pow(k, 0.85));
	float luma = dot(top_color, vec3(0.299, 0.587, 0.114));
	float night_amt = clamp(1.0 - luma * 3.0, 0.0, 1.0);
	vec2 p = vec2(wp.x + wp.z * 0.25, wp.y);

	// Nubes en movimiento claramente visibles también en las ventanas interiores.
	float cl = clouds(p, TIME) * smoothstep(0.0, 0.18, k);
	vec3 cl_col = mix(vec3(1.0, 0.99, 0.97), vec3(0.38, 0.43, 0.52), rain * 0.85);
	cl_col = mix(cl_col, vec3(0.18, 0.22, 0.34), night_amt * 0.8);
	c = mix(c, cl_col, cl * (0.68 + 0.28 * rain));
	// Halo cálido de sol en días despejados.
	if (night_amt < 0.3 && rain < 0.35) {
		float sun = smoothstep(0.58, 0.0, length(vec2(fract(p.x * 0.15) - 0.55, k - 0.48)));
		c = mix(c, vec3(1.0, 0.95, 0.78), sun * 0.32 * (1.0 - rain));
	}

	// Estrellas visibles a través de las ventanas cuando es de noche y no llueve.
	if (night_amt > 0.25 && rain < 0.4) {
		vec2 sp = floor(p * 18.0);
		float sh = sky_hash(sp);
		float tw = 0.6 + 0.4 * sin(TIME * 2.5 + sh * 40.0);
		float star = step(0.972, sh) * tw * smoothstep(0.35, 0.7, k);
		c += vec3(0.95, 0.95, 1.0) * star * night_amt * (1.0 - rain * 2.0);
	}

	// Lluvia exterior nítida en dos planos de profundidad.
	if (rain > 0.001) {
		float r = rain_layer(p, TIME, 0.58) + rain_layer(p * 1.65 + vec2(3.1, 0.0), TIME * 1.25, 0.42) * 0.65;
		c = mix(c, vec3(0.84, 0.91, 1.0), clamp(r, 0.0, 1.0) * 0.72 * rain);
	}
	if (hail > 0.001) {
		c = mix(c, vec3(0.97, 0.99, 1.0), hail_layer(p, TIME) * 0.88 * hail);
	}
	c = mix(c, vec3(0.96, 0.98, 1.0), clamp(flash, 0.0, 1.0) * 0.9);
	ALBEDO = c;
}
