// Física secundaria en el vértice (ya con el esqueleto aplicado). Los muelles se
// integran en Human._update_secondary y llegan aquí como desplazamientos en el espacio
// de la malla: pecho y glúteos se mueven unos milímetros con la inercia del cuerpo
// (sutil, sin exagerar) y las faldas ondean desde la cintura. Piel y ropa usan las
// mismas máscaras (coordenadas normalizadas del cuerpo en reposo, ver BodyMap), así
// la ropa acompaña a la piel y no la atraviesa.
uniform vec3 jig_chest = vec3(0.0);
uniform vec3 jig_glute = vec3(0.0);
// Centro (x, u, z) y radio normalizados del busto y del glúteo.
uniform vec4 jig_bust = vec4(0.17, 0.68, 0.2, 0.14);
uniform vec4 jig_seat = vec4(0.1, -0.12, -0.25, 0.2);

vec3 body_jiggle(vec3 p, float part) {
	// Los brazos (parte 1) no se mueven con el tronco.
	if (part > 0.5 && part < 1.5) {
		return vec3(0.0);
	}
	vec3 d = vec3(0.0);
	if (part < 0.5) {
		vec2 dc = vec2(abs(p.x) - jig_bust.x, p.y - jig_bust.y) / jig_bust.w;
		float mc = exp(-2.0 * dot(dc, dc)) * smoothstep(jig_bust.z - 0.22, jig_bust.z - 0.05, p.z);
		d += jig_chest * mc;
	}
	vec2 dg = vec2(abs(p.x) - jig_seat.x, p.y - jig_seat.y) / jig_seat.w;
	float mg = exp(-2.0 * dot(dg, dg)) * smoothstep(jig_seat.z + 0.22, jig_seat.z + 0.05, p.z);
	return d + jig_glute * mg;
}
