shader_type spatial;
render_mode unshaded, cull_disabled;
#include "look.gdshaderinc"

uniform float open = 1.0;   // how much sky it can see
uniform float held = 0.0;   // held up close, it catches a little extra light
uniform float seed = 0.0;

varying vec3 world;
varying vec3 normal_w;
varying vec4 paint;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	normal_w = normalize(mat3(MODEL_MATRIX) * NORMAL);
	paint = vec4(pow(CUSTOM0.rgb, vec3(2.2)), CUSTOM0.a);
}

void fragment() {
	vec3 eye = CAMERA_POSITION_WORLD;
	vec3 v = normalize(world - eye);
	vec3 n = normalize(normal_w);
	float gloss = paint.a;
	float metal = smoothstep(0.96, 0.99, gloss);
	float lit = mix(sunlit(world, n * 0.2), 1.0, held * 0.6);
	vec3 key = normalize(-v * 0.55 + sun_across * 0.55 + vec3(0.0, 0.75, 0.0));
	vec3 light = SUN_LIGHT * lit * max(dot(n, sun_dir), 0.0) * (1.0 - 0.4 * held);
	light += SKY_LIGHT * open * (0.62 + 0.38 * n.y);
	light += WARM_LIGHT * (0.30 - 0.16 * n.y) * mix(0.5, 1.0, open);
	light += vec3(1.22, 1.0, 0.77) * held * max(dot(n, key), 0.0);
	vec3 c = paint.rgb * light * (1.0 - 0.75 * metal);
	vec3 rf = reflect(v, n);
	float fres = mix(0.04, 0.5, metal) + 0.55 * gloss * pow(1.0 - max(dot(-v, n), 0.0), 4.0);
	vec3 shine = sky_colour(normalize(vec3(rf.x, abs(rf.y) + 0.05, rf.z))) * fres * gloss * max(open, 0.25);
	float tight = mix(8.0, 260.0, gloss * gloss);
	shine += SUN_LIGHT * lit * pow(max(dot(rf, sun_dir), 0.0), tight) * gloss * gloss * 1.6;
	shine += vec3(1.6, 1.35, 1.05) * held * pow(max(dot(rf, key), 0.0), tight * 0.6) * gloss * 1.2;
	// close up, a plain bright room to mirror instead of the blue sky; metal needs dark and light to look like metal
	vec3 room = mix(vec3(0.05, 0.04, 0.04), vec3(1.25, 1.12, 0.95), smoothstep(-0.15, 0.75, dot(rf, key)));
	shine = mix(shine, room * fres * gloss + (shine - sky_colour(normalize(vec3(rf.x, abs(rf.y) + 0.05, rf.z))) * fres * gloss * max(open, 0.25)), held * 0.85);
	shine += metal * room * 0.55;
	c += shine * mix(vec3(1.0), paint.rgb * 2.1, metal);
	ALBEDO = finish(mix(air(c, world, eye, FRAGCOORD.xy), c, held));
}
