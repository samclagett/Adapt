shader_type spatial;
render_mode unshaded, cull_back;
#include "look.gdshaderinc"

global uniform vec4 fire; // where something burns, and how fiercely
uniform sampler2D rock_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D ground_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D strata_tex : filter_linear, repeat_enable;
uniform sampler2D pebble_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D water_tex : filter_linear_mipmap, repeat_enable;

varying vec3 world;
varying vec3 normal_w;
varying vec4 baked; // open sky, bounced light, trodden, wet

void vertex() {
	world = VERTEX;
	normal_w = NORMAL;
	baked = CUSTOM0;
}

void fragment() {
	vec3 n = normalize(normal_w);
	vec3 eye = CAMERA_POSITION_WORLD;
	float dist = distance(world, eye);
	vec3 w = pow(abs(n), vec3(5.0));
	w /= w.x + w.y + w.z;

	float damp = max(baked.a * 2.0 - 1.0, 0.0);
	float forest = max(1.0 - baked.a * 2.0, 0.0);

	// rock, projected from the sides so cliffs never smear
	vec4 rx = texture(rock_tex, vec2(world.z, -world.y) * 0.105);
	vec4 rz = texture(rock_tex, vec2(world.x, -world.y) * 0.105 + 0.37);
	vec4 ry = texture(rock_tex, world.xz * 0.09);
	vec4 r = rx * w.x + rz * w.z + ry * w.y;
	vec4 far_r = texture(rock_tex, vec2((world.x + world.z) * 0.019, -world.y * 0.023));
	vec4 g = texture(ground_tex, world.xz * 0.16);
	vec4 g_big = texture(ground_tex, world.xz * 0.013);

	float bed = world.y + 3.2 * (g_big.a - 0.5) + 0.05 * world.x + 5.0 * (far_r.a - 0.5) + 0.9 * (r.a - 0.5);
	vec3 rock = texture(strata_tex, vec2(bed / 96.0, 0.5)).rgb;
	rock = pow(mix(rock, vec3(0.70, 0.50, 0.37), 0.34), vec3(1.7)) * 1.02;
	rock *= mix(0.42, 1.18, r.b) * mix(0.72, 1.16, far_r.b);
	// a seam of white chalk at the foot of the cave cliff, with rows of dark flint in it
	float seam = smoothstep(33.0, 37.0, world.x) * smoothstep(68.0, 62.0, world.x) * smoothstep(8.0, 12.0, world.z) * smoothstep(52.0, 47.0, world.z);
	float line_y = world.y + 1.3 * (g_big.a - 0.5) + 0.5 * (far_r.a - 0.5);
	seam *= smoothstep(4.0, 4.8, line_y) * smoothstep(10.2, 9.0, line_y) * smoothstep(0.85, 0.6, n.y);
	float row = smoothstep(0.30, 0.12, abs(fract(line_y * 0.62) - 0.5));
	float lump = smoothstep(0.50, 0.56, texture(ground_tex, vec2(world.x + world.z, world.y * 1.6) * 0.055).b) * row;
	rock = mix(rock, mix(vec3(0.84, 0.80, 0.70) * mix(0.62, 1.08, r.b), vec3(0.045, 0.045, 0.055), lump), seam);
	// black shale at the back of the bone cove, split in thin leaves, with a glint of heavy gold in it
	float shale = smoothstep(70.0, 74.0, world.z) * smoothstep(8.0, 16.0, world.x + 0.35 * (world.z - 76.0)) * smoothstep(21.0, 17.0, line_y + 1.5 * (g_big.b - 0.5));
	float leaf_y = fract(line_y * 1.9 + 0.3 * r.a);
	vec3 black = mix(vec3(0.13, 0.135, 0.16), vec3(0.34, 0.32, 0.31), smoothstep(0.1, 0.5, leaf_y) * r.b) * mix(1.0, 0.45, smoothstep(0.85, 1.0, leaf_y));
	black += vec3(0.75, 0.50, 0.14) * step(0.74, texture(ground_tex, vec2(world.x + world.z, world.y) * 0.62).b) * step(0.55, g_big.b + 0.3 * r.a);
	rock = mix(rock, black, shale);
	// rain-black streaks and pale salt near the sea
	float streak = texture(ground_tex, vec2((world.x - world.z) * 0.045, world.y * 0.004)).b;
	rock *= mix(1.0, 0.50, smoothstep(0.56, 0.86, streak) * (1.0 - w.y) * 0.8);
	float tide = 1.0 - smoothstep(0.6, 3.4, world.y + (r.a - 0.5) * 2.0);
	rock = mix(rock, vec3(0.055, 0.060, 0.045), tide * 0.82);

	vec3 sand = mix(vec3(0.80, 0.60, 0.40), vec3(0.93, 0.74, 0.52), g_big.a) * (0.80 + 0.28 * g.b);
	float shore_wet = 1.0 - smoothstep(0.25, 1.05, world.y + 0.4 * (g_big.b - 0.5));
	float wet = max(shore_wet, damp * 0.9);
	sand *= mix(1.0, 0.42, wet);
	// under the falls the sand gives way to dark gravel and soil, kept wet by the spray
	float spray = smoothstep(46.0, 20.0, distance(world.xz, vec2(38.0, -38.0))) * smoothstep(0.7, 1.6, world.y) * smoothstep(-14.0, -21.0, world.z);
	sand = mix(sand, mix(vec3(0.17, 0.125, 0.085), vec3(0.34, 0.27, 0.19), g.b) * (0.6 + 0.6 * g_big.a), spray * 0.92);

	vec3 grass = mix(vec3(0.105, 0.185, 0.030), vec3(0.34, 0.33, 0.07), smoothstep(0.35, 0.75, g_big.a + 0.25 * (g.b - 0.5)));
	grass *= 0.62 + 0.75 * g.b;
	vec3 earth = vec3(0.42, 0.25, 0.14) * (0.65 + 0.6 * g.b);

	float slope = n.y + (r.a - 0.5) * 0.34;
	float is_flat = smoothstep(0.62, 0.78, slope);
	float is_sand = is_flat * (1.0 - smoothstep(6.5, 9.5, world.y + (g.b - 0.5) * 3.0));
	float is_grass = is_flat * smoothstep(7.5, 10.5, world.y + (g.b - 0.5) * 3.0) * smoothstep(0.16, 0.34, baked.r);
	float path = smoothstep(0.25, 0.75, baked.b + (g.b - 0.5) * 0.5) * is_flat * (1.0 - is_sand);
	// the reef: black rock planed off by the waves, furred with weed where it stays wet
	float on_reef = 1.0 - smoothstep(0.86, 1.04, length((world.xz - vec2(-20.0, 71.0)) / vec2(27.0, 10.5)) + 0.22 * (g_big.b - 0.5));
	on_reef *= smoothstep(4.0, 2.5, world.y);
	if (on_reef > 0.0) {
		vec4 fr = texture(rock_tex, world.xz * 0.37);
		vec3 slab = mix(vec3(0.075, 0.072, 0.078), vec3(0.27, 0.235, 0.21), fr.b * smoothstep(-0.1, 0.9, world.y)) * (0.35 + 1.3 * fr.a);
		slab = mix(slab, mix(vec3(0.07, 0.12, 0.02), vec3(0.24, 0.26, 0.04), g.a), smoothstep(0.50, 0.68, g_big.a + 0.7 * (fr.a - 0.5)) * smoothstep(0.85, 0.35, world.y) * 0.85);
		slab = mix(slab, vec3(0.62, 0.60, 0.55), step(0.80, texture(ground_tex, world.xz * 0.93).b) * smoothstep(0.35, 0.6, world.y) * 0.7);  // barnacles
		rock = mix(rock, slab, on_reef);
		is_sand *= 1.0 - on_reef;
		is_grass *= 1.0 - on_reef;
		path *= 1.0 - on_reef;
	}
	vec3 c = mix(rock, sand, is_sand);
	c = mix(c, grass, is_grass);
	c = mix(c, earth, max(path, is_flat * (1.0 - is_sand) * (1.0 - is_grass) * 0.7 * (1.0 - on_reef)));
	// moss and ferns where the waterfall keeps the rock damp
	c = mix(c, vec3(0.07, 0.15, 0.03) * (0.5 + r.b), damp * smoothstep(0.35, 0.65, far_r.b + 0.2 * r.b) * (1.0 - is_sand) * 0.75);

	// the forest floor: a deep bed of fallen leaves, moss where nobody treads
	float litter = is_flat * smoothstep(0.18, 0.55, forest + (g.b - 0.5) * 0.5) * (1.0 - shore_wet);
	vec4 fine = texture(ground_tex, world.xz * 0.47);
	vec3 fallen = mix(vec3(0.27, 0.17, 0.095), vec3(0.58, 0.42, 0.24), smoothstep(0.4, 0.7, fine.b)) * (0.55 + 0.9 * fine.a);
	vec3 moss = mix(vec3(0.13, 0.21, 0.05), vec3(0.28, 0.37, 0.10), fine.b);
	// each area lays its own floor: red needles in the tall forest, green moss by the falls
	float tall = smoothstep(58.0, 72.0, world.x) * smoothstep(-24.0, -34.0, world.z) * smoothstep(42.0, 46.0, world.y);
	float falls = smoothstep(-14.0, -20.0, world.z) * smoothstep(16.0, 12.0, world.y);
	fallen = mix(fallen, fallen * vec3(1.25, 0.70, 0.50), tall);
	moss = mix(moss, vec3(0.06, 0.20, 0.07) * (0.5 + fine.b), falls);
	fallen = mix(fallen, moss, falls * 0.8);
	vec3 bed_of = mix(fallen, moss, smoothstep(0.42, 0.62, g_big.b + 0.35 * (g.a - 0.5)) * (1.0 - smoothstep(0.2, 0.7, baked.b)));
	c = mix(c, bed_of, litter);
	c = mix(c, vec3(0.10, 0.19, 0.03) * (0.5 + r.b), forest * smoothstep(0.42, 0.60, far_r.b + 0.3 * n.y) * (1.0 - is_flat) * 0.8);

	// beside running water the forest floor ends: moss first, then black mud, then the gravel the river has rolled round
	vec3 stones = vec3(0.0);
	float by_river = smoothstep(0.02, 0.10, damp) * smoothstep(0.45, 0.65, n.y) * max(smoothstep(50.0, 54.0, world.y), smoothstep(-14.0, -19.0, world.z) * smoothstep(12.0, 9.0, world.y));
	if (by_river > 0.0) {
		float ragged = damp + 0.34 * (g.b - 0.5) + 0.22 * (fine.a - 0.5);
		vec4 peb = texture(pebble_tex, world.xz * 0.58);
		vec3 mud = vec3(0.115, 0.080, 0.052) * (0.6 + 0.8 * g.b);
		vec3 lush = mix(vec3(0.07, 0.17, 0.03), vec3(0.17, 0.30, 0.05), fine.b) * (0.6 + 0.7 * g.b);
		vec3 rolled = mix(mix(vec3(0.30, 0.31, 0.33), vec3(0.56, 0.50, 0.43), fract(peb.a * 3.7)), vec3(0.46, 0.27, 0.19), step(0.82, peb.a)) * (0.55 + 0.75 * peb.a);
		rolled = mix(vec3(0.05, 0.042, 0.035), rolled, smoothstep(0.12, 0.45, peb.b));
		vec3 bank = mix(lush, mud, smoothstep(0.30, 0.46, ragged));
		float gravel = smoothstep(0.50, 0.66, ragged);
		bank = mix(bank, rolled, gravel);
		c = mix(c, bank, by_river * smoothstep(0.08, 0.24, ragged));
		stones = vec3(peb.r - 0.5, 0.0, peb.g - 0.5) * gravel * by_river * 1.6;
	}

	// fine relief
	vec3 bump = vec3(0.0);
	bump += vec3(0.0, -(rx.g - 0.5), rx.r - 0.5) * w.x + vec3(rz.r - 0.5, -(rz.g - 0.5), 0.0) * w.z + vec3(ry.r - 0.5, 0.0, ry.g - 0.5) * w.y;
	vec3 coarse = vec3(far_r.r - 0.5, -(far_r.g - 0.5), far_r.r - 0.5) * (1.0 - w.y);
	vec3 ripple = vec3(g.r - 0.5, 0.0, g.g - 0.5);
	float fade = 1.0 / (1.0 + dist * 0.012);
	vec3 nn = normalize(n + (bump * 1.7 * fade + coarse * 1.1) * (1.0 - is_sand * 0.95) * (1.0 - is_grass * 0.6) + ripple * is_sand * 0.95 * fade * (1.0 - wet * 0.8) + stones * fade);

	float lit = sunlit(world, n);
	float facing = max(dot(nn, sun_dir), 0.0);
	float wrap = smoothstep(-0.05, 0.25, dot(n, sun_dir));
	vec3 light = SUN_LIGHT * facing * wrap * lit;
	float open = baked.r * mix(0.72, 1.0, r.b);
	light += SKY_LIGHT * open * (0.72 + 0.4 * nn.y);
	light += WARM_LIGHT * baked.g * (0.9 - 0.25 * nn.y);
	light += vec3(0.085, 0.080, 0.090);
	light += LEAF_LIGHT * forest * (0.75 + 0.45 * nn.y);
	if (fire.w > 0.0) {
		vec3 to = fire.xyz - world;
		light += vec3(3.0, 1.15, 0.28) * fire.w * (0.45 + 0.55 * max(dot(nn, normalize(to)), 0.0)) / (1.0 + dot(to, to) * 0.035);
	}
	vec3 col = c * light;

	vec3 v = normalize(world - eye);
	if (wet > 0.01) {
		vec3 rf = reflect(v, normalize(mix(n, vec3(0.0, 1.0, 0.0), 0.6 * is_sand) + bump * 0.25));
		float fres = 0.03 + 0.75 * pow(1.0 - max(dot(-v, n), 0.0), 4.0);
		col += sky_colour(rf) * fres * wet * max(open * 1.3, 0.1) + SUN_LIGHT * lit * pow(max(dot(rf, sun_dir), 0.0), 90.0) * 1.6 * wet;
	}
	col *= 1.0 - 0.80 * smoothstep(0.55, 0.8, n.y) * smoothstep(3.4, 1.2, distance(world, vec3(46.6, 11.0, -3.6)) + 1.6 * (g.b - 0.5));  // scorched earth round the struck tree
	// grains of quartz that wink as you move
	col += SUN_LIGHT * lit * is_sand * (1.0 - litter) * step(0.965, g.b) * pow(max(dot(reflect(v, nn), sun_dir), 0.0), 6.0) * 0.6;
	// grass glows when the sun is behind it
	col += grass * (1.0 - litter) * SUN_LIGHT * is_grass * lit * pow(max(dot(v, sun_dir), 0.0), 3.0) * 0.55;

	if (world.y < 0.4) {
		float a = texture(water_tex, world.xz * 0.21 + TIME * vec2(0.021, 0.013)).b;
		float b = texture(water_tex, world.xz * 0.17 - TIME * vec2(0.017, 0.019)).b;
		col += c * SUN_LIGHT * min(a, b) * 0.9 * smoothstep(0.4, -0.5, world.y) * (0.05 + 0.95 * lit);
	}
	ALBEDO = finish(air(col, world, eye, FRAGCOORD.xy));
}
