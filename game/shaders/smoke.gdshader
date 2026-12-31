shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix;
#include "look.gdshaderinc"
// Smoke that leans inland with the wind, lit from below while the fire lives.
uniform sampler2D water_tex : filter_linear_mipmap, repeat_enable;
uniform float amount = 0.0;
uniform float glow = 0.0;
varying vec3 world;
varying vec2 card;
varying vec2 life;

void vertex() {
	float t = fract(TIME * (0.10 + 0.05 * COLOR.r) + COLOR.g);
	vec3 o = MODEL_MATRIX[3].xyz + vec3(9.0 * t * t, 15.0 * t, -2.5 * t * t);
	vec3 right = vec3(VIEW_MATRIX[0][0], VIEW_MATRIX[1][0], VIEW_MATRIX[2][0]);
	vec3 up = vec3(VIEW_MATRIX[0][1], VIEW_MATRIX[1][1], VIEW_MATRIX[2][1]);
	world = o + (right * VERTEX.x + up * VERTEX.y) * mix(2.0, 9.0, t) * (0.7 + 0.6 * COLOR.b);
	card = VERTEX.xy * 2.0;
	life = vec2(t, COLOR.r);
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(world, 1.0);
}

void fragment() {
	float n = texture(water_tex, card * 0.22 + life.y + vec2(0.0, TIME * 0.03)).a;
	float a = max(0.0, 1.0 - length(card)) * smoothstep(0.25, 0.8, n + 0.2) * smoothstep(0.0, 0.1, life.x) * (1.0 - life.x);
	vec3 c = SUN_LIGHT * 0.10 * sunlit(world, vec3(0.0)) + SKY_LIGHT * 0.20 + vec3(1.6, 0.5, 0.1) * glow * (1.0 - life.x) * (1.0 - life.x);
	ALBEDO = finish(c);
	ALPHA = clamp(a * 2.4, 0.0, 0.62) * amount;
}
