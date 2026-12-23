// Piel estilizada-realista para gl_compatibility (Godot 4.7).
// CUSTOM0 = (barba, cuero cabelludo, u, parte), CUSTOM1 = (x, z, t, -): coordenadas
// normalizadas del cuerpo en reposo (ver BodyMap), para pintar espuma y agua en el
// espacio del cuerpo y no en el atlas de UV.
// Completo: "wrap lighting" por canal (dispersión subsuperficial barata) + mapa de normales.
// LITE: luz estándar de Godot, sin mapa de normales base ni contraluz.
render_mode cull_back;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform vec4 tint : source_color = vec4(1.0);
uniform vec4 skin_tone = vec4(1.0);
uniform float roughness : hint_range(0.05, 1.0) = 0.52;
uniform float specular_amount : hint_range(0.0, 1.0) = 0.28;
// Estado biológico (0..1), controlado por el juego.
uniform float flush : hint_range(0.0, 1.0) = 0.0;
uniform float dirt : hint_range(0.0, 1.0) = 0.0;
uniform float pale : hint_range(0.0, 1.0) = 0.0;
// Agua: brillo húmedo, albedo algo más oscuro y regueros que bajan por el cuerpo.
uniform float wetness : hint_range(0.0, 1.0) = 0.0;
uniform bool wet_flow = true;
// Vueltas de textura por segundo. wet_speed * 3600 debe ser entero: Godot reinicia TIME cada
// 3600 s y así el reinicio no da ningún salto.
uniform float wet_speed = 0.32;
// Brillo especular extra de la piel mojada según el perfil gráfico (Alto 0.95).
uniform float wet_spec = 0.55;
uniform sampler2D wet_normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
// Espuma pintada con el dedo: máscara L8 proyectada de frente sobre (x, u).
uniform sampler2D foam_tex : hint_default_black, filter_linear;
// Vello facial (0 afeitado, 0.5 corta, 1 completa) y pelo rapado.
uniform float beard = 0.0;
uniform vec4 beard_color : source_color = vec4(0.12, 0.08, 0.06, 1.0);
uniform float scalp = 0.0;
uniform vec4 hair_color : source_color = vec4(0.12, 0.08, 0.06, 1.0);
#ifndef LITE
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform bool has_normal = false;
uniform float normal_strength : hint_range(0.0, 2.0) = 0.6;
uniform vec3 wrap = vec3(0.55, 0.28, 0.18);
uniform vec3 scatter_tint : source_color = vec3(1.0, 0.42, 0.32);
uniform float rim_amount : hint_range(0.0, 1.0) = 0.18;
#endif

// (barba, cuero cabelludo, altura real con la pose, oclusión de cuello y pliegues)
varying vec4 v_m;
varying vec3 v_p;
varying float v_wet;  // mojado de esta zona: lo calcula fragment() y lo usa light()

#include "res://shaders/jiggle.gdshaderinc"

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

// Oclusión de cuello y pliegues (0..~0,24), por vértice y en coordenadas del cuerpo en
// reposo: bajo la barbilla, axilas, pliegue bajo el pecho e interior de los muslos.
float body_cavity(vec3 p) {
	float ax = abs(p.x);
	float nk = (p.y - 1.05) / 0.13;
	float neck = exp(-nk * nk) * smoothstep(-0.08, 0.14, p.z) * (1.0 - smoothstep(0.11, 0.25, ax));
	vec3 a = (vec3(ax, p.y, p.z) - vec3(0.29, 0.70, 0.01)) / vec3(0.055, 0.085, 0.13);
	float armpit = exp(-dot(a, a));
	vec2 b = (vec2(ax, p.y) - vec2(jig_bust.x, jig_bust.y - jig_bust.w)) / vec2(0.11, 0.045);
	float chest = exp(-dot(b, b)) * smoothstep(0.05, 0.16, p.z);
	// Fundido arriba (sin corte duro en la costura tronco-muslo).
	float legs = (1.0 - smoothstep(0.05, 0.18, ax)) * smoothstep(-0.45, -0.14, p.y)
			* (1.0 - smoothstep(-0.14, 0.02, p.y));
	return clamp(0.16 * neck + 0.16 * armpit + 0.09 * chest + 0.08 * legs, 0.0, 0.24);
}

void vertex() {
	v_p = vec3(CUSTOM1.x, CUSTOM0.z, CUSTOM1.y);
	// VERTEX llega con el esqueleto aplicado: su altura es la real de la pose (brazos en alto).
	v_m = vec4(CUSTOM0.xy, VERTEX.y / max(jig_body_scale, 1e-3), body_cavity(v_p));
	VERTEX += body_jiggle(v_p, CUSTOM0.w) + body_weight_offset(v_p, NORMAL, CUSTOM0.w);
	if ((impact_time < 1.2 && impact_strength > 0.01) || (leg_mark_time < 1.2 && leg_mark_strength > 0.01)) {
		VERTEX += NORMAL * impact_wave_at(v_p);
	}
}

void fragment() {
	vec3 c = texture(albedo_tex, UV).rgb * tint.rgb * skin_tone.rgb;
	float l = dot(c, vec3(0.299, 0.587, 0.114));
	c = mix(c, vec3(l) * vec3(1.02, 1.0, 1.0), pale * 0.35);
	float redness = clamp((c.r - c.g) * 3.0, 0.0, 1.0);
	c = mix(c, c * vec3(1.18, 0.86, 0.84), flush * (0.35 + 0.65 * redness));
	float n = sin(UV.x * 61.0) * sin(UV.y * 47.0) + sin(UV.x * 23.0 + UV.y * 31.0);
	// Suciedad: manchas suaves que se van con el agua (no moratones).
	float smudge = smoothstep(0.7, 1.7, n) * dirt * 0.45 * (1.0 - wetness);
	c = mix(c, c * vec3(0.82, 0.76, 0.7), smudge);
	float rough = mix(roughness, 0.85, smudge);

	// Marca/enrojecimiento persistente tras nalgada o golpe en la pierna (~12-20 s).
	if (impact_strength > 0.01 && impact_time < 30.0) {
		float d_imp = distance(v_p, impact_pos_local);
		float r2 = max(impact_radius * impact_radius * 1.2345679, 0.002);
		float blush = impact_strength * exp(-max(impact_time, 0.0) * 0.12) * exp(-(d_imp * d_imp) / r2);
		c = mix(c, c * vec3(1.22, 0.68, 0.64), clamp(blush * 0.72, 0.0, 0.6));
	}
	if (leg_mark_strength > 0.01 && leg_mark_time < 30.0) {
		float d_leg = distance(v_p, leg_mark_pos);
		float blush_leg = leg_mark_strength * exp(-max(leg_mark_time, 0.0) * 0.12) * exp(-(d_leg * d_leg) / 0.010);
		c = mix(c, c * vec3(1.22, 0.68, 0.64), clamp(blush_leg * 0.72, 0.0, 0.6));
	}

	// Barba y pelo rapado: grano fino en el espacio del cuerpo.
	float grain = hash12(floor(v_p.xz * 900.0 + v_p.y * 300.0));
	if (beard > 0.0) {
		float density = beard > 0.75 ? 0.92 : 0.5;
		float hair = v_m.x * density * mix(0.55, 1.0, grain);
		c = mix(c, beard_color.rgb, clamp(hair, 0.0, 1.0));
		rough = mix(rough, 0.7, v_m.x * beard);
	}
	if (scalp > 0.0) {
		c = mix(c, hair_color.rgb, v_m.y * scalp * mix(0.55, 0.9, grain));
	}

	// AO de cuello y pliegues (ver body_cavity): sombra cálida suave, más un leve
	// oscurecimiento hacia la parte baja del cuerpo.
	float vert_ao = mix(0.94, 1.0, smoothstep(-1.65, -0.15, v_p.y));
	c *= vert_ao * mix(vec3(1.0), vec3(0.50, 0.36, 0.32), v_m.w);

	// Mojado: oscurece ~24% y baja rugosidad a 0.15 (brillo húmedo natural).
	// Curva suave (sin escalón al empezar a mojarse ni al secarse).
	// Mojado por zonas: la toalla seca donde se pasa (canal G) y, al aire, brazos, piernas y
	// cara se secan antes que el pecho, que es lo último que conserva agua.
	vec2 fuv = vec2((v_p.x + 1.25) / 2.5, 1.0 - (v_p.y + 1.7) / 3.4);
	vec2 body_map = texture(foam_tex, fuv).rg;
	float chest_y = (v_p.y - 0.52) / 0.30;
	float slow = exp(-chest_y * chest_y) * (1.0 - smoothstep(0.26, 0.46, abs(v_p.x)));
	float lag = 0.45 * (1.0 - slow);
	float wet_l = clamp((wetness - lag) / (1.0 - lag), 0.0, 1.0) * (1.0 - body_map.g);
	v_wet = wet_l;
	float wet_k = smoothstep(0.0, 1.0, wet_l);
	c *= mix(1.0, 0.76, wet_k);
	rough = mix(rough, mix(0.24, 0.13, clamp(wet_spec, 0.0, 1.0)), wet_k);

	// Espuma.
	float foam = body_map.r;
	if (foam > 0.01) {
		vec2 q = v_p.xy * vec2(70.0, 70.0) + vec2(v_p.z * 40.0, 0.0);
		vec2 cell = fract(q) - 0.5;
		float r = hash12(floor(q)) * 0.25 + 0.18;
		float bubble = 1.0 - smoothstep(r - 0.08, r, length(cell));
		float f = smoothstep(0.15, 0.6, foam) * mix(0.7, 1.0, bubble);
		c = mix(c, vec3(0.94, 0.96, 0.98), f * 0.92);
		rough = mix(rough, 0.35, f);
	}
	ALBEDO = c;
	ROUGHNESS = rough;

#ifndef LITE
	if (has_normal) {
		NORMAL_MAP = texture(normal_tex, UV).rgb;
		NORMAL_MAP_DEPTH = normal_strength;
	}
#endif
	if (wet_flow && wet_l > 0.01) {
		// Regueros selectivos y orgánicos (NO cubren todo el cuerpo por igual ni parecen falsos);
		// en las piernas, a media intensidad.
		float col_var = sin(v_p.x * 11.0 + v_p.z * 7.0) * 0.5 + 0.5;
		float patch_n = sin(v_p.x * 5.2 - v_p.y * 3.1 + v_p.z * 4.4) * sin(v_p.y * 6.8 + v_p.x * 2.9);
		float stream_mask = smoothstep(0.18, 0.78, col_var * 0.65 + patch_n * 0.55)
				* mix(0.5, 1.0, smoothstep(0.05, 0.9, v_p.y + 0.3));
		// Caída por la altura real de la pose: el dibujo baja siempre, también con los brazos en
		// alto. Fase periódica con fract; cada columna oscila alrededor de la velocidad media
		// (multiplicar TIME por una velocidad distinta por columna estiraba el dibujo sin fin).
		float ph = fract(TIME * wet_speed);
		float fall = ph + 0.09 * sin(TAU * ph + col_var * 5.0) + col_var * 0.35;
		vec2 wuv = vec2(v_p.x * 2.4 + v_p.z * 1.2, v_m.z + fall);
		vec2 wn = texture(wet_normal_tex, wuv).rg * 2.0 - 1.0;
		// Relieve en los ejes del cuerpo y no en la tangente del atlas: sin saltos en las
		// costuras de UV (y LITE no necesita tangentes).
		vec3 dir = vec3(wn.x * 0.894, -wn.y, wn.x * 0.447) * (wet_l * stream_mask * 0.36);
		vec3 dv = (VIEW_MATRIX * (MODEL_MATRIX * vec4(dir, 0.0))).xyz;
		vec3 n0 = NORMAL * inversesqrt(max(dot(NORMAL, NORMAL), 1e-8));
		vec3 nw = n0 + dv - n0 * dot(n0, dv);
		NORMAL = nw * inversesqrt(max(dot(nw, nw), 1e-8));
	}
#ifndef LITE
	SPECULAR = specular_amount;
	float rim = pow(max(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 1e-5), 3.0);
	EMISSION = c * scatter_tint * rim * rim_amount * 0.25;
#else
	SPECULAR = mix(0.25, 0.25 + wet_spec, wet_l);
#endif
}

#ifndef LITE
void light() {
	float ndl = dot(NORMAL, LIGHT);
	vec3 diffuse = clamp((vec3(ndl) + wrap) / (vec3(1.0) + wrap), 0.0, 1.0);
	float terminator = clamp(1.0 - abs(ndl) * 2.2, 0.0, 1.0);
	diffuse *= mix(vec3(1.0), scatter_tint * 1.35, terminator * 0.35);
	DIFFUSE_LIGHT += diffuse * ATTENUATION * LIGHT_COLOR / PI;
	// Semivector blindado: VIEW = -LIGHT (contraluz exacto) daba normalize(0) = NaN.
	vec3 h = VIEW + LIGHT;
	h *= inversesqrt(max(dot(h, h), 1e-8));
	float shininess = exp2(10.0 * (1.0 - ROUGHNESS) + 1.0);
	float spec = pow(clamp(dot(NORMAL, h), 1e-5, 1.0), shininess) * (shininess + 8.0) / (8.0 * PI);
	float fresnel = 0.04 + 0.96 * pow(max(1.0 - clamp(dot(VIEW, h), 0.0, 1.0), 1e-5), 5.0);
	float amount = specular_amount + v_wet * wet_spec;
	SPECULAR_LIGHT += spec * fresnel * amount * clamp(ndl, 0.0, 1.0) * ATTENUATION * LIGHT_COLOR / PI;
}
#endif
