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
	float t = UV.y - TIME * 0.93;
	float s1 = texture(water_tex, vec2(UV.x * 0.55 + layer * 0.31, t * 0.32)).a;
	float s2 = texture(water_tex, vec2(UV.x * 1.7 + layer * 0.17, t * 0.62)).b;
	float s3 = texture(water_tex, vec2(UV.x * 3.1, t * 0.95 + layer)).a;
	float edge = 1.0 - abs(UV.x * 2.0 - 1.0);
	float body = s1 * 0.75 + s2 * 0.35 + s3 * 0.45;
	float a = smoothstep(0.38 + UV.y * 0.055, 1.02, body + edge * 0.55 - 0.12);
	a *= smoothstep(0.0, 0.3, edge) * smoothstep(0.0, 0.12, UV.y);
	float lit = sunlit(world, sun_dir * 2.0);
	vec3 v = normalize(world - eye);
	vec3 c = SUN_LIGHT * lit * (0.30 + 0.25 * s3 + 0.5 * pow(max(dot(v, sun_dir), 0.0), 3.0)) + SKY_LIGHT * (0.45 + 0.35 * s2);
	ALBEDO = finish(air(c, world, eye, FRAGCOORD.xy));
	ALPHA = clamp(a, 0.0, 1.0) * 0.9;
}
