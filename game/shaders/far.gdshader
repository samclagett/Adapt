shader_type spatial;
render_mode unshaded, cull_back;
#include "look.gdshaderinc"

uniform sampler2D rock_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D ground_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D strata_tex : filter_linear, repeat_enable;
uniform sampler2D farmap : filter_linear_mipmap, repeat_disable;
uniform vec3 far_box;
uniform float detail = 1.0; // 1 on distant mountains, 0 on the neighbouring cliffs

varying vec3 world;
varying vec3 normal_w;
varying vec4 baked;

void vertex() {
	world = VERTEX;
	normal_w = NORMAL;
	baked = CUSTOM0;
}

void fragment() {
	vec3 eye = CAMERA_POSITION_WORLD;
	vec4 m = texture(farmap, (world.xz - far_box.xy) / far_box.z);
	vec2 t = m.rg * 2.0 - 1.0;
	vec3 fine = vec3(t.x, sqrt(max(0.02, 1.0 - dot(t, t))), t.y);
	vec3 n = normalize(mix(normal_w, fine, detail));
	float side = 1.0 - smoothstep(0.55, 0.85, n.y);
	vec4 r1 = texture(rock_tex, vec2((world.x + world.z * 0.7) * 0.0062, -world.y * 0.0085));
	vec4 r2 = texture(rock_tex, vec2((world.x - world.z * 0.8) * 0.027, -world.y * 0.031));
	vec4 g = texture(ground_tex, world.xz * 0.0031);
	vec4 g2 = texture(ground_tex, world.xz * 0.021);
	vec3 nn = normalize(n + vec3(r1.r - 0.5, -(r1.g - 0.5), r1.g - 0.5) * 0.9 * side + vec3(r2.r - 0.5, -(r2.g - 0.5), r2.r - 0.5) * 0.7 * side);

	float bed = world.y + 12.0 * (g.a - 0.5) + 6.0 * (r1.a - 0.5);
	vec3 rock = texture(strata_tex, vec2(bed / 96.0, 0.5)).rgb;
	rock = pow(mix(rock, vec3(0.66, 0.50, 0.40), 0.42), vec3(1.75));
	rock = mix(rock, vec3(0.30, 0.25, 0.25), smoothstep(250.0, 900.0, world.y) * 0.85);
	rock *= mix(0.45, 1.2, r1.b) * mix(0.62, 1.2, r2.b);
	vec3 green = mix(vec3(0.085, 0.155, 0.03), vec3(0.27, 0.27, 0.07), smoothstep(0.3, 0.75, g.a)) * (0.55 + 0.8 * g2.b);
	green = mix(green, vec3(0.045, 0.085, 0.025), smoothstep(0.5, 0.62, g2.a) * 0.7);
	float grow = smoothstep(0.58, 0.74, n.y + (r1.a - 0.5) * 0.3) * (1.0 - smoothstep(560.0, 900.0, world.y + (g.b - 0.5) * 260.0)) * smoothstep(12.0, 45.0, world.y);
	vec3 c = mix(rock, green, grow);
	float snow = smoothstep(880.0, 1250.0, world.y + (r1.a - 0.5) * 420.0) * smoothstep(0.42, 0.62, n.y + (r2.b - 0.5) * 0.35);
	c = mix(c, vec3(0.90, 0.92, 0.97), snow);
	c = mix(c, vec3(0.06, 0.06, 0.05), (1.0 - smoothstep(1.0, 5.0, world.y)) * 0.8);

	float lit = mix(sunlit(world, normal_w) * smoothstep(0.1, 0.5, m.b + 0.25), m.b, detail);
	vec3 light = SUN_LIGHT * max(dot(nn, sun_dir), 0.0) * lit;
	light += SKY_LIGHT * (0.35 + 0.65 * m.a) * (0.75 + 0.35 * nn.y) + WARM_LIGHT * 0.10;
	vec3 col = c * light;
	// last light catching the snow
	col += vec3(0.55, 0.18, 0.13) * snow * lit * max(dot(n, sun_dir), 0.0);
	ALBEDO = finish(air(col, world, eye, FRAGCOORD.xy));
}
