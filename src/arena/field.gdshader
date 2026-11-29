shader_type spatial;
// Arena floor: greybox concrete grid plus painted field markings (halfway
// line, center circle, goal boxes) and a faint team-color tint on each half.
// Team A defends the -Z end, team B the +Z end.

uniform vec4 base_color : source_color = vec4(0.66, 0.65, 0.62, 1.0);
uniform vec4 minor_line_color : source_color = vec4(0.6, 0.59, 0.57, 1.0);
uniform vec4 paint_color : source_color = vec4(0.96, 0.96, 0.94, 1.0);
uniform vec4 team_a_color : source_color = vec4(0.08, 0.78, 0.71, 1.0);
uniform vec4 team_b_color : source_color = vec4(1.0, 0.42, 0.24, 1.0);
uniform float team_tint = 0.12;
uniform float half_length = 42.0;
uniform float center_circle_radius = 9.0;
uniform float goal_box_width = 24.0;
uniform float goal_box_depth = 10.0;
uniform float paint_width = 0.18;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float stripe(float dist, float width) {
	float fw = fwidth(dist);
	return 1.0 - smoothstep(width * 0.5, width * 0.5 + fw, abs(dist));
}

float box_outline(vec2 p, vec2 center, vec2 half_size, float width) {
	vec2 d = abs(p - center) - half_size;
	float outside = length(max(d, 0.0)) + min(max(d.x, d.y), 0.0);
	return stripe(outside, width);
}

void fragment() {
	vec2 p = world_pos.xz;
	vec2 g = abs(fract(p + 0.5) - 0.5);
	vec2 fw = fwidth(p);
	vec2 l = 1.0 - smoothstep(vec2(0.03), vec2(0.03) + fw, g);
	vec3 col = mix(base_color.rgb, minor_line_color.rgb, max(l.x, l.y));

	vec3 team = p.y < 0.0 ? team_a_color.rgb : team_b_color.rgb;
	col = mix(col, team, team_tint);

	float paint = stripe(p.y, paint_width);
	paint = max(paint, stripe(length(p) - center_circle_radius, paint_width));
	paint = max(paint, 1.0 - smoothstep(0.45, 0.45 + fwidth(length(p)), length(p)));
	vec2 box_half = vec2(goal_box_width * 0.5, goal_box_depth * 0.5);
	float box_a = box_outline(p, vec2(0.0, -half_length + box_half.y), box_half, paint_width);
	float box_b = box_outline(p, vec2(0.0, half_length - box_half.y), box_half, paint_width);
	col = mix(col, paint_color.rgb, paint);
	col = mix(col, mix(paint_color.rgb, team_a_color.rgb, 0.6), box_a);
	col = mix(col, mix(paint_color.rgb, team_b_color.rgb, 0.6), box_b);

	ALBEDO = col;
	ROUGHNESS = 0.85;
}
