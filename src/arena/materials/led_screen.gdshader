shader_type spatial;
render_mode unshaded, shadows_disabled;
// Big LED screen: a team-colored gradient with diagonal sweeps, made of
// visible pixels up close. Bright enough to bloom a little.

uniform vec4 color_a : source_color = vec4(0.05, 0.3, 0.3, 1.0);
uniform vec4 color_b : source_color = vec4(0.08, 0.78, 0.71, 1.0);
uniform float energy = 1.3;
uniform vec2 pixels = vec2(220.0, 90.0);

void fragment() {
	vec2 uv = UV;
	vec3 c = mix(color_b.rgb, color_a.rgb, uv.y);
	float sweep = step(0.5, fract((uv.x * 2.4 - uv.y) * 1.5));
	c *= 0.82 + 0.18 * sweep;
	c *= 1.0 - 0.35 * pow(abs(uv.x - 0.5) * 2.0, 3.0);
	vec2 g = abs(fract(uv * pixels) - 0.5);
	vec2 fw = fwidth(uv * pixels);
	float px = 1.0 - smoothstep(0.32 - fw.x, 0.32 + fw.x, max(g.x, g.y));
	px = mix(px, 0.7, smoothstep(0.3, 0.8, max(fw.x, fw.y)));
	ALBEDO = c * energy * mix(0.55, 1.0, px);
}
