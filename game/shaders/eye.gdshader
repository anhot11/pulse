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
	float iris = smoothstep(ir, ir - 0.012, d) * smoothstep(pr, pr + 0.01, d);

	if (!natural) {
		vec3 s = pow(max(t.rgb, vec3(0.0)), vec3(1.0 / 2.2));
		float ratio = clamp(dot(s, vec3(0.299, 0.587, 0.114)) / max(lum_ref, 1e-3), 0.0, 2.0);
		float lr = pow(ratio, 2.2);
		// Hombro suave en las luces: el iris claro no se quema a blanco.
		lr = lr <= 1.0 ? lr : 1.0 + (lr - 1.0) / lr;
		c = mix(c, iris_color.rgb * lr, iris);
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

	// Anillo limbal: borde exterior del iris oscuro y difuminado hacia la esclerótica.
	float limbal = smoothstep(ir * 0.72, ir * 0.97, d) * (1.0 - smoothstep(ir * 0.99, ir * 1.14, d));
	c *= 1.0 - 0.52 * limbal;

	// Pupila más profunda.
	float pupil = smoothstep(pr + 0.006, pr - 0.004, d);
	c = mix(c, vec3(0.012, 0.010, 0.010), pupil * 0.9);

	// Esclerótica: el globo se curva hacia la cuenca y se oscurece (y templa) en los bordes.
	float sclera = smoothstep(ir * 0.98, ir * 1.12, d);
	float rim_s = smoothstep(ir * 1.25, ir * 2.5, d);
	c *= mix(vec3(1.0), vec3(0.80, 0.72, 0.70), rim_s * sclera * 0.75);

	// Sombra suave del párpado superior según la normal del globo.
	vec3 nm = v_n * inversesqrt(max(dot(v_n, v_n), 1e-8));
	vec3 up = lid_up * inversesqrt(max(dot(lid_up, lid_up), 1e-8));
	float lid = smoothstep(-0.05, 0.38, dot(nm, up));
	c *= 1.0 - lid_shadow * lid;

	ALBEDO = clamp(c, vec3(0.0), vec3(0.9));
	// Córnea brillante y nítida sobre el iris; esclerótica más mate.
	float cornea = smoothstep(ir * 1.06, ir * 0.9, d);
	ROUGHNESS = mix(0.28, 0.08, cornea);
	SPECULAR = mix(0.42, 0.65, cornea);
}
