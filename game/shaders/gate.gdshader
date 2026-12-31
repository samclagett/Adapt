shader_type spatial;
render_mode unshaded, cull_disabled;
#include "look.gdshaderinc"
// What closes the ways up: a jam of dead thorn that burns, or living roots that can be cut.
// CUSTOM0: colour, depth, sway, and when the fire gets here (thorn) or which cut frees it (roots).
uniform sampler2D rock_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D ground_tex : filter_linear_mipmap, repeat_enable;
uniform bool vines = false;
uniform float sky = 0.5;
uniform float warm = 0.1;
uniform vec3 at;
uniform float burn = 0.0;          // 0 untouched, 1 burnt through
uniform vec3 fallen = vec3(0.0);   // how far each cut part has dropped
varying vec3 world;
varying vec3 normal_w;
varying vec4 data;
varying float heat;
varying float lost;

void vertex() {
	world = VERTEX;
	normal_w = NORMAL;
	data = CUSTOM0;
	heat = 0.0;
	lost = 0.0;
	if (vines) {
		int part = int(round(CUSTOM0.a * 4.0));
		if (part > 0) {
			float f = fallen[part - 1];
			float rest = at.y + 0.04 + 0.16 * fract(world.x * 7.3 + world.z * 3.1);
			world.y = mix(world.y, min(world.y, rest), f * f);
			world.xz += (fract(world.zx * 5.7) - 0.5) * 0.8 * f;
			lost = f;
		}
		world.xz += vec2(0.03, 0.02) * sin(TIME * 0.9 + world.x + world.y * 1.3) * (1.0 - lost);
	} else {
		float b = burn * 1.55 - CUSTOM0.a;
		heat = smoothstep(0.0, 0.10, b) * (1.0 - smoothstep(0.16, 0.42, b));
		lost = smoothstep(0.14, 0.46, b);
		float rest = at.y - 0.25 + (world.x - at.x) * 0.55 + 0.35 * fract(world.x * 5.1 + world.z * 2.7);
		world.y = mix(world.y, min(world.y, rest), lost * lost);
	}
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(world, 1.0);
}

vec3 pigment(float h) {
	if (h > 0.74) return vec3(0.60, 0.55, 0.48);
	if (h > 0.68) return vec3(0.42, 0.24, 0.16);
	if (h > 0.30) return mix(vec3(0.26, 0.40, 0.08), vec3(0.10, 0.24, 0.07), fract(h * 40.0));
	if (h > 0.10) return vec3(0.72, 0.52, 0.22);
	return vines ? vec3(0.30, 0.25, 0.16) : vec3(0.46, 0.35, 0.25);
}

void fragment() {
	float speck = texture(ground_tex, world.xz * 0.9 + world.y * 0.7).b;
	if (!vines && lost > 0.02 && speck + 0.25 * fract(world.x * 9.0) < lost * 0.72) discard;
	vec3 eye = CAMERA_POSITION_WORLD;
	vec3 v = normalize(world - eye);
	vec3 n = normalize(normal_w);
	n = dot(n, v) > 0.0 && data.r > 0.09 && data.r < 0.6 ? -n : n;
	float lit = sunlit(world, sun_dir * 0.8);
	vec3 grain = texture(rock_tex, vec2((world.x + world.z) * 0.5, world.y * 0.35)).rgb;
	vec3 skin = pigment(data.r) * (0.45 + 1.1 * grain.g);
	float leafy = data.r > 0.30 && data.r < 0.6 ? 1.0 : 0.0;
	if (vines && lost > 0.0) skin = mix(skin, skin * vec3(0.9, 0.75, 0.6), lost);
	// lightning has been here: one corner is already charcoal, for anyone who looks
	float struck = vines ? 0.0 : smoothstep(3.3, 1.9, distance(world, at + vec3(-1.9, 1.3, 3.6)) + 1.4 * (speck - 0.5));
	skin = mix(skin, vec3(0.018, 0.016, 0.016), max(max(smoothstep(0.0, 0.6, heat), lost), struck) * (vines ? 0.0 : 1.0));
	vec3 l = SUN_LIGHT * lit * max(dot(n, sun_dir) * 0.8 + 0.2, 0.0) * 0.85;
	l += SKY_LIGHT * max(sky, vines ? 0.42 : 0.62) * (0.75 + 0.35 * n.y) + WARM_LIGHT * warm + LEAF_LIGHT * (vines ? 0.16 : 0.08);
	vec3 c = skin * l * mix(0.55, 1.0, data.g);
	c += skin * leafy * SUN_LIGHT * lit * (0.15 + 0.7 * pow(max(dot(v, sun_dir), 0.0), 4.0));
	float flick = 0.7 + 0.3 * sin(TIME * 13.0 + world.x * 5.0 + world.y * 7.0 + world.z * 3.0);
	c += vec3(4.2, 1.15, 0.16) * heat * flick * smoothstep(0.25, 0.65, speck + 0.3 * heat);
	c += vec3(1.8, 0.32, 0.04) * lost * (1.0 - smoothstep(0.92, 1.0, burn)) * smoothstep(0.62, 0.8, speck) * flick * (vines ? 0.0 : 1.0);
	ALBEDO = finish(air(c, world, eye, FRAGCOORD.xy));
}
