// Pelo, cejas y pestañas recoloreables: el color elegido se modula con la luminancia
// relativa de la textura original (en sRGB), así conserva mechones y brillos.
uniform sampler2D tex : source_color, filter_linear_mipmap, repeat_enable;
uniform vec4 hair_color : source_color = vec4(0.25, 0.15, 0.08, 1.0);
uniform bool natural = true;
uniform float lum_ref = 0.15;
uniform float scissor = 0.3;
uniform float rough = 0.6;
uniform float spec = 0.3;
// Pelo mojado (0..1): más oscuro y brillante; se recupera al secarse.
uniform float wetness : hint_range(0.0, 1.0) = 0.0;
// Caída del pelo: las puntas se quedan atrás con la inercia de la cabeza. El
// desplazamiento crece con la distancia bajo la coronilla (pivote) a lo largo del eje
// de la cabeza; el pelo corto apenas se mueve.
uniform vec3 hair_off = vec3(0.0);
uniform vec3 hair_pivot = vec3(0.0, 1.7, 0.0);
uniform vec3 hair_up = vec3(0.0, 1.0, 0.0);
uniform float hair_len = 0.35;

void vertex() {
	float k = clamp(dot(hair_pivot - VERTEX, hair_up) / max(hair_len, 1e-3), 0.0, 1.0);
	VERTEX += hair_off * k * k;
}

void fragment() {
	vec4 t = texture(tex, UV);
	vec3 c = t.rgb;
	if (!natural) {
		vec3 s = pow(max(t.rgb, vec3(1e-5)), vec3(1.0 / 2.2));
		float ratio = clamp(dot(s, vec3(0.299, 0.587, 0.114)) / max(lum_ref, 1e-3), 0.0, 2.2);
		float lr = pow(max(ratio, 1e-5), 2.2);
		// Hombro suave en las luces: antes llegaba a ×5,7 el color elegido y los mechones
		// claros (rubio, dorado) se quemaban a amarillo/blanco con luz directa.
		lr = lr <= 1.0 ? lr : 1.0 + 0.6 * (lr - 1.0) / (lr + 0.5);
		c = hair_color.rgb * lr;
	}
	// Albedo acotado conservando el tono: el pelo más claro nunca pasa de ~0,86.
	float mx = max(max(c.r, c.g), c.b);
	c *= min(1.0, 0.86 / max(mx, 1e-4));
	float wet_k = smoothstep(0.0, 1.0, clamp(wetness, 0.0, 1.0));
	ALBEDO = c * mix(1.0, 0.62, wet_k);
	// Brillo sedoso contenido: las puntas finas (alfa bajo) reflejan menos y el brillo
	// nunca llega a espejo aunque se configure una rugosidad baja.
	float tip = smoothstep(0.15, 0.85, t.a);
	float dry_rough = max(rough, 0.42) + 0.12 * (1.0 - tip);
	ROUGHNESS = clamp(mix(dry_rough, 0.30, wet_k), 0.0, 1.0);
	SPECULAR = mix(clamp(spec, 0.0, 0.5), 0.5, wet_k) * mix(0.55, 1.0, tip);
	ALPHA = t.a;
#ifndef BLEND
	ALPHA_SCISSOR_THRESHOLD = scissor;
#endif
}
