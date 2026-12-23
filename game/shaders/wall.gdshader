shader_type spatial;
// Pared con degradado vertical suave y zócalo; textura PBR de yeso pintado encima.
// Opcional: arrimadero de paneles con moldura media (wainscot_height > 0) y sombreado
// suave de rincón junto al suelo y bajo el techo (corner_shade > 0).
#include "res://shaders/pbr.gdshaderinc"

uniform vec3 top_color : source_color = vec3(0.99, 0.87, 0.80);
uniform vec3 bottom_color : source_color = vec3(0.96, 0.74, 0.66);
uniform vec3 trim_color : source_color = vec3(0.86, 0.83, 0.79);
uniform float trim_height = 0.16;
uniform float wainscot_height = 0.0;
uniform vec3 wainscot_color : source_color = vec3(0.74, 0.62, 0.53);
uniform vec3 rail_color : source_color = vec3(0.36, 0.25, 0.19);
uniform float panel_width = 0.46;
uniform float corner_shade = 0.0;

void fragment() {
	vec3 wp = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 n = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	float t = clamp(wp.y / 3.2, 0.0, 1.0);
	vec3 c = mix(bottom_color, top_color, t);
	float rail = 0.0;
	if (wainscot_height > 0.0) {
		// Paneles verticales con ranura fina; eje horizontal según la orientación del muro.
		float h = abs(n.x) > abs(n.z) ? wp.z : wp.x;
		float f = fract(h / panel_width);
		float groove = 1.0 - smoothstep(0.0, 0.018, f) * (1.0 - smoothstep(0.982, 1.0, f));
		float d = wp.y - wainscot_height;
		float below = step(d, 0.0);
		vec3 w = wainscot_color * (1.0 - groove * 0.28 * below);
		c = mix(c, w, below);
		// Moldura media: listón con brillo arriba y sombra suave debajo.
		rail = step(-0.03, d) * step(d, 0.025);
		float hl = (1.0 - smoothstep(0.0, 0.012, abs(d - 0.012)));
		c = mix(c, rail_color * (1.0 + hl * 0.45), rail);
		float under = (1.0 - smoothstep(0.0, 0.07, -0.03 - d)) * step(d, -0.03);
		c *= 1.0 - under * 0.24;
	}
	float trim = step(wp.y, trim_height);
	float line = (1.0 - smoothstep(0.0, 0.012, abs(wp.y - trim_height)));
	float bevel = (1.0 - smoothstep(0.0, 0.025, trim_height - wp.y)) * trim;
	c = mix(c, trim_color * (1.0 + bevel * 0.15), trim);
	c *= 1.0 - line * 0.25;
	// Rincones: penumbra suave sobre el zócalo y bajo el techo (profundidad sin luces).
	if (corner_shade > 0.0) {
		float floor_ao = 1.0 - smoothstep(trim_height, trim_height + 0.5, wp.y);
		float ceil_ao = smoothstep(2.55, 3.4, wp.y);
		c *= 1.0 - corner_shade * (floor_ao * (1.0 - trim) * 0.8 + ceil_ao * 0.6);
	}
	float rough = 0.9;
	if (use_maps) {
		vec2 uv;
		vec3 tu;
		vec3 tv;
		pbr_frame(wp, n, uv, tu, tv);
		c *= texture(albedo_tex, uv).r * 1.04;
		rough = mix(use_normal ? texture(rough_tex, uv).r : 0.9, 0.55, max(trim, rail));
		if (use_normal && trim < 0.5 && rail < 0.5) {
			NORMAL = pbr_normal(uv, tu, tv, n, VIEW_MATRIX);
		}
	}
	ALBEDO = c;
	ROUGHNESS = rough;
}
