shader_type spatial;
// Soccer-style ball: twelve dark patches at an icosahedron's corners on a
// white shell, with thin seams around each patch. Pattern is in object
// space so it rolls with the ball.

uniform vec4 shell_color : source_color = vec4(0.95, 0.95, 0.93, 1.0);
uniform vec4 patch_color : source_color = vec4(0.13, 0.14, 0.17, 1.0);
uniform float patch_size = 0.94;

varying vec3 obj_normal;

void vertex() {
	obj_normal = normalize(VERTEX);
}

void fragment() {
	const float p = 1.618034;
	vec3 corners[12] = vec3[](
		vec3(-1, p, 0), vec3(1, p, 0), vec3(-1, -p, 0), vec3(1, -p, 0),
		vec3(0, -1, p), vec3(0, 1, p), vec3(0, -1, -p), vec3(0, 1, -p),
		vec3(p, 0, -1), vec3(p, 0, 1), vec3(-p, 0, -1), vec3(-p, 0, 1));
	float best = -1.0;
	for (int i = 0; i < 12; i++) {
		best = max(best, dot(obj_normal, normalize(corners[i])));
	}
	float w = fwidth(best) * 1.5;
	float in_patch = smoothstep(patch_size - w, patch_size + w, best);
	float seam = 1.0 - smoothstep(0.0, w * 2.0, abs(best - (patch_size - 0.05)));
	vec3 col = mix(shell_color.rgb, patch_color.rgb, in_patch);
	col = mix(col, patch_color.rgb, seam * 0.6);
	ALBEDO = col;
	ROUGHNESS = mix(0.35, 0.55, in_patch);
	SPECULAR = 0.5;
	RIM = 0.25;
	RIM_TINT = 0.4;
}
