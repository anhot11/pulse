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

// Distancia con signo a un triángulo 2D (negativa dentro), de Inigo Quilez, blindada
// contra aristas degeneradas (división por cero) y con signo ±1 (sign(0) = 0 anulaba la
// forma entera). Mismo cálculo que GarmentShape._tri2d.
float c_tri2d(vec2 p, vec2 p0, vec2 p1, vec2 p2) {
	vec2 e0 = p1 - p0;
	vec2 e1 = p2 - p1;
	vec2 e2 = p0 - p2;
	vec2 v0 = p - p0;
	vec2 v1 = p - p1;
	vec2 v2 = p - p2;
	vec2 pq0 = v0 - e0 * clamp(dot(v0, e0) / max(dot(e0, e0), 1e-8), 0.0, 1.0);
	vec2 pq1 = v1 - e1 * clamp(dot(v1, e1) / max(dot(e1, e1), 1e-8), 0.0, 1.0);
	vec2 pq2 = v2 - e2 * clamp(dot(v2, e2) / max(dot(e2, e2), 1e-8), 0.0, 1.0);
	float s = (e0.x * e2.y - e0.y * e2.x) < 0.0 ? -1.0 : 1.0;
	vec2 d = min(min(vec2(dot(pq0, pq0), s * (v0.x * e0.y - v0.y * e0.x)),
			vec2(dot(pq1, pq1), s * (v1.x * e1.y - v1.y * e1.x))),
			vec2(dot(pq2, pq2), s * (v2.x * e2.y - v2.y * e2.x)));
	return -sqrt(max(d.x, 0.0)) * (d.y < 0.0 ? -1.0 : 1.0);
}

// Copas y tirantes (mismas uniformes que garment_prims). Las copas son triángulos
// redondeados (tri_b.w = radio de esquina, ya encogidos en GarmentShape.prims) y se
// cortan por delante con una intersección continua (sin escalón en z): curvas suaves en
// vez de esquinas de cuchilla. Mismo cálculo que GarmentShape.prim_sdf.
float cloth_prims(vec3 p) {
	float d = -9.0;
	for (int k = 0; k < 2; k++) {
		if (k >= tri_n) break;
		vec4 a = tri_a[k];
		vec4 b = tri_b[k];
		float cup = max(b.w, 0.0) - c_tri2d(p.xy, a.xy, a.zw, b.xy);
		d = max(d, min(cup, p.z - b.z));
	}
	for (int k = 0; k < 12; k++) {
		if (k >= cap_n) break;
		vec4 a = cap_a[k];
		vec3 ba = cap_b[k].xyz - a.xyz;
		vec3 pa = p - a.xyz;
		float h = clamp(dot(pa, ba) / max(dot(ba, ba), 1e-8), 0.0, 1.0);
		d = max(d, a.w - length(pa - ba * h));
	}
	return d;
}

// Encaje: motivo floral repetido; devuelve 1 en el hilo, 0 en los huecos.
float lace(vec3 p) {
	vec2 q = vec2(p.x * 1.0 + p.z * 0.6, p.y) * 34.0;
	vec2 cell = fract(q) - 0.5;
	float r = length(cell);
	// atan(0, 0) no está definido (NaN en algunos Mali): se desplaza un pelo del centro.
	float petals = abs(sin(atan(cell.y, cell.x + (r < 1e-5 ? 1e-5 : 0.0)) * 3.0));
	float flower = smoothstep(0.08, 0.05, abs(r - 0.22 - 0.07 * petals));
	float net = smoothstep(0.06, 0.02, min(abs(fract(q.x + q.y * 0.5) - 0.5), abs(fract(q.x - q.y * 0.5) - 0.5)));
	float dotc = smoothstep(0.07, 0.04, r);
	return clamp(flower + net + dotc, 0.0, 1.0);
}

// Encaje nítido de cerca y promedio estable de lejos (sin centelleo ni agujeros rotos).
float lace_aa(vec3 p) {
	float fw = fwidth(p.y * 34.0) + fwidth((p.x + p.z * 0.6) * 34.0);
	return mix(0.5, lace(p), clamp(1.4 - fw * 2.2, 0.0, 1.0));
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

// Campo de pliegues orgánicos (0..1, media ≈ 0,5): ondas largas que caen en vertical
// (la tela cuelga) más un pliegue cruzado corto; sin periodicidad ni franjas de cebra.
float folds(vec3 p) {
	vec2 q = vec2(p.x + p.z * 0.8, p.y);
	float n1 = vnoise(vec2(q.x * 7.0, q.y * 2.6));
	float n2 = vnoise(vec2(q.x * 11.0 - q.y * 4.0, q.y * 9.0) + vec2(17.0, 3.0));
	float n3 = vnoise(vec2(q.x * 3.0 + 5.0, q.y * 1.4));
	return clamp(n1 * 0.55 + n2 * 0.25 + n3 * 0.2, 0.0, 1.0);
}

// Perfil 3D redondeado del dobladillo según la distancia al borde d: canto enrollado
// con volumen real (deja de verse como un recorte de papel).
float hem_profile(float d) {
	float hw = max(hem_w, 1e-4);
	float rise = smoothstep(0.0, hw * 0.28, d);
	float ridge = 1.0 - 0.55 * smoothstep(hw * 0.55, hw, d);
	return rise * ridge;
}

// Pespunte del dobladillo y de las costuras: d = distancia a la línea, along = posición a
// lo largo; aa apaga las puntadas cuando miden menos de un píxel. Ancho y corte de cada
// puntada filtrados con fwidth: líneas limpias sin dientes de sierra.
float stitch(float d, float along, float aa) {
	float fw = fwidth(d);
	float line = 1.0 - smoothstep(0.0006, 0.0015 + fw, abs(d));
	float fa = fract(along);
	float fwa = min(fwidth(along), 0.3);
	float dash = smoothstep(0.22 - fwa, 0.34 + fwa, fa) * (1.0 - smoothstep(0.84 - fwa, 0.96 + fwa, fa));
	return line * dash * aa;
}

#ifndef LITE
// Relieve sin tangentes (gradiente de superficie con derivadas de pantalla): vale para
// gl_compatibility y para mallas generadas sin UV ni tangentes. Todo va normalizado por
// el área del píxel, así los umbrales no dependen de la distancia a la cámara; en
// siluetas o derivadas degeneradas se vuelve suavemente a la normal original (sin
// parpadeos ni píxeles negros en móvil).
vec3 bump_normal(vec3 n, vec3 pos, float h, float strength) {
	vec3 dpdx = dFdx(pos);
	vec3 dpdy = dFdy(pos);
	vec3 r1 = cross(dpdy, n);
	vec3 r2 = cross(n, dpdx);
	float det = dot(dpdx, r1);
	float inv_area = inversesqrt(max(dot(dpdx, dpdx) * dot(dpdy, dpdy), 1e-30));
	float det_n = det * inv_area;
	vec3 grad = (det < 0.0 ? -1.0 : 1.0) * (dFdx(h) * r1 + dFdy(h) * r2) * inv_area;
	vec3 r = abs(det_n) * n - strength * grad;
	vec3 bn = r * inversesqrt(max(dot(r, r), 1e-12));
	float ok = smoothstep(0.03, 0.18, abs(det_n)) * smoothstep(0.0, 0.25, dot(bn, n));
	vec3 m = mix(n, bn, ok);
	return m * inversesqrt(max(dot(m, m), 1e-12));
}

// Normal del mapa de la tela con un marco tangente sacado de las derivadas de pantalla
// (las prendas no tienen UV ni tangentes). Solo RG, como pbr_normal() de la casa. Si el
// marco es degenerado (silueta, UV casi constantes) se funde con la normal original.
vec3 fab_normal_at(vec3 n, vec3 pos, vec2 uv, float k) {
	vec3 dp1 = dFdx(pos);
	vec3 dp2 = dFdy(pos);
	vec2 duv1 = dFdx(uv);
	vec2 duv2 = dFdy(uv);
	vec3 dp2perp = cross(dp2, n);
	vec3 dp1perp = cross(n, dp1);
	vec3 t = dp2perp * duv1.x + dp1perp * duv2.x;
	vec3 b = dp2perp * duv1.y + dp1perp * duv2.y;
	float tb = max(dot(t, t), dot(b, b));
	float ref = dot(dp1, dp1) * dot(duv1, duv1) + dot(dp2, dp2) * dot(duv2, duv2);
	float ok = smoothstep(0.004, 0.05, tb / max(ref, 1e-30));
	float inv = inversesqrt(max(tb, 1e-24));
	vec2 xy = texture(fab_normal, uv).xy * 2.0 - 1.0;
	float z = sqrt(max(1.0 - dot(xy, xy), 0.0));
	xy *= k;
	// El verde apunta hacia -v (convención OpenGL de tools/gen_textures.gd).
	vec3 fn = t * inv * xy.x - b * inv * xy.y + n * max(z, 0.05);
	fn *= inversesqrt(max(dot(fn, fn), 1e-12));
	vec3 m = mix(n, fn, ok);
	return m * inversesqrt(max(dot(m, m), 1e-12));
}

// Altura del tejido (0..1) por tipo de tela; los hilos miden unos milímetros.
float weave(vec3 p, int f) {
	vec2 q = vec2(p.x + p.z * 0.8, p.y);
	if (f == 1) {
		// Sarga del vaquero: diagonales marcadas.
		return 0.5 + 0.5 * sin((q.y * 2.0 + q.x) * 420.0);
	} else if (f == 6) {
		// Punto/canalé: costillas verticales marcadas y bucles.
		float rib = 0.5 + 0.5 * sin(q.x * 260.0);
		return rib * rib * (0.8 + 0.2 * sin(q.y * 520.0));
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
	float ps = cloth_prims(p);
	float sd = max(s, ps);
	// Borde con antialias óptico: en vez del recorte duro (sd < 0) se reparte en ~1 píxel
	// con un tramado estable en pantalla; la tela sigue opaca (depth_draw_opaque) y la
	// ropa interior conserva su forma exacta.
	float edge_aa = clamp(fwidth(sd), 1e-5, 0.008);
	float dither = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
	if (clamp(sd / edge_aa + 0.5, 0.0, 1.0) <= dither) {
		discard;
	}
	float edge = max(sd, 0.0);
	// La falda de tubo guarda un margen fijo en su borde (nunca se recorta).
	float hem_d = tube ? max(edge - 0.06, 0.0) : edge;
	vec3 col = color_a.rgb;
	// Algodón: mate pero con algo de brillo de hilo; cada tejido se separa en rugosidad.
	float rough = 0.82;
	float spec = 0.3;
	float sheen = 0.0;
	// Atenuación de los detalles finos con la distancia (evita moaré y centelleo).
	vec2 wq = vec2(p.x + p.z * 0.8, p.y);
	float fine_fw = fwidth(wq.x * 260.0) + fwidth(wq.y * 260.0);
	float fine_aa = clamp(1.0 - fine_fw * 0.45, 0.0, 1.0);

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

	// Separación física de los 7 tejidos.
	float fold_k = 0.1;
	if (fabric == 0) {
		// Algodón: mate, con pelusa y un jaspeado de hilo muy leve.
		float lint = vnoise(wq * 140.0);
		col *= mix(1.0, 0.965 + 0.07 * lint, fine_aa);
		fold_k = 0.11;
	} else if (fabric == 1) {
		// Vaquero: sarga diagonal, hilo de trama jaspeado y desgaste suave en el muslo.
		float ta = (wq.y * 2.0 + wq.x) * 420.0;
		float tw = sin(ta);
		float aa = clamp(1.0 - fwidth(ta) * 0.3, 0.0, 1.0);
		float slub = vnoise(vec2(wq.x * 60.0, wq.y * 900.0));
		float worn = smoothstep(0.1, 0.5, p.z * 4.0) * smoothstep(-0.05, -0.45, p.y) * smoothstep(-1.0, -0.6, p.y);
		worn *= 0.75 + 0.25 * vnoise(wq * 18.0);
		col *= 1.0 + (tw * 0.06 + (slub - 0.5) * 0.08) * aa;
		col = mix(col, col * 1.38 + 0.035, worn * 0.3);
		rough = 0.9;
		spec = 0.2;
		fold_k = 0.1;
	} else if (fabric == 2) {
		// Licra: satinada y elástica; Fresnel suave en los contornos estirados.
		rough = 0.32;
		spec = 0.52;
		sheen = 0.3;
		fold_k = 0.075;
	} else if (fabric == 3) {
		// Satén: muy pulido, con vetas de brillo alargadas en la dirección del hilo
		// (anisotropía aproximada sin tangentes).
		float streak = vnoise(vec2(wq.x * 90.0, wq.y * 6.0));
		rough = mix(0.12, 0.24, streak);
		spec = mix(0.72, 0.85, 1.0 - streak);
		sheen = 0.5;
		fold_k = 0.12;
	} else if (fabric == 4) {
		col = mix(col, color_b.rgb, lace_aa(p) * 0.65);
		rough = 0.55;
		spec = 0.34;
		fold_k = 0.05;
	} else if (fabric == 5) {
		// Malla: red hexagonal equilibrada (ni plástico ni papel).
		vec2 mq = wq * 120.0;
		float net = max(abs(fract(mq.x + mq.y * 0.5) - 0.5), abs(fract(mq.x - mq.y * 0.5) - 0.5));
		col *= mix(1.0, 0.86 + 0.2 * smoothstep(0.32, 0.48, net), fine_aa);
		rough = 0.68;
		spec = 0.3;
		fold_k = 0.06;
	} else if (fabric == 6) {
		// Punto/canalé: costillas verticales con relieve de color.
		float rib = 0.5 + 0.5 * sin(wq.x * 260.0);
		col *= mix(1.0, 0.9 + 0.13 * rib, fine_aa);
		rough = 0.95;
		spec = 0.18;
		fold_k = 0.13;
	}

	// Textura PBR de la tela (ropa de dormir): mezcla legible y rugosidad del mapa.
	vec2 fuv = vec2(p.x + p.z * 0.8, p.y) * fab_scale;
	if (use_fab) {
		vec3 fa = texture(fab_albedo, fuv).rgb;
		col *= mix(vec3(1.0), fa, 0.92) * 1.04;
		float fr = texture(fab_rough, fuv).r;
		rough = fabric == 3 ? mix(fr, rough, 0.35) : fr;
	}

	// Pliegues orgánicos con volumen: sombra en los valles y ligero realce en las crestas.
	float fold_n = folds(p);
	float fold_s = clamp((fold_n - 0.5) * 2.6, -1.0, 1.0);
	fold_s = fold_s * (1.5 - 0.5 * fold_s * fold_s);
	col *= 1.0 + fold_k * (0.4 * max(fold_s, 0.0) + min(fold_s, 0.0));

	// Dobladillo grueso y costuras dobles: el canto redondeado oscurece hacia la piel y
	// levanta brillo en el lomo de la vuelta para dar grosor real (nunca aspecto de papel).
	bool hems = fabric != 4 && fabric != 5 && trim_style != 2;
	float hw = max(hem_w, 1e-4);
	float hem = 0.0;
	float seam_st = 0.0;
	float aa_e = clamp(1.0 - fwidth(hem_d) / 0.0024, 0.0, 1.0);
	float hem_along = dot(p, vec3(1.0, 0.6, 0.8)) * 165.0;
	// Bisel óptico: una línea de ~1,5 px algo más oscura marca el grosor del canto.
	if (!tube) {
		float bevel = 1.0 - smoothstep(0.0, edge_aa * 1.6, edge);
		col *= 1.0 - 0.22 * bevel;
	}
	if (hems && hem_d < hw) {
		hem = hem_profile(hem_d);
		// Sombra de contacto contra la piel justo en el canto + brillo del lomo enrollado.
		float lip_ao = mix(0.6, 1.0, smoothstep(0.0, hw * 0.28, hem_d));
		float ridge_hi = smoothstep(hw * 0.24, hw * 0.46, hem_d) * (1.0 - smoothstep(hw * 0.5, hw * 0.82, hem_d));
		col *= lip_ao * (1.0 + 0.1 * ridge_hi);
		// Doble pespunte de borde limpio.
		float st1 = stitch(hem_d - hw * 0.68, hem_along, aa_e);
		float st2 = stitch(hem_d - hw * 0.84, hem_along, aa_e);
		float st = max(st1, st2);
		seam_st = st;
		rough = mix(rough, max(0.18, rough * 0.88), hem);
	}
	// Costuras laterales y de hombro (plano medio del cuerpo, z ≈ 0) en tronco y piernas;
	// la falda de tubo no lleva costura falsa.
	float aa_z = clamp(1.0 - fwidth(p.z) / 0.0018, 0.0, 1.0);
	float seam = 0.0;
	if (hems && !tube && v_p.w != 1.0 && abs(p.x) > 0.04) {
		seam = 1.0 - smoothstep(0.0015, 0.0045, abs(p.z));
		col *= 1.0 - 0.1 * seam * aa_z;
		seam_st = max(seam_st, stitch(abs(p.z) - 0.0032, p.y * 150.0, aa_z));
	}
	if (seam_st > 0.0) {
		// Vaquero: hilo ocre de costura; el resto, puntada hundida algo más oscura.
		if (fabric == 1) {
			col = mix(col, vec3(0.72, 0.5, 0.2), seam_st * 0.8);
		} else {
			col *= 1.0 - 0.26 * seam_st;
		}
	}

	// Ribete del borde.
	if (trim_style == 1 && edge < trim_w) {
		col = color_b.rgb * mix(0.9, 1.0, smoothstep(0.0, trim_w * 0.5, edge));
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
		float op = fabric == 4 ? mix(max(sheer_opacity, 0.72), 0.98, lace(p)) : max(sheer_opacity, 0.55);
		if (dither > op) {
			discard;
		}
	}

	// Interior un poco más oscuro (por el cuello o las mangas se ve el revés).
	if (!FRONT_FACING) {
		col *= 0.55;
	}
	// Ropa mojada: se oscurece visiblemente y gana brillo húmedo al llover.
	float wk = clamp(wet, 0.0, 1.0);
	col *= mix(1.0, 0.54, wk);
	ALBEDO = clamp(col, vec3(0.0), vec3(1.0));
	ROUGHNESS = clamp(mix(rough, max(0.14, rough * 0.30), wk), 0.04, 1.0);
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
	float bump_k = fabric == 1 ? 0.0006 : (fabric == 6 ? 0.0008 : ((fabric == 2 || fabric == 3) ? 0.00012 : 0.0004));
	float h = 0.0;
	if (!use_fab && fabric != 4 && fabric != 5) {
		h += weave(p, fabric) * bump_k * fade;
	}
	// Pliegue: ±4 mm sobre ondas de varios cm (pendiente real, no un tinte plano).
	h += fold_s * fold_k * 0.032;
	h += hem * 0.0062 * aa_e + seam * 0.0012 * aa_z - seam_st * 0.0006;
	NORMAL = bump_normal(NORMAL, VERTEX, h, 1.0);
	// Brillo de borde (pelusa) en algodón, vaquero y punto: la tela se aclara a contraluz.
	float fuzz = fabric == 0 ? 0.35 : (fabric == 1 ? 0.26 : (fabric == 6 ? 0.45 : 0.0));
	RIM = fuzz * (1.0 - wk);
	RIM_TINT = 0.55;
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0);
	EMISSION = col * rim * sheen * 0.35;
#endif
}
