shader_type spatial;
// Greybox concrete with a world-space grid (1 m minor, 5 m major lines) so
// speed and distance read clearly before real art exists. Triplanar, so it
// works on floors, curved transitions and walls alike.

uniform vec4 base_color : source_color = vec4(0.66, 0.65, 0.62, 1.0);
uniform vec4 minor_line_color : source_color = vec4(0.58, 0.57, 0.55, 1.0);
uniform vec4 major_line_color : source_color = vec4(0.47, 0.46, 0.45, 1.0);
uniform float minor_size = 1.0;
uniform float major_size = 5.0;
uniform float line_width = 0.03;
uniform float roughness_value : hint_range(0.0, 1.0) = 0.9;

varying vec3 world_pos;
varying vec3 world_normal;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

float grid_line(vec2 p, float size, float width) {
	vec2 d = abs(fract(p / size + 0.5) - 0.5) * size;
	vec2 fw = fwidth(p) * 0.75;
	vec2 l = 1.0 - smoothstep(vec2(width), vec2(width) + fw, d);
	return max(l.x, l.y);
}

void fragment() {
	vec3 w = pow(abs(world_normal), vec3(4.0));
	w /= (w.x + w.y + w.z);
	float minor = grid_line(world_pos.zy, minor_size, line_width) * w.x
		+ grid_line(world_pos.xz, minor_size, line_width) * w.y
		+ grid_line(world_pos.xy, minor_size, line_width) * w.z;
	float major = grid_line(world_pos.zy, major_size, line_width * 1.8) * w.x
		+ grid_line(world_pos.xz, major_size, line_width * 1.8) * w.y
		+ grid_line(world_pos.xy, major_size, line_width * 1.8) * w.z;
	vec3 col = mix(base_color.rgb, minor_line_color.rgb, minor);
	col = mix(col, major_line_color.rgb, major);
	ALBEDO = col;
	ROUGHNESS = roughness_value;
}
