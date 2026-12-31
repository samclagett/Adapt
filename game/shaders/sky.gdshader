shader_type spatial;
render_mode unshaded, cull_disabled;
#include "look.gdshaderinc"

uniform sampler2D clouds : filter_linear, repeat_enable;
varying vec3 ray;

void vertex() {
	ray = VERTEX;
}

void fragment() {
	vec3 d = normalize(ray);
	vec3 c = sky_colour(d);
	float mu = dot(d, sun_dir);
	c += vec3(30.0, 21.0, 12.0) * smoothstep(0.99982, 0.99990, mu);
	if (d.y > 0.0) {
		float around = atan(d.z, d.x) / TAU + TIME * 0.00012;
		float up = pow(asin(clamp(d.y, 0.0, 1.0)) * 2.0 / PI, 1.0 / 1.7);
		vec4 k = textureLod(clouds, vec2(around, 1.0 - clamp(up, 0.004, 0.996)), 0.0);
		vec3 lit = vec3(3.2, 2.05, 1.18) * k.r * 1.25 + vec3(0.36, 0.42, 0.66) * k.g;
		lit = mix(sky_colour(normalize(vec3(d.x, 0.03, d.z))), lit, smoothstep(0.0, 0.16, d.y) * 0.85 + 0.1);
		c = mix(c, lit, k.a * smoothstep(0.004, 0.05, d.y));
	}
	vec3 eye = CAMERA_POSITION_WORLD;
	if (shafts > 0) c = air(c, eye + d * 262.0, eye, FRAGCOORD.xy);
	ALBEDO = finish(c);
}
