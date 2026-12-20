shader_type spatial;
// Piel estilizada-realista para Mobile y Compatibility.
// Difuso con "wrap lighting" por canal: el rojo envuelve más que el verde y el azul,
// lo que imita la dispersión subsuperficial (la penumbra se tiñe de rojo).
render_mode cull_back;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform bool has_normal = false;
uniform float normal_strength : hint_range(0.0, 2.0) = 0.6;
uniform vec4 tint : source_color = vec4(1.0);
uniform vec3 wrap = vec3(0.55, 0.28, 0.18);
uniform vec3 scatter_tint : source_color = vec3(1.0, 0.42, 0.32);
uniform float roughness : hint_range(0.05, 1.0) = 0.52;
uniform float specular_amount : hint_range(0.0, 1.0) = 0.28;
uniform float rim_amount : hint_range(0.0, 1.0) = 0.18;
// Estado biológico (0..1), controlado por el juego.
uniform float flush : hint_range(0.0, 1.0) = 0.0;
uniform float dirt : hint_range(0.0, 1.0) = 0.0;
uniform float pale : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	vec3 c = texture(albedo_tex, UV).rgb * tint.rgb;
	// Palidez (cansancio/hambre): desaturar y aclarar ligeramente.
	float l = dot(c, vec3(0.299, 0.587, 0.114));
	c = mix(c, vec3(l) * vec3(1.02, 1.0, 1.0), pale * 0.35);
	// Rubor: más rojo en zonas ya rojizas (mejillas, labios).
	float redness = clamp((c.r - c.g) * 3.0, 0.0, 1.0);
	c = mix(c, c * vec3(1.18, 0.86, 0.84), flush * (0.35 + 0.65 * redness));
	// Suciedad: manchas de baja frecuencia en espacio de UV.
	float n = sin(UV.x * 61.0) * sin(UV.y * 47.0) + sin(UV.x * 23.0 + UV.y * 31.0);
	float smudge = smoothstep(0.4, 1.4, n) * dirt;
	c = mix(c, c * vec3(0.62, 0.54, 0.46), smudge);
	ALBEDO = c;
	if (has_normal) {
		NORMAL_MAP = texture(normal_tex, UV).rgb;
		NORMAL_MAP_DEPTH = normal_strength;
	}
	ROUGHNESS = mix(roughness, 0.85, smudge);
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	EMISSION = c * scatter_tint * rim * rim_amount * 0.25;
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	vec3 diffuse = clamp((vec3(ndl) + wrap) / (vec3(1.0) + wrap), 0.0, 1.0);
	// Tinte cálido solo en la franja de penumbra.
	float terminator = clamp(1.0 - abs(ndl) * 2.2, 0.0, 1.0);
	diffuse *= mix(vec3(1.0), scatter_tint * 1.35, terminator * 0.35);
	DIFFUSE_LIGHT += diffuse * ATTENUATION * LIGHT_COLOR / PI;

	vec3 h = normalize(VIEW + LIGHT);
	float shininess = exp2(10.0 * (1.0 - roughness) + 1.0);
	float spec = pow(clamp(dot(NORMAL, h), 0.0, 1.0), shininess) * (shininess + 8.0) / (8.0 * PI);
	float fresnel = 0.04 + 0.96 * pow(1.0 - clamp(dot(VIEW, h), 0.0, 1.0), 5.0);
	SPECULAR_LIGHT += spec * fresnel * specular_amount * clamp(ndl, 0.0, 1.0) * ATTENUATION * LIGHT_COLOR / PI;
}
