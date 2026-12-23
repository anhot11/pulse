shader_type spatial;
// Césped procedural en espacio del mundo (cero repetición de mosaico/tiles): verde
// esmeralda con briznas peinadas, sombra profunda entre mechones, rodales de trébol y
// florecillas diminutas. Se oscurece y gana brillo suave cuando llueve.

uniform float wet : hint_range(0.0, 1.0) = 0.0;

// Hash sin sin(): estable en Mali con argumentos grandes (igual que window_sky).
float g_hash(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float g_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = g_hash(i);
	float b = g_hash(i + vec2(1.0, 0.0));
	float c = g_hash(i + vec2(0.0, 1.0));
	float d = g_hash(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

void fragment() {
	vec3 wp = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec2 p = wp.xz;
	// Manchas amplias y mechones medios.
	float macro = g_noise(p * 0.55) * 0.65 + g_noise(p * 1.18 + vec2(4.1, 2.3)) * 0.35;
	float mid = g_noise(p * 5.2 + vec2(7.2, 1.5));
	// Briznas: ruido estirado, peinado en dos direcciones que ondulan con los mechones.
	// Se funden a su media cuando ya no caben en un píxel (sin parpadeo a lo lejos).
	float bend = (mid - 0.5) * 0.09;
	float b1 = g_noise(vec2((p.x + p.y * 0.35 + bend) * 74.0, p.y * 15.0));
	float b2 = g_noise(vec2((p.x - p.y * 0.42 - bend) * 52.0 + 31.0, p.y * 12.0 + 9.0));
	float fw = max(fwidth(p.x), fwidth(p.y) * 0.4) * 74.0;
	float blade_k = clamp(1.35 - fw * 0.9, 0.0, 1.0);
	float blade = mix(0.5, max(b1, b2 * 0.92), blade_k);

	// Paleta natural de pradera/olivo (desaturada para armonizar con patio arquitectónico).
	vec3 c_deep = vec3(0.075, 0.115, 0.058);
	vec3 c_lush = vec3(0.145, 0.215, 0.105);
	vec3 c_sun = vec3(0.245, 0.300, 0.140);
	vec3 col = mix(c_lush, c_sun, smoothstep(0.32, 0.8, macro) * 0.75);
	// Sombra honda entre mechones y punta de la brizna encendida por el sol.
	col = mix(c_deep, col, smoothstep(0.08, 0.62, blade * 0.72 + mid * 0.34));
	col += vec3(0.042, 0.050, 0.016) * smoothstep(0.66, 0.95, blade) * blade_k;
	// Variación sutil cálida/fría entre zonas amplias del césped.
	float temp_n = g_noise(p * 0.32 + vec2(19.4, 8.2));
	col *= mix(vec3(0.92, 1.02, 1.06), vec3(1.08, 1.01, 0.88), smoothstep(0.28, 0.72, temp_n));

	// Rodales de trébol: verde salvia/olivo algo más mate, con grano redondo.
	float clover = smoothstep(0.6, 0.76, g_noise(p * 1.7 + vec2(12.7, 5.9)));
	col = mix(col, vec3(0.125, 0.195, 0.115) * (0.76 + 0.48 * mid), clover * 0.48);

	// Florecillas: como mucho una por celda de 20 cm (blancas, crema o lila), con cinco
	// pétalos y botón dorado. Más frecuentes entre el trébol.
	vec2 fp = p * 5.0;
	vec2 cell = floor(fp);
	float h = g_hash(cell + vec2(3.7, 19.3));
	if (h > mix(0.86, 0.66, clover)) {
		vec2 jit = vec2(g_hash(cell + vec2(41.0, 7.0)), g_hash(cell + vec2(13.0, 53.0)));
		vec2 q = (fract(fp) - 0.25 - 0.5 * jit) / 5.0;
		float r = length(q);
		float ang = r > 1e-6 ? atan(q.y, q.x) : 0.0;
		float petals = 0.0135 * (0.74 + 0.26 * cos(ang * 5.0 + h * 40.0));
		float aa = max(fwidth(p.x), 0.0008);
		vec3 tint = h > 0.95 ? vec3(0.56, 0.46, 0.66) : (h > 0.9 ? vec3(0.84, 0.72, 0.42) : vec3(0.84, 0.83, 0.77));
		float m = 1.0 - smoothstep(petals - aa, petals + aa, r);
		col *= 1.0 - 0.35 * (1.0 - smoothstep(0.012, 0.026, r));
		col = mix(col, tint, m * 0.92);
		col = mix(col, vec3(0.80, 0.48, 0.06), 1.0 - smoothstep(0.0036 - aa * 0.5, 0.0036 + aa, r));
	}

	// Césped húmedo por la lluvia: más oscuro y ligeramente reflectante.
	col *= mix(1.0, 0.58, wet);
	float rough_dry = clamp(0.88 + (mid - 0.5) * 0.08 + (0.5 - blade) * 0.06 * blade_k, 0.80, 0.96);
	ALBEDO = clamp(col, vec3(0.0), vec3(1.0));
	ROUGHNESS = mix(rough_dry, 0.32, wet);
	SPECULAR = mix(0.18, 0.65, wet);
}
