// Primitivas finas de las prendas (copas triangulares y tirantes) en coordenadas
// normalizadas del cuerpo en reposo. Mismo cálculo que GarmentShape.prim_sdf.
uniform vec4 tri_a[2];
uniform vec4 tri_b[2];
uniform int tri_n = 0;
uniform vec4 cap_a[12];
uniform vec4 cap_b[12];
uniform int cap_n = 0;

float g_tri2d(vec2 p, vec2 p0, vec2 p1, vec2 p2) {
	vec2 e0 = p1 - p0, e1 = p2 - p1, e2 = p0 - p2;
	vec2 v0 = p - p0, v1 = p - p1, v2 = p - p2;
	vec2 pq0 = v0 - e0 * clamp(dot(v0, e0) / dot(e0, e0), 0.0, 1.0);
	vec2 pq1 = v1 - e1 * clamp(dot(v1, e1) / dot(e1, e1), 0.0, 1.0);
	vec2 pq2 = v2 - e2 * clamp(dot(v2, e2) / dot(e2, e2), 0.0, 1.0);
	float s = sign(e0.x * e2.y - e0.y * e2.x);
	vec2 d = min(min(vec2(dot(pq0, pq0), s * (v0.x * e0.y - v0.y * e0.x)),
			vec2(dot(pq1, pq1), s * (v1.x * e1.y - v1.y * e1.x))),
			vec2(dot(pq2, pq2), s * (v2.x * e2.y - v2.y * e2.x)));
	return -sqrt(d.x) * sign(d.y);
}

float garment_prims(vec3 p) {
	float d = -9.0;
	for (int k = 0; k < 2; k++) {
		if (k >= tri_n) break;
		vec4 a = tri_a[k];
		vec4 b = tri_b[k];
		if (p.z > b.z) {
			d = max(d, -g_tri2d(p.xy, a.xy, a.zw, b.xy));
		}
	}
	for (int k = 0; k < 12; k++) {
		if (k >= cap_n) break;
		vec4 a = cap_a[k];
		vec3 ba = cap_b[k].xyz - a.xyz;
		vec3 pa = p - a.xyz;
		float h = clamp(dot(pa, ba) / max(dot(ba, ba), 1e-8), 0.0, 1.0);
		d = max(d, a.w - length(pa - ba * h));
	}
	return d;
}
