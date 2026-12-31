shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_add;
// Tongues of fire: cards that rise, narrow and tear. COLOR: size, phase, speed, and when the fire gets here.
uniform sampler2D water_tex : filter_linear_mipmap, repeat_enable;
uniform float burn = 0.0;
uniform float small = 1.0; // a campfire is a wall of thorns made little
varying vec2 card;
varying float age;
varying float power;
varying float seed;

void vertex() {
	float b = burn * 1.55 - COLOR.a;
	power = smoothstep(0.0, 0.08, b) * (1.0 - smoothstep(0.30, 0.55, b));
	age = fract(TIME * (0.7 + 0.6 * COLOR.b) + COLOR.g);
	seed = COLOR.g;
	vec3 o = MODEL_MATRIX[3].xyz + vec3(0.9 * age * age, age * (1.6 + 2.2 * COLOR.r), -0.3 * age) * small;
	float size = mix(0.9, 1.5, sin(age * 3.14)) * (0.9 + 1.5 * COLOR.r) * power * small;
	vec3 right = vec3(VIEW_MATRIX[0][0], VIEW_MATRIX[1][0], VIEW_MATRIX[2][0]);
	card = VERTEX.xy * 2.0;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(o + (right * VERTEX.x + vec3(0.0, 1.5, 0.0) * VERTEX.y) * size, 1.0);
}

void fragment() {
	vec2 q = vec2(card.x * 0.35 + seed * 7.0, -card.y * 0.28 + TIME * (0.9 + 0.3 * seed)); // the fire climbs
	float n = texture(water_tex, q * vec2(1.0, -1.0) + vec2(0.0, -2.0 * TIME * 0.45)).a * 0.65 + texture(water_tex, q * 2.1).b * 0.5;
	float shape = 1.0 - length(vec2(card.x * (1.35 + 0.8 * card.y), card.y * 0.95 + 0.1));
	float f = smoothstep(0.05, 0.75, shape + (n - 0.55) * 0.95) * (1.0 - age * age);
	ALBEDO = (vec3(0.80, 0.20, 0.025) * f + vec3(0.55, 0.40, 0.13) * f * f * f) * power;
}
