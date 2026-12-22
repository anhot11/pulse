shader_type spatial;
render_mode unshaded, cull_disabled;
// Cielo exterior vivo visto por TODAS las ventanas y detrás del patio:
// degradado según la hora, horizonte suave en ventanas interiores, nubes en
// movimiento, sol/luna, estrellas nocturnas, rayas de lluvia, granizo y relámpagos.

uniform vec3 top_color : source_color = vec3(0.45, 0.70, 0.98);
uniform vec3 bottom_color : source_color = vec3(0.90, 0.96, 1.0);
uniform float rain = 0.0;
uniform float hail = 0.0;
uniform float flash = 0.0;
uniform float sky_bottom = 0.0;
uniform float sky_top = 4.6;

// Hash sin sin(): fract(sin(x) * 43758) pierde precisión en Mali con argumentos grandes
// (bloques y bandas en las nubes). Mismo hash12 que la tela.
float sky_hash(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

// Ruido de valor con red periódica de 256 celdas: el desplazamiento del viento se puede
// envolver sin saltos y los argumentos nunca crecen hasta perder precisión.
float sky_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	vec2 i0 = mod(i, 256.0);
	vec2 i1 = mod(i + 1.0, 256.0);
	float a = sky_hash(i0);
	float b = sky_hash(vec2(i1.x, i0.y));
	float c = sky_hash(vec2(i0.x, i1.y));
	float d = sky_hash(i1);
	return clamp(mix(mix(a, b, f.x), mix(c, d, f.x), f.y), 0.0, 1.0);
}

float clouds(vec2 p, float t, float freq, out float raw_n) {
	float tx = t * 0.055;
	vec2 q = vec2(p.x * freq, p.y * (freq * 1.15));
	float n = sky_noise(q + vec2(mod(tx, 256.0), 0.0)) * 0.58
			+ sky_noise(q * 2.2 + vec2(4.2 + mod(tx * 2.2, 256.0), 1.7)) * 0.28
			+ sky_noise(q * 4.5 + vec2(mod(tx * 4.5, 256.0), 0.0)) * 0.14;
	raw_n = n;
	return smoothstep(0.36, 0.63, n);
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
	float span = max(sky_top - sky_bottom, 0.01);
	bool is_win = span < 4.0;
	float k = clamp((wp.y - sky_bottom) / span, 0.0, 1.0);
	vec3 c = mix(bottom_color, top_color, pow(max(k, 0.0), 0.85));
	float luma = dot(top_color, vec3(0.299, 0.587, 0.114));
	float night_amt = clamp(1.0 - luma * 3.0, 0.0, 1.0);
	// Atardecer: el horizonte cálido (rojo > azul) tiñe el halo del sol y la bruma.
	float warm = clamp((bottom_color.r - bottom_color.b) * 2.5, 0.0, 1.0) * (1.0 - night_amt);
	// Bruma luminosa pegada al horizonte: transición suave cielo-tierra (de día y al
	// atardecer; de noche casi nada).
	float haze = (1.0 - smoothstep(0.0, is_win ? 0.42 : 0.3, k)) * (1.0 - night_amt * 0.85);
	vec3 haze_col = mix(bottom_color * 1.05 + vec3(0.03), vec3(1.0, 0.78, 0.55), warm * 0.6);
	c = mix(c, min(haze_col, vec3(1.0)), haze * 0.28);
	vec2 p = vec2(wp.x + wp.z * 0.25, wp.y);

	// Nubes bien definidas (mayor frecuencia en ventanas interiores de ~1 m).
	float cfreq = is_win ? 1.55 : 0.48;
	float cl_n = 0.0;
	float cl = clouds(p, TIME, cfreq, cl_n) * smoothstep(is_win ? 0.16 : 0.05, is_win ? 0.36 : 0.22, k);
	float cl_lit = smoothstep(0.46, 0.72, cl_n);
	vec3 cl_col = mix(vec3(0.84, 0.90, 0.98), vec3(1.0, 0.99, 0.97), cl_lit);
	cl_col = mix(cl_col, vec3(0.32, 0.37, 0.46), rain * 0.88);
	cl_col = mix(cl_col, vec3(0.18, 0.22, 0.34), night_amt * 0.82);
	c = mix(c, cl_col, cl * (0.86 + 0.14 * rain));

	// Disco solar cálido de día o luna suave de noche.
	if (rain < 0.45) {
		float ox = is_win ? (fract(wp.x * 0.35 + 0.2) - 0.65) * 1.4 : (fract(p.x * 0.12) - 0.58);
		float d_orb = length(vec2(ox, k - (is_win ? 0.68 : 0.52)));
		if (night_amt < 0.3) {
			float sun_disc = smoothstep(0.16, 0.05, d_orb);
			// Halo en dos capas (núcleo y corona amplia) que se apaga antes del salto de
			// fract() en el borde de cada repetición: sin cortes.
			float fade = 1.0 - smoothstep(0.26, 0.4, d_orb);
			float sun_halo = (exp(-d_orb * d_orb * 14.0) * 0.75 + exp(-d_orb * 4.5) * 0.25) * fade;
			vec3 halo_col = mix(vec3(1.0, 0.95, 0.76), vec3(1.0, 0.66, 0.38), warm);
			float sun_k = clamp(1.0 - rain * 2.0, 0.0, 1.0);
			c = mix(c, halo_col, clamp(sun_halo * (0.34 + 0.16 * warm), 0.0, 1.0) * sun_k);
			c = mix(c, mix(vec3(1.0, 0.98, 0.88), vec3(1.0, 0.86, 0.62), warm), sun_disc * 0.92 * sun_k);
		} else {
			float moon = smoothstep(0.12, 0.06, d_orb);
			c = mix(c, vec3(0.95, 0.96, 0.88), moon * night_amt * (1.0 - rain * 2.0));
		}
	}

	// Estrellas circulares suaves visibles de noche y sin lluvia.
	if (night_amt > 0.25 && rain < 0.4) {
		float sfreq = is_win ? 18.0 : 11.0;
		vec2 sg = p * sfreq;
		vec2 sp = floor(sg);
		float sh = sky_hash(sp);
		vec2 off = vec2(sky_hash(sp + vec2(17.3, 4.1)), sky_hash(sp + vec2(3.7, 29.1))) * 0.5 - vec2(0.25);
		float d_star = length(fract(sg) - vec2(0.5) - off);
		float tw = 0.6 + 0.4 * sin(TIME * 2.5 + sh * 40.0);
		float dot_s = smoothstep(0.22, 0.04, d_star);
		float star = step(0.955, sh) * dot_s * tw * smoothstep(0.24, 0.56, k);
		c += vec3(0.96, 0.97, 1.0) * star * night_amt * (1.0 - rain * 2.0);
	}

	// Silueta suave de colina lejana al pie de las ventanas interiores.
	if (is_win) {
		float hill = 0.13 + 0.04 * sin(wp.x * 2.4 + 0.9) + 0.025 * cos(wp.x * 5.2);
		if (k < hill) {
			vec3 hcol = mix(vec3(0.26, 0.48, 0.24), vec3(0.08, 0.13, 0.20), night_amt * 0.85);
			hcol = mix(hcol, vec3(0.24, 0.30, 0.34), rain * 0.45);
			c = hcol;
		}
	}

	// Lluvia exterior nítida en dos planos de profundidad.
	if (rain > 0.001) {
		float r = rain_layer(p, TIME, 0.62) + rain_layer(p * 1.65 + vec2(3.1, 0.0), TIME * 1.25, 0.45) * 0.65;
		c = mix(c, vec3(0.86, 0.92, 1.0), clamp(r, 0.0, 1.0) * 0.78 * rain);
	}
	if (hail > 0.001) {
		c = mix(c, vec3(0.97, 0.99, 1.0), hail_layer(p, TIME) * 0.9 * hail);
	}
	c = mix(c, vec3(0.96, 0.98, 1.0), clamp(flash, 0.0, 1.0) * 0.9);
	ALBEDO = c;
}
