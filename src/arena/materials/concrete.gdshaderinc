// Shared poured-concrete look: large blotches, mottling, fine grain and
// stains, all from one tiling noise texture sampled at several scales.
// Coordinates are in meters along the surface.

global uniform sampler2D detail_noise : filter_linear_mipmap, repeat_enable;
global uniform sampler2D detail_normal : hint_normal, filter_linear_mipmap, repeat_enable;
global uniform vec4 team_a_color : source_color;
global uniform vec4 team_b_color : source_color;

float cnoise(vec2 p) {
	return texture(detail_noise, p).r;
}

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

vec3 concrete_albedo(vec3 base, vec2 m) {
	float big = cnoise(m * 0.013);
	float mid = cnoise(m * 0.061 + vec2(0.31, 0.17));
	float fine = cnoise(m * 0.47 + vec2(0.62, 0.47));
	float grain = cnoise(m * 3.1 + vec2(0.13, 0.81));
	float v = (big - 0.5) * 0.55 + (mid - 0.5) * 0.4 + (fine - 0.5) * 0.25 + (grain - 0.5) * 0.3;
	vec3 col = base * (1.0 + v);
	// Slightly warm and cool patches, like different pours.
	col *= mix(vec3(1.04, 1.0, 0.94), vec3(0.95, 0.99, 1.05), smoothstep(0.35, 0.65, big));
	// Water stains.
	float stain = smoothstep(0.56, 0.68, mid * 0.6 + big * 0.5);
	col *= 1.0 - stain * 0.16;
	return col;
}

float concrete_roughness(vec2 m) {
	return 0.78 + (cnoise(m * 0.2 + vec2(0.5)) - 0.5) * 0.3;
}

// Saw-cut joint every [spacing] meters along [coord]; 1 on the line.
float joint_line(float coord, float spacing, float width) {
	float d = abs(fract(coord / spacing + 0.5) - 0.5) * spacing;
	float fw = fwidth(coord);
	return 1.0 - smoothstep(width, width + fw * 1.5, d);
}

// Painted line mask with antialiasing; [dist] is signed distance in meters.
float paint_stripe(float dist, float width) {
	float fw = fwidth(dist);
	return 1.0 - smoothstep(width * 0.5 - fw * 0.5, width * 0.5 + fw * 0.5, abs(dist));
}

// Wear on paint: patchy, worn through more in some places.
float paint_wear(vec2 m) {
	float n = cnoise(m * 0.35 + vec2(0.2, 0.7)) * 0.6 + cnoise(m * 2.3) * 0.4;
	return smoothstep(0.27, 0.41, n);
}

vec3 team_color_at(float z) {
	return z < 0.0 ? team_a_color.rgb : team_b_color.rgb;
}
