shader_type spatial;
// Arena floor: poured concrete slabs with painted field markings (boundary,
// halfway line, center circle, goal boxes) in white and team colors, worn
// where the paint has been ridden over. Team A defends the -Z end, team B
// the +Z end.

#include "res://src/arena/materials/concrete.gdshaderinc"

uniform vec4 base_color : source_color = vec4(0.6, 0.59, 0.56, 1.0);
uniform vec4 paint_color : source_color = vec4(0.95, 0.95, 0.92, 1.0);
// Where the flat floor meets the bowl transition, and that edge's corner
// radius.
uniform vec2 flat_half = vec2(74.0, 94.5);
uniform float flat_corner = 10.0;
uniform float boundary_inset = 2.4;
uniform float center_circle_radius = 18.0;
uniform float goal_box_width = 52.0;
uniform float goal_box_depth = 20.0;
uniform float paint_width = 0.5;
uniform float slab_size = 4.0;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float rounded_box(vec2 p, vec2 half_size, float r) {
	vec2 d = abs(p) - half_size + r;
	return length(max(d, 0.0)) + min(max(d.x, d.y), 0.0) - r;
}

float box(vec2 p, vec2 center, vec2 half_size) {
	vec2 d = abs(p - center) - half_size;
	return length(max(d, 0.0)) + min(max(d.x, d.y), 0.0);
}

float fill(float sdf) {
	float fw = fwidth(sdf);
	return 1.0 - smoothstep(-fw * 0.5, fw * 0.5, sdf);
}

void fragment() {
	vec2 p = world_pos.xz;
	vec3 col = concrete_albedo(base_color.rgb, p);
	float rough = concrete_roughness(p);

	// Slab joints, plus darker grit near the walls.
	float j = max(joint_line(p.x, slab_size, 0.012), joint_line(p.y, slab_size, 0.012));
	col *= 1.0 - 0.3 * j;
	float edge = rounded_box(p, flat_half, flat_corner);
	col *= mix(1.0, 0.86, smoothstep(-5.0, 0.0, edge) * (0.6 + 0.6 * cnoise(p * 0.15)));

	vec3 team = team_color_at(p.y);
	float wear = paint_wear(p);

	// Team-colored areas: goal boxes with diagonal stripes, center ring.
	vec2 gb_half = vec2(goal_box_width * 0.5, goal_box_depth * 0.5);
	float gl = flat_half.y - boundary_inset;
	float in_box = max(fill(box(p, vec2(0.0, -gl + gb_half.y), gb_half)),
			fill(box(p, vec2(0.0, gl - gb_half.y), gb_half)));
	float diag = (p.x + abs(p.y)) * 0.7071;
	float stripes = step(0.5, fract(diag / 3.2));
	float r = length(p);
	float ring = fill(abs(r - (center_circle_radius - 2.8)) - 2.2);
	float team_area = in_box * mix(0.35, 0.6, stripes) + ring * 0.75;
	col = mix(col, team * (0.85 + 0.15 * cnoise(p * 0.8)), team_area * wear);
	col = mix(col, team, 0.05);

	// White lines.
	float paint = paint_stripe(edge + boundary_inset, paint_width);
	paint = max(paint, paint_stripe(p.y, paint_width) * step(abs(p.x), flat_half.x - boundary_inset));
	paint = max(paint, paint_stripe(r - center_circle_radius, paint_width));
	paint = max(paint, fill(r - 1.2));
	paint = max(paint, paint_stripe(box(p, vec2(0.0, -gl + gb_half.y), gb_half), paint_width));
	paint = max(paint, paint_stripe(box(p, vec2(0.0, gl - gb_half.y), gb_half), paint_width));
	paint *= wear;
	col = mix(col, paint_color.rgb * (0.92 + 0.08 * cnoise(p * 2.0)), paint);

	float painted = max(paint, team_area * wear);
	ALBEDO = col;
	ROUGHNESS = mix(rough, 0.55, painted);
	NORMAL_MAP = texture(detail_normal, p * 0.45).rgb;
	NORMAL_MAP_DEPTH = 0.6 * (1.0 - painted * 0.6);
}
