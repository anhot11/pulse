shader_type spatial;
// Ojos: iris recoloreable sobre la textura de MakeHuman (dos ojos en un atlas).
uniform sampler2D tex : source_color, filter_linear_mipmap;
uniform vec4 iris_color : source_color = vec4(0.36, 0.2, 0.1, 1.0);
uniform bool natural = true;
uniform vec2 iris_a = vec2(0.703, 0.298);
uniform vec2 iris_b = vec2(0.288, 0.708);
uniform float iris_r = 0.112;
uniform float pupil_r = 0.037;
uniform float lum_ref = 0.2;

void fragment() {
	vec4 t = texture(tex, UV);
	vec3 c = t.rgb * vec3(1.0, 1.04, 1.07);
	float d = min(distance(UV, iris_a), distance(UV, iris_b));
	float iris = smoothstep(iris_r, iris_r - 0.012, d) * smoothstep(pupil_r, pupil_r + 0.01, d);
	if (!natural) {
		vec3 s = pow(max(t.rgb, vec3(0.0)), vec3(1.0 / 2.2));
		float ratio = clamp(dot(s, vec3(0.299, 0.587, 0.114)) / lum_ref, 0.0, 2.0);
		c = mix(c, iris_color.rgb * pow(ratio, 2.2), iris);
	}
	ALBEDO = c;
	ROUGHNESS = 0.12;
	SPECULAR = 0.7;
}
