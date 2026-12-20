// Texturas PBR procedurales (generadas en la CI) con proyección planar en el espacio del
// mundo según el eje dominante de la normal: sirve para suelos, paredes y azulejos sin
// UV. El albedo es un factor neutro (sin source_color): el color lo da cada material.
uniform sampler2D albedo_tex : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rough_tex : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool use_maps = false;
uniform bool use_normal = true;
uniform float tex_scale = 1.0;
uniform float normal_depth = 1.0;

// uv: coordenadas de textura; t/b: ejes del mundo de u y v; n: normal del mundo.
void pbr_frame(vec3 wp, vec3 n, out vec2 uv, out vec3 t, out vec3 b) {
	vec3 a = abs(n);
	if (a.y >= a.x && a.y >= a.z) {
		uv = wp.xz;
		t = vec3(1.0, 0.0, 0.0);
		b = vec3(0.0, 0.0, 1.0);
	} else if (a.x >= a.z) {
		uv = vec2(wp.z, -wp.y);
		t = vec3(0.0, 0.0, 1.0);
		b = vec3(0.0, -1.0, 0.0);
	} else {
		uv = vec2(wp.x, -wp.y);
		t = vec3(1.0, 0.0, 0.0);
		b = vec3(0.0, -1.0, 0.0);
	}
	uv /= tex_scale;
}

// Normal perturbada en espacio de vista. El verde del mapa apunta hacia -v (OpenGL).
vec3 pbr_normal(vec2 uv, vec3 t, vec3 b, vec3 n, mat4 view) {
	vec3 m = texture(normal_tex, uv).xyz * 2.0 - 1.0;
	m.xy *= normal_depth;
	vec3 w = normalize(t * m.x - b * m.y + n * max(m.z, 0.05));
	return normalize((view * vec4(w, 0.0)).xyz);
}
