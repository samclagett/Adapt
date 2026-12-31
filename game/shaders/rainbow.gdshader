shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_add;
#include "look.gdshaderinc"
// A true rainbow: it stands 42 degrees from the point opposite the sun, so it moves as you do.
uniform vec3 heart = vec3(31.0, 22.0, -30.0);
varying vec3 world;

void vertex() {
	vec3 right = vec3(VIEW_MATRIX[0][0], VIEW_MATRIX[1][0], VIEW_MATRIX[2][0]);
	world = heart + right * VERTEX.x * 130.0 + vec3(0.0, VERTEX.y * 110.0, 0.0);
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(world, 1.0);
}

vec3 band(float a) {
	float x = (a - 40.3) / 2.1;
	vec3 c = exp(-pow((vec3(x) - vec3(0.86, 0.50, 0.14)) / vec3(0.20, 0.20, 0.18), vec3(2.0)));
	return c;
}

void fragment() {
	vec3 eye = CAMERA_POSITION_WORLD;
	vec3 d = normalize(world - eye);
	float a = degrees(acos(clamp(dot(d, -sun_dir), -1.0, 1.0)));
	float mist = exp(-pow(distance(world.xz, heart.xz) / 46.0, 2.0)) * (1.0 - smoothstep(30.0, 74.0, world.y)) * smoothstep(0.0, 5.0, world.y) * smoothstep(24.0, 44.0, distance(eye, world));
	float lit = 0.0;
	for (int i = 0; i < 4; i++) lit += sunlit_one(world - d * float(i) * 5.0) * 0.25;
	// a little always shows, even where the arch's shadow falls
	lit = 0.4 + 0.6 * lit;
	vec3 c = band(a);
	ALBEDO = c * vec3(0.62, 0.46, 0.55) * mist * lit * 0.62 + vec3(0.03, 0.025, 0.02) * mist * lit * step(a, 40.5);
}
