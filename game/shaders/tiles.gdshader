shader_type spatial;
// Azulejos en espacio del mundo (paredes y suelos), con juntas y ligera variación por
// pieza. Con texturas PBR (2×2 piezas por repetición): relieve del bisel, junta mate
// (su rugosidad alta sirve de máscara para colorearla) y esmalte brillante.
#include "res://shaders/pbr.gdshaderinc"

uniform vec3 tile_a : source_color = vec3(0.86, 0.93, 0.96);
uniform vec3 tile_b : source_color = vec3(0.78, 0.89, 0.94);
uniform vec3 grout : source_color = vec3(0.80, 0.81, 0.80);
uniform float tile_size = 0.2;
uniform float grout_w = 0.035;
uniform float rough = 0.22;

// Hash sin sin(): estable en Mali con argumentos grandes (p. ej. wp.x = -9.0 en el baño).
float hash(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

void fragment() {
	vec3 wp = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 raw_n = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
	float n_len = length(raw_n);
	vec3 wn = n_len > 1e-5 ? raw_n / n_len : vec3(0.0, 1.0, 0.0);
	vec3 an = abs(wn);
	vec2 p = an.y > 0.5 ? wp.xz : (an.x > 0.5 ? wp.zy : wp.xy);
	if (use_maps) {
		vec2 uv;
		vec3 tu;
		vec3 tv;
		pbr_frame(wp, wn, uv, tu, tv);
		// tex_scale lo fija Pbr: 2 azulejos por repetición.
		vec2 id = floor(uv * 2.0);
		vec3 c = mix(tile_a, tile_b, hash(id));
		float alb = texture(albedo_tex, uv).r;
		float r = texture(rough_tex, uv).r;
		float g = smoothstep(0.45, 0.8, r);
		// Junta algo más honda y bisel en sombra alrededor de cada pieza.
		float bev = smoothstep(0.28, 0.45, r) * (1.0 - g);
		c *= 1.0 - bev * 0.16;
		ALBEDO = mix(c, grout * 0.86, g) * (alb * 1.04);
		float base_r = clamp(mix(rough + (r - 0.19) * 0.5, r, g), 0.0, 1.0);
		// Esmalte: brillante en Alto, satinado en los perfiles bajos (sin reflejos nítidos).
		ROUGHNESS = mix(max(base_r, 0.55), base_r, spec_k);
		SPECULAR = 0.5 * spec_k;
		if (use_normal) {
			NORMAL = pbr_normal(uv, tu, tv, wn, VIEW_MATRIX);
		}
	} else {
		vec2 q = p / max(tile_size, 0.01);
		vec2 id = floor(q);
		vec2 f = fract(q);
		float h = hash(id);
		vec3 c = mix(tile_a, tile_b, h);
		float e = min(min(f.x, 1.0 - f.x), min(f.y, 1.0 - f.y));
		float g = 1.0 - smoothstep(grout_w * 0.5, grout_w, e);
		float bev = (1.0 - smoothstep(grout_w, grout_w * 2.4, e)) * (1.0 - g);
		c *= 1.0 - bev * 0.14;
		// Brillo cálido del esmalte hacia el centro de la pieza.
		c *= 1.0 + smoothstep(0.15, 0.5, e) * 0.04;
		ALBEDO = mix(c, grout * 0.86, g);
		float base_r = clamp(mix(rough, 0.85, g), 0.0, 1.0);
		ROUGHNESS = mix(max(base_r, 0.55), base_r, spec_k);
		SPECULAR = 0.5 * spec_k;
	}
}
