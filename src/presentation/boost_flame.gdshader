shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
// Rocket flame: white-hot at the nozzle, team-colored toward the tip, soft
// at the edges, flickering. Drawn on a cone pointing out of the nozzle.

uniform vec4 color : source_color = vec4(0.08, 0.78, 0.71, 1.0);
uniform float intensity = 1.0;
uniform float length_m = 0.6;

varying float along;

void vertex() {
	// CylinderMesh is centered on its origin along Y; 0 at the nozzle.
	along = clamp(0.5 - VERTEX.y / length_m, 0.0, 1.0);
}

void fragment() {
	float edge = pow(clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0), 1.5);
	float flicker = 0.85 + 0.15 * sin(TIME * 70.0 + along * 20.0);
	vec3 hot = vec3(1.0, 0.95, 0.85) * 3.0;
	vec3 c = mix(hot, color.rgb * 2.5, smoothstep(0.0, 0.45, along));
	float fade = (1.0 - smoothstep(0.35, 1.0, along)) * edge * flicker * intensity;
	ALBEDO = c * fade;
	ALPHA = fade;
}
