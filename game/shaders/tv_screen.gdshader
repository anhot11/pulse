shader_type canvas_item;
// Pantalla de la Smart TV: animación procedural larga y variada por canal.
//  0 Noticias Pulse: estudio informativo, globo 3D giratorio, ondas y franja de última hora.
//  1 Fit TV (Ejercicio): estudio luminoso de gimnasio con entrenador articulado (5 ejercicios).
//  2 El Clima: radar circular exacto (uniform `aspect`) sincronizado al clima real.
//  3 Comiquita: episodio animado multi-escena (4 escenarios, gatito saltando tras una pelota).
//  4 Música Pulse: vinilo giratorio, espectro LED reactivo, ondas de neón y bokeh.
// zap > 0.01 mezcla estática breve de cambio de canal.

uniform int channel = 0;
uniform float zap = 0.0;
// Relación ancho/alto real de la pantalla (mitad superior de la Smart TV): corrige el
// radar, el globo, el entrenador, el gatito y el vinilo para evitar óvalos estirados.
uniform float aspect = 1.65;
// tv_overlay.gd fija `aspect` con el tamaño real del rectángulo. Con auto_aspect = true
// el shader la mide él mismo con las derivadas de UV (y `aspect` queda de respaldo).
uniform bool auto_aspect = false;
// Parámetros opcionales sincronizados con los subtítulos/ticker de tv_overlay.gd.
uniform float tv_time = 0.0;
// 0=day, 1=sunset, 2=night, 3=rain, 4=storm, 5=hail
uniform float weather_kind = 0.0;
// Progreso de rutina Fit TV (0..4 ejercicio, 0..1 dentro de la serie, 0..1 dentro de la rep).
uniform float fit_exercise = 0.0;
uniform float fit_progress = 0.0;
uniform float fit_rep_frac = 0.0;
// Escena actual de Comiquita (0..3) y mezcla de transición (0..1).
uniform float cartoon_scene = 0.0;
uniform float cartoon_fade = 0.0;
// Tema visual actual de Música Pulse (0..3) y bloque de Noticias (0..4).
uniform float music_theme = 0.0;
uniform float news_idx = 0.0;

// ---- Utilidades seguras (cero NaN en GLSL ES / Mali gl_compatibility) ----

float hash21(vec2 p) {
	vec2 q = fract(p * vec2(123.34, 456.21));
	q += dot(q, q + 45.32);
	return fract(q.x * q.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float fbm3(vec2 p) {
	float v = 0.55 * vnoise(p);
	v += 0.30 * vnoise(p * 2.13 + vec2(7.3, -3.1));
	v += 0.15 * vnoise(p * 4.37 + vec2(-2.9, 5.7));
	return v;
}

// smoothstep decreciente 100% conforme a GLSL ES (edge0 < edge1).
float inv_ss(float lo, float hi, float x) {
	return 1.0 - smoothstep(lo, max(hi, lo + 1e-5), x);
}

float safe_atan(float y, float x) {
	float eps = (abs(x) + abs(y) < 1e-5) ? 1e-5 : 0.0;
	return atan(y, x + eps);
}

float sd_seg(vec2 p, vec2 a, vec2 b) {
	vec2 pa = p - a;
	vec2 ba = b - a;
	float h = clamp(dot(pa, ba) / max(dot(ba, ba), 1e-5), 0.0, 1.0);
	return length(pa - ba * h);
}

float sd_box(vec2 p, vec2 b) {
	vec2 d = abs(p) - b;
	return length(max(d, 0.0)) + min(max(d.x, d.y), 0.0);
}

float sd_ellipse_approx(vec2 p, vec2 r) {
	vec2 sr = max(r, vec2(1e-4));
	return (length(p / sr) - 1.0) * min(sr.x, sr.y);
}

float sd_tri(vec2 p, vec2 a, vec2 b, vec2 c) {
	vec2 e0 = b - a;
	vec2 e1 = c - b;
	vec2 e2 = a - c;
	vec2 v0 = p - a;
	vec2 v1 = p - b;
	vec2 v2 = p - c;
	vec2 pq0 = v0 - e0 * clamp(dot(v0, e0) / max(dot(e0, e0), 1e-5), 0.0, 1.0);
	vec2 pq1 = v1 - e1 * clamp(dot(v1, e1) / max(dot(e1, e1), 1e-5), 0.0, 1.0);
	vec2 pq2 = v2 - e2 * clamp(dot(v2, e2) / max(dot(e2, e2), 1e-5), 0.0, 1.0);
	float s = sign(e0.x * e2.y - e0.y * e2.x);
	s = (abs(s) < 0.5) ? 1.0 : s;
	vec2 d = min(
		min(
			vec2(dot(pq0, pq0), s * (v0.x * e0.y - v0.y * e0.x)),
			vec2(dot(pq1, pq1), s * (v1.x * e1.y - v1.y * e1.x))
		),
		vec2(dot(pq2, pq2), s * (v2.x * e2.y - v2.y * e2.x))
	);
	return -sqrt(max(d.x, 0.0)) * sign(d.y);
}

vec2 rot2(vec2 p, float a) {
	float c = cos(a);
	float s = sin(a);
	return vec2(c * p.x - s * p.y, s * p.x + c * p.y);
}

// ============================================================================
// CANAL 0: NOTICIAS PULSE
// ============================================================================
vec3 news(vec2 uv, float t, float ar) {
	float idx = mod(floor(news_idx + 0.01), 5.0);
	vec3 base_lo = mix(vec3(0.03, 0.08, 0.22), vec3(0.06, 0.06, 0.20), 0.5 + 0.5 * sin(idx * 1.4));
	vec3 base_hi = mix(vec3(0.09, 0.24, 0.48), vec3(0.14, 0.30, 0.56), 0.5 + 0.5 * cos(idx * 1.1));
	vec3 col = mix(base_lo, base_hi, uv.y);

	// Retícula diagonal sutil de estudio informativo.
	float grid_bg = inv_ss(0.0, 0.022, 0.5 - abs(fract((uv.x * ar + uv.y) * 5.0) - 0.5));
	col += vec3(0.12, 0.32, 0.62) * grid_bg * 0.14;

	// Ondas luminosas de señal sobre el horizonte.
	for (int k = 0; k < 4; k++) {
		float fk = float(k);
		float wave = 0.52 + 0.055 * sin(uv.x * (5.0 + fk * 2.5) + t * (0.7 + fk * 0.28) + fk * 1.6 + idx * 0.7);
		float dist_w = abs(uv.y - wave + (fk - 1.5) * 0.065);
		float line = inv_ss(0.0, 0.010, dist_w);
		float glow = inv_ss(0.0, 0.065, dist_w);
		vec3 wc = mix(vec3(0.22, 0.58, 1.0), vec3(0.35, 0.85, 1.0), fk * 0.33);
		col += wc * (line * 0.48 + glow * 0.12);
	}

	// Panel izquierdo: gráfico de tendencia / datos en directo.
	float px_in = step(0.05, uv.x) * step(uv.x, 0.48) * step(0.28, uv.y) * step(uv.y, 0.68);
	col = mix(col, vec3(0.03, 0.09, 0.20), px_in * 0.52);
	float p_border = px_in * max(
		max(inv_ss(0.0, 0.005, abs(uv.x - 0.05)), inv_ss(0.0, 0.005, abs(uv.x - 0.48))),
		max(inv_ss(0.0, 0.007, abs(uv.y - 0.28)), inv_ss(0.0, 0.007, abs(uv.y - 0.68)))
	);
	col += vec3(0.30, 0.68, 1.0) * p_border * 0.45;
	// Barras animadas dentro del panel.
	if (uv.x > 0.075 && uv.x < 0.455 && uv.y > 0.31 && uv.y < 0.62) {
		float bx = (uv.x - 0.075) / 0.38;
		float bid = floor(bx * 8.0);
		float bfx = fract(bx * 8.0);
		float bh = 0.06 + 0.21 * (0.5 + 0.5 * sin(t * 1.1 + bid * 1.3 + idx * 2.1))
			* (0.7 + 0.3 * vnoise(vec2(bid + idx, t * 0.4)));
		float on = step(bfx, 0.68) * step(uv.y, 0.31 + bh);
		vec3 bc = mix(vec3(0.18, 0.62, 1.0), vec3(0.95, 0.28, 0.32), step(6.5, bid));
		col = mix(col, bc, on * 0.78);
		// Línea de tendencia suave por encima.
		float ty = 0.39 + 0.14 * sin(bx * 5.2 + t * 0.65 + idx * 1.5);
		col += vec3(0.95, 0.98, 1.0) * inv_ss(0.0, 0.008, abs(uv.y - ty)) * 0.75;
	}
	// Líneas simuladas de titular arriba del gráfico.
	float l1 = step(0.075, uv.x) * step(uv.x, 0.38) * step(0.635, uv.y) * step(uv.y, 0.655);
	col = mix(col, vec3(0.95, 0.32, 0.28), l1 * 0.85);
	float l2 = step(0.075, uv.x) * step(uv.x, 0.28) * step(0.605, uv.y) * step(uv.y, 0.618);
	col = mix(col, vec3(0.75, 0.88, 1.0), l2 * 0.55);

	// Globo terráqueo 3D esquemático a la derecha (corregido por `aspect`).
	vec2 g = uv - vec2(0.74, 0.54);
	g.x *= ar;
	float r = length(g);
	float R = 0.26;
	// Anillo orbital inclinado (parte trasera).
	vec2 og = rot2(g, 0.32);
	float orbit_d = abs(sd_ellipse_approx(og, vec2(0.35, 0.095)));
	float orbit_back = inv_ss(0.0, 0.008, orbit_d) * step(0.0, og.y);
	col += vec3(0.35, 0.78, 1.0) * orbit_back * 0.55;
	// Halo atmosférico.
	float halo = inv_ss(R - 0.01, R + 0.085, r);
	col += vec3(0.20, 0.62, 1.0) * halo * 0.35;
	// Esfera con continentes y retícula de meridianos/paralelos.
	if (r < R) {
		float z = sqrt(max(R * R - r * r, 0.0));
		float lon = safe_atan(g.x, z) + t * 0.22;
		float lat = safe_atan(g.y, sqrt(max(g.x * g.x + z * z, 1e-6)));
		// Continentes suaves en coordenadas esféricas.
		float land_n = fbm3(vec2(lon * 1.45, lat * 1.9 + 2.3));
		float land = smoothstep(0.50, 0.55, land_n);
		// Iluminación direccional suave.
		vec3 nrm = vec3(g.x, g.y, z) / max(R, 1e-4);
		float ndl = clamp(dot(nrm, normalize(vec3(-0.45, 0.55, 0.70))), 0.15, 1.0);
		float rim = pow(max(1.0 - max(nrm.z, 0.0), 0.0), 2.5);
		vec3 ocean_c = vec3(0.06, 0.25, 0.58) * (0.45 + 0.65 * ndl);
		vec3 land_c = vec3(0.22, 0.72, 0.78) * (0.50 + 0.60 * ndl);
		vec3 gcol = mix(ocean_c, land_c, land);
		// Retícula fina.
		float g_lon = inv_ss(0.0, 0.055, 0.5 - abs(fract(lon * 1.90986) - 0.5));
		float g_lat = inv_ss(0.0, 0.055, 0.5 - abs(fract(lat * 2.54648) - 0.5));
		gcol += vec3(0.45, 0.85, 1.0) * max(g_lon, g_lat) * 0.28;
		// Puntos de corresponsales pulsando.
		float city = smoothstep(0.70, 0.74, hash21(floor(vec2(lon * 3.0, lat * 3.0))));
		float ping = 0.5 + 0.5 * sin(t * 4.5 + lon * 6.0);
		gcol += vec3(1.0, 0.35, 0.28) * city * ping * land * 0.55;
		gcol += vec3(0.32, 0.78, 1.0) * rim * 0.75;
		float edge = inv_ss(R - 0.008, R, r);
		col = mix(col, gcol, edge);
	}
	// Anillo orbital (parte frontal) + satélite en movimiento.
	float orbit_front = inv_ss(0.0, 0.009, orbit_d) * step(og.y, 0.0);
	col += vec3(0.55, 0.90, 1.0) * orbit_front * 0.82;
	float sat_a = t * 0.85;
	vec2 sat_p = vec2(cos(sat_a) * 0.35, sin(sat_a) * 0.095);
	float sat = inv_ss(0.006, 0.018, length(og - sat_p));
	col += vec3(1.0, 0.92, 0.55) * sat * 0.95;

	// Pulso luminoso "EN VIVO" arriba a la derecha.
	vec2 lp = (uv - vec2(0.935, 0.89)) * vec2(ar, 1.0);
	float ld = length(lp);
	float live_dot = inv_ss(0.012, 0.020, ld);
	float live_pulse = (0.5 + 0.5 * sin(t * 5.0)) * inv_ss(0.016, 0.042, ld);
	col = mix(col, vec3(1.0, 0.16, 0.16), live_dot * 0.95);
	col += vec3(1.0, 0.22, 0.18) * live_pulse * 0.45;

	// Franja roja de última hora justo sobre el área del ticker inferior.
	float band = step(0.145, uv.y) * step(uv.y, 0.235);
	vec3 red = vec3(0.76, 0.08, 0.10) + 0.06 * sin(uv.x * 28.0 - t * 5.0);
	col = mix(col, red, band);
	float shine = inv_ss(0.0, 0.10, abs(fract(uv.x * 0.45 - t * 0.28) - 0.5)) * band;
	col += vec3(0.45, 0.20, 0.14) * shine;
	float dashes = step(0.45, fract(uv.x * 16.0 - t * 1.4)) * step(0.220, uv.y) * step(uv.y, 0.235);
	col = mix(col, vec3(1.0, 0.85, 0.30), dashes * 0.85);
	col = mix(col, vec3(0.05, 0.10, 0.20), step(uv.y, 0.145) * 0.72);
	return col;
}

// ============================================================================
// CANAL 1: FIT TV (ENTRENADOR ARTICULADO — 5 EJERCICIOS, CICLO ~90 s)
// ============================================================================
vec3 draw_limb(vec3 col, vec2 p, vec2 a, vec2 b, float r, vec3 fill_c, vec3 rim_c) {
	float d = sd_seg(p, a, b) - r;
	float outline = inv_ss(-0.002, 0.007, d);
	float body = inv_ss(-0.005, 0.002, d);
	col = mix(col, vec3(0.09, 0.11, 0.18), outline * 0.85);
	vec3 shade = mix(fill_c, rim_c, clamp((p.y - min(a.y, b.y)) * 3.0 + 0.35, 0.0, 1.0) * 0.38);
	return mix(col, shade, body);
}

vec3 fit_tv(vec2 uv, float t, float ar) {
	// Fondo luminoso de estudio de gimnasio moderno.
	vec3 col = mix(vec3(0.86, 0.91, 0.96), vec3(0.96, 0.98, 1.0), smoothstep(0.24, 0.95, uv.y));
	// Pared con franja coral-turquesa decorativa en altura media.
	float stripe = step(0.30, uv.y) * step(uv.y, 0.325);
	col = mix(col, vec3(0.14, 0.72, 0.72), stripe * 0.75);
	float stripe2 = step(0.285, uv.y) * step(uv.y, 0.30);
	col = mix(col, vec3(0.96, 0.44, 0.30), stripe2 * 0.75);

	// Ventanales altos luminosos con suave rayo de sol.
	for (int w = 0; w < 2; w++) {
		float wx = (w == 0) ? 0.12 : 0.72;
		float win_in = step(wx, uv.x) * step(uv.x, wx + 0.16) * step(0.39, uv.y) * step(uv.y, 0.90);
		vec3 sky_w = mix(vec3(0.76, 0.93, 1.0), vec3(0.45, 0.76, 0.98), clamp((uv.y - 0.39) / 0.51, 0.0, 1.0));
		col = mix(col, sky_w, win_in * 0.85);
		// Marco de ventana y cruceta.
		float frame_v = step(0.39, uv.y) * step(uv.y, 0.90) * max(
			max(inv_ss(0.0, 0.008, abs(uv.x - wx)), inv_ss(0.0, 0.008, abs(uv.x - (wx + 0.16)))),
			inv_ss(0.0, 0.006, abs(uv.x - (wx + 0.08)))
		);
		float frame_h = step(wx, uv.x) * step(uv.x, wx + 0.16) * max(
			max(inv_ss(0.0, 0.010, abs(uv.y - 0.39)), inv_ss(0.0, 0.010, abs(uv.y - 0.90))),
			inv_ss(0.0, 0.007, abs(uv.y - 0.65))
		);
		col = mix(col, vec3(0.98, 0.99, 1.0), clamp(frame_v + frame_h, 0.0, 1.0));
	}
	// Rayo diagonal suave de luz natural.
	float sunray = inv_ss(0.0, 0.18, abs((uv.x + uv.y * 0.35) - 0.42)) * step(0.24, uv.y);
	col += vec3(1.0, 0.96, 0.84) * sunray * 0.12;

	// Suelo de madera clara con líneas de perspectiva.
	float floor_m = step(uv.y, 0.27);
	vec3 wood = mix(vec3(0.68, 0.53, 0.38), vec3(0.84, 0.70, 0.53), clamp(uv.y / 0.27, 0.0, 1.0));
	float persp = (uv.x - 0.5) / max(0.38 - uv.y, 0.08);
	float plank = inv_ss(0.0, 0.045, 0.5 - abs(fract(persp * 1.15) - 0.5));
	float plank_h = inv_ss(0.0, 0.055, 0.5 - abs(fract(uv.y * 14.0) - 0.5));
	wood *= 1.0 - plank * 0.09 - plank_h * 0.05;
	col = mix(col, wood, floor_m);
	col = mix(col, vec3(0.55, 0.42, 0.30), inv_ss(0.0, 0.009, abs(uv.y - 0.27)) * 0.55);

	// Coordenadas del entrenador (corregidas por `aspect`, centrado a la izquierda-centro).
	vec2 p = vec2((uv.x - 0.43) * ar, uv.y - 0.25);
	// Esterilla deportiva debajo del entrenador.
	float mat_d = sd_box(vec2(p.x, p.y + 0.015), vec2(0.34, 0.032));
	col = mix(col, vec3(0.09, 0.54, 0.56), inv_ss(0.0, 0.008, mat_d) * 0.92);
	col = mix(col, vec3(0.18, 0.74, 0.74), inv_ss(-0.012, -0.002, mat_d) * 0.75);

	// Selecciona el ejercicio actual (0..4).
	int ex = int(mod(floor(fit_exercise + 0.01), 5.0));
	float rep = fit_rep_frac;
	float s_wave = 0.5 - 0.5 * cos(rep * 6.2831853);
	float bi_wave = sin(rep * 6.2831853);

	// Halo de energía detrás del entrenador al ritmo.
	float aura_r = 0.28 + 0.045 * s_wave;
	float aura_d = abs(length(p - vec2(0.0, 0.30)) - aura_r);
	vec3 ex_col = vec3(0.14, 0.72, 0.72);
	if (ex == 1) {
		ex_col = vec3(0.95, 0.46, 0.22);
	} else if (ex == 2) {
		ex_col = vec3(0.24, 0.58, 0.96);
	} else if (ex == 3) {
		ex_col = vec3(0.68, 0.36, 0.92);
	} else if (ex == 4) {
		ex_col = vec3(0.22, 0.78, 0.50);
	}
	col += ex_col * inv_ss(0.0, 0.025, aura_d) * 0.32;

	// Articulaciones base (en espacio local del cuerpo, y = 0 es suelo).
	vec2 hip = vec2(0.0, 0.26);
	vec2 sh = vec2(0.0, 0.45);
	vec2 head = vec2(0.0, 0.56);
	vec2 l_elb = vec2(-0.11, 0.36);
	vec2 r_elb = vec2(0.11, 0.36);
	vec2 l_hand = vec2(-0.14, 0.25);
	vec2 r_hand = vec2(0.14, 0.25);
	vec2 l_knee = vec2(-0.06, 0.14);
	vec2 r_knee = vec2(0.06, 0.14);
	vec2 l_foot = vec2(-0.06, 0.015);
	vec2 r_foot = vec2(0.06, 0.015);
	float bob = 0.0;

	if (ex == 0) {
		// 0: JUMPING JACKS
		float j = s_wave;
		bob = 0.055 * sin(rep * 3.1415926);
		hip.y += bob;
		sh.y += bob;
		head.y += bob;
		float foot_x = 0.055 + 0.125 * j;
		l_foot = vec2(-foot_x, 0.015 + bob * 0.85);
		r_foot = vec2(foot_x, 0.015 + bob * 0.85);
		l_knee = mix(hip + vec2(-0.045, 0.0), l_foot, 0.50) + vec2(-0.02 * j, 0.0);
		r_knee = mix(hip + vec2(0.045, 0.0), r_foot, 0.50) + vec2(0.02 * j, 0.0);
		float arm_a = mix(-1.35, 1.18, j);
		l_elb = sh + vec2(-0.08 - 0.04 * (1.0 - abs(arm_a) * 0.4), sin(arm_a) * 0.10);
		r_elb = sh + vec2(0.08 + 0.04 * (1.0 - abs(arm_a) * 0.4), sin(arm_a) * 0.10);
		l_hand = sh + vec2(-0.14 * cos(arm_a * 0.68) - 0.02, sin(arm_a) * 0.21);
		r_hand = sh + vec2(0.14 * cos(arm_a * 0.68) + 0.02, sin(arm_a) * 0.21);
	} else if (ex == 1) {
		// 1: SENTADILLAS (SQUATS)
		float sq = s_wave;
		hip = vec2(0.0, mix(0.265, 0.155, sq));
		sh = vec2(0.025 * sq, mix(0.455, 0.34, sq));
		head = sh + vec2(0.015 * sq, 0.108);
		l_foot = vec2(-0.095, 0.015);
		r_foot = vec2(0.095, 0.015);
		l_knee = vec2(mix(-0.075, -0.14, sq), mix(0.14, 0.135, sq));
		r_knee = vec2(mix(0.075, 0.14, sq), mix(0.14, 0.135, sq));
		l_elb = sh + vec2(-0.095, mix(-0.09, -0.02, sq));
		r_elb = sh + vec2(0.095, mix(-0.09, -0.02, sq));
		l_hand = sh + vec2(-0.07, mix(-0.19, 0.015, sq));
		r_hand = sh + vec2(0.07, mix(-0.19, 0.015, sq));
	} else if (ex == 2) {
		// 2: ELEVACIÓN DE BRAZOS
		float up = s_wave;
		float breathe = 0.009 * bi_wave;
		sh.y += breathe;
		head.y += breathe;
		l_foot = vec2(-0.065, 0.015);
		r_foot = vec2(0.065, 0.015);
		l_knee = vec2(-0.065, 0.14);
		r_knee = vec2(0.065, 0.14);
		float a = mix(-1.42, 1.38, up);
		l_elb = sh + vec2(-cos(a) * 0.11 - 0.015, sin(a) * 0.105);
		r_elb = sh + vec2(cos(a) * 0.11 + 0.015, sin(a) * 0.105);
		l_hand = sh + vec2(-cos(a) * 0.21 - 0.02, sin(a) * 0.205);
		r_hand = sh + vec2(cos(a) * 0.21 + 0.02, sin(a) * 0.205);
	} else if (ex == 3) {
		// 3: ZANCADAS (LUNGES alternando lado en cada repetición)
		float side = (mod(floor(fit_progress * 8.0), 2.0) < 1.0) ? 1.0 : -1.0;
		float lg = s_wave;
		hip = vec2(side * 0.025 * lg, mix(0.265, 0.165, lg));
		sh = hip + vec2(0.0, 0.185);
		head = sh + vec2(0.0, 0.108);
		l_foot = vec2(mix(-0.06, -0.06 - side * 0.11, lg), 0.015);
		r_foot = vec2(mix(0.06, 0.06 + side * 0.11, lg), 0.015);
		l_knee = vec2(mix(-0.06, -0.09 - side * 0.04, lg), mix(0.14, 0.11 + 0.03 * side, lg));
		r_knee = vec2(mix(0.06, 0.09 + side * 0.04, lg), mix(0.14, 0.11 - 0.03 * side, lg));
		// Brazos equilibran suavemente hacia los lados/cintura.
		l_elb = sh + vec2(-0.11, -0.06 + 0.04 * lg);
		r_elb = sh + vec2(0.11, -0.06 + 0.04 * lg);
		l_hand = sh + vec2(-0.16 - 0.04 * lg, -0.03 + 0.10 * lg);
		r_hand = sh + vec2(0.16 + 0.04 * lg, -0.03 + 0.10 * lg);
	} else {
		// 4: ESTIRAMIENTOS (inclinación lateral suave izquierda/derecha sin saltos)
		float bend = bi_wave;
		float bm = smoothstep(-0.22, 0.22, bend);
		float ab = abs(bend);
		hip = vec2(0.0, 0.26);
		sh = vec2(0.065 * bend, 0.445 - ab * 0.018);
		head = sh + vec2(0.045 * bend, 0.106);
		l_foot = vec2(-0.075, 0.015);
		r_foot = vec2(0.075, 0.015);
		l_knee = vec2(-0.072, 0.14);
		r_knee = vec2(0.072, 0.14);
		vec2 l_elb_up = sh + vec2(-0.05 + 0.06 * ab, 0.11);
		vec2 l_hand_up = sh + vec2(0.06 + 0.09 * ab, 0.18);
		vec2 l_elb_dn = sh + vec2(-0.11, -0.08);
		vec2 l_hand_dn = hip + vec2(-0.075, 0.01);
		vec2 r_elb_up = sh + vec2(0.05 - 0.06 * ab, 0.11);
		vec2 r_hand_up = sh + vec2(-0.06 - 0.09 * ab, 0.18);
		vec2 r_elb_dn = sh + vec2(0.11, -0.08);
		vec2 r_hand_dn = hip + vec2(0.075, 0.01);
		l_elb = mix(l_elb_dn, l_elb_up, bm);
		l_hand = mix(l_hand_dn, l_hand_up, bm);
		r_elb = mix(r_elb_up, r_elb_dn, bm);
		r_hand = mix(r_hand_up, r_hand_dn, bm);
	}

	// Sombra de contacto en la esterilla.
	float sh_s = 1.0 - clamp(bob * 4.5, 0.0, 0.45);
	float shadow_d = sd_ellipse_approx(vec2(p.x - hip.x * 0.5, p.y + 0.005), vec2(0.15 * sh_s, 0.022));
	col = mix(col, vec3(0.05, 0.20, 0.22), inv_ss(0.0, 0.015, shadow_d) * 0.45);

	vec3 skin = vec3(0.95, 0.76, 0.62);
	vec3 skin_hi = vec3(1.0, 0.86, 0.74);
	vec3 top_c = ex_col;
	vec3 top_hi = mix(ex_col, vec3(1.0), 0.35);
	vec3 leg_c = vec3(0.17, 0.21, 0.30);
	vec3 leg_hi = vec3(0.28, 0.34, 0.48);
	vec3 shoe_c = vec3(0.98, 0.98, 0.99);

	// Piernas (muslo + pantorrilla + zapatillas).
	col = draw_limb(col, p, hip + vec2(-0.036, -0.01), l_knee, 0.030, leg_c, leg_hi);
	col = draw_limb(col, p, hip + vec2(0.036, -0.01), r_knee, 0.030, leg_c, leg_hi);
	col = draw_limb(col, p, l_knee, l_foot, 0.023, leg_c, leg_hi);
	col = draw_limb(col, p, r_knee, r_foot, 0.023, leg_c, leg_hi);
	col = draw_limb(col, p, l_foot + vec2(-0.018, 0.0), l_foot + vec2(0.026, -0.004), 0.017, shoe_c, ex_col);
	col = draw_limb(col, p, r_foot + vec2(-0.026, -0.004), r_foot + vec2(0.018, 0.0), 0.017, shoe_c, ex_col);

	// Torso deportivo + cuello.
	col = draw_limb(col, p, hip + vec2(0.0, 0.02), sh, 0.062, top_c, top_hi);
	col = draw_limb(col, p, sh + vec2(-0.025, 0.0), sh + vec2(0.025, 0.0), 0.044, top_c, top_hi);
	col = draw_limb(col, p, sh, head - vec2(0.0, 0.042), 0.020, skin, skin_hi);

	// Brazos (manga + antebrazo).
	vec2 l_sh = sh + vec2(-0.056, -0.01);
	vec2 r_sh = sh + vec2(0.056, -0.01);
	col = draw_limb(col, p, l_sh, l_elb, 0.022, skin, skin_hi);
	col = draw_limb(col, p, r_sh, r_elb, 0.022, skin, skin_hi);
	col = draw_limb(col, p, l_elb, l_hand, 0.018, skin, skin_hi);
	col = draw_limb(col, p, r_elb, r_hand, 0.018, skin, skin_hi);
	// Muñequeras / acento de color en manos.
	col = mix(col, top_c, inv_ss(0.012, 0.020, length(p - l_hand)));
	col = mix(col, top_c, inv_ss(0.012, 0.020, length(p - r_hand)));

	// Cabeza, coleta que rebota y cinta deportiva.
	vec2 pony = head + vec2(-0.055, 0.015 + bob * 0.4 - 0.012 * abs(bi_wave));
	float pony_d = length(p - pony) - 0.032;
	col = mix(col, vec3(0.22, 0.14, 0.11), inv_ss(-0.002, 0.005, pony_d));
	float hd = length(p - head) - 0.055;
	col = mix(col, vec3(0.10, 0.12, 0.18), inv_ss(-0.002, 0.006, hd));
	col = mix(col, skin_hi, inv_ss(-0.005, 0.002, hd));
	// Pelo superior y cinta.
	float hair_m = step(head.y + 0.012, p.y) * inv_ss(-0.002, 0.002, hd);
	col = mix(col, vec3(0.22, 0.14, 0.11), hair_m);
	float band_m = step(head.y + 0.004, p.y) * step(p.y, head.y + 0.020) * inv_ss(-0.002, 0.002, hd);
	col = mix(col, top_c, band_m);
	// Sonrisa simple.
	float eye_l = inv_ss(0.004, 0.008, length(p - (head + vec2(-0.016, -0.006))));
	float eye_r = inv_ss(0.004, 0.008, length(p - (head + vec2(0.016, -0.006))));
	col = mix(col, vec3(0.12, 0.10, 0.12), max(eye_l, eye_r));
	float smile_d = abs(length(p - (head + vec2(0.0, -0.017))) - 0.015);
	float smile = inv_ss(0.002, 0.005, smile_d) * step(p.y, head.y - 0.019);
	col = mix(col, vec3(0.75, 0.25, 0.25), smile);

	// Anillo de progreso de repetición (lado derecho, círculo exacto con `aspect`).
	vec2 gp = (uv - vec2(0.80, 0.56)) * vec2(ar, 1.0);
	float gr = length(gp);
	float ring_band = inv_ss(0.018, 0.024, abs(gr - 0.145));
	float bg_disc = inv_ss(0.130, 0.136, gr);
	col = mix(col, vec3(0.10, 0.13, 0.20), bg_disc * 0.72);
	col = mix(col, vec3(0.22, 0.27, 0.36), ring_band * 0.78);
	float ang = safe_atan(gp.x, gp.y); // empieza arriba (12h)
	float arc = fract(ang / 6.2831853);
	float fill_m = ring_band * step(arc, clamp(fit_progress, 0.02, 1.0));
	col = mix(col, ex_col, fill_m * 0.95);
	// Pulso interior en cada repetición.
	float rep_dot = inv_ss(0.032 + 0.028 * s_wave, 0.044 + 0.028 * s_wave, gr);
	col = mix(col, mix(ex_col, vec3(1.0), 0.35), rep_dot * 0.85);

	// Barra de 5 segmentos de la rutina (parte baja derecha, sobre el ticker).
	for (int s = 0; s < 5; s++) {
		float fs = float(s);
		float x0 = 0.64 + fs * 0.062;
		float x1 = x0 + 0.052;
		float in_s = step(x0, uv.x) * step(uv.x, x1) * step(0.24, uv.y) * step(uv.y, 0.28);
		float done = (s < ex) ? 1.0 : ((s == ex) ? step((uv.x - x0) / max(x1 - x0, 1e-4), fit_progress) : 0.0);
		vec3 s_col = mix(vec3(0.15, 0.19, 0.26), ex_col, done);
		col = mix(col, s_col, in_s * 0.92);
	}
	return col;
}

// ============================================================================
// CANAL 2: EL CLIMA (radar circular exacto con `aspect`)
// ============================================================================
vec3 weather(vec2 uv, float t, float ar) {
	int wk = int(clamp(floor(weather_kind + 0.5), 0.0, 5.0));
	vec3 bg_lo = vec3(0.02, 0.11, 0.10);
	vec3 bg_hi = vec3(0.04, 0.20, 0.18);
	if (wk == 1) { // atardecer
		bg_lo = vec3(0.08, 0.09, 0.12);
		bg_hi = vec3(0.20, 0.14, 0.14);
	} else if (wk == 2) { // noche
		bg_lo = vec3(0.01, 0.06, 0.12);
		bg_hi = vec3(0.03, 0.12, 0.20);
	} else if (wk == 3) { // lluvia
		bg_lo = vec3(0.02, 0.09, 0.14);
		bg_hi = vec3(0.05, 0.18, 0.24);
	} else if (wk == 4) { // tormenta
		bg_lo = vec3(0.02, 0.05, 0.09);
		bg_hi = vec3(0.07, 0.10, 0.16);
	} else if (wk == 5) { // granizo
		bg_lo = vec3(0.04, 0.10, 0.14);
		bg_hi = vec3(0.10, 0.20, 0.26);
	}
	vec3 col = mix(bg_lo, bg_hi, uv.y);

	// Centro elevado ligeramente para dejar el radar completo sobre el ticker inferior.
	vec2 c = uv - vec2(0.5, 0.54);
	c.x *= ar;
	float r = length(c);
	float rad = 0.37;
	float in_radar = step(r, rad);

	// Fondo interior del disco radar.
	col = mix(col, bg_lo * 0.72 + vec3(0.01, 0.06, 0.05), in_radar * 0.65);

	// Retícula polar (anillos concéntricos + ejes N/S/E/W + marcas perimetrales).
	float rings = inv_ss(0.0, 0.038, 0.5 - abs(fract(r / max(rad * 0.25, 1e-4)) - 0.5)) * in_radar;
	col += vec3(0.12, 0.62, 0.40) * rings * 0.62;
	float axes = max(inv_ss(0.0, 0.004, abs(c.x)), inv_ss(0.0, 0.004, abs(c.y))) * in_radar;
	col += vec3(0.12, 0.55, 0.38) * axes * 0.38;

	// Aro exterior del radar.
	float bezel = inv_ss(0.006, 0.016, abs(r - rad));
	col += vec3(0.24, 0.88, 0.58) * bezel * 0.85;

	// Barrido circular con estela suave y línea líder brillante.
	float ang = safe_atan(c.y, c.x);
	float speed = (wk == 4) ? 0.30 : ((wk == 3 || wk == 5) ? 0.24 : 0.18);
	float sweep = fract((ang / 6.2831853) + t * speed);
	float trail = pow(max(1.0 - sweep, 0.0), 7.0) * in_radar;
	float lead = inv_ss(0.0, 0.016, sweep) * in_radar;
	vec3 sweep_col = (wk == 5) ? vec3(0.45, 0.92, 1.0) : vec3(0.20, 1.0, 0.55);
	col += sweep_col * (trail * 0.62 + lead * 0.55);

	// Nubes en movimiento sincronizadas con el tipo de clima.
	float cloud_speed = (wk >= 3) ? 0.14 : 0.07;
	vec2 q = uv * vec2(3.1, 2.1) + vec2(-t * cloud_speed, 0.02 * sin(t * 0.3));
	float n = fbm3(q * 2.1);
	float cloud_thr = 0.58;
	if (wk == 3) {
		cloud_thr = 0.44;
	} else if (wk == 4) {
		cloud_thr = 0.38;
	} else if (wk == 5) {
		cloud_thr = 0.42;
	}
	float cloud = smoothstep(cloud_thr, cloud_thr + 0.16, n);
	col = mix(col, vec3(0.84, 0.92, 0.95), cloud * ((wk >= 3) ? 0.42 : 0.28));

	// Ecos de precipitación dentro del radar.
	if (wk >= 3) {
		float echo = smoothstep(cloud_thr + 0.10, cloud_thr + 0.22, n) * in_radar;
		vec3 echo_c = vec3(0.25, 0.95, 0.40);
		if (wk == 4) {
			echo_c = mix(vec3(0.95, 0.80, 0.12), vec3(1.0, 0.20, 0.16), smoothstep(0.68, 0.78, n));
		} else if (wk == 5) {
			echo_c = mix(vec3(0.35, 0.85, 1.0), vec3(0.95, 0.98, 1.0), smoothstep(0.66, 0.75, n));
		}
		col += echo_c * echo * (0.28 + trail * 1.45);
	} else {
		// Ecos ligeros de nubosidad en buen tiempo.
		col += vec3(0.55, 0.90, 0.30) * smoothstep(0.70, 0.79, n) * trail * 1.2;
	}

	// Destello sutil de relámpago en modo tormenta.
	if (wk == 4) {
		float flash = pow(max(sin(t * 0.95) * sin(t * 2.7 + 1.1), 0.0), 18.0);
		col += vec3(0.72, 0.84, 1.0) * flash * 0.32;
	}

	// Marcas de estaciones meteorológicas (se iluminan al pasar el barrido).
	for (int b = 0; b < 5; b++) {
		float fb = float(b);
		float ba = fb * 1.25 + 0.4;
		float br = 0.12 + 0.045 * mod(fb * 1.7, 4.0);
		vec2 bp = vec2(cos(ba), sin(ba)) * br;
		float bd = length(c - bp);
		float b_sw = fract((ba / 6.2831853) + t * speed);
		float blip = inv_ss(0.006, 0.015, bd) * (0.35 + 0.65 * pow(max(1.0 - b_sw, 0.0), 4.0));
		col += vec3(0.95, 0.98, 0.55) * blip;
	}
	// Punto central de la estación.
	col += vec3(0.75, 1.0, 0.85) * inv_ss(0.008, 0.016, r);
	return col;
}

// ============================================================================
// CANAL 3: COMIQUITA (4 ESCENAS ANIMADAS, GATITO PERSIGUIENDO PELOTA)
// ============================================================================
vec3 draw_cloud(vec3 col, vec2 p, vec2 center, float s, vec3 c_fill) {
	vec2 q = (p - center) / max(s, 1e-4);
	float d = min(
		min(length(q - vec2(-0.045, 0.0)) - 0.036, length(q - vec2(0.045, 0.0)) - 0.034),
		min(length(q - vec2(0.0, 0.022)) - 0.044, length(q - vec2(0.018, 0.016)) - 0.032)
	);
	return mix(col, c_fill, inv_ss(-0.005, 0.005, d));
}

vec3 cartoon(vec2 uv, float t, float ar) {
	int sc = int(mod(floor(cartoon_scene + 0.01), 4.0));
	// Paletas por escena (0: Pradera, 1: Parque, 2: Atardecer, 3: Noche mágica).
	vec3 sky_top = vec3(0.24, 0.62, 0.98);
	vec3 sky_bot = vec3(0.72, 0.92, 1.0);
	vec3 hill_far = vec3(0.38, 0.78, 0.44);
	vec3 hill_near = vec3(0.24, 0.68, 0.32);
	vec3 cloud_c = vec3(0.99, 0.99, 1.0);
	vec3 cat_fur = vec3(0.98, 0.56, 0.20);
	vec3 cat_stripe = vec3(0.78, 0.35, 0.10);
	if (sc == 1) {
		sky_top = vec3(0.22, 0.72, 0.95);
		sky_bot = vec3(0.96, 0.95, 0.78);
		hill_far = vec3(0.34, 0.76, 0.48);
		hill_near = vec3(0.22, 0.62, 0.34);
		cloud_c = vec3(1.0, 0.99, 0.95);
	} else if (sc == 2) {
		sky_top = vec3(0.42, 0.22, 0.60);
		sky_bot = vec3(1.0, 0.56, 0.32);
		hill_far = vec3(0.50, 0.28, 0.48);
		hill_near = vec3(0.28, 0.22, 0.36);
		cloud_c = vec3(1.0, 0.78, 0.66);
		cat_fur = vec3(0.99, 0.62, 0.28);
	} else if (sc == 3) {
		sky_top = vec3(0.06, 0.06, 0.22);
		sky_bot = vec3(0.18, 0.14, 0.38);
		hill_far = vec3(0.12, 0.18, 0.32);
		hill_near = vec3(0.09, 0.15, 0.26);
		cloud_c = vec3(0.30, 0.32, 0.50);
		cat_fur = vec3(0.95, 0.68, 0.40);
	}

	vec3 col = mix(sky_bot, sky_top, smoothstep(0.22, 0.95, uv.y));
	vec2 ap = vec2(uv.x * ar, uv.y);

	// Cielo: sol giratorio, luna creciente o estrellas titilantes.
	if (sc <= 2) {
		float sun_y = (sc == 2) ? 0.42 : 0.78;
		float sun_x = (sc == 2) ? 0.76 * ar : 0.80 * ar;
		vec2 sp = ap - vec2(sun_x, sun_y);
		float sr = length(sp);
		float sa = safe_atan(sp.y, sp.x);
		float rays = 0.5 + 0.5 * sin(sa * 10.0 - t * 1.4);
		float sun_rad = (sc == 2) ? 0.13 : 0.095;
		vec3 sun_c = (sc == 2) ? vec3(1.0, 0.80, 0.38) : vec3(1.0, 0.92, 0.34);
		col += sun_c * inv_ss(sun_rad, sun_rad + 0.13 + 0.04 * rays, sr) * 0.45;
		col = mix(col, sun_c, inv_ss(sun_rad - 0.008, sun_rad, sr));
		if (sc <= 1) {
			// Carita feliz del sol en pradera/parque.
			float el = inv_ss(0.005, 0.011, length(sp - vec2(-0.025, 0.016)));
			float er = inv_ss(0.005, 0.011, length(sp - vec2(0.025, 0.016)));
			col = mix(col, vec3(0.45, 0.25, 0.05), max(el, er));
			float sm = inv_ss(0.003, 0.008, abs(length(sp - vec2(0.0, -0.005)) - 0.028)) * step(sp.y, -0.010);
			col = mix(col, vec3(0.45, 0.25, 0.05), sm);
		}
	} else {
		// Estrellas titilantes.
		vec2 st_g = uv * vec2(30.0, 18.0);
		vec2 scell = floor(st_g);
		vec2 sf = fract(st_g) - 0.5;
		float sh = hash21(scell);
		float sd = length(sf - (vec2(hash21(scell + 2.3), hash21(scell + 6.1)) - 0.5) * 0.55);
		float star = inv_ss(0.04, 0.12, sd) * step(0.80, sh) * (0.55 + 0.45 * sin(t * 3.4 + sh * 35.0));
		col += vec3(1.0, 0.96, 0.80) * star;
		// Estrella fugaz suave periódica.
		float shoot_t = fract(t * 0.18);
		vec2 shoot_p = vec2(mix(-0.2, ar + 0.2, shoot_t), mix(0.92, 0.56, shoot_t));
		float shoot_d = sd_seg(ap, shoot_p, shoot_p + vec2(-0.18, 0.07));
		col += vec3(1.0, 0.96, 0.85) * inv_ss(0.0, 0.010, shoot_d) * step(shoot_t, 0.55) * 0.85;
		// Luna creciente luminosa.
		vec2 mp = ap - vec2(0.78 * ar, 0.76);
		float moon = inv_ss(0.095, 0.102, length(mp)) * smoothstep(0.082, 0.092, length(mp - vec2(-0.045, 0.025)));
		col = mix(col, vec3(1.0, 0.94, 0.72), moon);
	}

	// Nubes en parallax suave.
	for (int i = 0; i < 3; i++) {
		float fi = float(i);
		float cx = mod(uv.x - t * (0.025 + fi * 0.012) - fi * 0.37 + 10.0, 1.35) - 0.175;
		float cy = 0.72 + 0.09 * sin(fi * 2.2);
		col = draw_cloud(col, ap, vec2(cx * ar, cy), 0.95 + fi * 0.22, cloud_c);
	}

	// Colinas lejanas y cercanas en parallax.
	float scroll = t * 0.18;
	float h_far = 0.36 + 0.09 * sin((uv.x + scroll * 0.35) * 4.5 + 0.8) + 0.035 * sin((uv.x + scroll * 0.35) * 11.0);
	col = mix(col, hill_far, step(uv.y, h_far));

	// Elementos del fondo según escena: árboles (Parque) o reflejo de agua (Atardecer).
	if (sc == 1) {
		for (int tr = 0; tr < 3; tr++) {
			float ftr = float(tr);
			float tx = mod(ftr * 0.58 - scroll * 0.55 + 4.0, 1.75) - 0.25;
			vec2 tp = ap - vec2(tx, 0.35);
			float trunk = step(abs(tp.x), 0.022) * step(-0.05, tp.y) * step(tp.y, 0.14);
			col = mix(col, vec3(0.45, 0.28, 0.16), trunk);
			float crown = inv_ss(0.085, 0.094, length(tp - vec2(0.0, 0.18)));
			col = mix(col, vec3(0.18, 0.60, 0.26), crown);
			float crown_hi = inv_ss(0.045, 0.052, length(tp - vec2(-0.022, 0.21)));
			col = mix(col, vec3(0.32, 0.76, 0.36), crown_hi);
		}
	} else if (sc == 2) {
		float water = step(0.24, uv.y) * step(uv.y, 0.33);
		vec3 wc = mix(vec3(0.45, 0.25, 0.52), vec3(1.0, 0.58, 0.34), clamp((uv.y - 0.24) / 0.09, 0.0, 1.0));
		float glint = step(0.55, sin(uv.x * 48.0 + t * 2.5)) * inv_ss(0.0, 0.20, abs(uv.x - 0.76));
		col = mix(col, wc + vec3(1.0, 0.85, 0.45) * glint * 0.45, water * 0.88);
	}

	float h_near = 0.265 + 0.028 * sin((uv.x + scroll) * 6.0);
	col = mix(col, hill_near, step(uv.y, h_near));

	// Flores que se mecen (Escenas 0 y 1) o luciérnagas mágicas (Escena 3).
	if (sc <= 1) {
		for (int fl = 0; fl < 6; fl++) {
			float ffl = float(fl);
			float fx = mod(ffl * 0.30 - scroll * 0.85 + 6.0, 1.8) - 0.1;
			float fy = 0.23 + 0.015 * sin(ffl * 3.1);
			vec2 fp = ap - vec2(fx + 0.008 * sin(t * 2.6 + ffl), fy);
			float pet = inv_ss(0.012, 0.018, length(fp));
			vec3 fc = (mod(ffl, 2.0) < 1.0) ? vec3(1.0, 0.42, 0.56) : vec3(1.0, 0.90, 0.28);
			col = mix(col, fc, pet);
			col = mix(col, vec3(1.0, 0.96, 0.55), inv_ss(0.005, 0.009, length(fp)));
		}
	} else if (sc == 3) {
		for (int ff = 0; ff < 7; ff++) {
			float fff = float(ff);
			vec2 ffp = vec2(
				(0.12 + 0.76 * fract(fff * 0.37 + 0.12 * sin(t * 0.5 + fff))) * ar,
				0.30 + 0.30 * (0.5 + 0.5 * sin(t * 0.9 + fff * 2.1))
			);
			float glow = inv_ss(0.0, 0.042, length(ap - ffp)) * (0.5 + 0.5 * sin(t * 3.8 + fff * 1.9));
			col += vec3(0.95, 0.98, 0.45) * glow * 0.75;
		}
	}

	// ---- Pelota saltarina con rayas ----
	float cycle = fract(t * 0.16);
	float ball_u = 0.22 + 0.58 * (0.5 - 0.5 * cos(cycle * 6.2831853));
	float dir = (cycle < 0.5) ? 1.0 : -1.0;
	float bounce_t = abs(sin(t * 3.4));
	float ball_r = 0.056;
	vec2 ball_p = vec2(ball_u * ar, h_near + ball_r + 0.14 * bounce_t);
	// Sombra de la pelota.
	float b_sh_d = sd_ellipse_approx(ap - vec2(ball_p.x, h_near - 0.008), vec2(ball_r * (1.0 - 0.32 * bounce_t), 0.015));
	col = mix(col, vec3(0.04, 0.14, 0.08), inv_ss(0.0, 0.010, b_sh_d) * 0.42);
	vec2 bp = ap - ball_p;
	float b_squash = mix(0.86, 1.04, bounce_t);
	vec2 bsp = vec2(bp.x / max(2.0 - b_squash, 0.5), bp.y / max(b_squash, 0.5));
	float bd = length(bsp) - ball_r;
	if (bd < 0.006) {
		vec2 rbp = rot2(bsp, -t * 3.2 * dir);
		float stripe_b = step(0.0, sin(rbp.x * 46.0));
		vec3 bcol = mix(vec3(0.98, 0.24, 0.28), vec3(0.99, 0.96, 0.92), stripe_b);
		if (sc == 3) {
			bcol = mix(vec3(0.38, 0.92, 1.0), vec3(1.0, 0.94, 0.65), stripe_b);
		}
		float rim = inv_ss(0.012, 0.022, length(bsp - vec2(-0.020, 0.022)));
		bcol = mix(bcol, vec3(1.0), rim * 0.45);
		col = mix(col, vec3(0.10, 0.08, 0.12), inv_ss(-0.002, 0.006, bd));
		col = mix(col, bcol, inv_ss(-0.005, 0.002, bd));
	}

	// ---- Gatito simpático persiguiendo la pelota ----
	float lag_cycle = fract(t * 0.16 - 0.065);
	float cat_u = 0.20 + 0.58 * (0.5 - 0.5 * cos(lag_cycle * 6.2831853));
	float cat_dir = (lag_cycle < 0.5) ? 1.0 : -1.0;
	float hop = abs(sin(t * 3.8 + 0.5));
	vec2 cat_base = vec2(cat_u * ar, h_near + 0.082 + 0.115 * hop);
	float c_sh_d = sd_ellipse_approx(ap - vec2(cat_base.x, h_near - 0.008), vec2(0.095 * (1.0 - 0.28 * hop), 0.018));
	col = mix(col, vec3(0.04, 0.14, 0.08), inv_ss(0.0, 0.012, c_sh_d) * 0.44);

	vec2 cp = ap - cat_base;
	cp.x *= cat_dir; // mira siempre hacia la dirección de carrera
	float sq = mix(0.88, 1.08, hop);
	cp.x /= max(2.0 - sq, 0.6);
	cp.y /= max(sq, 0.6);

	// Cola juguetona moviéndose.
	vec2 tail_a = vec2(-0.072, 0.005);
	vec2 tail_b = vec2(-0.145, 0.065 + 0.045 * sin(t * 7.0));
	col = draw_limb(col, cp, tail_a, tail_b, 0.018, cat_fur, cat_stripe);
	// Patitas saltando.
	col = draw_limb(col, cp, vec2(-0.045, -0.042), vec2(-0.065 - 0.025 * hop, -0.080), 0.018, cat_fur, vec3(1.0, 0.94, 0.85));
	col = draw_limb(col, cp, vec2(0.042, -0.042), vec2(0.072 + 0.025 * hop, -0.078), 0.018, cat_fur, vec3(1.0, 0.94, 0.85));
	// Cuerpo regordete.
	float body_d = sd_ellipse_approx(cp - vec2(0.0, -0.010), vec2(0.086, 0.064));
	col = mix(col, vec3(0.14, 0.09, 0.08), inv_ss(-0.002, 0.006, body_d));
	col = mix(col, cat_fur, inv_ss(-0.005, 0.002, body_d));
	float belly_d = sd_ellipse_approx(cp - vec2(0.022, -0.024), vec2(0.048, 0.038));
	col = mix(col, vec3(1.0, 0.92, 0.80), inv_ss(-0.003, 0.003, belly_d));
	// Orejas puntiagudas.
	vec2 head_c = vec2(0.048, 0.058);
	float ear_l = sd_tri(cp, head_c + vec2(-0.045, 0.020), head_c + vec2(-0.010, 0.042), head_c + vec2(-0.040, 0.088));
	float ear_r = sd_tri(cp, head_c + vec2(0.005, 0.042), head_c + vec2(0.045, 0.020), head_c + vec2(0.042, 0.088));
	float ears = min(ear_l, ear_r);
	col = mix(col, vec3(0.14, 0.09, 0.08), inv_ss(-0.002, 0.006, ears));
	col = mix(col, cat_fur, inv_ss(-0.005, 0.002, ears));
	float in_l = sd_tri(cp, head_c + vec2(-0.036, 0.032), head_c + vec2(-0.018, 0.044), head_c + vec2(-0.034, 0.072));
	float in_r = sd_tri(cp, head_c + vec2(0.016, 0.044), head_c + vec2(0.036, 0.032), head_c + vec2(0.034, 0.072));
	col = mix(col, vec3(0.98, 0.62, 0.68), inv_ss(-0.002, 0.002, min(in_l, in_r)));
	// Cabeza redonda + cara simpática.
	float hd = length(cp - head_c) - 0.060;
	col = mix(col, vec3(0.14, 0.09, 0.08), inv_ss(-0.002, 0.006, hd));
	col = mix(col, cat_fur, inv_ss(-0.005, 0.002, hd));
	// Rayitas de tigre en la frente.
	float st1 = inv_ss(0.002, 0.007, sd_seg(cp, head_c + vec2(-0.012, 0.044), head_c + vec2(-0.012, 0.028)));
	float st2 = inv_ss(0.002, 0.007, sd_seg(cp, head_c + vec2(0.006, 0.046), head_c + vec2(0.006, 0.030)));
	col = mix(col, cat_stripe, max(st1, st2));
	// Ojos grandes con parpadeo ocasional.
	float blink = step(0.96, sin(t * 1.1));
	float eye_h = mix(0.012, 0.0025, blink);
	float el_c = inv_ss(-0.002, 0.003, sd_ellipse_approx(cp - (head_c + vec2(0.002, 0.006)), vec2(0.010, eye_h)));
	float er_c = inv_ss(-0.002, 0.003, sd_ellipse_approx(cp - (head_c + vec2(0.034, 0.006)), vec2(0.010, eye_h)));
	col = mix(col, vec3(0.10, 0.08, 0.12), max(el_c, er_c));
	if (blink < 0.5) {
		col = mix(col, vec3(1.0), inv_ss(0.003, 0.006, length(cp - (head_c + vec2(0.005, 0.010)))));
		col = mix(col, vec3(1.0), inv_ss(0.003, 0.006, length(cp - (head_c + vec2(0.037, 0.010)))));
	}
	// Naricita rosa y bigotes.
	col = mix(col, vec3(0.96, 0.44, 0.52), inv_ss(0.005, 0.010, length(cp - (head_c + vec2(0.022, -0.012)))));
	float cheek = inv_ss(0.006, 0.018, length(cp - (head_c + vec2(-0.012, -0.014))));
	col = mix(col, vec3(0.98, 0.46, 0.52), cheek * 0.45);
	float wh1 = inv_ss(0.001, 0.003, sd_seg(cp, head_c + vec2(0.036, -0.010), head_c + vec2(0.072, -0.004)));
	float wh2 = inv_ss(0.001, 0.003, sd_seg(cp, head_c + vec2(0.036, -0.018), head_c + vec2(0.070, -0.024)));
	col = mix(col, vec3(0.24, 0.14, 0.12), max(wh1, wh2) * 0.8);

	// Transición suave (iris/cortinilla) al cambiar de escena cada ~20 s.
	float fade = clamp(cartoon_fade, 0.0, 1.0);
	if (fade > 0.01) {
		float iris = smoothstep(0.0, 0.85, (1.0 - fade) * 1.15 - length((uv - 0.5) * vec2(ar, 1.0)) * 0.72);
		col = mix(vec3(0.08, 0.06, 0.12), col, iris);
	}
	return col;
}

// ============================================================================
// CANAL 4: MÚSICA PULSE (VINILO GIRATORIO + ESPECTRO + ONDAS + BOKEH)
// ============================================================================
vec3 music(vec2 uv, float t, float ar) {
	int th = int(mod(floor(music_theme + 0.01), 4.0));
	vec3 bg_a = vec3(0.07, 0.03, 0.16);
	vec3 bg_b = vec3(0.20, 0.05, 0.30);
	vec3 c1 = vec3(0.10, 0.95, 1.0);
	vec3 c2 = vec3(1.0, 0.24, 0.82);
	if (th == 1) {
		bg_a = vec3(0.14, 0.04, 0.14);
		bg_b = vec3(0.32, 0.10, 0.22);
		c1 = vec3(1.0, 0.72, 0.22);
		c2 = vec3(1.0, 0.28, 0.48);
	} else if (th == 2) {
		bg_a = vec3(0.02, 0.10, 0.16);
		bg_b = vec3(0.06, 0.22, 0.30);
		c1 = vec3(0.20, 1.0, 0.68);
		c2 = vec3(0.24, 0.64, 1.0);
	} else if (th == 3) {
		bg_a = vec3(0.10, 0.06, 0.08);
		bg_b = vec3(0.26, 0.14, 0.12);
		c1 = vec3(1.0, 0.82, 0.34);
		c2 = vec3(0.98, 0.46, 0.56);
	}
	vec3 col = mix(bg_a, bg_b, uv.y);
	float beat = pow(max(0.5 + 0.5 * sin(t * 7.6), 0.0), 4.0);
	col += mix(c1, c2, 0.5) * beat * 0.07;

	// Bokeh suave flotante de fondo.
	for (int k = 0; k < 6; k++) {
		float fk = float(k);
		vec2 bp = vec2(
			fract(fk * 0.23 + 0.04 * sin(t * 0.4 + fk)),
			fract(t * (0.04 + 0.01 * fk) + fk * 0.31)
		);
		float bd = length((uv - bp) * vec2(ar, 1.0));
		float bk = inv_ss(0.02, 0.14, bd);
		col += mix(c1, c2, fract(fk * 0.37)) * bk * (0.10 + 0.06 * beat);
	}

	// Ondas de neón suaves detrás del ecualizador.
	for (int w = 0; w < 2; w++) {
		float fw = float(w);
		float wy = 0.52 + (0.06 + 0.04 * beat) * sin(uv.x * (7.0 + fw * 4.0) - t * (1.8 + fw * 0.9) + fw * 2.1);
		float wd = abs(uv.y - wy);
		vec3 wc = (w == 0) ? c1 : c2;
		col += wc * (inv_ss(0.0, 0.008, wd) * 0.65 + inv_ss(0.0, 0.055, wd) * 0.18);
	}

	// Disco de vinilo giratorio (izquierda, círculo perfecto con `aspect`).
	vec2 vp = (uv - vec2(0.21, 0.56)) * vec2(ar, 1.0);
	float vr = length(vp);
	float disc_R = 0.235 + 0.006 * beat;
	float halo = inv_ss(disc_R - 0.01, disc_R + 0.08, vr);
	col += mix(c1, c2, 0.5 + 0.5 * sin(t * 0.8)) * halo * (0.35 + 0.18 * beat);
	if (vr < disc_R) {
		float va = safe_atan(vp.y, vp.x) - t * 1.6;
		// Surcos finos del vinilo + brillo especular giratorio.
		float grooves = 0.5 + 0.5 * sin(vr * 240.0);
		float spec = pow(max(abs(cos(va * 2.0)), 0.0), 8.0) * 0.22;
		vec3 vcol = vec3(0.05, 0.05, 0.07) + vec3(0.04) * grooves + vec3(0.32, 0.34, 0.42) * spec;
		// Etiqueta central giratoria con franja indicadora de giro.
		if (vr < 0.088) {
			float band_l = step(0.0, sin(va));
			vcol = mix(c1, c2, band_l * 0.85 + 0.15 * cos(va * 3.0));
			vcol *= 0.85 + 0.15 * inv_ss(0.072, 0.088, vr);
		}
		// Agujero central.
		vcol = mix(vcol, vec3(0.92, 0.94, 0.98), inv_ss(0.010, 0.018, vr));
		col = mix(col, vcol, inv_ss(disc_R - 0.006, disc_R, vr));
	}
	// Brazo fonocaptor estilizado.
	vec2 arm_base = vec2(0.22, 0.17);
	vec2 arm_tip = vec2(0.08, 0.01 + 0.008 * sin(t * 1.6));
	float arm_d = sd_seg(vp, arm_base, arm_tip);
	col = mix(col, vec3(0.82, 0.86, 0.94), inv_ss(0.006, 0.014, arm_d));
	col = mix(col, vec3(0.92, 0.94, 0.98), inv_ss(0.018, 0.026, length(vp - arm_base)));

	// Ecualizador LED reactivo en el sector derecho (x: 0.40 .. 0.96).
	if (uv.x > 0.40 && uv.x < 0.96) {
		float ex_u = (uv.x - 0.40) / 0.56;
		float bars = 18.0;
		float id = floor(ex_u * bars);
		float fx = fract(ex_u * bars);
		float base_y = 0.22;
		float freq_w = mix(1.15, 0.72, id / bars);
		float h = (0.10 + 0.42 * vnoise(vec2(id * 0.68, t * 2.5)) + 0.22 * beat * (0.55 + 0.45 * sin(id * 1.25))) * freq_w;
		float on = step(fx, 0.76) * step(base_y, uv.y) * step(uv.y, base_y + h);
		float seg = step(0.26, fract(uv.y * 28.0));
		float norm_h = clamp((uv.y - base_y) / 0.60, 0.0, 1.0);
		vec3 neon = mix(c1, c2, norm_h);
		col += neon * on * seg * 0.95;
		// Pico brillante.
		float peak = inv_ss(0.0, 0.032, abs(uv.y - base_y - h - 0.018)) * step(fx, 0.76);
		col += mix(neon, vec3(1.0), 0.45) * peak * 0.85;
		// Reflejo en el suelo.
		float refl = step(uv.y, base_y) * step(base_y - h * 0.28, uv.y) * step(fx, 0.76);
		col += neon * refl * 0.22 * clamp(1.0 - (base_y - uv.y) / max(h * 0.28, 1e-4), 0.0, 1.0);
	}
	return col;
}

void fragment() {
	vec2 uv = vec2(UV.x, 1.0 - UV.y);
	float t = (tv_time > 0.001) ? mod(tv_time, 3600.0) : mod(TIME, 3600.0);
	float ar = clamp(aspect, 0.25, 4.0);
	if (auto_aspect) {
		float du = abs(dFdx(UV.x)) + abs(dFdy(UV.x));
		float dv = abs(dFdx(UV.y)) + abs(dFdy(UV.y));
		float m = dv / max(du, 1e-6);
		ar = (du > 1e-6 && m > 0.25 && m < 4.0) ? m : ar;
	}
	vec3 col;
	if (channel == 1) {
		col = fit_tv(uv, t, ar);
	} else if (channel == 2) {
		col = weather(uv, t, ar);
	} else if (channel == 3) {
		col = cartoon(uv, t, ar);
	} else if (channel == 4) {
		col = music(uv, t, ar);
	} else {
		col = news(uv, t, ar);
	}
	// Scanlines sutiles y viñeta suave de panel.
	float scan = 0.95 + 0.05 * sin(UV.y * 820.0 + t * 4.0);
	col *= scan;
	vec2 v = UV - 0.5;
	col *= 1.0 - dot(v, v) * 0.45;
	// Estática breve al cambiar de canal.
	if (zap > 0.01) {
		float sn = hash21(floor(UV * vec2(320.0, 180.0)) + floor(t * 60.0));
		float roll = step(0.94, fract(UV.y * 3.0 - t * 7.0));
		vec3 stat = vec3(sn) * (0.75 + 0.25 * roll);
		col = mix(col, stat, clamp(zap, 0.0, 1.0));
	}
	COLOR = vec4(clamp(col, vec3(0.0), vec3(1.0)), 1.0);
}
