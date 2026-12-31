shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix;
#include "look.gdshaderinc"
// Spray rising off the plunge pool. INSTANCE: place, size and phase in COLOR.
uniform sampler2D water_tex : filter_linear_mipmap, repeat_enable;
varying vec3 world;
varying vec4 life;
varying vec2 card;

void vertex() {
	float t = fract(TIME * (0.07 + 0.05 * COLOR.r) + COLOR.g);
	vec3 o = MODEL_MATRIX[3].xyz;
	o += vec3(-3.0 - 9.0 * COLOR.b, 3.0 + 24.0 * COLOR.r, (COLOR.b - 0.5) * 11.0) * t + vec3(1.6, 0.0, -0.8) * t * t * 5.0;
	float size = mix(3.0, 13.0, t) * (0.7 + 0.6 * COLOR.b);
	vec3 right = vec3(VIEW_MATRIX[0][0], VIEW_MATRIX[1][0], VIEW_MATRIX[2][0]);
	vec3 up = vec3(VIEW_MATRIX[0][1], VIEW_MATRIX[1][1], VIEW_MATRIX[2][1]);
	world = o + (right * VERTEX.x + up * VERTEX.y) * size;
	card = VERTEX.xy * 2.0;
	life = vec4(t, COLOR.rgb);
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(world, 1.0);
}

void fragment() {
	vec2 q = card;
	float n = texture(water_tex, card * 0.2 + life.yz + TIME * 0.02).a;
	float a = max(0.0, 1.0 - length(q)) * smoothstep(0.2, 0.85, n + 0.25) * smoothstep(0.0, 0.12, life.x) * (1.0 - life.x);
	vec3 eye = CAMERA_POSITION_WORLD;
	float lit = sunlit(world, vec3(0.0));
	vec3 c = SUN_LIGHT * 0.30 * lit + SKY_LIGHT * 0.75;
	ALBEDO = finish(air(c, world, eye, FRAGCOORD.xy));
	float close = smoothstep(1.5, 9.0, distance(world, eye));
	ALPHA = clamp(a * 1.5, 0.0, 0.30) * close;
}
