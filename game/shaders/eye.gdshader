shader_type spatial;
// Ojos: iris recoloreable sobre la textura de MakeHuman (dos ojos en un atlas).
// Esclerótica blanca cálida (nunca luminiscente), anillo limbal, fibras radiales del
// iris, pupila profunda y sombra suave del párpado superior y de los bordes del globo.
uniform sampler2D tex : source_color, filter_linear_mipmap;
uniform vec4 iris_color : source_color = vec4(0.36, 0.2, 0.1, 1.0);
uniform bool natural = true;
uniform vec2 iris_a = vec2(0.703, 0.298);
uniform vec2 iris_b = vec2(0.288, 0.708);
uniform float iris_r = 0.112;
uniform float pupil_r = 0.037;
uniform float lum_ref = 0.2;
// "Arriba" de la cabeza en el espacio del modelo (ya con el skin aplicado): el párpado
// superior y las pestañas sombrean la parte alta del globo ocular.
uniform vec3 lid_up = vec3(0.0, 1.0, 0.0);
uniform float lid_shadow : hint_range(0.0, 1.0) = 0.28;

varying vec3 v_n;

void vertex() {
	v_n = NORMAL;
}

void fragment() {
	vec4 t = texture(tex, UV);
	// Blanco ocular cálido y algo apagado (el empuje frío anterior lo quemaba).
	vec3 c = t.rgb * vec3(0.92, 0.90, 0.89);
	float da = distance(UV, iris_a);
	float db = distance(UV, iris_b);
	float d = min(da, db);
	vec2 dv = da < db ? UV - iris_a : UV - iris_b;
	float ir = max(iris_r, 1e-3);
	float pr = clamp(pupil_r, 1e-4, ir * 0.9);
	float iris = (1.0 - smoothstep(ir - 0.012, ir, d)) * smoothstep(pr, pr + 0.01, d);

	if (!natural) {
		vec3 s = pow(max(t.rgb, vec3(1e-5)), vec3(1.0 / 2.2));
		float ratio = clamp(dot(s, vec3(0.299, 0.587, 0.114)) / max(lum_ref, 1e-3), 0.0, 2.0);
		float lr = pow(max(ratio, 1e-5), 2.2);
		// Hombro suave en las luces: el iris claro no se quema a blanco.
		lr = lr <= 1.0 ? lr : 1.0 + 0.25 * (lr - 1.0) / lr;
		c = mix(c, iris_color.rgb * lr * 0.72, iris);
	}

	// Fibras radiales del iris (sin atan(0, 0): NaN en algunos Mali).
	float guard = abs(dv.x) + abs(dv.y) < 1e-6 ? 1e-6 : 0.0;
	float ang = atan(dv.y, dv.x + guard);
	float rn = d / ir;
	float fib = 0.5 + 0.5 * sin(ang * 41.0 + 1.9 * sin(ang * 9.0) + rn * 6.0);
	fib = fib * 0.6 + 0.4 * (0.5 + 0.5 * sin(ang * 97.0 - rn * 23.0));
	// Collarete: anillo algo más claro alrededor de la pupila.
	float collar = smoothstep(pr * 1.15, pr * 1.7, d) * (1.0 - smoothstep(pr * 1.8, pr * 2.6, d));
	float fib_k = natural ? 0.12 : 0.22;
	c *= mix(vec3(1.0), vec3(mix(1.0 - fib_k, 1.0 + fib_k * 0.6, fib)) * (1.0 + 0.10 * collar), iris);

	// Anillo limbal: borde exterior del iris algo más rico y profundo hacia la esclerótica.
	float limbal = smoothstep(ir * 0.70, ir * 0.97, d) * (1.0 - smoothstep(ir * 0.99, ir * 1.15, d));
	c *= 1.0 - 0.62 * limbal;

	// Pupila más profunda.
	float pupil = 1.0 - smoothstep(pr - 0.004, pr + 0.006, d);
	c = mix(c, vec3(0.010, 0.008, 0.009), pupil * 0.93);

	// Esclerótica: el globo se curva hacia la cuenca y se oscurece (y templa) en los bordes.
	float sclera = smoothstep(ir * 0.98, ir * 1.12, d);
	float rim_s = smoothstep(ir * 1.25, ir * 2.5, d);
	c *= mix(vec3(1.0), vec3(0.80, 0.72, 0.70), rim_s * sclera * 0.75);

	// Sombra suave del párpado superior y leve luminosidad refractada en la parte baja del iris.
	vec3 nm = v_n * inversesqrt(max(dot(v_n, v_n), 1e-8));
	vec3 up = lid_up * inversesqrt(max(dot(lid_up, lid_up), 1e-8));
	float ndu = dot(nm, up);
	float lid = smoothstep(-0.05, 0.38, ndu);
	c *= 1.0 - lid_shadow * lid;
	c *= 1.0 + 0.08 * (1.0 - smoothstep(-0.35, 0.05, ndu)) * iris;

	// Córnea brillante y nítida sobre el iris; esclerótica más mate.
	float cornea = 1.0 - smoothstep(ir * 0.88, ir * 1.06, d);
	// Reflejos húmedos ("catchlights") en espacio de vista: independientes de la rotación UV.
	vec3 vn = NORMAL * inversesqrt(max(dot(NORMAL, NORMAL), 1e-8));
	vec3 vv = VIEW * inversesqrt(max(dot(VIEW, VIEW), 1e-8));
	vec3 k1 = vec3(-0.34, 0.38, 0.86);
	k1 *= inversesqrt(max(dot(k1, k1), 1e-8));
	vec3 h1 = vv + k1;
	h1 *= inversesqrt(max(dot(h1, h1), 1e-8));
	float nh1 = clamp(dot(vn, h1), 0.0, 1.0);
	float g_soft = pow(max(nh1, 1e-5), 96.0);
	float glint1 = (smoothstep(0.988, 0.996, nh1) * 0.88 + g_soft * 0.12) * cornea * (1.0 - lid * 0.38);

	vec3 k2 = vec3(0.42, -0.34, 0.84);
	k2 *= inversesqrt(max(dot(k2, k2), 1e-8));
	vec3 h2 = vv + k2;
	h2 *= inversesqrt(max(dot(h2, h2), 1e-8));
	float nh2 = clamp(dot(vn, h2), 0.0, 1.0);
	float glint2 = smoothstep(0.9960, 0.9985, nh2) * cornea;

	vec3 glint_col = vec3(0.98, 0.97, 0.95);
	c += glint_col * (glint1 * 0.22 + glint2 * 0.16);
	ALBEDO = clamp(c, vec3(0.0), vec3(0.95));
	EMISSION = clamp(glint_col * (glint1 * 0.20 + glint2 * 0.14), vec3(0.0), vec3(0.3));
	ROUGHNESS = mix(0.26, 0.05, cornea);
	SPECULAR = mix(0.44, 0.78, cornea);
}
