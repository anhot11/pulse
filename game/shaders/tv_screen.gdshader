shader_type canvas_item;
// Pantalla de la Smart TV: emisión procedural animada por canal con scanlines sutiles.
//  0 Noticias: estudio informativo con ondas/horizonte y franja roja de última hora.
//  1 Música Lo-Fi: barras ecualizadoras de neón al ritmo.
//  2 Clima: barrido de radar circular y siluetas de nubes en movimiento.
//  3 Serie / Cine nocturno: cielo estrellado suave y bandas cinematográficas cálidas.
// zap > 0.01 mezcla una estática breve de cambio de canal.

uniform int channel = 0;
uniform float zap = 0.0;
// Relación ancho/alto real de la pantalla (mitad superior de la Smart TV): corrige el
// radar, el globo y la luna para que sean círculos y no óvalos estirados.
uniform float aspect = 1.65;
// tv_overlay.gd fija `aspect` con el tamaño real del rectángulo. Con auto_aspect = true
// el shader la mide él mismo con las derivadas de UV (y `aspect` queda de respaldo).
uniform bool auto_aspect = false;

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

vec3 news(vec2 uv, float t, float ar) {
	// Fondo de estudio azul profundo con degradado y ondas luminosas sobre el horizonte.
	vec3 col = mix(vec3(0.05, 0.12, 0.28), vec3(0.12, 0.3, 0.55), uv.y);
	for (int k = 0; k < 3; k++) {
		float fk = float(k);
		float wave = 0.55 + 0.05 * sin(uv.x * (6.0 + fk * 3.0) + t * (0.8 + fk * 0.35) + fk * 1.7);
		float line = smoothstep(0.012, 0.0, abs(uv.y - wave + fk * 0.06));
		col += vec3(0.25, 0.55, 1.0) * line * (0.55 - fk * 0.12);
	}
	// Globo terráqueo esquemático a la derecha.
	vec2 g = uv - vec2(0.76, 0.46);
	g.x *= ar;
	float r = length(g);
	float globe = smoothstep(0.2, 0.19, r);
	float grid = smoothstep(0.02, 0.0, abs(fract((g.x / max(0.2 - r * 0.5, 0.05)) * 2.0 + t * 0.15) - 0.5) - 0.46);
	grid += smoothstep(0.012, 0.0, abs(fract(g.y * 12.0) - 0.5) - 0.46);
	col = mix(col, vec3(0.15, 0.4, 0.75) + grid * 0.25, globe * 0.85);
	// Franja roja animada de última hora abajo.
	float band = step(uv.y, 0.2) * step(0.06, uv.y);
	vec3 red = vec3(0.78, 0.08, 0.1) + 0.08 * sin(uv.x * 30.0 - t * 6.0);
	col = mix(col, red, band);
	float shine = smoothstep(0.08, 0.0, abs(fract(uv.x * 0.5 - t * 0.35) - 0.5)) * band;
	col += vec3(0.35, 0.18, 0.12) * shine;
	col = mix(col, vec3(0.95), step(uv.y, 0.06) * 0.9);
	return col;
}

vec3 music(vec2 uv, float t) {
	vec3 col = mix(vec3(0.08, 0.03, 0.16), vec3(0.2, 0.06, 0.28), uv.y);
	float bars = 18.0;
	float id = floor(uv.x * bars);
	float fx = fract(uv.x * bars);
	float beat = pow(0.5 + 0.5 * sin(t * 8.0), 4.0);
	float h = 0.15 + 0.45 * vnoise(vec2(id * 0.7, t * 2.2)) + 0.22 * beat * (0.6 + 0.4 * sin(id * 1.3));
	float on = step(fx, 0.78) * step(0.08, uv.y) * step(uv.y, 0.08 + h);
	// Segmentos LED y neón cian -> magenta.
	float seg = step(0.25, fract(uv.y * 26.0));
	vec3 neon = mix(vec3(0.1, 0.95, 1.0), vec3(1.0, 0.25, 0.85), clamp((uv.y - 0.08) / 0.6, 0.0, 1.0));
	col += neon * on * seg * 0.95;
	// Brillo de los picos y reflejo en el suelo.
	col += neon * 0.25 * smoothstep(0.08, 0.0, abs(uv.y - 0.08 - h)) * step(fx, 0.78);
	float refl = step(uv.y, 0.08) * step(fx, 0.78) * step(0.08 - uv.y, h * 0.25);
	col += neon * refl * 0.25;
	return col;
}

vec3 weather(vec2 uv, float t, float ar) {
	vec3 col = mix(vec3(0.02, 0.12, 0.1), vec3(0.04, 0.2, 0.18), uv.y);
	vec2 c = uv - vec2(0.5, 0.5);
	c.x *= ar;
	float r = length(c);
	// Anillos del radar.
	float rings = smoothstep(0.01, 0.0, abs(fract(r * 6.0) - 0.5) - 0.47) * step(r, 0.5);
	col += vec3(0.1, 0.55, 0.35) * rings * 0.6;
	// Barrido circular con estela.
	float ang = atan(c.y, c.x + (abs(c.x) + abs(c.y) < 1e-6 ? 1e-6 : 0.0));
	float sweep = fract((ang / 6.2831853) + t * 0.18);
	float trail = pow(1.0 - sweep, 8.0) * step(r, 0.5);
	col += vec3(0.2, 1.0, 0.55) * trail * 0.65;
	// Siluetas de nubes que cruzan.
	vec2 q = uv * vec2(3.0, 2.0) + vec2(-t * 0.08, 0.0);
	float n = vnoise(q * 2.0) * 0.6 + vnoise(q * 4.3) * 0.3 + vnoise(q * 9.1) * 0.1;
	float cloud = smoothstep(0.55, 0.7, n);
	col = mix(col, vec3(0.85, 0.92, 0.95), cloud * 0.55);
	// Ecos de lluvia (verde-amarillo) donde la nube es más densa.
	col += vec3(0.6, 0.9, 0.2) * smoothstep(0.72, 0.8, n) * trail * 1.5;
	return col;
}

vec3 cinema(vec2 uv, float t, float ar) {
	vec3 col = mix(vec3(0.03, 0.02, 0.08), vec3(0.12, 0.06, 0.18), uv.y);
	// Estrellas que derivan lentamente y titilan.
	vec2 sp = uv * vec2(42.0, 24.0) + vec2(t * 0.6, 0.0);
	vec2 cell = floor(sp);
	vec2 f = fract(sp) - 0.5;
	float h = hash21(cell);
	float star = smoothstep(0.08, 0.0, length(f - (vec2(hash21(cell + 3.1), hash21(cell + 7.7)) - 0.5) * 0.6));
	star *= step(0.82, h) * (0.6 + 0.4 * sin(t * 3.0 + h * 40.0));
	col += vec3(1.0, 0.95, 0.85) * star;
	// Luna cálida y horizonte de colinas.
	float moon = smoothstep(0.075, 0.07, length((uv - vec2(0.72, 0.66)) * vec2(ar, 1.0)));
	col = mix(col, vec3(1.0, 0.88, 0.62), moon);
	float hill = 0.25 + 0.05 * sin(uv.x * 7.0 + 1.3) + 0.03 * sin(uv.x * 17.0);
	col = mix(col, vec3(0.04, 0.03, 0.06), step(uv.y, hill));
	// Bandas cinematográficas cálidas arriba y abajo.
	float bars = step(uv.y, 0.1) + step(0.9, uv.y);
	col = mix(col, vec3(0.16, 0.08, 0.04), bars);
	col += vec3(0.35, 0.18, 0.06) * smoothstep(0.03, 0.0, abs(uv.y - 0.1)) * 0.6;
	col += vec3(0.35, 0.18, 0.06) * smoothstep(0.03, 0.0, abs(uv.y - 0.9)) * 0.6;
	return col;
}

void fragment() {
	vec2 uv = vec2(UV.x, 1.0 - UV.y);
	float t = TIME;
	float ar = clamp(aspect, 0.25, 4.0);
	if (auto_aspect) {
		float du = abs(dFdx(UV.x)) + abs(dFdy(UV.x));
		float dv = abs(dFdx(UV.y)) + abs(dFdy(UV.y));
		float m = dv / max(du, 1e-7);
		ar = (du > 1e-7 && m > 0.25 && m < 4.0) ? m : ar;
	}
	vec3 col;
	if (channel == 1) {
		col = music(uv, t);
	} else if (channel == 2) {
		col = weather(uv, t, ar);
	} else if (channel == 3) {
		col = cinema(uv, t, ar);
	} else {
		col = news(uv, t, ar);
	}
	// Scanlines sutiles y viñeta suave de panel.
	float scan = 0.94 + 0.06 * sin(UV.y * 820.0 + t * 4.0);
	col *= scan;
	vec2 v = UV - 0.5;
	col *= 1.0 - dot(v, v) * 0.55;
	// Estática breve al cambiar de canal.
	if (zap > 0.01) {
		float sn = hash21(floor(UV * vec2(320.0, 180.0)) + floor(t * 60.0));
		float roll = step(0.94, fract(UV.y * 3.0 - t * 7.0));
		vec3 stat = vec3(sn) * (0.75 + 0.25 * roll);
		col = mix(col, stat, clamp(zap, 0.0, 1.0));
	}
	COLOR = vec4(col, 1.0);
}
