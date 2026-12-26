shader_type spatial;
render_mode unshaded, cull_disabled;
#include "look.gdshaderinc"

varying vec3 world;
varying vec3 normal_w;
varying vec3 tint;
varying vec3 light;
varying float leaf;

vec3 pigment(float hue, float r) {
	if (hue > 0.95) return mix(vec3(0.90, 0.13, 0.02), vec3(1.0, 0.34, 0.02), r);  // aloe fire
	if (hue > 0.87) return mix(vec3(0.86, 0.10, 0.34), vec3(0.95, 0.40, 0.62), r); // pink
	if (hue > 0.80) return mix(vec3(1.0, 0.62, 0.04), vec3(1.0, 0.86, 0.40), r);   // sun yellow
	if (hue > 0.48) return vec3(0.14, 0.27, 0.17);                                  // aloe leaf
	if (hue < 0.05) return vec3(0.20, 0.12, 0.075);                                 // bark
	vec3 g = mix(vec3(0.50, 0.40, 0.10), vec3(0.085, 0.20, 0.03), smoothstep(0.10, 0.36, hue + (r - 0.5) * 0.12));
	return g;
}

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	normal_w = normalize(mat3(MODEL_MATRIX) * NORMAL);
	float gust = sin(TIME * 1.1 - world.x * 0.09 + world.z * 0.05) * 0.5 + 0.5;
	float flutter = sin(TIME * 5.3 + world.x * 2.1 + world.z * 1.7);
	float bend = CUSTOM0.b * (0.10 + 0.20 * gust + 0.035 * flutter);
	world += vec3(0.86, -0.16, -0.45) * bend;
	leaf = CUSTOM0.g;
	tint = pigment(CUSTOM0.r, COLOR.b);
	light = vec3(COLOR.r, COLOR.g, CUSTOM0.r < 0.05 ? 0.0 : 1.0);
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(world, 1.0);
}

void fragment() {
	vec3 eye = CAMERA_POSITION_WORLD;
	vec3 v = normalize(world - eye);
	vec3 n = normalize(normal_w);
	float lit = sunlit(world, sun_dir * 1.2);
	float face = dot(n, sun_dir);
	vec3 l = SUN_LIGHT * lit * (max(face * 0.8 + 0.2, 0.0) * 0.85) * mix(0.35, 1.0, leaf);
	// light through the leaves
	vec3 through = SUN_LIGHT * lit * light.z * (0.16 + 0.75 * pow(max(dot(v, sun_dir), 0.0), 4.0)) * leaf;
	vec3 c = tint * (l + SKY_LIGHT * light.r * (0.65 + 0.4 * n.y) * leaf + WARM_LIGHT * light.g * leaf);
	c += tint * vec3(1.15, 1.25, 0.6) * through;
	ALBEDO = finish(air(c, world, eye, FRAGCOORD.xy));
}
