// The light every surface shares: one low golden sun, a deep sky, and air you can see.
uniform vec3 sun_dir = vec3(-0.8, 0.3, 0.52);
uniform vec3 sun_across;
uniform vec3 sun_rise;
uniform vec3 sun_lo;
uniform vec3 sun_span = vec3(1.0);
uniform vec2 sun_size = vec2(2048.0, 1280.0);
uniform sampler2D sunmap : filter_nearest, repeat_disable;
global uniform float exposure;
uniform int shafts = 8;
global uniform float haze; // damp air under the trees shows the beams

const vec3 SUN_LIGHT = vec3(3.35, 2.32, 1.50);
const vec3 SKY_LIGHT = vec3(0.52, 0.68, 1.02);
const vec3 WARM_LIGHT = vec3(1.10, 0.66, 0.42);
const vec3 LEAF_LIGHT = vec3(0.96, 0.92, 0.58); // sun that has come down through many leaves

float sun_depth(ivec2 p) {
	vec2 e = texelFetch(sunmap, clamp(p, ivec2(0), ivec2(sun_size) - 1), 0).rg;
	return (e.r * 65280.0 + e.g * 255.0) / 65535.0;
}

vec3 sun_place(vec3 p) {
	return (vec3(dot(p, sun_across), dot(p, sun_rise), dot(p, sun_dir)) - sun_lo) / sun_span;
}

// Is the sun visible from here? Cheap version, one look.
float sunlit_one(vec3 p) {
	vec3 q = sun_place(p);
	if (q.x < 0.0 || q.y < 0.0 || q.x > 1.0 || q.y > 1.0) return 1.0;
	return step(sun_depth(ivec2(q.xy * sun_size)), q.z + 0.0015);
}

float sunlit(vec3 p, vec3 n) {
	vec3 q = sun_place(p + n * 0.45);
	if (q.x < 0.0 || q.y < 0.0 || q.x > 1.0 || q.y > 1.0) return 1.0;
	vec2 t = q.xy * sun_size - 0.5;
	ivec2 i = ivec2(floor(t));
	vec2 f = smoothstep(0.0, 1.0, fract(t));
	float z = q.z + 0.0012;
	vec4 s = vec4(step(sun_depth(i), z), step(sun_depth(i + ivec2(1, 0)), z), step(sun_depth(i + ivec2(0, 1)), z), step(sun_depth(i + ivec2(1, 1)), z));
	return mix(mix(s.x, s.y, f.x), mix(s.z, s.w, f.x), f.y);
}

vec3 sky_colour(vec3 d) {
	float up = max(d.y, 0.0);
	float mu = max(dot(d, sun_dir), 0.0);
	float side = 0.5 + 0.5 * dot(normalize(d.xz + 1e-4), normalize(sun_dir.xz));
	vec3 high = vec3(0.085, 0.225, 0.52);
	vec3 low = mix(vec3(0.50, 0.55, 0.74), vec3(1.55, 0.88, 0.46), side * side);
	vec3 c = mix(low, high, 1.0 - exp(-up * 3.4));
	c += vec3(0.25, 0.10, 0.17) * exp(-abs(up - 0.13) * 9.0) * (1.0 - side);
	c += vec3(1.5, 0.75, 0.30) * pow(mu, 7.0) * 0.36 + vec3(2.4, 1.5, 0.75) * pow(mu, 60.0) * 0.6;
	return c;
}

float grain(vec2 p) {
	return fract(52.9829189 * fract(dot(p, vec2(0.06711056, 0.00583715))));
}

// Air between you and what you see, with sunbeams where the sun gets through.
vec3 air(vec3 c, vec3 p, vec3 eye, vec2 frag) {
	vec3 v = p - eye;
	float dist = length(v);
	vec3 d = v / max(dist, 0.001);
	float mean_y = max(0.0, 0.5 * (p.y + eye.y));
	float thick = 1.0 - exp(-dist * 0.00021 * exp(-mean_y / 1100.0) - pow(dist * 0.00004, 2.0));
	vec3 h = normalize(vec3(d.x, max(d.y * 0.4, 0.015), d.z));
	c = mix(c, sky_colour(h) * vec3(0.80, 0.90, 1.06), thick);
	if (shafts > 0) {
		float reach = min(dist, 260.0);
		float stride = reach / float(shafts);
		float s = 0.0;
		float t = stride * grain(frag);
		for (int i = 0; i < shafts; i++) {
			s += sunlit_one(eye + d * t);
			t += stride;
		}
		s /= float(shafts);
		float mu = max(dot(d, sun_dir), 0.0);
		float glow = 0.05 + 0.30 * pow(mu, 4.0) + 0.5 * pow(mu, 24.0);
		c += vec3(1.5, 0.95, 0.52) * glow * s * haze * (1.0 - exp(-reach * 0.0052));
		c *= mix(1.0, 0.93, 1.0 - exp(-reach * 0.004));
	}
	return c;
}

// Film-like finish: bright things roll off softly and colour stays rich.
vec3 finish(vec3 c) {
	c = max(c * exposure * 0.72, 0.0);
	float l = dot(c, vec3(0.25, 0.62, 0.13));
	c = max(mix(vec3(l), c, 1.02), 0.0);
	return clamp((c * (2.51 * c + 0.03)) / (c * (2.43 * c + 0.59) + 0.14), 0.0, 1.0);
}
