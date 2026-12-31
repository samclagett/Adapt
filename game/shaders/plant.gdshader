shader_type spatial;
render_mode unshaded, cull_disabled;
#include "look.gdshaderinc"

uniform sampler2D rock_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D ground_tex : filter_linear_mipmap, repeat_enable;
varying vec3 world;
varying vec3 normal_w;
varying vec3 tint;
varying vec3 light;
varying float leaf;
varying float moss;
varying float shade;
varying float mossy;

vec3 pigment(float hue, float r) {
	if (hue > 0.64 && hue < 0.80) {  // stone, chalk, dead wood, flint, weed
		if (hue > 0.775) return vec3(0.105, 0.098, 0.100);
		if (hue > 0.745) return mix(vec3(0.62, 0.58, 0.52), vec3(0.78, 0.73, 0.65), r);
		if (hue > 0.715) return mix(vec3(0.72, 0.68, 0.58), vec3(0.88, 0.84, 0.74), r);
		if (hue > 0.68) return mix(vec3(0.26, 0.27, 0.29), vec3(0.46, 0.42, 0.37), r);
		return mix(vec3(0.16, 0.075, 0.03), vec3(0.27, 0.13, 0.05), r);
	}
	if (hue > 0.95) return mix(vec3(0.90, 0.13, 0.02), vec3(1.0, 0.34, 0.02), r);  // aloe fire
	if (hue > 0.87) return mix(vec3(0.86, 0.10, 0.34), vec3(0.95, 0.40, 0.62), r); // pink
	if (hue > 0.80) return mix(vec3(1.0, 0.62, 0.04), vec3(1.0, 0.86, 0.40), r);   // sun yellow
	if (hue > 0.48) return vec3(0.14, 0.27, 0.17);                                  // aloe leaf
	if (hue < 0.05) return vec3(0.20, 0.12, 0.075);                                 // bark
	if (hue < 0.099) {
		if (hue > 0.088) return mix(vec3(0.24, 0.30, 0.17), vec3(0.36, 0.40, 0.24), r);  // beards of lichen
		return vec3(0.36, 0.25, 0.17);                                                 // old bark, moss is added below
	}
	if (hue > 0.355) {  // forest greens: fresh fern to deep, blue-green canopy
		vec3 fresh = mix(vec3(0.30, 0.42, 0.075), vec3(0.15, 0.30, 0.085), r);
		vec3 deep = mix(vec3(0.075, 0.165, 0.055), vec3(0.175, 0.245, 0.055), r);
		return mix(fresh, deep, smoothstep(0.38, 0.44, hue));
	}
	vec3 g = mix(vec3(0.50, 0.40, 0.10), vec3(0.085, 0.20, 0.03), smoothstep(0.10, 0.36, hue + (r - 0.5) * 0.12));
	return g;
}

// Every area has its own cast, so you can tell where you are by colour alone.
vec3 cast_of(float area, bool wood) {
	if (area < 1.0 || area > 7.5) return vec3(1.0);
	if (area < 2.0) return wood ? vec3(1.15, 1.10, 1.05) : vec3(1.40, 1.16, 1.15);  // low wood: silver and olive
	if (area < 3.0) return wood ? vec3(0.62, 0.75, 0.70) : vec3(0.62, 1.05, 1.35);  // the falls: blue-green
	if (area < 4.0) return wood ? vec3(1.0) : vec3(1.15, 1.18, 0.60);               // lower valley: lime
	if (area < 5.0) return wood ? vec3(1.1, 0.95, 0.8) : vec3(1.45, 1.06, 0.65);    // upper valley: gold
	if (area < 6.0) return wood ? vec3(1.22, 0.72, 0.55) : vec3(0.86, 0.95, 0.90);  // tall forest: red columns
	if (area < 7.0) return vec3(1.08, 1.05, 0.9);
	return wood ? vec3(1.2, 1.15, 1.1) : vec3(1.15, 1.02, 1.20);                    // headland: grey-green
}

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	normal_w = normalize(mat3(MODEL_MATRIX) * NORMAL);
	float gust = sin(TIME * 1.1 - world.x * 0.09 + world.z * 0.05) * 0.5 + 0.5;
	float flutter = sin(TIME * 5.3 + world.x * 2.1 + world.z * 1.7);
	float bend = CUSTOM0.b * (0.10 + 0.20 * gust + 0.035 * flutter);
	world += vec3(0.86, -0.16, -0.45) * bend;
	leaf = CUSTOM0.g;
	tint = pigment(CUSTOM0.r, fract(COLOR.b));
	if (CUSTOM0.r < 0.48) tint *= cast_of(COLOR.b, CUSTOM0.r < 0.088);
	light = vec3(COLOR.r, COLOR.g, CUSTOM0.r < 0.088 || (CUSTOM0.r > 0.64 && CUSTOM0.r < 0.80) ? 0.0 : 1.0);
	mossy = floor(COLOR.b) == 5.0 ? 0.35 : floor(COLOR.b) == 1.0 ? 0.2 : 1.0;
	shade = COLOR.a;
	bool bone = CUSTOM0.r > 0.745 && CUSTOM0.r < 0.775;  // dead wood: weathered grain, no moss
	bool rock = CUSTOM0.r > 0.685 && CUSTOM0.r < 0.695;  // river boulders: moss on their dry backs
	moss = (CUSTOM0.r > 0.05 && CUSTOM0.r < 0.088) || bone || rock || (CUSTOM0.r > 0.775 && CUSTOM0.r < 0.80) ? 1.0 : 0.0;
	if (rock) mossy = 0.55;
	if (bone || CUSTOM0.r > 0.775) mossy = 0.0;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(world, 1.0);
}

void fragment() {
	vec3 eye = CAMERA_POSITION_WORLD;
	vec3 v = normalize(world - eye);
	vec3 n = normalize(normal_w);
	float lit = sunlit(world, sun_dir * 1.2);
	lit = mix(0.16 * light.z, 1.0, lit);  // leaves are thin: a little sun always comes through
	float face = dot(n, sun_dir);
	vec3 skin = tint;
	if (moss > 0.5) {  // furrowed bark, with moss on its shaded and upward sides
		vec2 at = vec2(atan(n.x, n.z) * 1.9, world.y * 0.22 + (world.x + world.z) * 0.15);
		vec3 grain = texture(rock_tex, at).rgb;
		float g = dot(grain, vec3(0.333));
		float soft = texture(ground_tex, world.xz * 0.21 + world.y * 0.33).r;
		float cover = smoothstep(0.42, 0.72, n.y * 0.5 + soft * 0.75 + 0.22 * n.x);
		skin = mix(tint * (0.15 + 2.6 * g * g + 0.4 * g), mix(vec3(0.12, 0.25, 0.03), vec3(0.28, 0.40, 0.08), soft) * (0.35 + 1.5 * g), cover * mossy);
	}
	vec3 l = SUN_LIGHT * lit * (max(face * 0.8 + 0.2, 0.0) * 0.85) * mix(0.35, 1.0, leaf);
	// light through the leaves
	vec3 through = SUN_LIGHT * lit * light.z * (0.16 + 0.75 * pow(max(dot(v, sun_dir), 0.0), 4.0)) * leaf;
	vec3 c = skin * (l + SKY_LIGHT * light.r * (0.65 + 0.4 * n.y) * leaf + WARM_LIGHT * light.g * leaf);
	c += skin * LEAF_LIGHT * shade * (0.8 + 0.4 * n.y) * (0.35 + 0.65 * leaf);
	c += tint * vec3(1.15, 1.25, 0.6) * through;
	// waxy leaves catch the sky at a glancing angle, and the sun full on
	float graze = 1.0 - abs(dot(v, n));
	c += SKY_LIGHT * light.r * light.z * leaf * (0.025 + 0.16 * graze * graze * graze);
	c += SUN_LIGHT * lit * light.z * 0.10 * pow(max(dot(reflect(v, n), sun_dir), 0.0), 12.0);
	ALBEDO = finish(air(c, world, eye, FRAGCOORD.xy));
}
