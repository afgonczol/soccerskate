shader_type spatial;
// Concrete for bowl walls, ramps and decks. Needs UVs in meters along the
// surface (the procedural pieces generate them). Optional extras for the
// bowl: a tiled band under the coping in team colors, grime where the
// transition meets the floor, and rubber marks where wheels ride.

#include "res://src/arena/materials/concrete.gdshaderinc"

uniform vec4 base_color : source_color = vec4(0.62, 0.61, 0.58, 1.0);
// Joint spacing along UV.x and UV.y in meters (0 = no joints that way).
uniform vec2 joint_spacing = vec2(4.0, 0.0);
uniform float joint_width = 0.012;
// UV.y of the coping. The tile band ends just below it.
uniform float coping_v = 0.0;
// Height of the tile band in meters (0 = none).
uniform float tile_band = 0.0;
uniform float tile_size = 0.15;
// Dirt collected at the bottom of the transition (UV.y near 0).
uniform float grime = 0.0;
// Faint rubber streaks along the riding direction (UV.x).
uniform float wheel_marks = 0.0;
// Painted edge stripe along UV.y = edge_v (e.g. a kicker lip). 0 = none.
uniform float edge_v = 0.0;
uniform float edge_width = 0.0;
uniform vec4 edge_color : source_color = vec4(0.98, 0.82, 0.12, 1.0);

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 m = UV;
	vec3 col = concrete_albedo(base_color.rgb, m);
	float rough = concrete_roughness(m);

	float j = 0.0;
	if (joint_spacing.x > 0.0) {
		j = max(j, joint_line(m.x, joint_spacing.x, joint_width));
	}
	if (joint_spacing.y > 0.0) {
		j = max(j, joint_line(m.y, joint_spacing.y, joint_width));
	}
	col *= 1.0 - 0.55 * j;

	if (grime > 0.0) {
		float g = 1.0 - smoothstep(0.0, 1.6, m.y);
		g *= 0.5 + cnoise(m * vec2(0.11, 0.6));
		col = mix(col, col * vec3(0.66, 0.62, 0.56), clamp(g * grime, 0.0, 1.0));
	}

	if (wheel_marks > 0.0) {
		float s = cnoise(vec2(m.x * 0.011, m.y * 0.55) + vec2(0.5, 0.2));
		float band = smoothstep(0.4, 1.4, m.y) * (1.0 - smoothstep(coping_v - 1.6, coping_v - 0.5, m.y));
		float marks = smoothstep(0.58, 0.66, s) * band;
		col *= 1.0 - marks * 0.3 * wheel_marks;
		rough -= marks * 0.15 * wheel_marks;
	}

	if (edge_width > 0.0) {
		float e = paint_stripe(m.y - edge_v, edge_width) * paint_wear(m * 1.7);
		col = mix(col, edge_color.rgb * (0.9 + 0.2 * cnoise(m)), e);
		rough = mix(rough, 0.55, e);
	}

	if (tile_band > 0.0) {
		float top = coping_v - 0.03;
		float d = top - m.y;
		float fw = fwidth(m.y);
		float inside = smoothstep(-fw, fw, d) * (1.0 - smoothstep(tile_band - fw, tile_band + fw, d));
		vec2 tg = vec2(m.x, d) / tile_size;
		vec2 cell = floor(tg);
		vec2 f = abs(fract(tg) - 0.5);
		vec2 gfw = fwidth(tg);
		float grout = max(smoothstep(0.44 - gfw.x, 0.44 + gfw.x, f.x), smoothstep(0.44 - gfw.y, 0.44 + gfw.y, f.y));
		vec3 team = team_color_at(world_pos.z);
		// Two-tone rows: the top row darker, like a pool tile line.
		float row = cell.y;
		vec3 tile = row < 1.0 ? team * 0.55 : mix(team, vec3(1.0), 0.15);
		tile *= 0.88 + 0.24 * hash12(cell + floor(world_pos.z * 0.01) * 7.0);
		vec3 tcol = mix(tile, vec3(0.82, 0.81, 0.77), grout);
		col = mix(col, tcol, inside);
		rough = mix(rough, mix(0.12, 0.7, grout), inside);
	}

	ALBEDO = col;
	ROUGHNESS = clamp(rough, 0.05, 1.0);
	NORMAL_MAP = texture(detail_normal, m * 0.45).rgb;
	NORMAL_MAP_DEPTH = 0.35 * (1.0 - j * 0.5);
}
