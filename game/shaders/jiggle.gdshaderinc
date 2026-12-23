// Física secundaria en el vértice (ya con el esqueleto aplicado). Cuatro osciladores
// viscoelásticos anisotrópicos independientes (pecho L/R y glúteo L/R) con conservación
// de volumen (squash & stretch) y acoplamiento cruzado entre lados, integrados en
// Human._update_secondary. Piel y ropa evalúan la misma función sobre coordenadas
// normalizadas del cuerpo en reposo (ver BodyMap), así la tela acompaña a la piel y no
// la atraviesa.
// Por lado: xyz = desplazamiento (espacio de malla), w = estiramiento lateral sx = sy.
uniform vec4 jig_chest_l = vec4(0.0, 0.0, 0.0, 1.0);
uniform vec4 jig_chest_r = vec4(0.0, 0.0, 0.0, 1.0);
uniform vec4 jig_glute_l = vec4(0.0, 0.0, 0.0, 1.0);
uniform vec4 jig_glute_r = vec4(0.0, 0.0, 0.0, 1.0);
// Factor de conversión de coordenadas normalizadas a espacio de malla (m / unidad norm.).
uniform float jig_body_scale = 0.5;
// Centro (x, u, z) y radio normalizados del busto y del glúteo.
uniform vec4 jig_bust = vec4(0.17, 0.68, 0.2, 0.14);
uniform vec4 jig_seat = vec4(0.1, -0.12, -0.25, 0.2);

// Peso corporal dinámico compartido entre piel y ropa (-1.0 un poquito flaca, 0.0 neutro, +1.0 rellenita).
uniform float body_weight : hint_range(-1.0, 1.0) = 0.0;

// Onda superficial de impacto y marca/enrojecimiento persistente (espacio normalizado v_p).
uniform vec3 impact_pos_local = vec3(0.0);
uniform float impact_time = 10.0;
uniform float impact_strength = 0.0;
uniform float impact_radius = 0.09;
// Marca dedicada para azote en la pierna/muslo (coexiste con la marca del glúteo).
uniform vec3 leg_mark_pos = vec3(0.0);
uniform float leg_mark_time = 10.0;
uniform float leg_mark_strength = 0.0;

// Escala menos uno a partir de sx = sy: sz = 1 / sx², así el volumen (sx·sy·sz) es siempre 1.
vec3 jig_squash(float sxy) {
	return vec3(sxy - 1.0, sxy - 1.0, 1.0 / max(sxy * sxy, 0.01) - 1.0);
}

vec3 body_jiggle(vec3 p, float part) {
	// Los brazos (parte 1) no se mueven con el tronco.
	if (part > 0.5 && part < 1.5) {
		return vec3(0.0);
	}
	vec3 d = vec3(0.0);
	if (part < 0.5) {
		float cw = max(jig_bust.w, 1e-4);
		vec3 cc_l = vec3(jig_bust.x, jig_bust.y, jig_bust.z);
		vec3 cc_r = vec3(-jig_bust.x, jig_bust.y, jig_bust.z);
		vec2 dc_l = (p.xy - cc_l.xy) / cw;
		vec2 dc_r = (p.xy - cc_r.xy) / cw;
		float front_c = smoothstep(jig_bust.z - 0.22, jig_bust.z - 0.05, p.z);
		float mc_l = exp(-2.0 * dot(dc_l, dc_l)) * front_c;
		float mc_r = exp(-2.0 * dot(dc_r, dc_r)) * front_c;
		float mc_norm = max(mc_l + mc_r, 1.0);
		mc_l /= mc_norm;
		mc_r /= mc_norm;
		vec3 sc_l = jig_squash(jig_chest_l.w);
		vec3 sc_r = jig_squash(jig_chest_r.w);
		d += (jig_chest_l.xyz + (p - cc_l) * sc_l * jig_body_scale) * mc_l;
		d += (jig_chest_r.xyz + (p - cc_r) * sc_r * jig_body_scale) * mc_r;
	}
	float gw = max(jig_seat.w, 1e-4);
	vec3 gc_l = vec3(jig_seat.x, jig_seat.y, jig_seat.z);
	vec3 gc_r = vec3(-jig_seat.x, jig_seat.y, jig_seat.z);
	vec2 dg_l = (p.xy - gc_l.xy) / gw;
	vec2 dg_r = (p.xy - gc_r.xy) / gw;
	float back_g = (1.0 - smoothstep(jig_seat.z + 0.05, jig_seat.z + 0.22, p.z));
	float mg_l = exp(-2.0 * dot(dg_l, dg_l)) * back_g;
	float mg_r = exp(-2.0 * dot(dg_r, dg_r)) * back_g;
	float mg_norm = max(mg_l + mg_r, 1.0);
	mg_l /= mg_norm;
	mg_r /= mg_norm;
	vec3 sg_l = jig_squash(jig_glute_l.w);
	vec3 sg_r = jig_squash(jig_glute_r.w);
	d += (jig_glute_l.xyz + (p - gc_l) * sg_l * jig_body_scale) * mg_l;
	d += (jig_glute_r.xyz + (p - gc_r) * sg_r * jig_body_scale) * mg_r;
	return d;
}

// Onda radial amortiguada (hacia fuera desde c). Arranca en cero y crece en unas centésimas
// para que la superficie no salte en el fotograma del golpe.
float impact_ring(vec3 p, vec3 c, float time, float strength) {
	float t = max(time, 0.0);
	float d = distance(p, c);
	return (1.0 - exp(-t * 40.0)) * exp(-t * 6.5 - d * d / 0.008) * sin(d * 55.0 - t * 28.0) * strength * 0.008;
}

float impact_wave_at(vec3 p) {
	float w = 0.0;
	if (impact_time < 1.2 && impact_strength > 0.01) {
		w += impact_ring(p, impact_pos_local, impact_time, impact_strength);
	}
	if (leg_mark_time < 1.2 && leg_mark_strength > 0.01) {
		w += impact_ring(p, leg_mark_pos, leg_mark_time, leg_mark_strength);
	}
	return w;
}

// Desplazamiento radial compartido piel+ropa según body_weight (-1..+1).
// En 0.0 devuelve vec3(0.0) exacto; en +1.0 aporta volumen visible en barriga, busto,
// glúteos/caderas, brazos, muslos/pantorrillas, empeine/pies y mejillas (sin tocar ojos/nariz).
// En -1.0 adelgaza suavemente. Todos los smoothstep cumplen edge0 < edge1 (seguro en Mali).
vec3 body_weight_offset(vec3 p, vec3 n, float part) {
	float bw = clamp(body_weight, -1.0, 1.0);
	if (abs(bw) < 1e-4) {
		return vec3(0.0);
	}
	float k = max(bw, 0.0) - max(-bw, 0.0) * 0.42;
	vec3 n_dir = n * inversesqrt(max(dot(n, n), 1e-8));
	float ax = abs(p.x);
	float amt = 0.0;

	// Glúteos y caderas (cruzan tronco y muslo superior para evitar costuras en u = 0).
	float gw = max(jig_seat.w, 1e-4);
	vec2 dg_l = (p.xy - vec2(jig_seat.x, jig_seat.y)) / gw;
	vec2 dg_r = (p.xy - vec2(-jig_seat.x, jig_seat.y)) / gw;
	float back_g = 1.0 - smoothstep(jig_seat.z + 0.04, jig_seat.z + 0.26, p.z);
	float glute_w = clamp((exp(-1.5 * dot(dg_l, dg_l)) + exp(-1.5 * dot(dg_r, dg_r))) * back_g, 0.0, 1.0);
	float hip_y = smoothstep(-0.42, -0.14, p.y) * (1.0 - smoothstep(-0.02, 0.18, p.y));
	float hip_w = hip_y * mix(0.4, 1.0, smoothstep(0.08, 0.22, ax));
	float pelvis_amt = max(glute_w * 0.024, hip_w * 0.020);

	if (part < 0.5) {
		// Barriga / cintura (0.05..0.55 con transición suave hacia cadera y bajo pecho).
		float belly_y = smoothstep(-0.08, 0.14, p.y) * (1.0 - smoothstep(0.42, 0.68, p.y));
		float belly_front = mix(0.35, 1.0, smoothstep(-0.18, 0.18, p.z));
		float belly_amt = belly_y * belly_front * 0.025;

		// Pecho / busto radial alrededor de jig_bust.
		float cw = max(jig_bust.w, 1e-4);
		vec2 dc_l = (p.xy - vec2(jig_bust.x, jig_bust.y)) / cw;
		vec2 dc_r = (p.xy - vec2(-jig_bust.x, jig_bust.y)) / cw;
		float front_c = smoothstep(jig_bust.z - 0.24, jig_bust.z - 0.04, p.z);
		float bust_w = clamp((exp(-1.5 * dot(dc_l, dc_l)) + exp(-1.5 * dot(dc_r, dc_r))) * front_c, 0.0, 1.0);
		float bust_amt = bust_w * 0.019;

		// Mejillas y mandíbula inferior (jamás deforma nariz |x|<=0.04 ni ojos/frente u>=1.38).
		float cheek_x = smoothstep(0.04, 0.11, ax) * (1.0 - smoothstep(0.18, 0.26, ax));
		float cheek_y = smoothstep(1.05, 1.15, p.y) * (1.0 - smoothstep(1.24, 1.38, p.y));
		float cheek_z = smoothstep(-0.14, 0.08, p.z);
		float cheek_amt = cheek_x * cheek_y * cheek_z * 0.008;

		amt = max(max(belly_amt, bust_amt), max(pelvis_amt, cheek_amt));
	} else if (part < 1.5) {
		// Brazos: engrosamiento/adelgazamiento suave, atenuando manos/dedos para evitar clipping.
		float arm_band = mix(0.7, 1.0, smoothstep(0.22, 0.36, ax));
		float hand_fade = (1.0 - smoothstep(0.78, 0.98, ax)) * smoothstep(-0.22, 0.05, p.y);
		amt = arm_band * hand_fade * 0.009;
	} else {
		// Muslos, pantorrillas y empeine/pies (evita solapar muslos internos y no hunde la planta).
		float px_s = p.x < 0.0 ? -1.0 : 1.0;
		float inner_damp = mix(0.5, 1.0, smoothstep(-0.85, 0.2, px_s * n_dir.x));
		float thigh_w = smoothstep(-0.85, -0.25, p.y) * inner_damp;
		float calf_w = smoothstep(-1.45, -1.05, p.y) * (1.0 - smoothstep(-0.88, -0.62, p.y));
		float foot_top = smoothstep(-0.65, -0.1, n_dir.y);
		float foot_w = (1.0 - smoothstep(-1.58, -1.42, p.y)) * foot_top;
		amt = max(max(pelvis_amt, thigh_w * 0.014), max(calf_w * 0.010, foot_w * 0.009));
	}

	return n_dir * clamp(amt * k, -0.012, 0.026);
}
