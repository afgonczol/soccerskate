shader_type spatial;
// Spectators: one small mesh drawn many times with a MultiMesh. Instance
// color is the shirt; INSTANCE_CUSTOM is (phase, tempo, excitement, skin).
// Everyone bounces a little, some a lot.

uniform float head_height = 0.84;

varying float v_head;
varying float v_skin;

void vertex() {
	v_head = step(head_height, VERTEX.y);
	v_skin = INSTANCE_CUSTOM.w;
	float t = TIME * (3.0 + INSTANCE_CUSTOM.y * 3.0) + INSTANCE_CUSTOM.x * 6.2832;
	float bounce = max(sin(t), 0.0) * INSTANCE_CUSTOM.z * 0.22;
	VERTEX.y += bounce * (0.4 + 0.6 * smoothstep(0.0, 1.3, VERTEX.y));
	VERTEX.x += sin(t * 0.5) * 0.04 * VERTEX.y;
}

void fragment() {
	vec3 skin = mix(vec3(0.95, 0.76, 0.6), vec3(0.36, 0.22, 0.14), v_skin);
	ALBEDO = mix(COLOR.rgb, skin, v_head);
	ROUGHNESS = 0.8;
}
