shader_type canvas_item;
// Efecto opcional "Pantalla LED" (inspirado en BlenderKit Custom LED Screen Effect):
// rejilla sutil RGB + líneas de barrido ligeras para darle un toque retro/pantalla.
uniform float intensity : hint_range(0.0, 1.0) = 0.22;
uniform float pitch = 4.0;

void fragment() {
	vec2 px = FRAGCOORD.xy;
	float row = mod(floor(px.y), pitch);
	float scan = mix(1.0, 0.72, step(pitch * 0.5, row));
	float sub = mod(floor(px.x), 3.0);
	vec3 rgb = vec3(
		sub < 1.0 ? 1.0 : 0.75,
		(sub >= 1.0 && sub < 2.0) ? 1.0 : 0.75,
		sub >= 2.0 ? 1.0 : 0.75
	);
	vec3 tint = rgb * scan;
	COLOR = vec4(tint, intensity * (1.0 - min(tint.r, min(tint.g, tint.b)) * 0.45));
}
