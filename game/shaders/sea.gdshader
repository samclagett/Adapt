shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix;
#include "look.gdshaderinc"

uniform sampler2D water_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D seabed : filter_linear, repeat_disable;
uniform vec4 box;
uniform bool mirror = true;
varying vec3 world;
varying vec3 swell_n;

vec4 bed_at(vec2 p) {
	vec2 u = (p - box.xy) / box.zw;
	vec2 e = max(abs(u - 0.5) - 0.47, 0.0) * 30.0;
	return mix(textureLod(seabed, clamp(u, 0.001, 0.999), 0.0), vec4(0.05, 1.0, 1.0, 0.0), clamp(max(e.x, e.y), 0.0, 1.0));
}

float bed_height(float v) {
	float s = v * 2.0 - 1.0;
	return sign(s) * s * s * 14.0;
}

void wave(vec2 p, vec2 dir, float len, float amp, float speed, inout vec3 off, inout vec2 grad) {
	float k = TAU / len;
	float f = k * dot(dir, p) - speed * TIME;
	off.y += amp * sin(f);
	off.xz += dir * amp * 0.75 * cos(f);
	grad += dir * k * amp * cos(f);
}

void vertex() {
	vec3 p = VERTEX + vec3(CAMERA_POSITION_WORLD.x, 0.0, CAMERA_POSITION_WORLD.z);
	vec4 b = bed_at(p.xz);
	float open = b.b * mix(0.22, 1.0, smoothstep(0.0, 0.8, b.g));
	float away = distance(p, CAMERA_POSITION_WORLD);
	open *= 1.0 - smoothstep(500.0, 1400.0, away) * 0.8;
	vec3 off = vec3(0.0);
	vec2 grad = vec2(0.0);
	wave(p.xz, vec2(0.92, -0.39), 46.0, 0.42, 1.15, off, grad);
	wave(p.xz, vec2(0.99, 0.12), 27.0, 0.24, 1.5, off, grad);
	wave(p.xz, vec2(0.74, -0.67), 15.0, 0.13, 2.0, off, grad);
	wave(p.xz, vec2(0.60, 0.80), 9.0, 0.06, 2.6, off, grad);
	p += off * open;
	// the wash running up and down the sand
	p.y += (1.0 - smoothstep(0.0, 0.5, b.g)) * b.b * (0.16 * sin(TIME * 0.72 + p.z * 0.045) + 0.05);
	world = p;
	swell_n = vec3(-grad.x * open, 1.0, -grad.y * open);
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(p, 1.0);
}

// What the water mirrors: march a coarse height map until the ray meets land.
vec3 mirrored(vec3 p, vec3 r) {
	vec3 sky = sky_colour(r);
	if (!mirror) return sky;
	float t = 3.0;
	for (int i = 0; i < 12; i++) {
		vec3 q = p + r * t;
		vec2 u = (q.xz - box.xy) / box.zw;
		if (u.x < 0.0 || u.y < 0.0 || u.x > 1.0 || u.y > 1.0) break;
		float h = textureLod(seabed, u, 0.0).a * 150.0;
		if (h > q.y + 0.5 && h > 2.0) {
			float facing = smoothstep(-0.2, 0.8, -dot(normalize(r.xz), normalize(sun_dir.xz)));
			vec3 lit = vec3(1.25, 0.66, 0.34) * facing * sunlit_one(q + vec3(-3.0, 1.5, 2.0));
			return mix(sky, vec3(0.13, 0.12, 0.13) + lit, 0.88);
		}
		t *= 1.42;
	}
	return sky;
}

void fragment() {
	vec3 eye = CAMERA_POSITION_WORLD;
	vec3 v = world - eye;
	float dist = length(v);
	v /= dist;
	vec4 b = bed_at(world.xz);
	float depth = max(world.y - bed_height(b.r), 0.0);
	float shore = b.g * 40.0;

	vec2 p = world.xz;
	vec2 a1 = texture(water_tex, p * 0.115 + TIME * vec2(0.021, -0.012)).rg - 0.5;
	vec2 a2 = texture(water_tex, p * 0.047 + TIME * vec2(0.010, 0.007)).rg - 0.5;
	vec2 a3 = texture(water_tex, p * 0.009 + TIME * vec2(0.002, -0.001)).rg - 0.5;
	float calm = mix(0.25, 1.0, b.b);
	vec2 chop = (a1 * 0.55 + a2 * 0.62 + a3 * 0.45) * calm;
	vec3 n = normalize(normalize(swell_n) + vec3(chop.x, 0.0, chop.y) * mix(1.0, 0.55, smoothstep(60.0, 1500.0, dist)));

	float lit = mix(sunlit(world + vec3(0.0, 0.4, 0.0), vec3(0.0)), 1.0, 0.0);
	float cosv = max(dot(-v, n), 0.02);
	float fres = 0.022 + 0.978 * pow(1.0 - cosv, 5.0);
	fres = min(fres, 0.82);
	vec3 r = reflect(v, n);
	r.y = abs(r.y) + 0.01;
	r = normalize(r);
	vec3 mir = mirrored(world, r);
	// the path of the sun over the sea
	float s = max(dot(r, sun_dir), 0.0);
	vec3 glit = SUN_LIGHT * lit * (pow(s, 420.0) * 14.0 + pow(s, 60.0) * 0.55);

	float path_len = depth * (1.0 + 0.6 / max(cosv, 0.25));
	vec3 through = exp(-path_len * vec3(0.42, 0.085, 0.075));
	vec3 deep = vec3(0.004, 0.055, 0.105);
	vec3 shallow = vec3(0.02, 0.40, 0.40);
	vec3 body = mix(shallow, deep, 1.0 - exp(-depth * 0.17)) * (0.45 + 0.85 * lit);
	// light glowing through the backs of the waves
	float back = max(dot(v, normalize(vec3(sun_dir.x, 0.0, sun_dir.z))), 0.0);
	body += vec3(0.02, 0.34, 0.27) * lit * back * back * clamp(world.y * 0.9 + 0.35 + chop.x, 0.0, 1.0) * b.b;

	float t_mean = dot(through, vec3(0.2, 0.45, 0.35));
	float alpha = max(1.0 - (1.0 - fres) * t_mean, smoothstep(6.0, 10.5, depth));
	vec3 c = (mir * fres + (1.0 - fres) * body * (1.0 - through)) / max(alpha, 0.02) + glit;

	// foam: lines rolling in, lace left behind, and a collar round every rock
	float lace = texture(water_tex, p * 0.13 + a2 * 0.10).b;
	float lace2 = texture(water_tex, p * 0.31 - a2 * 0.13 + 0.3).b;
	float uneven = texture(water_tex, p * 0.012 + TIME * 0.004).a;
	float roll = fract(shore * 0.075 + TIME * 0.115 + uneven * 0.9);
	float line = smoothstep(0.80, 0.97, roll) * (1.0 - smoothstep(0.97, 1.0, roll)) + 0.35 * smoothstep(0.25, 0.8, roll);
	float near = 1.0 - smoothstep(1.0, 17.0, shore);
	float foam = line * near * (0.35 + lace * 0.8 + lace2 * 0.4);
	foam += (1.0 - smoothstep(0.0, 1.5 + uneven, depth)) * (0.25 + lace2 * 0.9) * 0.8;
	foam += (1.0 - smoothstep(0.4, 3.4, shore)) * smoothstep(0.8, 2.2, depth) * (lace + lace2) * 0.75;
	foam += smoothstep(0.62, 0.86, uneven) * smoothstep(0.42, 0.9, world.y) * lace * 0.7 * smoothstep(4.0, 30.0, shore);
	foam = clamp(foam * b.b, 0.0, 1.0);
	vec3 white = vec3(0.92) * (SUN_LIGHT * 0.30 * lit + SKY_LIGHT * 0.75);
	c = mix(c, white, foam * 0.92);
	alpha = max(alpha, foam * 0.92);
	alpha *= smoothstep(0.0, 0.10, depth);

	ALBEDO = finish(air(c, world, eye, FRAGCOORD.xy));
	ALPHA = clamp(alpha, 0.0, 1.0);
}
