shader_type spatial;
render_mode unshaded, cull_disabled;
#include "look.gdshaderinc"
// Gulls riding the updraught. COLOR: orbit radius, phase, height, speed. Vertex x is along the wing.
varying vec3 world;
varying float wing;

void vertex() {
	vec3 c = MODEL_MATRIX[3].xyz;
	float w = mix(0.10, 0.24, COLOR.a) * (COLOR.g > 0.5 ? 1.0 : -1.0);
	float a = COLOR.g * 40.0 + TIME * w;
	float r = mix(14.0, 60.0, COLOR.r);
	vec3 o = c + vec3(cos(a) * r, COLOR.b * 34.0 + 5.0 * sin(TIME * 0.21 + COLOR.g * 30.0), sin(a) * r * 0.8);
	vec3 fwd = normalize(vec3(-sin(a), 0.12 * cos(TIME * 0.21 + COLOR.g * 30.0), cos(a) * 0.8)) * sign(w);
	vec3 up = normalize(vec3(-cos(a), 1.7, -sin(a)));
	vec3 side = normalize(cross(fwd, up));
	float glide = smoothstep(-0.1, 0.5, sin(TIME * 0.5 + COLOR.g * 50.0));
	float beat = sin(TIME * (8.0 + COLOR.r * 3.0) + COLOR.g * 90.0) * glide * 0.6 + 0.16;
	float s = VERTEX.x;
	vec3 q = side * s * (1.0 - 0.2 * abs(beat)) + up * (abs(s) * beat + VERTEX.y - s * s * 0.12) + fwd * VERTEX.z;
	world = o + q * 1.25;
	wing = abs(s);
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(world, 1.0);
}

void fragment() {
	vec3 eye = CAMERA_POSITION_WORLD;
	float lit = sunlit_one(world);
	vec3 c = mix(vec3(0.95), vec3(0.10), smoothstep(0.85, 0.98, wing));
	c *= SUN_LIGHT * lit * 0.42 + SKY_LIGHT * 0.7;
	ALBEDO = finish(air(c, world, eye, FRAGCOORD.xy));
}
