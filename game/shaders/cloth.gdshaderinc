// Tela procedural para las prendas generadas sobre el cuerpo.
// CUSTOM0 = (distancia al borde, panel de tul, zona, -), CUSTOM1 = (x, u, z, parte).
#ifdef LITE
render_mode cull_disabled, depth_draw_opaque, specular_disabled;
#else
render_mode cull_disabled, depth_draw_opaque;
#endif

#include "res://shaders/garment.gdshaderinc"
#include "res://shaders/jiggle.gdshaderinc"

// Vuelo de la falda: desplazamiento del bajo (m), creciente desde la cintura.
uniform vec3 jig_drape = vec3(0.0);
uniform vec2 drape_range = vec2(0.2, -0.5);

uniform vec4 color_a : source_color = vec4(0.9, 0.9, 0.9, 1.0);
uniform vec4 color_b : source_color = vec4(0.2, 0.2, 0.25, 1.0);
// 0 algodón, 1 vaquero, 2 licra, 3 satén, 4 encaje, 5 malla, 6 punto/canalé
uniform int fabric = 0;
// 0 liso, 1 rayas, 2 cuadros, 3 lunares, 4 bloque inferior, 5 bloque lateral
uniform int pattern = 0;
// Ribete en el borde: 0 nada, 1 color secundario, 2 encaje festoneado
uniform int trim_style = 0;
uniform float trim_w = 0.0;
uniform float sheer_opacity : hint_range(0.0, 1.0) = 0.42;
// Banda de color secundario (cinturón, goma): centro en u y semiancho.
uniform vec2 band = vec2(-9.0, 0.0);
uniform float wet : hint_range(0.0, 1.0) = 0.0;
uniform bool tube = false;
// Tela con textura PBR (ropa de dormir: algodón del pijama, satén del camisón). Proyección
// sobre las coordenadas del cuerpo (x + z, u); fab_scale = repeticiones por unidad del
// cuerpo (cadera-cuello). El albedo es un factor neutro (≈ 0,9), como en la casa.
uniform bool use_fab = false;
uniform sampler2D fab_albedo : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform sampler2D fab_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D fab_rough : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform float fab_scale = 4.0;
uniform float fab_normal_k = 1.0;
// Dobladillo en los bordes (cuello, mangas, bajos): anchura en unidades del cuerpo.
uniform float hem_w = 0.045;

varying vec4 v_g;
varying vec4 v_p;

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

// Encaje: motivo floral repetido; devuelve 1 en el hilo, 0 en los huecos.
float lace(vec3 p) {
	vec2 q = vec2(p.x * 1.0 + p.z * 0.6, p.y) * 34.0;
	vec2 cell = fract(q) - 0.5;
	float r = length(cell);
	float petals = abs(sin(atan(cell.y, cell.x) * 3.0));
	float flower = smoothstep(0.08, 0.05, abs(r - 0.22 - 0.07 * petals));
	float net = smoothstep(0.06, 0.02, min(abs(fract(q.x + q.y * 0.5) - 0.5), abs(fract(q.x - q.y * 0.5) - 0.5)));
	float dotc = smoothstep(0.07, 0.04, r);
	return clamp(flower + net + dotc, 0.0, 1.0);
}

// Ruido de valor suave (0..1) para repartir los pliegues sin que se vean regulares.
float vnoise(vec2 q) {
	vec2 i = floor(q);
	vec2 f = fract(q);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash12(i);
	float b = hash12(i + vec2(1.0, 0.0));
	float c = hash12(i + vec2(0.0, 1.0));
	float d = hash12(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

// Pliegues orgánicos muy suaves (sin ondas periódicas ni franjas tipo cebra).
float folds(vec3 p) {
	float n1 = vnoise(vec2(p.x * 5.0 + p.z * 4.0, p.y * 5.0));
	float n2 = vnoise(vec2(p.x * 11.0 - p.z * 7.0, p.y * 13.0));
	return smoothstep(0.42, 0.9, n1 * 0.65 + n2 * 0.35);
}

// Perfil 3D redondeado del dobladillo según la distancia al borde d: canto enrollado
// con volumen real (deja de verse como un recorte de papel).
float hem_profile(float d) {
	float rise = smoothstep(0.0, hem_w * 0.28, d);
	float ridge = 1.0 - 0.55 * smoothstep(hem_w * 0.55, hem_w, d);
	return rise * ridge;
}

// Pespunte del dobladillo y de las costuras: d = distancia a la línea, along = posición a
// lo largo; aa apaga las puntadas cuando miden menos de un píxel.
float stitch(float d, float along, float aa) {
	float line = 1.0 - smoothstep(0.0007, 0.0016, abs(d));
	float dash = smoothstep(0.25, 0.35, fract(along)) * smoothstep(0.95, 0.85, fract(along));
	return line * dash * aa;
}

#ifndef LITE
// Relieve sin tangentes (gradiente de superficie con derivadas de pantalla): vale para
// gl_compatibility y para mallas generadas sin UV ni tangentes.
vec3 bump_normal(vec3 n, vec3 pos, float h, float strength) {
	vec3 dpdx = dFdx(pos);
	vec3 dpdy = dFdy(pos);
	vec3 r1 = cross(dpdy, n);
	vec3 r2 = cross(n, dpdx);
	float det = dot(dpdx, r1);
	vec3 grad = sign(det) * (dFdx(h) * r1 + dFdy(h) * r2);
	vec3 r = abs(det) * n - strength * grad;
	// Derivadas degeneradas (píxeles de silueta): se queda la normal original.
	return dot(r, r) > 1e-30 ? normalize(r) : n;
}

// Normal del mapa de la tela con un marco tangente sacado de las derivadas de pantalla
// (las prendas no tienen UV ni tangentes). Solo RG, como pbr_normal() de la casa.
vec3 fab_normal_at(vec3 n, vec3 pos, vec2 uv, float k) {
	vec3 dp1 = dFdx(pos);
	vec3 dp2 = dFdy(pos);
	vec2 duv1 = dFdx(uv);
	vec2 duv2 = dFdy(uv);
	vec3 dp2perp = cross(dp2, n);
	vec3 dp1perp = cross(n, dp1);
	vec3 t = dp2perp * duv1.x + dp1perp * duv2.x;
	vec3 b = dp2perp * duv1.y + dp1perp * duv2.y;
	float inv = inversesqrt(max(max(dot(t, t), dot(b, b)), 1e-24));
	vec2 xy = texture(fab_normal, uv).xy * 2.0 - 1.0;
	float z = sqrt(max(1.0 - dot(xy, xy), 0.0));
	xy *= k;
	// El verde apunta hacia -v (convención OpenGL de tools/gen_textures.gd).
	return normalize(t * inv * xy.x - b * inv * xy.y + n * max(z, 0.05));
}

// Altura del tejido (0..1) por tipo de tela; los hilos miden unos milímetros.
float weave(vec3 p, int f) {
	vec2 q = vec2(p.x + p.z * 0.8, p.y);
	if (f == 1) {
		// Sarga del vaquero: diagonales marcadas.
		return 0.5 + 0.5 * sin((q.y * 2.0 + q.x) * 420.0);
	} else if (f == 6) {
		// Punto/canalé: costillas verticales y bucles.
		return 0.5 + 0.5 * sin(q.x * 260.0) * (0.75 + 0.25 * sin(q.y * 520.0));
	} else if (f == 2 || f == 3) {
		// Licra y satén: casi lisos, un microgranulado muy fino.
		return 0.5 + 0.5 * sin(q.x * 900.0) * sin(q.y * 900.0);
	}
	// Algodón: tafetán (trama y urdimbre cruzadas).
	return 0.5 + 0.25 * (sin(q.x * 700.0) + sin(q.y * 700.0));
}
#endif

void vertex() {
	v_g = CUSTOM0;
	v_p = CUSTOM1;
	VERTEX += body_jiggle(CUSTOM1.xyz, CUSTOM1.w);
	if (tube) {
		float t = clamp((drape_range.x - CUSTOM1.y) / max(drape_range.x - drape_range.y, 0.05), 0.0, 1.0);
		VERTEX += jig_drape * t * t;
	}
}

void fragment() {
	vec3 p = v_p.xyz;
	float s = v_g.x;
	float ps = garment_prims(p);
	float sd = max(s, ps);
	if (sd < 0.0) {
		discard;
	}
	float edge = sd;
	// La falda de tubo guarda un margen fijo en su borde (nunca se recorta).
	float hem_d = tube ? max(edge - 0.06, 0.0) : edge;
	vec3 col = color_a.rgb;
	// Algodón: mate pero con algo de brillo de hilo; cada tejido se separa en rugosidad.
	float rough = 0.8;
	float spec = 0.32;
	float sheen = 0.0;

	// Estampado.
	if (pattern == 1) {
		col = mix(col, color_b.rgb, step(0.5, fract(p.y * 9.0)));
	} else if (pattern == 2) {
		float c = step(0.5, fract(p.y * 8.0)) + step(0.5, fract((p.x + p.z) * 8.0));
		col = mix(col, color_b.rgb, 0.5 * abs(c - 1.0));
	} else if (pattern == 3) {
		vec2 q = vec2(p.x + p.z * 0.7, p.y) * 16.0;
		q.x += step(0.5, fract(q.y * 0.5)) * 0.5;
		col = mix(col, color_b.rgb, smoothstep(0.24, 0.2, length(fract(q) - 0.5)));
	} else if (pattern == 4) {
		col = mix(col, color_b.rgb, step(p.y, 0.25));
	} else if (pattern == 5) {
		col = mix(col, color_b.rgb, step(0.78, abs(p.x) / (length(p.xz) + 1e-4)));
	}

	if (fabric == 1) {
		// Vaquero: sarga diagonal y desgaste claro en la parte delantera del muslo.
		float tw = sin((p.y * 2.0 + p.x + p.z) * 420.0);
		float aa = clamp(1.0 - fwidth((p.y * 2.0 + p.x + p.z) * 420.0) * 0.3, 0.0, 1.0);
		float worn = smoothstep(0.1, 0.5, p.z * 4.0) * smoothstep(-0.05, -0.45, p.y) * smoothstep(-1.0, -0.6, p.y);
		col *= 1.0 + tw * 0.06 * aa;
		col = mix(col, col * 1.45 + 0.04, worn * 0.35);
		rough = 0.92;
		spec = 0.18;
	} else if (fabric == 2) {
		// Licra: satinada y elástica, brillo suave en las zonas estiradas.
		rough = 0.3;
		spec = 0.55;
		sheen = 0.3;
	} else if (fabric == 3) {
		// Satén: muy pulido.
		rough = 0.14;
		spec = 0.8;
		sheen = 0.55;
	} else if (fabric == 4) {
		col = mix(col, color_b.rgb, lace(p) * 0.65);
		rough = 0.55;
	} else if (fabric == 5) {
		rough = 0.7;
	} else if (fabric == 6) {
		col *= 0.93 + 0.07 * sin(p.x * 260.0 + p.z * 160.0);
		rough = 0.95;
		spec = 0.18;
	}

	// Textura PBR de la tela (ropa de dormir): mezcla legible y rugosidad del mapa.
	vec2 fuv = vec2(p.x + p.z * 0.8, p.y) * fab_scale;
	if (use_fab) {
		vec3 fa = texture(fab_albedo, fuv).rgb;
		col *= mix(vec3(1.0), fa, 0.92) * 1.04;
		rough = texture(fab_rough, fuv).r;
	}

	// Dobladillo grueso y costuras dobles: el canto redondeado oscurece hacia la piel y
	// levanta brillo en el lomo de la vuelta para dar grosor real (nunca aspecto de papel).
	bool hems = fabric != 4 && fabric != 5 && trim_style != 2;
	float hem = 0.0;
	float seam_st = 0.0;
	float aa_e = clamp(1.0 - fwidth(hem_d) / 0.0024, 0.0, 1.0);
	float hem_along = dot(p, vec3(1.0, 0.6, 0.8)) * 165.0;
	if (hems && hem_d < hem_w) {
		hem = hem_profile(hem_d);
		// Sombra marcada del canto enrollado + ligero realce en el lomo doblado.
		float lip_ao = mix(0.58, 1.0, smoothstep(0.0, hem_w * 0.38, hem_d));
		float ridge_hi = smoothstep(hem_w * 0.24, hem_w * 0.48, hem_d) * (1.0 - smoothstep(hem_w * 0.48, hem_w * 0.82, hem_d));
		col *= lip_ao * (1.0 + 0.09 * ridge_hi);
		// Doble pespunte de borde real.
		float st1 = stitch(hem_d - hem_w * 0.68, hem_along, aa_e);
		float st2 = stitch(hem_d - hem_w * 0.84, hem_along, aa_e);
		float st = max(st1, st2);
		col *= 1.0 - 0.28 * st;
		rough = mix(rough, max(0.18, rough * 0.88), hem);
		seam_st = st;
	}
	// Costuras laterales y de hombro (plano medio del cuerpo, z ≈ 0) en tronco y piernas.
	float aa_z = clamp(1.0 - fwidth(p.z) / 0.0018, 0.0, 1.0);
	float seam = 0.0;
	if (hems && v_p.w != 1.0 && abs(p.x) > 0.04) {
		seam = 1.0 - smoothstep(0.0015, 0.0045, abs(p.z));
		col *= 1.0 - 0.1 * seam * aa_z;
		seam_st = max(seam_st, stitch(abs(p.z) - 0.0032, p.y * 150.0, aa_z));
		col *= 1.0 - 0.15 * stitch(abs(p.z) - 0.0032, p.y * 150.0, aa_z);
	}
	// Pliegues: oclusión muy sutil para dar volumen sin rayar la tela.
	float fold_k = fabric == 2 ? 0.2 : (fabric == 6 ? 0.5 : (fabric == 4 || fabric == 5 ? 0.0 : 1.0));
	float fold = folds(p) * fold_k;
	col *= 1.0 - 0.018 * fold;

	// Ribete del borde.
	if (trim_style == 1 && edge < trim_w) {
		col = color_b.rgb;
	} else if (trim_style == 2 && edge < trim_w) {
		// Encaje festoneado visible sin agujeros rotos en móvil.
		float along = (p.x + p.z) * 52.0 + p.y * 18.0;
		float scallop = trim_w * (0.25 + 0.55 * abs(sin(along)));
		col = mix(col, color_b.rgb, smoothstep(0.0, trim_w, trim_w - edge + scallop * 0.35));
		rough = 0.58;
	}
	if (band.y > 0.0 && abs(p.y - band.x) < band.y) {
		col = color_b.rgb;
	}

	// Panel de tul/encaje: transparencia suave sin agujerear todo el sujetador.
	if (v_g.y > 0.5) {
		float n = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
		float op = fabric == 4 ? mix(max(sheer_opacity, 0.72), 0.98, lace(p)) : max(sheer_opacity, 0.55);
		if (n > op) {
			discard;
		}
	}

	// Interior un poco más oscuro (por el cuello o las mangas se ve el revés).
	if (!FRONT_FACING) {
		col *= 0.55;
	}
	// Ropa mojada: se oscurece visiblemente y gana brillo húmedo al llover.
	col *= mix(1.0, 0.54, wet);
	ALBEDO = col;
	ROUGHNESS = mix(rough, max(0.14, rough * 0.30), wet);
#ifdef LITE
	SPECULAR = 0.0;
#else
	SPECULAR = spec;
	if (use_fab) {
		NORMAL = fab_normal_at(NORMAL, VERTEX, fuv, fab_normal_k);
	}
	// Micro-relieve del tejido: se apaga con la distancia (fwidth) para no centellear. Con
	// textura de tela ya lo trae el mapa. Se suman el dobladillo, las costuras y los
	// pliegues (alturas en metros aproximados).
	float freq = fwidth(p.x * 700.0) + fwidth(p.y * 700.0);
	float fade = clamp(1.0 - freq * 0.35, 0.0, 1.0);
	float bump_k = fabric == 1 ? 0.0006 : (fabric == 6 ? 0.0007 : ((fabric == 2 || fabric == 3) ? 0.00012 : 0.0004));
	float h = 0.0;
	if (!use_fab && fabric != 4 && fabric != 5) {
		h += weave(p, fabric) * bump_k * fade;
	}
	h += hem * 0.0062 * aa_e + seam * 0.0012 * aa_z - seam_st * 0.0006 + fold * 0.00035;
	NORMAL = bump_normal(NORMAL, VERTEX, h, 1.0);
	// Brillo de borde (pelusa) en algodón, vaquero y punto: la tela se aclara a contraluz.
	float fuzz = fabric == 0 ? 0.35 : (fabric == 1 ? 0.28 : (fabric == 6 ? 0.45 : 0.0));
	RIM = fuzz * (1.0 - wet);
	RIM_TINT = 0.55;
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0);
	EMISSION = col * rim * sheen * 0.35;
#endif
}
