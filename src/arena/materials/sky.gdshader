shader_type sky;
// Noon sky for outdoor levels: a deep blue zenith fading to a pale, hazy
// horizon, a bright sun with a soft halo, and stylized cumulus clouds from
// a tiling noise texture projected onto a flat cloud layer. Static (no
// TIME), so the sky's lighting is only computed once.

uniform vec4 zenith_color : source_color = vec4(0.16, 0.38, 0.78, 1.0);
uniform vec4 horizon_color : source_color = vec4(0.66, 0.78, 0.9, 1.0);
uniform vec4 ground_color : source_color = vec4(0.36, 0.36, 0.37, 1.0);
uniform vec4 cloud_light : source_color = vec4(1.0, 0.99, 0.97, 1.0);
uniform vec4 cloud_shade : source_color = vec4(0.62, 0.68, 0.78, 1.0);
uniform sampler2D cloud_noise : filter_linear_mipmap, repeat_enable;
uniform float cloud_coverage : hint_range(0.0, 1.0) = 0.42;
uniform float cloud_softness = 0.14;
uniform float cloud_scale = 0.22;
uniform float sun_size = 0.03;
uniform float sun_energy = 30.0;

float clouds(vec2 uv) {
	float n = texture(cloud_noise, uv).r * 0.7 + texture(cloud_noise, uv * 2.9 + vec2(0.37, 0.11)).r * 0.3;
	return smoothstep(1.0 - cloud_coverage, 1.0 - cloud_coverage + cloud_softness, n);
}

void sky() {
	vec3 d = EYEDIR;
	float h = d.y;
	float up = clamp(h, 0.0, 1.0);
	vec3 col = mix(horizon_color.rgb, zenith_color.rgb, pow(up, 0.55));
	// Brighter haze right at the horizon.
	col = mix(col, horizon_color.rgb * 1.08, exp(-abs(h) * 18.0) * 0.6);

	vec3 sun_dir = LIGHT0_DIRECTION;
	float sd = dot(d, sun_dir);
	float halo = pow(max(sd, 0.0), 12.0) * 0.18 + pow(max(sd, 0.0), 180.0) * 0.6;
	col += LIGHT0_COLOR * halo;

	if (h > 0.0) {
		// Flat cloud layer: farther clouds bunch toward the horizon.
		vec2 uv = d.xz / (h + 0.12) * cloud_scale;
		float c = clouds(uv);
		// Fake light from the sun: sample a little toward it; denser
		// cloud there means this point is in the cloud's own shade.
		vec2 toward_sun = normalize(sun_dir.xz + vec2(1e-4)) * 0.025;
		float shadow = clouds(uv + toward_sun);
		float lit = clamp(1.0 - (shadow - c * 0.6), 0.0, 1.0);
		vec3 ccol = mix(cloud_shade.rgb, cloud_light.rgb, lit * 0.8 + 0.2 * up);
		ccol += LIGHT0_COLOR * pow(max(sd, 0.0), 8.0) * 0.25 * (1.0 - c);
		float fade = smoothstep(0.0, 0.18, h);
		col = mix(col, ccol, c * fade * 0.95);
	}

	if (!AT_CUBEMAP_PASS) {
		float disk = smoothstep(cos(sun_size), cos(sun_size * 0.7), sd);
		col += LIGHT0_COLOR * disk * sun_energy;
	}

	// Below the horizon: the city ground, seen through haze.
	col = mix(col, mix(horizon_color.rgb * 0.8, ground_color.rgb, clamp(-h * 4.0, 0.0, 1.0)),
			smoothstep(0.0, -0.02, h));
	COLOR = col;
}
