shader_type spatial;
// City building facades, many buildings in one mesh. Per vertex:
//   UV     facade meters: u along the wall from its corner, v up from the
//          street
//   UV2    x: building seed (0..1), y: building height
//   COLOR  rgb: wall color (glass tint for glass towers), a: style / 3
// Styles: 0 brick walk-up, 1 painted stucco, 2 glass curtain wall,
// 3 panel office. Bay widths and floor heights here must match the ones the
// scenery builder sizes buildings with (UrbanScenery.BAY, FLOOR).

#include "res://src/arena/materials/concrete.gdshaderinc"

const float GROUND = 4.4;
const float PARAPET = 1.2;

float box_mask(vec2 p, vec2 lo, vec2 hi, vec2 fw) {
	vec2 a = smoothstep(lo - fw, lo + fw, p);
	vec2 b = 1.0 - smoothstep(hi - fw, hi + fw, p);
	return a.x * a.y * b.x * b.y;
}

void fragment() {
	vec2 f = UV;
	float seed = UV2.x;
	float height = UV2.y;
	int style = int(round(COLOR.a * 3.0));
	vec3 wall = COLOR.rgb;

	float bay = 2.8;
	float floor_h = 3.4;
	vec2 wlo = vec2(0.26, 0.28);
	vec2 whi = vec2(0.74, 0.84);
	if (style == 1) { bay = 3.2; wlo = vec2(0.2, 0.3); whi = vec2(0.8, 0.8); }
	if (style == 2) { bay = 1.6; floor_h = 3.8; wlo = vec2(0.03, 0.24); whi = vec2(0.97, 0.98); }
	if (style == 3) { bay = 3.0; floor_h = 3.6; wlo = vec2(0.04, 0.36); whi = vec2(0.96, 0.78); }

	// --- Wall material ---------------------------------------------------
	vec3 col = wall;
	float rough = 0.85;
	float metal = 0.0;
	if (style == 0) {
		vec2 b = vec2(f.x / 0.24, f.y / 0.08);
		b.x += 0.5 * mod(floor(b.y), 2.0);
		vec2 bf = abs(fract(b) - 0.5);
		vec2 bw = fwidth(b);
		vec2 m = smoothstep(vec2(0.42, 0.36) - bw, vec2(0.42, 0.36) + bw, bf);
		float mortar = max(m.x, m.y);
		mortar = mix(mortar, 0.22, smoothstep(0.2, 0.6, max(bw.x, bw.y)));
		vec3 brick = wall * (0.85 + 0.3 * hash12(floor(b) + seed * 91.0));
		col = mix(brick, vec3(0.62, 0.6, 0.56), mortar);
	} else if (style == 1) {
		col = wall * (0.92 + 0.16 * cnoise(f * 0.21 + seed));
		// String course at each floor.
		float sc = paint_stripe(fract((f.y - GROUND) / floor_h + 0.02) * floor_h - 0.07, 0.14);
		col = mix(col, wall * 1.12, sc * step(GROUND, f.y));
	} else if (style == 2) {
		col = vec3(0.32, 0.34, 0.37);
		rough = 0.4;
		metal = 0.6;
	} else {
		vec2 pj = vec2(f.x / 1.5, f.y / (floor_h * 0.5));
		vec2 pf = abs(fract(pj) - 0.5);
		vec2 pw = fwidth(pj);
		float joint = max(smoothstep(0.47 - pw.x, 0.47 + pw.x, pf.x), smoothstep(0.47 - pw.y, 0.47 + pw.y, pf.y));
		col = wall * (0.95 + 0.1 * hash12(floor(pj) + seed * 13.0)) * (1.0 - 0.25 * joint);
		rough = 0.6;
	}

	// Weathering: rain streaks from the top and dirt at street level.
	float streak = cnoise(vec2(f.x * 0.35 + seed * 17.0, f.y * 0.015));
	col *= 1.0 - 0.18 * smoothstep(0.45, 0.75, streak) * smoothstep(height - 14.0, height, f.y);
	col *= mix(0.78, 1.0, smoothstep(0.0, 2.5, f.y));

	// Cornice / parapet cap.
	float cap = smoothstep(height - PARAPET * 0.45 - fwidth(f.y), height - PARAPET * 0.45, f.y);
	vec3 cap_col = style == 0 ? vec3(0.72, 0.68, 0.6) : (style == 2 ? vec3(0.3, 0.32, 0.35) : wall * 0.8);

	// --- Windows ---------------------------------------------------------
	vec2 cell = vec2(f.x / bay, (f.y - GROUND) / floor_h);
	vec2 id = floor(cell);
	vec2 fc = fract(cell);
	vec2 cfw = fwidth(cell);
	float upper = step(GROUND + 0.01, f.y) * step(f.y, height - PARAPET - 0.3);
	float win = box_mask(fc, wlo, whi, cfw) * upper;
	float frame = box_mask(fc, wlo - vec2(0.05, 0.03), whi + vec2(0.05, 0.03), cfw) * upper - win;
	float sill = box_mask(fc, vec2(wlo.x - 0.06, wlo.y - 0.06), vec2(whi.x + 0.06, wlo.y - 0.03), cfw) * upper;

	// Ground floor: storefronts with a colored sign band.
	float gx = fract(f.x / 6.0);
	float gid = floor(f.x / 6.0);
	float gfw = fwidth(f.x / 6.0);
	float shop = box_mask(vec2(gx, f.y), vec2(0.08, 0.35), vec2(0.92, GROUND - 1.25), vec2(gfw, fwidth(f.y)));
	float sign_band = box_mask(vec2(gx, f.y), vec2(0.03, GROUND - 1.05), vec2(0.97, GROUND - 0.35), vec2(gfw, fwidth(f.y)));
	float hs = hash12(vec2(gid, seed * 37.0));
	vec3 sign_col = 0.5 + 0.5 * cos(6.2832 * (hs + vec3(0.0, 0.33, 0.67)));
	win = max(win, shop);

	float h = hash12(id + seed * 113.0);
	vec3 tint = style == 2 ? wall : vec3(0.1, 0.13, 0.16);
	vec3 glass = tint * (0.55 + 0.5 * h);
	float glass_rough = 0.06 + 0.1 * h;
	float glass_metal = style == 2 ? 0.75 : 0.25;
	// Some windows have their blinds down or curtains drawn.
	float blinds = step(0.72, h) * step(fc.y, mix(whi.y, wlo.y, fract(h * 7.3) * 0.8));
	glass = mix(glass, vec3(0.62, 0.58, 0.5) * (0.7 + 0.3 * fract(h * 3.1)), blinds * float(style != 2));
	vec3 emit = vec3(1.0, 0.82, 0.55) * step(0.965, h) * 0.6 * float(style != 2);

	vec3 frame_col = style == 0 ? vec3(0.86, 0.85, 0.8) : (style == 2 ? vec3(0.28, 0.3, 0.33) : vec3(0.2, 0.21, 0.22));
	col = mix(col, frame_col, clamp(frame, 0.0, 1.0));
	col = mix(col, vec3(0.75, 0.73, 0.68), sill * (1.0 - win) * float(style != 2));
	col = mix(col, sign_col * 0.85, sign_band * step(f.y, GROUND));
	col = mix(col, glass, win);
	col = mix(col, cap_col, cap);
	rough = mix(rough, glass_rough + blinds * 0.6, win);
	metal = mix(metal, glass_metal * (1.0 - blinds), win);

	ALBEDO = col;
	ROUGHNESS = rough;
	METALLIC = metal;
	EMISSION = emit * win;
}
