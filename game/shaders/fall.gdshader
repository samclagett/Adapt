shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix;
#include "look.gdshaderinc"
// Falling water. UV.x across, UV.y is seconds of falling, so streaks stretch as they speed up.
uniform sampler2D water_tex : filter_linear_mipmap, repeat_enable;
uniform float layer = 0.0;
varying vec3 world;

void vertex() {
	world = VERTEX + vec3(sin(TIME * 1.3 + UV.y * 2.0 + layer), 0.0, cos(TIME * 1.1 + UV.y * 1.7 + layer * 2.0)) * UV.y * 0.10;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(world, 1.0);
}

void fragment() {
	vec3 eye = CAMERA_POSITION_WORLD;
	float t = UV.y - TIME * 0.97;
	float across = UV.x + 0.03 * sin(UV.y * 3.0 + layer * 2.0 + TIME * 0.7);
	// ropes of water: broad surges, strands inside them, and fine tearing that grows as it falls
	float s1 = texture(water_tex, vec2(across * 0.45 + layer * 0.31, t * 0.23)).a;
	float s2 = texture(water_tex, vec2(across * 1.9 + layer * 0.17, t * 0.30 + 0.4)).b;
	float s3 = texture(water_tex, vec2(across * 4.3 + layer * 0.5, t * 0.62)).a;
	float edge = 1.0 - abs(UV.x * 2.0 - 1.0);
	float young = smoothstep(1.1, 0.1, UV.y);  // it leaves the lip as one clear sheet, then tears
	float rope = s1 * 0.5 + s2 * 0.42 + s3 * 0.38;
	float a = smoothstep(0.50 + UV.y * 0.03, 0.98, rope + 0.30 * smoothstep(0.0, 0.7, edge) - 0.06 * layer);
	a = max(a, young * 0.66 * step(layer, 0.5)) * smoothstep(0.0, 0.22, edge + 0.25 * (s2 - 0.5));
	float lit = 0.35 + 0.65 * sunlit_one(world);
	vec3 v = normalize(world - eye);
	float round_ = smoothstep(0.45, 0.95, rope);  // the strands stand out from each other
	vec3 c = SUN_LIGHT * lit * (0.05 + 0.26 * round_ + 0.45 * round_ * pow(max(dot(v, sun_dir), 0.0), 3.0)) + SKY_LIGHT * (0.16 + 0.52 * round_ * round_);
	vec3 glass = vec3(0.02, 0.13, 0.12) + SUN_LIGHT * 0.05 * lit + SKY_LIGHT * 0.30 * s2 * s2;
	c = mix(c, glass, young * (1.0 - 0.8 * smoothstep(0.55, 0.9, rope)));
	ALBEDO = finish(air(c, world, eye, FRAGCOORD.xy));
	ALPHA = clamp(a, 0.0, 1.0) * mix(0.95, 0.70, layer * 0.5);
}
