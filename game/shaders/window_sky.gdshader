shader_type spatial;
render_mode unshaded, cull_disabled;
// Cielo exterior vivo visto por TODAS las ventanas y detrás del patio:
// degradado según la hora, horizonte suave en ventanas interiores, nubes en
// movimiento, sol/luna, estrellas nocturnas, rayas de lluvia, granizo y relámpagos.

uniform vec3 top_color : source_color = vec3(0.50, 0.70, 0.92);
uniform vec3 bottom_color : source_color = vec3(0.90, 0.95, 0.99);
uniform float rain = 0.0;
uniform float hail = 0.0;
uniform float flash = 0.0;
uniform float sky_bottom = 0.0;
uniform float sky_top = 4.6;
// Detalle de nubes: < 0.25 = 1 capa barata (Ultra Bajo); 0.5 = 2 capas; 1.0 = 3 capas FBM parallax.
uniform float cloud_detail = 1.0;

// Hash sin sin(): fract(sin(x) * 43758) pierde precisión en Mali con argumentos grandes
// (bloques y bandas en las nubes). Mismo hash12 que la tela.
float sky_hash(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

// Red periódica de 128 celdas y deriva de 128 celdas por vuelta de TIME (el motor lo reinicia
// cada 3600 s): cada capa avanza un múltiplo entero de la red y el reinicio no da saltos.
const float CLOUD_GRID = 128.0;
const float CLOUD_DRIFT = 128.0 / 3600.0;

// Ruido de valor: las 4 esquinas comparten el hash de fila y columna en un solo vec4
// (bastante menos aritmética que 4 llamadas a sky_hash, sin sin() ni argumentos grandes).
float sky_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = p - i;
	f = f * f * (3.0 - 2.0 * f);
	vec4 g = mod(vec4(i, i + vec2(1.0)), CLOUD_GRID);
	g = 17.0 * fract(g * 0.3183099 + vec4(0.71, 0.113, 0.71, 0.113));
	vec4 h = fract(g.xzxz * g.yyww * (g.xzxz + g.yyww));
	vec2 m = mix(h.xz, h.yw, f.x);
	return mix(m.x, m.y, f.y);
}

// Densidad de nubes 0 … 1. Evaluaciones de ruido por píxel: 1, 2 o 3 según cloud_detail
// (las ramas dependen de un uniform: el nivel bajo no calcula las capas que no usa).
float clouds(vec2 p, float t, float freq) {
	float drift = t * CLOUD_DRIFT;
	vec2 q = vec2(p.x * freq, p.y * (freq * 1.15));
	// Capa 1 (lejana, deriva lenta de viento).
	float n1 = sky_noise(q + vec2(drift, 0.0));
	if (cloud_detail < 0.25) {
		return n1;
	}
	// Capa 2 (media, parallax suave ligeramente distorsionado por la capa base).
	float n2 = sky_noise(q * 2.15 + vec2(4.2 + (n1 - 0.5) * 0.22 + drift * 2.0, 1.7));
	if (cloud_detail < 0.75) {
		return n1 * 0.66 + n2 * 0.34;
	}
	// Capa 3 (detalle fino de borde en FBM parallax, deriva más rápida).
	float n3 = sky_noise(q * 4.45 + vec2(11.3 + drift * 3.0, 3.1));
	return n1 * 0.56 + n2 * 0.29 + n3 * 0.15;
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
	// Cielo cubierto por lluvia o granizo (house.gd los envía repartidos: suman el total).
	float wet = clamp(rain + hail, 0.0, 1.0);
	float luma = dot(top_color, vec3(0.299, 0.587, 0.114));
	// Noche según el cenit. La tormenta de día también lo oscurece: con cielo cubierto se
	// exige mucho más negro para no confundirla con la noche.
	float night_amt = clamp(1.0 - luma * mix(3.4, 10.0, wet), 0.0, 1.0);
	float hill = is_win ? 0.13 + 0.04 * sin(wp.x * 2.4 + 0.9) + 0.025 * cos(wp.x * 5.2) : -1.0;
	vec2 p = vec2(wp.x + wp.z * 0.25, wp.y);
	vec3 c;
	if (k < hill) {
		// Silueta suave de colina lejana al pie de las ventanas interiores: tapa el cielo,
		// así que ahí no se calcula nada más.
		c = mix(vec3(0.26, 0.48, 0.24), vec3(0.08, 0.13, 0.20), night_amt * 0.85);
		c = mix(c, vec3(0.24, 0.30, 0.34), wet * 0.45);
	} else {
		c = mix(bottom_color, top_color, pow(max(k, 1e-5), 0.85));
		// Atardecer: el horizonte cálido (rojo > azul) tiñe el halo del sol y la bruma.
		float warm = clamp((bottom_color.r - bottom_color.b) * 2.5, 0.0, 1.0) * (1.0 - night_amt);
		// Desatura levemente el cenit diurno para que se sienta fotográfico y natural.
		float sky_luma = dot(c, vec3(0.299, 0.587, 0.114));
		float day_zenith = (1.0 - night_amt) * (1.0 - warm * 0.55) * smoothstep(0.18, 0.95, k);
		c = mix(c, vec3(sky_luma) * vec3(0.99, 1.0, 1.02), day_zenith * 0.24);
		// Bruma luminosa pegada al horizonte: transición suave cielo-tierra (de día y al
		// atardecer; de noche casi nada).
		float haze = (1.0 - smoothstep(0.0, is_win ? 0.42 : 0.3, k)) * (1.0 - night_amt * 0.85);
		vec3 haze_col = mix(bottom_color * 1.05 + vec3(0.03), vec3(1.0, 0.78, 0.55), warm * 0.6);
		c = mix(c, min(haze_col, vec3(1.0)), haze * 0.28);

		// Posición del astro calculada antes para iluminar el borde plateado de las nubes.
		float ox = is_win ? (fract(wp.x * 0.35 + 0.2) - 0.65) * 1.4 : (p.x * 0.12 - 0.58);
		// La altura usa la misma escala por metro que el ancho: disco redondo, no ovalado.
		float d_orb = length(vec2(ox, (k - (is_win ? 0.68 : 0.52)) * span * (is_win ? 0.49 : 0.12)));

		// Nubes FBM parallax bien definidas (mayor frecuencia en ventanas interiores de ~1 m).
		float cl = 0.0;
		float cl_fade = smoothstep(is_win ? 0.16 : 0.05, is_win ? 0.36 : 0.22, k);
		if (cl_fade > 0.0) {
			float cl_n = clouds(p, TIME, is_win ? 1.55 : 0.48);
			// Con mal tiempo el manto crece y se cierra poco a poco.
			float cl_cov = smoothstep(0.36, 0.64, cl_n + wet * 0.08);
			cl = cl_cov * cl_fade;
			float cl_lit = smoothstep(0.46, 0.72, cl_n);
			vec3 cl_base = mix(vec3(0.82, 0.87, 0.95), vec3(0.96, 0.90, 0.86), warm * 0.55);
			vec3 cl_top = mix(vec3(0.99, 0.98, 0.96), vec3(1.0, 0.86, 0.68), warm * 0.70);
			vec3 cl_col = mix(cl_base, cl_top, cl_lit);
			// Brillo de borde plateado ("silver lining") iluminado por el sol y teñido al
			// atardecer. Llega a cero antes del borde de cada repetición de fract(): sin costura.
			float edge_band = clamp(1.0 - abs(cl_n - 0.52) * 3.0, 0.0, 1.0);
			float sun_dir = 1.0 - smoothstep(0.05, 0.42, d_orb);
			float silver_k = edge_band * edge_band * (0.28 + 0.72 * sun_dir) * (1.0 - night_amt * 0.82) * (1.0 - wet * 0.85);
			vec3 silver_col = mix(vec3(1.0, 0.98, 0.93), vec3(1.0, 0.76, 0.48), warm);
			cl_col += silver_col * silver_k * 0.36;
			// Nublado y noche: el volumen sale del propio color del cielo, así la tormenta y
			// la noche oscurecen las nubes sin tonos fijos ni saltos al combinarse.
			vec3 cl_dark = (top_color + bottom_color) * mix(0.42, 0.74, cl_lit);
			cl_col = mix(cl_col, cl_dark, 1.0 - (1.0 - wet * 0.92) * (1.0 - night_amt * 0.94));
			c = mix(c, cl_col, cl * (0.86 + 0.14 * wet));
			// Sutil halo atmosférico alrededor del contorno iluminado de la nube hacia el sol.
			c += silver_col * silver_k * (1.0 - cl_cov) * sun_dir * cl_fade * 0.08;
		}

		// Los astros se funden al cubrirse el cielo; sol y luna se relevan sin solaparse.
		float clear_k = clamp(1.0 - wet * 2.2, 0.0, 1.0);
		float sun_k = clear_k * (1.0 - smoothstep(0.2, 0.5, night_amt));
		float moon_k = clear_k * smoothstep(0.5, 0.85, night_amt);
		// Disco solar cálido de día: la nube tapa el disco y deja pasar parte del resplandor.
		if (sun_k > 0.0 && d_orb < 0.4) {
			float sun_disc = 1.0 - smoothstep(0.05, 0.16, d_orb);
			// Halo en dos capas (núcleo y corona amplia) que se apaga antes del salto de
			// fract() en el borde de cada repetición: sin cortes.
			float fade = 1.0 - smoothstep(0.26, 0.4, d_orb);
			float sun_halo = (exp(-d_orb * d_orb * 14.0) * 0.75 + exp(-d_orb * 4.5) * 0.25) * fade;
			vec3 halo_col = mix(vec3(1.0, 0.95, 0.76), vec3(1.0, 0.66, 0.38), warm);
			c = mix(c, halo_col, clamp(sun_halo * (0.34 + 0.16 * warm), 0.0, 1.0) * sun_k);
			c = mix(c, mix(vec3(1.0, 0.98, 0.88), vec3(1.0, 0.86, 0.62), warm), sun_disc * 0.92 * sun_k * (1.0 - cl * 0.75));
		}
		// Luna suave de noche, velada por las nubes.
		if (moon_k > 0.0 && d_orb < 0.12) {
			float moon = 1.0 - smoothstep(0.06, 0.12, d_orb);
			c = mix(c, vec3(0.95, 0.96, 0.88), moon * moon_k * (1.0 - cl * 0.85));
		}

		// Estrellas circulares suaves visibles de noche y sin lluvia, detrás de las nubes.
		float star_k = clear_k * smoothstep(0.25, 0.9, night_amt) * smoothstep(0.24, 0.56, k) * (1.0 - cl);
		if (star_k > 0.0) {
			vec2 sg = p * (is_win ? 18.0 : 11.0);
			vec2 sp = floor(sg);
			float sh = sky_hash(sp);
			// Solo ~1 de cada 22 celdas tiene estrella: el resto sale con un único hash.
			if (sh > 0.955) {
				vec2 off = vec2(sky_hash(sp + vec2(17.3, 4.1)), sky_hash(sp + vec2(3.7, 29.1))) * 0.5 - vec2(0.25);
				float d_star = length(sg - sp - vec2(0.5) - off);
				// 0.4 ciclos/s: número entero de ciclos en los 3600 s de TIME.
				float tw = 0.6 + 0.4 * sin(TAU * fract(TIME * 0.4 + sh * 40.0));
				c += vec3(0.96, 0.97, 1.0) * ((1.0 - smoothstep(0.04, 0.22, d_star)) * tw * star_k);
			}
		}
	}

	// Lluvia exterior nítida en dos planos de profundidad (solo el cercano en Ultra Bajo).
	if (rain > 0.001) {
		float r = rain_layer(p, TIME, 0.62);
		if (cloud_detail >= 0.25) {
			r += rain_layer(p * 1.65 + vec2(3.1, 0.0), TIME * 1.25, 0.45) * 0.65;
		}
		c = mix(c, vec3(0.86, 0.92, 1.0), clamp(r, 0.0, 1.0) * 0.78 * rain);
	}
	if (hail > 0.001) {
		c = mix(c, vec3(0.97, 0.99, 1.0), hail_layer(p, TIME) * 0.9 * hail);
	}
	c = mix(c, vec3(0.96, 0.98, 1.0), clamp(flash, 0.0, 1.0) * 0.9);
	// Cielos oscuros: tramado de ~1 nivel de 8 bits (en lineal, proporcional a la raíz) para
	// que el degradado nocturno no se vea en franjas.
	if (luma < 0.2) {
		float dith = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715)))) - 0.5;
		c += sqrt(max(c, vec3(0.0))) * (dith * 1.2 / 255.0);
	}
	ALBEDO = clamp(c, vec3(0.0), vec3(1.25));
}
