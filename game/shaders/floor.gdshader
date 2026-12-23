shader_type spatial;
// Suelo de tablones de madera: textura PBR (4 tablas por repetición) teñida con los
// dos tonos de la madera; sin texturas, el patrón procedural de siempre.
#include "res://shaders/pbr.gdshaderinc"

uniform vec3 wood_a : source_color = vec3(0.643, 0.514, 0.373);
uniform vec3 wood_b : source_color = vec3(0.510, 0.392, 0.286);
uniform float plank_width = 0.22;
uniform float plank_length = 1.4;

float hash(vec2 p) {
	// Hash aritmético: fract(sin(x) * 43758) pierde precisión en Mali.
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

void fragment() {
	vec3 wp = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	if (use_maps) {
		// Tablas a lo largo de z: u cruza 4 tablas, v recorre 2 largos de tabla.
		vec2 uv = vec2(wp.x / (plank_width * 4.0), wp.z / (plank_length * 2.0));
		float l = texture(albedo_tex, uv).r;
		vec3 c = mix(wood_b * 0.86, wood_a * 1.08, clamp(l * 1.2, 0.0, 1.0));
		// Tono propio por tabla y veta cálida a baja frecuencia (sin muestras extra).
		float plank = hash(vec2(floor(uv.x * 4.0), 7.0));
		c *= 0.93 + plank * 0.12;
		c *= vec3(1.03, 1.0, 0.95) * (0.96 + 0.04 * sin(wp.x * 1.7 + wp.z * 0.9));
		ALBEDO = c * mix(0.5, 1.0, smoothstep(0.02, 0.18, l));
		// En Ultra bajo (sin normales) tampoco se lee la rugosidad: una muestra menos.
		ROUGHNESS = use_normal ? texture(rough_tex, uv).r : 0.58;
		// Sin brillos (perfiles bajos) la madera es mate: nada de reflejos nítidos.
		ROUGHNESS = mix(max(ROUGHNESS, 0.7), ROUGHNESS, spec_k);
		SPECULAR = 0.48 * spec_k;
		if (use_normal) {
			vec3 n = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
			if (n.y > 0.9) {
				NORMAL = pbr_normal(uv, vec3(1.0, 0.0, 0.0), vec3(0.0, 0.0, 1.0), n, VIEW_MATRIX);
			}
		}
	} else {
		float row = floor(wp.x / plank_width);
		float off = hash(vec2(row, 3.0)) * plank_length;
		float col = floor((wp.z + off) / plank_length);
		float id = hash(vec2(row, col));
		vec2 f = vec2(fract(wp.x / plank_width), fract((wp.z + off) / plank_length));
		float grain = sin(wp.z * 38.0 + sin(wp.x * 9.0 + id * 6.0) * 2.0) * 0.5 + 0.5;
		grain = grain * grain;
		vec3 c = mix(wood_a * 1.05, wood_b * 0.9, id * 0.65 + grain * 0.35) * vec3(1.03, 1.0, 0.95);
		float seam = smoothstep(0.0, 0.04, f.x) * (1.0 - smoothstep(0.96, 1.0, f.x)) * smoothstep(0.0, 0.01, f.y) * (1.0 - smoothstep(0.99, 1.0, f.y));
		ALBEDO = c * mix(0.48, 1.0, seam);
		ROUGHNESS = mix(0.45, 0.7, grain);
		SPECULAR = 0.48 * spec_k;
	}
}
