// Tela procedural para las prendas generadas sobre el cuerpo.
// CUSTOM0 = (distancia al borde, panel de tul | avance de la puntilla, zona, perfil),
// CUSTOM1 = (x, u, z, parte). Zona: 0 tela, 1 cordón 3D del dobladillo, 2 puntilla de encaje.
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
// 0 liso, 1 raya diplomática fina, 2 vichy/escocés fino, 3 lunares, 4 bloque inferior, 5 bloque lateral, 6 franja deportiva lateral,
// 7 jaspeado deportivo (heather/mélange) con costuras planas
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
// La tela acaba esta distancia antes del borde, escondida bajo el cordón 3D.
uniform float hem_cut = 0.0;
// Tapeta central con botones (camisas y pijama).
uniform bool placket = false;
// Banda horizontal exacta (contorno del sujetador): u inferior, u superior, |x| máximo.
uniform vec3 strip = vec3(0.0, -1.0, 0.0);
// --- Confección opcional (apagada por defecto: ver Outfit._detail_params) ---
// Cinturilla/banda del mismo tejido, con canalé elástico, en vez del color secundario.
uniform bool band_self = false;
// Cordón con lazada en el centro de la cinturilla.
uniform bool drawcord = false;
// Hilo metálico (lurex) entretejido: destellos finos que se promedian de lejos.
uniform float lurex : hint_range(0.0, 1.0) = 0.0;
// Frunces horizontales recogidos en los costados, por debajo de la altura ruche_u.
uniform float ruching : hint_range(0.0, 1.0) = 0.0;
uniform float ruche_u = 0.26;
// Canesú de encaje forrado por encima de esta altura (9 = sin canesú).
uniform float yoke_u = 9.0;
// Americana: solapas, camisa, botones y pañuelo. suit_v = (u del botón, u del cuello, semiancho).
uniform bool suit_detail = false;
uniform vec3 suit_v = vec3(0.33, 0.94, 0.12);
uniform bool trouser_crease = false;
// Tirante asimétrico (1 izquierda, -1 derecha, 0 los dos) y cintas cruzadas al torso
// (u, pendiente, semiancho, |x| máximo). Ver GarmentShape.wrap_sdf.
uniform float strap_side = 0.0;
uniform vec4 wrap = vec4(0.0);
// Ejes del brazo (hombro, codo, muñeca) y la pierna (cadera, rodilla, tobillo) izquierdos
// en reposo, en coordenadas del cuerpo (x, u, z).
uniform vec3 limb_arm0 = vec3(0.3, 0.85, 0.0);
uniform vec3 limb_arm1 = vec3(0.6, 0.45, 0.0);
uniform vec3 limb_arm2 = vec3(0.85, 0.1, 0.05);
uniform vec3 limb_leg0 = vec3(0.18, 0.0, 0.0);
uniform vec3 limb_leg1 = vec3(0.2, -0.85, 0.0);
uniform vec3 limb_leg2 = vec3(0.22, -1.6, -0.05);

varying vec4 v_g;
varying vec4 v_p;
// Coordenadas de patronaje: (alrededor, a lo largo, brazo 0..1).
varying vec3 v_c;

// "Alrededor" es el ángulo en torno al tronco, la pierna o el brazo (0 en la costura lateral,
// + delante, - detrás) por su radio medio: rayas, cuadros e hilo siguen el cuerpo sin
// estirarse en los costados ni tener saltos (delante y detrás se reflejan en el centro).
vec3 cloth_coords(vec3 p, float part) {
	float ax = abs(p.x);
	if (part > 0.5 && part < 1.5) {
		vec3 q = vec3(ax, p.y, p.z);
		vec3 up = limb_arm1 - limb_arm0;
		vec3 fo = limb_arm2 - limb_arm1;
		float lu = max(length(up), 1e-3);
		float lf = max(length(fo), 1e-3);
		up /= lu;
		fo /= lf;
		// Vector desde el eje, fundido en el codo para que las rayas no se quiebren.
		vec3 a = q - limb_arm0;
		vec3 b = q - limb_arm1;
		float along = dot(a, up);
		float k = smoothstep(-0.1, 0.1, along - lu);
		vec3 r = mix(a - up * along, b - fo * dot(b, fo), k);
		vec2 side = normalize(vec2(-up.y, up.x) + vec2(1e-5, 0.0));
		return vec3(atan(r.z, max(abs(dot(r.xy, side)), 1e-4)) * 0.11, -mix(along, lu + dot(b, fo), k), 1.0);
	}
	float leg = (1.0 - smoothstep(-0.25, 0.02, p.y)) * (tube ? 0.0 : 1.0);
	float kn = clamp((limb_leg0.y - p.y) / max(limb_leg0.y - limb_leg1.y, 1e-3), 0.0, 1.0);
	float an = clamp((limb_leg1.y - p.y) / max(limb_leg1.y - limb_leg2.y, 1e-3), 0.0, 1.0);
	vec2 c = mix(mix(limb_leg0.xz, limb_leg1.xz, kn), limb_leg2.xz, an) * leg;
	// En la pierna el ángulo sigue hasta ±pi en la costura interior: casa con el centro del
	// tronco (0,3 · pi/2 ≈ 0,19 · 2,4) y las rayas bajan rectas por la entrepierna.
	float dx = ax - c.x;
	dx = abs(dx) < 1e-4 ? 1e-4 : dx;
	return vec3(atan(p.z - c.y, dx) * mix(0.3, 0.19, leg), p.y, 0.0);
}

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

// Dos cintas en X alrededor del torso (positivo = tela).
float wrap_sdf(vec3 p) {
	float dy = p.y - wrap.x;
	float inv = inversesqrt(1.0 + wrap.y * wrap.y);
	float a = abs(dy - wrap.y * p.x) * inv;
	float b = abs(dy + wrap.y * p.x) * inv;
	// Unión suave en el cruce, algo mayor que GarmentShape.WRAP_SOFT: la tela llega siempre por
	// debajo del cordón y no queda rendija en el ángulo agudo.
	float h = max(0.07 - abs(a - b), 0.0) / 0.07;
	return min(wrap.z - min(a, b) + h * h * 0.07 * 0.25, wrap.w - abs(p.x));
}

// Copas y tirantes (mismas uniformes que garment_prims). Las copas son triángulos
// redondeados (tri_b.w = radio de esquina, ya encogidos en GarmentShape.prims) y se
// cortan por delante con una intersección continua (sin escalón en z): curvas suaves en
// vez de esquinas de cuchilla. Mismo cálculo que GarmentShape.prim_sdf.
float cloth_prims(vec3 p) {
	float d = -9.0;
	if (strip.y > strip.x) {
		d = min(min(p.y - strip.x, strip.y - p.y), strip.z - abs(p.x));
	}
	for (int k = 0; k < 2; k++) {
		if (k >= tri_n) break;
		vec4 a = tri_a[k];
		vec4 b = tri_b[k];
		float cup = max(b.w, 0.0) - c_tri2d(p.xy, a.xy, a.zw, b.xy);
		d = max(d, min(cup, p.z - b.z));
	}
	if (wrap.z > 0.0) {
		d = max(d, wrap_sdf(p));
	}
	if (p.x * strap_side < 0.0) {
		return d;
	}
	// Tirantes en espejo: las 12 cápsulas describen el lado izquierdo.
	p.x = abs(p.x);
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
	float flower = (1.0 - smoothstep(0.05, 0.08, abs(r - 0.22 - 0.07 * petals)));
	float net = (1.0 - smoothstep(0.02, 0.06, min(abs(fract(q.x + q.y * 0.5) - 0.5), abs(fract(q.x - q.y * 0.5) - 0.5))));
	float dotc = (1.0 - smoothstep(0.04, 0.07, r));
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

// Ruido que se funde en su media (0,5) cuando el grano baja de un par de píxeles.
// px = tamaño del píxel en las unidades de q antes de escalar; k = frecuencia mayor.
float vnoise_aa(vec2 q, float px, float k) {
	return mix(vnoise(q), 0.5, smoothstep(0.45, 1.1, px * k));
}

// Fibras entremezcladas del punto jaspeado (0 oscura .. 1 clara): hebras cortas en dos
// direcciones más un moteado de baja frecuencia que sobrevive de lejos sin moaré.
// Cada octava va girada un ángulo distinto: la rejilla del ruido nunca se alinea.
float heather(vec2 q, float px) {
	float a = vnoise_aa(vec2(q.x * 88.0 + q.y * 46.0, q.y * 300.0 - q.x * 92.0), px, 310.0);
	float b = vnoise_aa(vec2(q.x * 330.0 + q.y * 120.0, q.y * 105.0 - q.x * 64.0) + vec2(31.0, 7.0), px, 350.0);
	float c = vnoise_aa(vec2(q.x * 88.0 - q.y * 62.0, q.y * 150.0 + q.x * 70.0) + vec2(3.0, 19.0), px, 165.0);
	float d = vnoise(vec2(q.x * 31.0 + q.y * 23.0, q.y * 34.0 - q.x * 19.0) + vec2(11.0, 5.0));
	return clamp(0.5 + (a - 0.5) * 0.8 + (b - 0.5) * 0.65 + (c - 0.5) * 0.6 + (d - 0.5) * 0.3, 0.0, 1.0);
}

// Encaje floral del canesú: flores de cinco pétalos al tresbolillo, cada una con su giro,
// sobre una red fina. Devuelve la densidad de hilo (0..1), con antialias por derivadas.
float lace_floral(vec2 q) {
	q *= 13.0;
	float fw = clamp(max(fwidth(q.x), fwidth(q.y)), 1e-3, 1.0);
	float row = floor(q.y);
	q.x += 0.5 * mod(row, 2.0);
	vec2 id = vec2(floor(q.x), row);
	vec2 c = fract(q) - 0.5;
	float r = length(c);
	float a = atan(c.y, c.x + (r < 1e-5 ? 1e-5 : 0.0)) + hash12(id) * 6.2832;
	float petal = 0.27 + 0.13 * abs(cos(a * 2.5));
	float w = 0.03 + fw;
	float fill = smoothstep(w, -w, r - petal) * (0.62 + 0.38 * smoothstep(0.1, 0.2, abs(fract(r * 9.0) - 0.5)));
	float rim = smoothstep(0.025 + w, 0.025 - w * 0.5, abs(r - petal));
	float heart = smoothstep(0.07 + w, 0.07 - w, r);
	vec2 n = abs(fract(vec2(q.x + q.y, q.x - q.y) * 3.0) - 0.5);
	float net = (1.0 - smoothstep(0.04, 0.12, min(n.x, n.y))) * 0.45;
	float t = max(max(fill * 0.75, rim), max(heart, net));
	return mix(t, 0.5, smoothstep(0.35, 0.9, fw * 2.0));
}

// Frunce horizontal (-1 valle .. 1 cresta): pliegues que nacen apretados en la costura
// lateral, cuelgan hacia el centro y se bifurcan; x = alrededor (0 en el costado).
float ruche_wave(vec3 p, vec3 c) {
	float side = 1.0 - smoothstep(0.0, 0.34, abs(c.x));
	float y = p.y + 0.045 * (1.0 - side) * (1.0 - side);
	float warp = vnoise(vec2(c.x * 7.0 + p.x * 3.0, y * 9.0)) - 0.5;
	float ph = y * 128.0 + warp * 5.5;
	float w = clamp(1.5 - fwidth(ph) * 0.6, 0.0, 1.0);
	float s = sin(ph) + 0.4 * sin(ph * 1.9 + 2.0 + warp * 6.0);
	return s * 0.72 * w * (0.55 + 0.45 * side);
}

// Línea o raya con antialias: duty = fracción cubierta; de lejos se funde en su media.
float bar(float x, float duty) {
	float w = clamp(fwidth(x), 1e-4, 1.0);
	float d = abs(fract(x) - 0.5);
	float s = 1.0 - smoothstep(duty * 0.5 - w * 0.6, duty * 0.5 + w * 0.6, d);
	return mix(s, duty, smoothstep(0.35, 0.8, w));
}

// Seno de hilo que se apaga cuando mide menos de un par de píxeles (sin moaré).
float thread(float x) {
	return sin(x) * clamp(1.6 - fwidth(x) * 0.9, 0.0, 1.0);
}

// Campo de pliegues orgánicos (0..1, media ≈ 0,5): ondas largas que caen en vertical
// (la tela cuelga) más un pliegue cruzado corto; sin periodicidad ni franjas de cebra.
// En calidad completa se suman pliegues de tensión: abanico desde el busto y la entrepierna
// y arrugas cruzadas en codo, cintura y rodilla.
float folds(vec3 p, vec3 c) {
	// Desfase continuo con x: izquierda y derecha no salen calcadas y no hay salto en el centro.
	float side = p.x * 5.0;
	float n1 = vnoise(vec2(c.x * 9.0 + side, c.y * 2.6 + c.z * 5.0));
	float n3 = vnoise(vec2(c.x * 4.0 + 5.0 + side, c.y * 1.4));
#ifdef LITE
	return clamp(n1 * 0.7 + n3 * 0.3, 0.0, 1.0);
#else
	float n2 = vnoise(vec2(c.x * 13.0 - c.y * 4.0 + side, c.y * 9.0) + vec2(17.0, 3.0));
	float f = n1 * 0.5 + n2 * 0.22 + n3 * 0.28;
	if (tube) {
		return clamp(f, 0.0, 1.0);
	}
	float trunk = 1.0 - c.z;
	// Abanico: líneas que irradian de un punto de tensión y se apagan a unos 15 cm.
	vec2 bv = vec2(abs(p.x) - jig_bust.x, p.y - jig_bust.y);
	vec2 cv = vec2(abs(p.x) + 0.02, p.y + 0.1);
	bool low = p.y < 0.3;
	vec2 rv = low ? cv : bv;
	float rl = length(rv);
	float ray = vnoise(vec2(atan(rv.x, -rv.y + (rl < 1e-4 ? 1e-4 : 0.0)) * 5.0 + 9.0, rl * 5.0));
	float rk = trunk * step(0.0, p.z) * smoothstep(0.05, 0.12, rl) * (1.0 - smoothstep(0.16, 0.36, rl)) * (low ? 0.55 : 0.45 * (1.0 - smoothstep(-0.08, 0.0, bv.y)) * smoothstep(0.3, 0.38, p.y));
	f = mix(f, ray, rk);
	// Arrugas de compresión cruzadas al miembro.
	float joint = c.z > 0.5 ? (-c.y - length(limb_arm1 - limb_arm0)) / 0.14 : (p.y - limb_leg1.y) / 0.13;
	float wy = (p.y - 0.3) / 0.09;
	float waist = trunk * exp(-wy * wy) * 0.5;
	float jk = max(exp(-joint * joint) * 0.75, waist);
	f = mix(f, vnoise(vec2(c.x * 5.0 + side, c.y * 24.0 + c.x * 6.0)), jk);
	return clamp(f, 0.0, 1.0);
#endif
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

#ifdef LITE
// Sin especular (calidad ligera), satén y licra se quedaban en el mismo mate que el algodón:
// lomo claro de frente, medio tono más hondo y canto encendido, solo con el ángulo de visión.
float lite_gloss(float nv, float k) {
	float f = clamp(nv, 0.0, 1.0);
	float g = f * f;
	float e = (1.0 - f) * (1.0 - f);
	return 1.0 + k * (0.55 * g * g + 0.5 * e * e - 0.25);
}
#endif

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

// Altura del tejido (0..1) por tipo de tela; los hilos miden unos milímetros. q son las
// coordenadas de patronaje, así la sarga y el canalé siguen cada pernera y cada manga.
float weave(vec2 q, int f) {
	if (f == 1) {
		// Sarga del vaquero: cordoncillo diagonal con canto (sube despacio y cae rápido).
		float a = (q.y * 1.6 + q.x) * 420.0;
		return 0.5 + 0.36 * thread(a) + 0.14 * thread(a * 2.0 + 0.8);
	} else if (f == 6) {
		// Punto/canalé: costilla redonda con surco estrecho y el bucle de cada malla.
		float rib = 0.5 + 0.5 * thread(q.x * 340.0);
		return sqrt(max(rib, 0.0)) * (0.88 + 0.12 * thread(q.y * 620.0));
	} else if (f == 2) {
		// Licra deportiva: rejilla diagonal finísima.
		return 0.5 + 0.25 * (thread((q.x + q.y) * 620.0) + thread((q.x - q.y) * 620.0));
	} else if (f == 3) {
		return 0.5 + 0.5 * thread(q.x * 900.0) * thread(q.y * 900.0);
	}
	// Algodón: tafetán (trama y urdimbre cruzadas).
	return 0.5 + 0.25 * (thread(q.x * 700.0) + thread(q.y * 700.0));
}
#endif

void vertex() {
	v_g = CUSTOM0;
	v_p = CUSTOM1;
	v_c = cloth_coords(CUSTOM1.xyz, CUSTOM1.w);
	VERTEX += body_jiggle(CUSTOM1.xyz, CUSTOM1.w) + body_weight_offset(CUSTOM1.xyz, NORMAL, CUSTOM1.w);
	if ((impact_time < 1.2 && impact_strength > 0.01) || (leg_mark_time < 1.2 && leg_mark_strength > 0.01)) {
		VERTEX += NORMAL * impact_wave_at(CUSTOM1.xyz);
	}
	if (tube) {
		float t = clamp((drape_range.x - CUSTOM1.y) / max(drape_range.x - drape_range.y, 0.05), 0.0, 1.0);
		VERTEX += jig_drape * t * t;
	}
}

void fragment() {
	vec3 p = v_p.xyz;
	bool rim_z = v_g.z > 0.5 && v_g.z < 1.5;
	bool lace_z = v_g.z >= 1.5;
	float dither = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
	float sd = v_g.x;
	float edge_aa = 1e-5;
	if (lace_z) {
		// Puntilla: festón en el canto y calados redondos, con el mismo tramado que el borde.
		float a = fract(v_g.y) - 0.5;
		float v = v_g.w;
		float fv = clamp(fwidth(v), 1e-4, 1.0);
		float lim = 0.66 + 0.34 * sqrt(max(1.0 - 4.0 * a * a, 0.0));
		float cover = clamp((lim - v) / fv + 0.5, 0.0, 1.0);
		vec2 hq = vec2(a * 1.1, v - 0.55);
		float fine = clamp(1.3 - fv * 3.0, 0.0, 1.0);
		float hole = smoothstep(0.24, 0.24 - max(fv, 0.03), length(hq)) * smoothstep(0.07, 0.07 + max(fv, 0.03), length(hq));
		float a2 = abs(fract(v_g.y * 2.0) - 0.5);
		hole = max(hole, smoothstep(0.1, 0.1 - max(fv, 0.03), length(vec2(a2 * 0.55, v - 0.16))));
		if (min(cover, 1.0 - hole * fine * 0.92) <= dither) {
			discard;
		}
	} else if (!rim_z) {
		sd = max(sd, cloth_prims(p));
		// Borde con antialias óptico: en vez del recorte duro (sd < 0) se reparte en ~1 píxel
		// con un tramado estable en pantalla; la tela sigue opaca (depth_draw_opaque) y la
		// ropa interior conserva su forma exacta.
		edge_aa = clamp(fwidth(sd), 1e-5, 0.008);
		if (clamp((sd - (tube ? 0.0 : hem_cut)) / edge_aa + 0.5, 0.0, 1.0) <= dither) {
			discard;
		}
	}
	bool panel = v_g.z < 0.5;
	float edge = max(sd, 0.0);
	// La falda de tubo guarda un margen fijo en su borde (nunca se recorta).
	float hem_d = tube ? max(edge - 0.06, 0.0) : edge;
	vec3 col = color_a.rgb;
	// Algodón: mate pero con algo de brillo de hilo; cada tejido se separa en rugosidad.
	float rough = 0.82;
	float spec = 0.3;
	float sheen = 0.0;
	// Atenuación de los detalles finos con la distancia (evita moaré y centelleo).
	vec2 wq = v_c.xy;
	vec2 wq_fw = fwidth(wq);
	float wq_px = max(wq_fw.x, wq_fw.y);
	float fine_fw = (wq_fw.x + wq_fw.y) * 260.0;
	float fine_aa = clamp(1.0 - fine_fw * 0.45, 0.0, 1.0);
	// Costura de la sisa: franja donde el patrón pasa del tronco a la manga.
	// (v_g.w = pertenencia al brazo difuminada; 0,5 justo en la costura).
	float arm_d = panel && !tube ? abs(v_g.w - 0.5) : 0.5;
	float arm_band = 1.0 - smoothstep(0.16, 0.42, arm_d);
	// Entrepierna: por dentro de la pierna el ángulo salta de +pi a -pi; esa franja queda lisa.
	float outer = 1.0;
	vec2 leg_c = limb_leg0.xz;
	if (!tube && p.y < 0.0) {
		float kn = clamp((limb_leg0.y - p.y) / max(limb_leg0.y - limb_leg1.y, 1e-3), 0.0, 1.0);
		float an = clamp((limb_leg1.y - p.y) / max(limb_leg1.y - limb_leg2.y, 1e-3), 0.0, 1.0);
		vec2 lc = mix(mix(limb_leg0.xz, limb_leg1.xz, kn), limb_leg2.xz, an);
		leg_c = lc;
		outer = max(smoothstep(-0.03, 0.02, abs(p.x) - lc.x), smoothstep(-0.02, 0.0, p.y));
		arm_band = max(arm_band, (1.0 - outer) * (1.0 - smoothstep(0.03, 0.075, abs(p.z - lc.y))));
	}

	// Estampado.
	if (pattern == 1) {
		// Raya diplomática fina y vertical (a lo largo de mangas y perneras).
		float st = mix(bar(wq.x * 26.0, 0.2), 0.2, arm_band);
		col = mix(col, color_b.rgb, st * 0.72);
	} else if (pattern == 2) {
		// Vichy/escocés fino: dos juegos de bandas translúcidas y un filete claro cruzado.
		vec2 g = wq * 13.0;
		float bx = mix(bar(g.x, 0.5), 0.5, arm_band);
		float by = mix(bar(g.y, 0.5), 0.5, arm_band);
		col = mix(col, color_b.rgb, 0.3 * (bx + by));
		float fil = max(bar(g.x * 0.5 + 0.25, 0.05), bar(g.y * 0.5 + 0.25, 0.05)) * (1.0 - arm_band);
		col = mix(col, vec3(0.96, 0.94, 0.9), fil * 0.45);
	} else if (pattern == 3) {
		vec2 q = wq * 19.0;
		q.x += step(1.0, mod(q.y, 2.0)) * 0.5;
		float fd = clamp(fwidth(wq.y * 19.0), 0.02, 0.5);
		col = mix(col, color_b.rgb, smoothstep(0.2 + fd, 0.2 - fd * 0.3, length(fract(q) - 0.5)));
	} else if (pattern == 4) {
		col = mix(col, color_b.rgb, step(p.y, 0.25));
	} else if (pattern == 5) {
		float sp = abs(p.x) / (length(p.xz) + 1e-4);
		float fs = clamp(fwidth(sp), 1e-4, 0.1);
		col = mix(col, color_b.rgb, smoothstep(0.78 - fs, 0.78 + fs, sp));
	} else if (pattern == 6) {
		// Franja deportiva lateral fina y doble (estilo jogger/chándal real).
		float ax = abs(wq.x);
		float fs = clamp(fwidth(ax), 1e-4, 0.02);
		float s1 = 1.0 - smoothstep(0.011 - fs, 0.011 + fs, ax);
		float s2 = 1.0 - smoothstep(0.004 - fs, 0.004 + fs, abs(ax - 0.021));
		float mask = clamp(s1 + s2 * 0.85, 0.0, 1.0) * (1.0 - arm_band) * outer;
		col = mix(col, color_b.rgb, mask);
	} else if (pattern == 7) {
		// Jaspeado: base saturada con hebras claras y sombra entre fibras.
		// Inclinado al revés en cada mitad: el ruido no se refleja en el centro ni salta en él.
		float hn = heather(vec2(wq.x, wq.y + p.x * 0.35), wq_px);
		col = mix(col * 0.78, mix(col, color_b.rgb, 0.36), hn);
	}

	// Separación física de los 7 tejidos. thread_h = relieve propio del hilo (m) en los que
	// no pasan por weave(): encaje, malla, tul y vetas del satén.
	float fold_k = 0.14;
	float thread_h = 0.0;
	if (fabric == 0) {
		// Algodón: mate, con pelusa y un jaspeado de hilo muy leve.
		float lint = vnoise(wq * 140.0);
		col *= mix(1.0, 0.94 + 0.12 * lint, fine_aa);
		fold_k = 0.18;
	} else if (fabric == 1) {
		// Vaquero: sarga diagonal, bigotes en cadera, jaspeado y desgaste real en muslo/rodilla.
		float lum = dot(col, vec3(0.299, 0.587, 0.114));
		col = mix(col, lum * vec3(0.76, 0.96, 1.28), 0.45) * 0.82;
		float tw = thread((wq.y * 1.6 + wq.x) * 420.0);
		float slub = vnoise(vec2(wq.x * 65.0, wq.y * 920.0));
		float front = smoothstep(0.02, 0.2, wq.x);
		float ky = (p.y - limb_leg1.y) / 0.17;
		float worn = front * max((1.0 - smoothstep(-0.42, -0.10, p.y)) * smoothstep(-0.98, -0.60, p.y), 0.95 * exp(-ky * ky));
		worn = max(worn, 0.65 * (1.0 - smoothstep(-0.2, -0.05, wq.x)) * (1.0 - smoothstep(-0.08, 0.08, p.y)) * smoothstep(-0.34, -0.18, p.y));
		// Bigotes horizontales de desgaste en la cadera/entrepierna.
		float wh_zone = front * (1.0 - smoothstep(0.02, 0.14, p.y)) * smoothstep(-0.24, -0.08, p.y);
		float whisker = wh_zone * smoothstep(0.55, 0.88, vnoise(vec2(wq.x * 11.0, p.y * 58.0 + abs(p.x) * 14.0)));
		worn = max(worn, whisker * 0.65);
		worn *= (0.7 + 0.3 * vnoise(wq * vec2(46.0, 14.0))) * (1.0 - smoothstep(0.38, 0.5, abs(wq.x)) * (1.0 - outer)) * (1.0 - arm_band);
		col *= 0.92 + (tw * 0.11 + (slub - 0.5) * 0.12 * fine_aa);
		col = mix(col, col * 1.55 + 0.065, worn * 0.55);
		// Índigo más cargado junto a la costura lateral.
		col *= 1.0 - 0.18 * (1.0 - smoothstep(0.0, 0.055, abs(wq.x))) * outer;
		rough = 0.88;
#ifndef LITE
		// La zona gastada queda pulida por el roce.
		rough -= 0.1 * worn;
#endif
		spec = 0.22;
		fold_k = 0.18;
	} else if (fabric == 2) {
		// Licra: elástica, brillo medio y uniforme (menos prieto que el satén).
#ifndef LITE
		col *= 1.0 + 0.05 * thread((wq.x + wq.y) * 620.0) * thread((wq.x - wq.y) * 620.0);
#endif
		rough = 0.47;
		spec = 0.45;
		sheen = 0.28;
		fold_k = 0.08;
		if (pattern == 7) {
			// Punto técnico: más mate que la licra lisa.
			rough = 0.66;
			spec = 0.3;
			sheen = 0.1;
		}
		if (lurex > 0.0) {
			// Lurex: hilo metálico en pasadas horizontales. El grano es fijo en la prenda y se
			// funde en su media al alejarse, así no parpadea.
			float gl = vnoise_aa(vec2(wq.x * 520.0 + wq.y * 190.0, wq.y * 760.0 - wq.x * 230.0), wq_px, 800.0);
			float gm = vnoise_aa(vec2(wq.x * 250.0 - wq.y * 90.0, wq.y * 300.0 + wq.x * 110.0) + vec2(5.0, 23.0), wq_px, 320.0);
			float glint = smoothstep(0.5, 0.95, gl * 0.62 + gm * 0.38);
			float haze = vnoise(wq * vec2(16.0, 24.0));
			col = mix(col, col * 1.5 + vec3(0.07, 0.065, 0.02), lurex * (0.6 * glint + 0.16 * haze));
			rough = mix(rough, mix(0.46, 0.26, clamp(glint * 0.7 + haze * 0.3, 0.0, 1.0)), lurex);
			spec = mix(spec, 0.62, lurex);
		}
#ifdef LITE
		col *= lite_gloss(dot(NORMAL, VIEW), sheen);
#endif
	} else if (fabric == 3) {
		// Satén: brillo ancho y sedoso (charmeuse, no vinilo) con vetas alargadas anisotrópicas.
		float streak = vnoise(vec2(wq.x * 90.0, wq.y * 6.0));
		sheen = 0.44;
		fold_k = 0.21;
#ifdef LITE
		rough = 0.46;
		col *= (0.95 + 0.1 * streak) * lite_gloss(dot(NORMAL, VIEW), sheen);
#else
		rough = mix(0.36, 0.54, streak);
		spec = mix(0.34, 0.44, 1.0 - streak);
		thread_h = use_fab ? 0.0 : streak * 0.0002;
#endif
		if (ruching > 0.0) {
			// Satén encerado de noche: reflejo más prieto que el del camisón.
			rough = mix(rough, 0.27 + 0.08 * streak, 0.85);
			spec = 0.6;
			fold_k = 0.12;
		}
	} else if (fabric == 4) {
		// Encaje: hilo con cuerpo y algo de brillo sobre un fondo de tul mate y hundido.
		float lh = lace_aa(p);
		col = mix(col, color_b.rgb, lh * 0.65);
		rough = 0.55;
		spec = 0.34;
#ifndef LITE
		rough = mix(0.74, 0.5, lh);
		spec = mix(0.24, 0.38, lh);
		thread_h = lh * 0.00026;
#endif
		fold_k = 0.06;
	} else if (fabric == 5) {
		// Malla: red hexagonal equilibrada (ni plástico ni papel).
		vec2 mq = wq * 120.0;
		float net = max(abs(fract(mq.x + mq.y * 0.5) - 0.5), abs(fract(mq.x - mq.y * 0.5) - 0.5));
		float cord = smoothstep(0.32, 0.48, net);
		col *= mix(1.0, 0.86 + 0.2 * cord, fine_aa);
		rough = 0.68;
#ifndef LITE
		rough = mix(0.68, 0.8 - 0.22 * cord, fine_aa);
		thread_h = cord * fine_aa * 0.00022;
#endif
		spec = 0.3;
		fold_k = 0.08;
	} else if (fabric == 6) {
		// Punto/canalé jaspeado (heather/mélange): costillas verticales finas y fibra suave.
		float rib = 0.5 + 0.5 * thread(wq.x * 380.0);
		float heather = vnoise(wq * 290.0);
		col *= (0.84 + 0.20 * sqrt(max(rib, 0.0))) * mix(1.0, 0.93 + 0.14 * heather, fine_aa);
		rough = 0.94;
		spec = 0.18;
		fold_k = 0.19;
	}

	// Textura PBR de la tela (ropa de dormir): mezcla legible y rugosidad del mapa.
	vec2 fuv = wq * fab_scale;
	if (use_fab) {
		vec3 fa = texture(fab_albedo, fuv).rgb;
		col *= mix(vec3(1.0), fa, 0.92) * 1.04;
#ifndef LITE
		// (Sin especular el mapa de rugosidad no se aprecia: una lectura menos en calidad ligera.)
		float fr = texture(fab_rough, fuv).r;
		rough = fabric == 3 ? mix(fr, rough, 0.6) : fr;
#endif
	}

	// Pliegues orgánicos con volumen: sombra en los valles y ligero realce en las crestas.
	float fold_n = mix(folds(p, v_c), 0.5, arm_band);
	float fold_s = clamp((fold_n - 0.5) * 2.6, -1.0, 1.0);
	fold_s = fold_s * (1.5 - 0.5 * fold_s * fold_s);
	float ruche = 0.0;
	if (ruching > 0.0 && panel) {
		float zone = ruching * smoothstep(ruche_u + 0.05, ruche_u - 0.05, p.y);
		ruche = ruche_wave(p, v_c) * zone;
		fold_s *= 0.55 - 0.4 * zone;
		// Valle oscuro y cresta con luz: se lee también sin especular (calidad ligera).
		col *= 1.0 + 0.3 * min(ruche, 0.0) + 0.26 * max(ruche, 0.0);
	}
	col *= 1.0 + fold_k * (0.4 * max(fold_s, 0.0) + min(fold_s, 0.0));
	if (panel && p.y > yoke_u - 0.04 && v_g.y < 0.5) {
		// Canesú: encaje sobre forro de tul rosado, con el borde ondulado de la puntilla.
		float yl = yoke_u + 0.012 * abs(sin(wq.x * 34.0)) + 0.02 * smoothstep(0.0, 0.2, abs(p.x));
		float yw = clamp(fwidth(p.y), 1e-5, 0.01);
		float yk = smoothstep(yl - yw, yl + yw, p.y);
		vec3 lined = mix(color_a.rgb, vec3(0.62, 0.33, 0.28), 0.34) * 0.9;
		vec3 lc_col = mix(lined, mix(color_a.rgb, color_b.rgb, 0.6), lace_floral(vec2(p.x + p.z * 0.35, p.y)));
		col = mix(col, lc_col, yk);
		col *= 1.0 - 0.3 * (1.0 - smoothstep(0.0, 0.007 + yw, abs(p.y - yl)));
		rough = mix(rough, 0.6, yk);
		spec = mix(spec, 0.3, yk);
	}
	if (panel && v_g.y > 0.5 && fabric == 3) {
		// Manga de tul de una prenda de satén: red fina y mate.
		vec2 tq = wq * 150.0;
		float tn = smoothstep(0.32, 0.48, max(abs(fract(tq.x + tq.y * 0.5) - 0.5), abs(fract(tq.x - tq.y * 0.5) - 0.5)));
		// Teñido hacia la piel que transparenta: menos contraste en el tramado.
		col = mix(color_a.rgb, vec3(0.55, 0.24, 0.19), 0.36) * mix(0.95, 0.8 + 0.3 * tn, fine_aa);
		thread_h = tn * fine_aa * 0.00018;
		rough = 0.7;
		spec = 0.25;
		sheen = 0.1;
	}

	if (tube && panel) {
		// Oclusión de las ondas de la falda: valles más oscuros, crestas con luz.
		col *= 1.0 + 0.24 * clamp(v_g.w, -1.35, 0.5);
	}

	// Dobladillo grueso y costuras dobles: el canto redondeado oscurece hacia la piel y
	// levanta brillo en el lomo de la vuelta para dar grosor real (nunca aspecto de papel).
	// Las cintas finas cruzadas van enteras en el color principal, sin vivo ni pespuntes.
	float wrap_d = wrap.z > 0.0 ? wrap_sdf(p) : -9.0;
	float no_wrap = 1.0 - smoothstep(-0.012, -0.006, wrap_d);
	bool hems = panel && fabric != 4 && fabric != 5 && trim_style != 2 && no_wrap > 0.5 && !(tube && ruching > 0.0);
	float hw = max(hem_w, 1e-4);
	float hem = 0.0;
	float seam_st = 0.0;
	float aa_e = clamp(1.0 - fwidth(hem_d) / 0.0024, 0.0, 1.0);
	float hem_along = dot(p, vec3(1.0, 0.6, 0.8)) * 165.0;
	// Bisel óptico: una línea de ~1,5 px algo más oscura marca el grosor del canto.
	if (!tube && panel && hem_cut <= 0.0) {
		float bevel = 1.0 - smoothstep(0.0, edge_aa * 1.6, edge);
		col *= 1.0 - 0.22 * bevel;
	}
	if (hems && hem_d < hw) {
		hem = hem_profile(hem_d);
		// Sombra de contacto contra la piel justo en el canto + brillo del lomo enrollado.
		// (con cordón 3D basta un surco leve: la sombra de contacto la da la geometría).
		float lip_ao = mix(hem_cut > 0.0 ? 0.93 : 0.72, 1.0, smoothstep(0.0, hw * 0.4, hem_d));
		float ridge_hi = smoothstep(hw * 0.24, hw * 0.46, hem_d) * (1.0 - smoothstep(hw * 0.5, hw * 0.82, hem_d));
		col *= lip_ao * (1.0 + 0.1 * ridge_hi);
		// Doble pespunte de borde limpio.
		float st1 = stitch(hem_d - hw * 0.68, hem_along, aa_e);
		float st2 = stitch(hem_d - hw * 0.84, hem_along, aa_e);
		float st = max(st1, st2);
		seam_st = st;
		rough = mix(rough, max(0.18, rough * 0.88), hem);
	}
	// Costuras laterales, de manga y entrepierna: justo donde "alrededor" vale 0. La falda de
	// tubo no lleva costura falsa.
	float aa_z = clamp(1.25 - fwidth(wq.x) / 0.0032, 0.0, 1.0);
	float seam = 0.0;
	if (hems && !tube && fabric != 2 && abs(p.x) > 0.04) {
		seam = (1.0 - smoothstep(0.001, 0.007, abs(wq.x))) * (1.0 - arm_band) * outer;
		col *= 1.0 - 0.16 * seam * aa_z;
		seam_st = max(seam_st, stitch(abs(wq.x) - 0.009, wq.y * 150.0, aa_z) * (1.0 - arm_band) * outer);
	}
	float relief = 0.0;
	if (panel && fabric == 1 && !tube && v_c.z < 0.01) {
		// Bolsillos del vaquero: boca curva delante, parche detrás, bragueta pespunteada,
		// botón metálico y trabillas en la cinturilla.
		float py = p.y - (band.x - band.y);
		vec2 fq = vec2(wq.x, py);
		float pd = (length(fq / vec2(0.2, 0.17)) - 1.0) * 0.17;
		float in_front = step(0.0, p.z) * step(py, 0.0);
		vec2 bq = abs(vec2(wq.x + 0.235, py + 0.17 + 0.06 * abs(wq.x + 0.235))) - vec2(0.088, 0.092);
		float bd = length(max(bq, vec2(0.0))) + min(max(bq.x, bq.y), 0.0);
		float in_back = step(p.z, 0.0) * step(py, 0.0);
		float fpy = clamp(1.0 - fwidth(p.y) / 0.0045, 0.0, 1.0);
		float shade = in_front * smoothstep(-0.035, 0.0, pd) * step(pd, 0.0) + in_back * (1.0 - smoothstep(0.0, 0.012, abs(bd)));
		col *= 1.0 - 0.24 * shade;
		relief = in_back * (1.0 - smoothstep(-0.004, 0.004, bd)) + in_front * smoothstep(-0.003, 0.003, pd);
		float al = (p.y + wq.x) * 110.0;
		float ps = max(stitch(pd - 0.008, al, fpy), stitch(pd - 0.02, al, fpy)) * in_front;
		ps = max(ps, max(stitch(bd + 0.008, al, fpy), stitch(bd + 0.02, al, fpy)) * in_back);
		float fly = stitch(abs(p.x) - 0.045, p.y * 110.0, fpy) * step(0.0, p.x) * in_front * step(-0.2, py);
		// Doble pespunte de la cinturilla y J-stitch.
		float wb_st = stitch(abs(p.y - band.x) - (band.y - 0.005), wq.x * 110.0, fpy);
		seam_st = max(seam_st, max(max(ps, fly), wb_st));
		// Remaches de cobre en las esquinas del bolsillo.
		float rv = in_front * (1.0 - smoothstep(0.006, 0.009, length(fq - vec2(0.196, -0.012))));
		col = mix(col, vec3(0.68, 0.42, 0.22), rv);
		// Botón metálico central en la cinturilla.
		float btn = step(0.0, p.z) * (1.0 - smoothstep(0.016, 0.022, length(vec2(p.x, p.y - band.x))));
		col = mix(col, vec3(0.66, 0.56, 0.36), btn);
		rough = mix(rough, 0.26, btn);
		// Trabillas de cinturón repartidas en la cintura.
		if (band.y > 0.0 && abs(p.y - band.x) < band.y + 0.008) {
			float loop_x = min(abs(abs(wq.x) - 0.14), abs(abs(wq.x) - 0.34));
			float loop = (1.0 - smoothstep(0.010, 0.015, loop_x)) * (1.0 - smoothstep(0.0, 0.02, abs(p.y - band.x) - band.y));
			col *= 1.0 + 0.12 * loop;
			relief = max(relief, loop * 0.9);
		}
	}
	if (hems && fabric != 2) {
		// Pegado de la manga: surco suave con luz a un lado.
		col *= 1.0 - 0.2 * (1.0 - smoothstep(0.0, 0.05, arm_d));
	}
	if (seam_st > 0.0) {
		// Vaquero: hilo ocre de costura; el resto, puntada hundida algo más oscura.
		if (fabric == 1) {
			col = mix(col, vec3(0.8, 0.54, 0.2), min(seam_st * 1.1, 1.0));
		} else {
			col *= 1.0 - 0.26 * seam_st;
		}
	}
	// Tapeta central: dos cantos cosidos y botones de nácar.
	if (placket && panel && p.z > 0.0 && v_c.z < 0.01) {
		float px = abs(p.x);
		float fp = clamp(fwidth(p.x), 1e-5, 0.02);
		float flap = 1.0 - smoothstep(0.034 - fp, 0.034 + fp, px);
		float line = 1.0 - smoothstep(0.002, 0.004 + fp, abs(px - 0.034));
		col *= 1.0 - 0.24 * line;
		vec2 b = vec2(p.x, (fract(p.y / 0.15 + 0.3) - 0.5) * 0.15);
		float br = length(b);
		float btn = smoothstep(0.0145 + fp, 0.0145 - fp, br);
		float shadow = (1.0 - smoothstep(0.012, 0.022, length(b + vec2(0.0, 0.003))));
		float holes = smoothstep(0.0026 + fp, 0.0026 - fp * 0.5, length(abs(b) - vec2(0.0038)));
		vec3 pearl = mix(color_b.rgb, vec3(0.97, 0.95, 0.91), 0.6) * (0.86 + 0.14 * smoothstep(0.006, 0.0125, br));
		col = mix(col * (1.0 - 0.35 * shadow), pearl * (1.0 - 0.55 * holes), btn);
		rough = mix(rough, 0.28, btn);
		relief = flap * 0.5 + btn * 1.1;
	}

	// Costuras planas (flatlock) del punto deportivo: dos hilos y el zigzag que los une.
	if (pattern == 7 && panel) {
		float fd = abs(wq.x);
		float fw2 = clamp(fwidth(wq.x), 1e-4, 0.02);
		float rails = 1.0 - smoothstep(0.0012, 0.0028 + fw2, abs(fd - 0.0095));
		float bridge = (1.0 - smoothstep(0.0085 - fw2, 0.0095 + fw2, fd)) * bar(wq.y * 85.0 + sign(wq.x) * 0.25, 0.45);
		float fl = (1.0 - arm_band) * outer;
		col = mix(col, color_a.rgb * 0.62, rails * fl * 0.7);
		col = mix(col, mix(color_a.rgb, color_b.rgb, 0.4), bridge * fl * 0.45);
		relief = max(relief, (1.0 - smoothstep(0.009, 0.013, fd)) * fl * 0.5);
	}
	// Americana: camisa en el pico, solapas con muesca, cierre, botones, bolsillos y pañuelo.
	if (suit_detail && panel && v_c.z < 0.01) {
		col *= 0.96 + 0.08 * vnoise_aa(wq * vec2(210.0, 60.0), wq_px, 210.0);
		if (p.z > 0.0) {
			float ax = abs(p.x);
			float fx = clamp(fwidth(p.x) + fwidth(p.y), 1e-4, 0.02);
			float t = (p.y - suit_v.x) / max(suit_v.y - suit_v.x, 0.05);
			float tc = clamp(t, 1e-3, 1.0);
			float dv = ax - suit_v.z * pow(tc, 0.85);
			float up = smoothstep(0.0, 0.01, t);
			float shirt = smoothstep(fx * 0.6, -fx * 0.6, dv) * up;
			// Solapa: crece desde el botón; por encima de la muesca sigue el cuello, más estrecho.
			float lw = 0.08 * smoothstep(0.0, 0.6, tc) * mix(1.0, 0.78, smoothstep(0.735, 0.745, tc));
			float dl = dv - lw;
			float k_l = clamp(dv / max(lw, 1e-3), 0.0, 1.0);
			float gorge = abs(tc - 0.74 + 0.05 * (k_l - 1.0));
			float notch = smoothstep(fx, -fx, gorge - 0.028 * smoothstep(0.45, 1.0, k_l));
			float lapel = smoothstep(fx * 0.6, -fx * 0.6, dl) * up * (1.0 - shirt) * (1.0 - notch * step(0.4, k_l));
			float edge_l = (1.0 - smoothstep(0.0015, 0.004 + fx, abs(dl))) * up;
			float seam_g = (1.0 - smoothstep(0.001, 0.003 + fx, gorge)) * step(0.0, dv) * step(dl, 0.0);
			// Sombra que arroja la solapa sobre el delantero.
			col *= 1.0 - 0.34 * up * step(0.0, dl) * (1.0 - smoothstep(0.0, 0.028, dl));
			col *= (1.0 + 0.16 * lapel) * (1.0 - 0.45 * max(edge_l, seam_g * up));
			relief = max(relief, lapel * 1.4);
			// Cierre: el delantero izquierdo monta sobre el derecho.
			float close = (1.0 - smoothstep(0.001, 0.003 + fx, abs(p.x + 0.004))) * (1.0 - up);
			col *= 1.0 - 0.5 * close;
			// Camisa con tapeta, botoncitos y cuello vuelto.
			vec3 sc = color_b.rgb * (0.95 + 0.05 * fold_s);
			sc *= 1.0 - 0.14 * (1.0 - smoothstep(0.001, 0.003 + fx, abs(ax - 0.021)));
			float sb = length(vec2(p.x, (fract((p.y - suit_v.x) / 0.125) - 0.5) * 0.125));
			sc *= 1.0 - 0.3 * smoothstep(0.008 + fx, 0.008 - fx, sb);
			// Cuello abierto: dos palas que siguen el escote y acaban en punta.
			float leaf_y = p.y - (suit_v.y - 0.135 - 0.55 * ax);
			float leaf = min(0.062 - sd, leaf_y * 0.88);
			sc *= 1.0 - 0.3 * step(leaf, 0.0) * smoothstep(-0.024, 0.0, leaf);
			sc *= 1.0 - 0.22 * (1.0 - smoothstep(0.0, 0.003 + fx, abs(leaf)));
			relief = max(relief, smoothstep(0.0, 0.004, leaf) * shirt);
			sc *= mix(0.68, 1.0, smoothstep(0.0, 0.035, -dv));
			col = mix(col, sc, shirt);
			rough = mix(rough, 0.72, shirt);
			// Botones del cierre.
			for (int k = 0; k < 2; k++) {
				vec2 bq = p.xy - vec2(0.012, suit_v.x - 0.025 - 0.11 * float(k));
				float br = length(bq);
				float bm = smoothstep(0.0155 + fx, 0.0155 - fx * 0.5, br);
				col *= 1.0 - 0.35 * (1.0 - smoothstep(0.014, 0.024, length(bq + vec2(0.0, 0.004))));
				col = mix(col, color_a.rgb * 0.5 + vec3(0.05, 0.045, 0.04) * smoothstep(0.008, 0.014, br), bm);
				rough = mix(rough, 0.3, bm);
				relief = max(relief, bm * 1.6);
			}
			// Bolsillo de pecho con pañuelo blanco (a la izquierda de quien lo lleva).
			vec2 pq = vec2(p.x - 0.222, p.y - 0.64 - 0.12 * (p.x - 0.222));
			float welt = max(abs(pq.x) - 0.048, abs(pq.y) - 0.009);
			col *= 1.0 - 0.4 * (1.0 - smoothstep(0.0, 0.003 + fx, abs(welt)));
			float peak = 0.03 - 0.012 * abs(fract(pq.x * 21.0 + 0.2) - 0.5) * 2.0;
			float sq = max(abs(pq.x) - 0.037, max(0.008 - pq.y, pq.y - peak));
			float sm = smoothstep(fx * 0.6, -fx * 0.6, sq);
			vec3 linen = mix(color_b.rgb, vec3(0.97), 0.6) * (0.86 + 0.14 * smoothstep(0.008, 0.02, pq.y));
			col = mix(col, linen, sm);
			relief = max(relief, max(sm * 1.4, (1.0 - smoothstep(-0.002, 0.002, welt))));
			// Bolsillos de cadera con tapeta.
			vec2 hq = abs(vec2(ax - 0.2, p.y - 0.08 + 0.1 * (ax - 0.2))) - vec2(0.06, 0.02);
			float hp = max(hq.x, hq.y);
			col *= 1.0 - 0.36 * (1.0 - smoothstep(0.0, 0.003 + fx, abs(hp)));
			relief = max(relief, (1.0 - smoothstep(-0.002, 0.002, hp)) * 0.8);
		}
	}
	// Raya planchada en el centro de cada pernera.
	if (trouser_crease && panel && p.y < 0.0) {
		float cd = abs(abs(p.x) - leg_c.x);
		float cr = (1.0 - smoothstep(0.0, 0.022, cd)) * (1.0 - smoothstep(-0.14, -0.02, p.y));
		col *= 1.0 + 0.16 * cr;
		relief = max(relief, cr * 1.6);
	}

	// Ribete del borde.
	float trim_aa = clamp(fwidth(hem_d), 1e-5, 0.01);
	if (panel && trim_style == 1 && trim_w > 0.0) {
		// Vivo de color contrastado, con su costura.
		float tk = smoothstep(trim_w + trim_aa, trim_w - trim_aa, hem_d) * (tube ? 0.0 : 1.0) * no_wrap;
		float groove = 1.0 - smoothstep(0.0, 0.003 + trim_aa, abs(hem_d - trim_w));
		col = mix(col, color_b.rgb * (0.97 + 0.05 * fold_s), tk) * (1.0 - 0.25 * groove * no_wrap);
	} else if (panel && trim_style == 2 && fabric != 3 && trim_w > 0.0) {
		// Encaje aplicado: ondas del color secundario sobre la tela.
		float sc = trim_w * (0.7 + 0.5 * abs(sin(wq.x * 130.0 + wq.y * 60.0)));
		col = mix(col, color_b.rgb, 0.7 * smoothstep(sc + trim_aa, sc - trim_aa, hem_d) * (tube ? 0.0 : 1.0));
	}
	if (band.y > 0.0 && panel) {
		float bw = clamp(fwidth(p.y), 1e-5, 0.01);
		float bdist = abs(p.y - band.x) - band.y;
		float bk = smoothstep(bw, -bw, bdist);
		float groove = 1.0 - smoothstep(0.0, 0.004 + bw, abs(bdist));
		// Goma o cinturilla: canto hundido y lomo iluminado.
		vec3 band_c = color_b.rgb;
		if (band_self) {
			// Mismo tejido, algo más tupido, con el canalé vertical del elástico.
			band_c = col * (pattern == 7 ? 0.84 : 0.98) * (0.93 + 0.1 * thread(wq.x * 210.0));
		}
		col = mix(col, band_c * (0.86 + 0.16 * (1.0 - clamp(abs(p.y - band.x) / band.y, 0.0, 1.0))), bk) * (1.0 - 0.3 * groove);
		relief = max(relief, bk);
	}
	if (drawcord && panel && p.z > 0.0 && v_c.z < 0.01) {
		// Cordón: lazada en la cinturilla y dos cabos con herrete que cuelgan algo desiguales.
		float sgn = p.x < 0.0 ? -1.0 : 1.0;
		float drop = band.x - p.y;
		float len = 0.15 + 0.022 * sgn;
		float fc = clamp(fwidth(p.x) + fwidth(p.y), 1e-4, 0.01);
		float mid = 0.012 + 0.016 * smoothstep(0.0, 0.09, drop) + 0.003 * sin(drop * 46.0 + sgn);
		float cx = abs(p.x) - mid;
		float vis = step(0.0, drop) * step(drop, len);
		float cd = max(abs(cx) - 0.0052, 0.0);
		vec2 kq = vec2(abs(p.x) - 0.02, drop + 0.002);
		float loop_d = abs(length(kq * vec2(1.0, 1.7)) - 0.016) - 0.0045;
		float cm = max(smoothstep(fc, 0.0, cd) * vis, smoothstep(fc, 0.0, max(loop_d, 0.0)));
		float sh_c = (1.0 - smoothstep(0.0, 0.012, abs(cx - 0.007) - 0.004)) * vis;
		vec3 cc = mix(color_a.rgb, color_b.rgb, 0.72) * (0.85 + 0.2 * bar(drop * 120.0, 0.5));
		cc = mix(cc, color_b.rgb * 0.7, step(len - 0.02, drop));
		col = mix(col * (1.0 - 0.3 * sh_c), cc, cm);
		relief = max(relief, cm * 1.8);
	}
	if (rim_z) {
		// Cordón del dobladillo: ribete si lo hay; el lomo recoge luz y al bajar hacia la
		// piel se oscurece (sombra de contacto).
		if (trim_style == 1) {
			col = mix(color_a.rgb, color_b.rgb, 1.0 - smoothstep(-0.036, -0.028, wrap_d));
		} else if (suit_detail && (p.y > 0.7 || v_c.z > 0.5)) {
			// Cuello y puños de la camisa asoman por el borde de la americana.
			col = color_b.rgb;
		} else if (trim_style == 2 && fabric == 4) {
			col = mix(col, color_b.rgb, 0.5);
		}
		col *= mix(1.05, 0.58, smoothstep(0.6, 1.0, v_g.w));
	} else if (lace_z) {
		col = color_b.rgb * (0.9 + 0.1 * smoothstep(0.0, 0.3, v_g.w));
		rough = 0.7;
		spec = 0.25;
		sheen = 0.1;
	}

	// Panel de tul/encaje: transparencia suave sin agujerear todo el sujetador.
	if (!lace_z && v_g.y > 0.5) {
		float op = fabric == 4 ? mix(max(sheer_opacity, 0.72), 0.98, lace(p)) : max(sheer_opacity, 0.55);
		if (fabric == 3) {
			// El tul se cierra en los bordes del brazo, donde la tela se ve de canto.
			op = mix(op, 0.96, pow(max(1.0 - clamp(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.0, 1.0), 1e-5), 1.5));
		}
		if (dither > op) {
			discard;
		}
	}

	// AO vertical/cavidad ligero (sin texturas extra): contraste sutil en valles de
	// pliegue, costuras y parte baja de la prenda para ganar volumen en móvil.
	float fold_cav = panel ? clamp(-fold_s, 0.0, 1.0) : 0.0;
	float seam_cav = hems ? clamp(max(seam, (fabric != 2 ? 1.0 - smoothstep(0.0, 0.06, arm_d) : 0.0)), 0.0, 1.0) : 0.0;
	float cloth_v_ao = mix(0.93, 1.0, smoothstep(-1.55, 0.40, p.y));
	col *= clamp(cloth_v_ao * (1.0 - 0.06 * fold_cav - 0.07 * seam_cav), 0.80, 1.0);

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
	// En el fondo de los pliegues apenas entra luz: también pierden brillo.
	SPECULAR = spec * (1.0 - 0.35 * fold_cav);
	if (use_fab && !lace_z) {
		NORMAL = fab_normal_at(NORMAL, VERTEX, fuv, fab_normal_k);
	}
	// Micro-relieve del tejido: se apaga con la distancia (fwidth) para no centellear. Con
	// textura de tela ya lo trae el mapa. Se suman el dobladillo, las costuras y los
	// pliegues (alturas en metros aproximados).
	float freq = (wq_fw.x + wq_fw.y) * 340.0;
	float fade = clamp(1.0 - freq * 0.35, 0.0, 1.0);
	float bump_k = fabric == 1 ? 0.0012 : (fabric == 6 ? 0.0015 : ((fabric == 2 || fabric == 3) ? 0.00018 : 0.00055));
	float h = 0.0;
	if (panel && !use_fab && fabric != 4 && fabric != 5) {
		float wv = weave(wq, fabric);
		h += wv * bump_k * fade;
		// La cresta del hilo está pulida y el surco es mate (más en vaquero y punto).
		float rough_k = fabric == 1 ? 0.22 : ((fabric == 0 || fabric == 6) ? 0.14 : 0.07);
		ROUGHNESS = clamp(ROUGHNESS + (0.5 - wv) * rough_k * fade * (1.0 - wk), 0.04, 1.0);
	}
	h += thread_h * fade;
	// Pliegue: ±5 mm sobre ondas de varios cm (pendiente real, no un tinte plano).
	h += fold_s * fold_k * 0.042;
	h += ruche * 0.0017;
	h += hem * 0.003 * aa_e - seam * 0.0007 * aa_z - seam_st * 0.0006 + relief * 0.0012;
	if (panel) {
		NORMAL = bump_normal(NORMAL, VERTEX, h, 1.0);
	}
	// Brillo de borde (pelusa) en algodón, vaquero y punto: la tela se aclara a contraluz.
	float fuzz = fabric == 0 ? 0.35 : (fabric == 1 ? 0.26 : (fabric == 6 ? 0.45 : 0.0));
	RIM = fuzz * (1.0 - wk);
	RIM_TINT = 0.55;
	// Satén y licra se aclaran de canto. Va en el albedo y no en EMISSION: así depende de la
	// luz del cuarto y la prenda no brilla sola con las luces apagadas.
	float rim = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	rim *= rim;
	ALBEDO = clamp(col * (1.0 + 0.5 * sheen * rim * rim), vec3(0.0), vec3(1.0));
#endif
}
