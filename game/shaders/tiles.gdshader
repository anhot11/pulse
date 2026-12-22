shader_type spatial;
// Azulejos en espacio del mundo (paredes y suelos), con juntas y ligera variación por
// pieza. Con texturas PBR (2×2 piezas por repetición): relieve del bisel, junta mate
// (su rugosidad alta sirve de máscara para colorearla) y esmalte brillante.
#include "res://shaders/pbr.gdshaderinc"

uniform vec3 tile_a : source_color = vec3(0.86, 0.93, 0.96);
uniform vec3 tile_b : source_color = vec3(0.78, 0.89, 0.94);
uniform vec3 grout : source_color = vec3(0.93, 0.94, 0.95);
uniform float tile_size = 0.2;
uniform float grout_w = 0.035;
uniform float rough = 0.22;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

void fragment() {
	vec3 wp = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 wn = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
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
		ROUGHNESS = mix(rough + (r - 0.19) * 0.5, r, g);
		// Esmalte: brillante en Alto, satinado en los perfiles bajos (sin reflejos nítidos).
		ROUGHNESS = mix(max(ROUGHNESS, 0.55), ROUGHNESS, spec_k);
		SPECULAR = 0.5 * spec_k;
		if (use_normal) {
			NORMAL = pbr_normal(uv, tu, tv, wn, VIEW_MATRIX);
		}
	} else {
		vec2 q = p / tile_size;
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
		ROUGHNESS = mix(max(mix(rough, 0.85, g), 0.55), mix(rough, 0.85, g), spec_k);
		SPECULAR = 0.5 * spec_k;
	}
}
