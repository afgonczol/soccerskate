shader_type spatial;
render_mode cull_disabled, depth_draw_never;
// Fence above the bowl (UVs in meters, v = height above the coping): a
// chain-link diamond mesh up to [mesh_height], then faint stadium netting
// to the ceiling. Far away, where wires get thinner than a pixel, both fade
// to their average coverage instead of shimmering. Right in front of a
// camera backed up against it (ball cam from the coping) it fades out, like
// Rocket League's see-through goalposts.

uniform vec4 wire_color : source_color = vec4(0.62, 0.64, 0.66, 1.0);
uniform vec4 net_color : source_color = vec4(0.12, 0.13, 0.15, 1.0);
uniform float mesh_height = 4.0;
// Diamond size and wire thickness, in meters.
uniform float cell = 0.07;
uniform float wire = 0.006;
uniform float net_cell = 0.6;
uniform float net_cord = 0.012;
uniform float net_opacity = 0.45;
// Distance from the camera (m) over which the fence fades back in.
uniform vec2 camera_fade = vec2(2.0, 6.0);

float diamonds(vec2 uv, float size, float thickness) {
	vec2 q = vec2(uv.x + uv.y, uv.x - uv.y) * (0.70710678 / size);
	vec2 fw = fwidth(q);
	float w = thickness / size;
	vec2 dist = 0.5 - abs(fract(q) - 0.5);
	vec2 lines = 1.0 - smoothstep(vec2(w * 0.5) - fw * 0.5, vec2(w * 0.5) + fw * 0.5, dist);
	// Average coverage once a cell is only a few pixels wide.
	lines = mix(lines, vec2(w), smoothstep(0.15, 0.5, fw));
	return 1.0 - (1.0 - lines.x) * (1.0 - lines.y);
}

void fragment() {
	if (UV.y < mesh_height) {
		ALBEDO = wire_color.rgb;
		METALLIC = 0.7;
		ROUGHNESS = 0.45;
		ALPHA = diamonds(UV, cell, wire);
	} else {
		ALBEDO = net_color.rgb;
		ROUGHNESS = 0.8;
		ALPHA = diamonds(UV, net_cell, net_cord) * net_opacity;
	}
	ALPHA *= smoothstep(camera_fade.x, camera_fade.y, length(VERTEX));
}
