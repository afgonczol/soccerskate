shader_type spatial;
// Street level around the sunken bowl, by distance from the deck's outer
// rectangle: a paved plaza, a curb, a two-lane asphalt ring road with lane
// paint (double yellow center line), then sidewalk up to the buildings and beyond.

#include "res://src/arena/materials/concrete.gdshaderinc"

uniform vec2 deck_half = vec2(44.0, 54.0);
uniform float plaza_width = 12.0;
uniform float street_width = 14.0;
uniform float sidewalk_width = 5.0;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float rect_sdf(vec2 p, vec2 half_size) {
	vec2 d = abs(p) - half_size;
	return length(max(d, 0.0)) + min(max(d.x, d.y), 0.0);
}

void fragment() {
	vec2 p = world_pos.xz;
	float d = rect_sdf(p, deck_half);
	float fw = fwidth(d);

	float s0 = plaza_width;
	float s1 = plaza_width + street_width;
	float in_street = smoothstep(s0 - fw, s0 + fw, d) * (1.0 - smoothstep(s1 - fw, s1 + fw, d));

	// Pavers and sidewalk slabs.
	float paver = max(joint_line(p.x, 1.0, 0.01), joint_line(p.y, 1.0, 0.01));
	vec3 paving = concrete_albedo(vec3(0.56, 0.54, 0.51), p) * (1.0 - 0.3 * paver);
	float slab = max(joint_line(p.x, 1.6, 0.012), joint_line(p.y, 1.6, 0.012));
	vec3 sidewalk = concrete_albedo(vec3(0.6, 0.59, 0.56), p) * (1.0 - 0.3 * slab);
	vec3 col = d < s1 ? paving : sidewalk;
	// Curbs.
	float curb = max(paint_stripe(d - s0, 0.3), paint_stripe(d - s1, 0.3));
	col = mix(col, vec3(0.7, 0.69, 0.66), curb);

	// Asphalt with patches, a center line and edge lines.
	float a = cnoise(p * 0.07) * 0.6 + cnoise(p * 1.7) * 0.4;
	vec3 asphalt = vec3(0.13, 0.13, 0.14) * (0.8 + 0.5 * a);
	asphalt = mix(asphalt, vec3(0.09, 0.09, 0.1), smoothstep(0.6, 0.66, cnoise(p * 0.031 + 0.4)));
	float mid = (s0 + s1) * 0.5;
	float paint = paint_stripe(d - mid - 0.12, 0.12) + paint_stripe(d - mid + 0.12, 0.12);
	vec3 lane = mix(asphalt, vec3(0.85, 0.66, 0.12), clamp(paint, 0.0, 1.0) * paint_wear(p));
	float edge = paint_stripe(d - s0 - 0.6, 0.15) + paint_stripe(d - s1 + 0.6, 0.15);
	lane = mix(lane, vec3(0.85), edge * paint_wear(p * 1.3) * 0.9);
	col = mix(col, lane, in_street);

	ALBEDO = col;
	ROUGHNESS = mix(0.85, 0.75, in_street);
}
