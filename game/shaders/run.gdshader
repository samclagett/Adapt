shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix;
#include "look.gdshaderinc"
// Running water: river, stream and pool. UV.y counts metres downstream.
uniform sampler2D water_tex : filter_linear_mipmap, repeat_enable;
uniform float pace = 1.2;
uniform float still = 0.0;
uniform vec2 plunge = vec2(47.0, -38.0);
varying vec3 world;

void vertex() { world = VERTEX; }

void fragment() {
	vec3 eye = CAMERA_POSITION_WORLD;
	vec3 v = normalize(world - eye);
	vec2 q = mix(vec2(UV.x * 0.5, UV.y * 0.11 - TIME * pace * 0.11), world.xz * 0.12 + TIME * 0.02, still);
	vec4 a = texture(water_tex, q);
	vec4 b = texture(water_tex, q * 2.3 + vec2(0.3, -TIME * pace * 0.13));
	vec3 n = normalize(vec3(a.r + b.r - 1.0, 1.1, a.g + b.g - 1.0));
	float edge = mix(1.0 - abs(UV.x * 2.0 - 1.0), 1.0, still);
	float lit = sunlit(world, vec3(0.0, 1.0, 0.0));
	float fres = 0.03 + 0.85 * pow(1.0 - max(dot(-v, n), 0.0), 4.0);
	vec3 r = reflect(v, n);
	r.y = abs(r.y);
	vec3 c = mix(vec3(0.02, 0.20, 0.21) * (0.4 + lit), sky_colour(r) * 0.8, fres);
	c += SUN_LIGHT * lit * pow(max(dot(r, sun_dir), 0.0), 120.0) * 4.0;
	float churn = still * (1.0 - smoothstep(2.0, 11.0, distance(world.xz, plunge)));
	float foam = clamp(smoothstep(0.45, 1.0, b.b * 0.75 + a.b * 0.5) * (0.45 + 0.6 * (1.0 - edge)) + churn * (0.4 + b.b), 0.0, 1.0);
	c = mix(c, SUN_LIGHT * 0.28 * lit + SKY_LIGHT * 0.6, foam);
	ALBEDO = finish(air(c, world, eye, FRAGCOORD.xy));
	ALPHA = clamp(smoothstep(0.0, 0.35, edge) * max(0.62 + 0.3 * fres, foam), 0.0, 1.0);
}
