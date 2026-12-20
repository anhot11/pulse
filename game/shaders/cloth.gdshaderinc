// Tela procedural para las prendas generadas sobre el cuerpo.
// CUSTOM0 = (distancia al borde, panel de tul, zona, -), CUSTOM1 = (x, u, z, parte).
#ifdef LITE
render_mode cull_disabled, depth_draw_opaque, specular_disabled;
#else
render_mode cull_disabled, depth_draw_opaque;
#endif

#include "res://shaders/garment.gdshaderinc"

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

void vertex() {
	v_g = CUSTOM0;
	v_p = CUSTOM1;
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
	vec3 col = color_a.rgb;
	float rough = 0.85;
	float spec = 0.3;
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
		rough = 0.9;
		spec = 0.2;
	} else if (fabric == 2) {
		rough = 0.38;
		spec = 0.45;
		sheen = 0.25;
	} else if (fabric == 3) {
		rough = 0.2;
		spec = 0.7;
		sheen = 0.45;
	} else if (fabric == 4) {
		col = mix(col, color_b.rgb, lace(p) * 0.65);
		rough = 0.6;
	} else if (fabric == 6) {
		col *= 0.93 + 0.07 * sin(p.x * 260.0 + p.z * 160.0);
	}

	// Ribete del borde.
	if (trim_style == 1 && edge < trim_w) {
		col = color_b.rgb;
	} else if (trim_style == 2 && edge < trim_w) {
		// Encaje festoneado: ondas a lo largo del borde, con huecos del motivo.
		float along = (p.x + p.z) * 60.0 + p.y * 20.0;
		float scallop = trim_w * (0.35 + 0.65 * abs(sin(along)));
		if (edge < trim_w - scallop || lace(p * 1.4) < 0.35) {
			discard;
		}
		col = color_b.rgb;
		rough = 0.6;
	}
	if (band.y > 0.0 && abs(p.y - band.x) < band.y) {
		col = color_b.rgb;
	}

	// Panel de tul: transparencia por tramado (sin ordenar transparencias).
	if (v_g.y > 0.5) {
		float n = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
		float op = fabric == 4 ? mix(sheer_opacity * 0.6, 0.95, lace(p)) : sheer_opacity;
		if (n > op) {
			discard;
		}
	}

	// Interior un poco más oscuro (por el cuello o las mangas se ve el revés).
	if (!FRONT_FACING) {
		col *= 0.55;
	}
	col *= mix(1.0, 0.7, wet);
	ALBEDO = col;
	ROUGHNESS = mix(rough, 0.25, wet);
#ifdef LITE
	SPECULAR = 0.0;
#else
	SPECULAR = spec;
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0);
	EMISSION = col * rim * sheen * 0.35;
#endif
}
