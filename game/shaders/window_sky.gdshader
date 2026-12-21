shader_type spatial;
render_mode unshaded, cull_disabled;
// Cielo exterior visto por las ventanas (y detrás del porche). Degradado vertical
// en espacio del mundo, de modo que todas las ventanas muestran el mismo cielo, más
// la lluvia o el granizo que caen FUERA de la casa y el destello de los relámpagos.

uniform vec3 top_color : source_color = vec3(0.61, 0.78, 1.0);
uniform vec3 bottom_color : source_color = vec3(0.92, 0.96, 1.0);
uniform float rain = 0.0;   // 0..1: rayas de lluvia
uniform float hail = 0.0;   // 0..1: bolitas de granizo
uniform float flash = 0.0;  // 0..1: relámpago
uniform float sky_bottom = 0.6;  // alturas (m) del degradado
uniform float sky_top = 3.6;

float sky_hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

// Rayas finas que caen algo inclinadas; columnas de unos 4 cm.
float rain_layer(vec2 p, float t, float density) {
	vec2 q = vec2(p.x * 24.0 + p.y * 1.5, p.y * 1.2 + t * 7.5);
	float col = floor(q.x);
	float h = sky_hash(vec2(col, 3.7));
	float y = q.y + h * 9.0;
	float cell = floor(y);
	float f = fract(y);
	float on = step(1.0 - density, sky_hash(vec2(col, cell)));
	float line = 1.0 - smoothstep(0.03, 0.16, abs(fract(q.x) - 0.5));
	float seg = smoothstep(0.0, 0.05, f) * (1.0 - smoothstep(0.05, 0.32, f));
	return line * seg * on;
}

// Granizo: bolitas que caen más rápido y algo desordenadas.
float hail_layer(vec2 p, float t) {
	vec2 q = vec2(p.x * 9.0, p.y * 9.0 + t * 16.0);
	vec2 cell = floor(q);
	float h = sky_hash(cell);
	vec2 f = fract(q) - vec2(0.5 + (h - 0.5) * 0.5, 0.5);
	return (1.0 - smoothstep(0.08, 0.16, length(f))) * step(0.62, h);
}

void fragment() {
	vec3 wp = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float k = clamp((wp.y - sky_bottom) / max(sky_top - sky_bottom, 0.01), 0.0, 1.0);
	vec3 c = mix(bottom_color, top_color, k);
	vec2 p = vec2(wp.x + wp.z * 0.3, wp.y);
	if (rain > 0.001) {
		float r = rain_layer(p, TIME, 0.55) + rain_layer(p * 1.7 + vec2(3.1, 0.0), TIME * 1.2, 0.35) * 0.6;
		c = mix(c, vec3(0.86, 0.9, 0.96), clamp(r, 0.0, 1.0) * 0.55 * rain);
	}
	if (hail > 0.001) {
		c = mix(c, vec3(0.97, 0.98, 1.0), hail_layer(p, TIME) * 0.85 * hail);
	}
	c = mix(c, vec3(0.95, 0.97, 1.0), clamp(flash, 0.0, 1.0) * 0.85);
	ALBEDO = c;
}
