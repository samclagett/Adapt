shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix;
#include "look.gdshaderinc"
// Running water, laid in its bed. UV is metres across and seconds downstream, so every ripple travels at the speed
// the slope gives it and stretches where the water hurries. CUSTOM0: depth, slope, roughness behind rocks, pace.
uniform sampler2D water_tex : filter_linear_mipmap, repeat_enable;
uniform vec2 plunge = vec2(41.0, -39.0);
varying vec3 world;
varying vec4 bed;

void vertex() {
	world = VERTEX;
	bed = CUSTOM0;
	world.y += (bed.b * 0.10 + bed.g * 0.05) * sin(UV.x * 3.1 + TIME * 5.0 - UV.y * 6.0) * smoothstep(0.0, 0.2, bed.r);
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(world, 1.0);
}

void fragment() {
	vec3 eye = CAMERA_POSITION_WORLD;
	vec3 v = normalize(world - eye);
	float calm = 1.0 - step(0.02, bed.a);
	float deep = bed.r * 1.5;
	float t = UV.y - TIME;
	vec4 a = texture(water_tex, mix(vec2(UV.x * 0.16, t * 0.13), world.xz * 0.11 + TIME * vec2(0.013, 0.008), calm));
	vec4 b = texture(water_tex, mix(vec2(UV.x * 0.41 + 0.3, t * 0.31), world.xz * 0.27 - TIME * vec2(0.011, 0.017), calm));
	vec4 f = texture(water_tex, mix(vec2(UV.x * 0.95, t * 0.55 + 0.2), world.xz * 0.55 + TIME * vec2(-0.03, 0.05), calm));
	vec2 slope = (a.rg + b.rg - 1.0) * (0.55 + 1.1 * max(bed.g, bed.b));
	// rings run out from where the fall lands
	vec2 out_ = world.xz - plunge;
	float far = length(out_);
	slope += calm * out_ / max(far, 0.1) * 0.55 * sin(far * 2.6 - TIME * 5.5) * exp(-far * 0.16);
	vec3 n = normalize(vec3(slope.x, 1.15, slope.y));
	float lit = sunlit(world, vec3(0.0, 1.0, 0.0));
	float fres = 0.02 + 0.85 * pow(1.0 - max(dot(-v, n), 0.0), 4.5);
	vec3 r = reflect(v, n);
	r.y = abs(r.y);
	// clear over its stones, green where it is deep
	float body = 1.0 - exp(-deep * 1.5 / max(abs(v.y), 0.25));
	vec3 c = mix(vec3(0.075, 0.16, 0.12), vec3(0.015, 0.13, 0.13), smoothstep(0.2, 1.4, deep)) * (0.55 + 0.5 * lit + 0.35 * bed.g);
	c = mix(c, sky_colour(r) * 0.75, fres);
	c += SUN_LIGHT * lit * pow(max(dot(r, sun_dir), 0.0), 140.0) * 3.5;
	// white only where water is broken: on steep drops, behind rocks, under the fall, and a thin lace at the banks
	float break_ = clamp(smoothstep(0.10, 0.75, bed.g) * 0.95 + bed.b * 0.95, 0.0, 1.15);
	float lace = smoothstep(0.16, 0.03, deep) * 0.45;
	float web = f.b * 0.55 + b.a * 0.45 + a.b * 0.25;
	float foam = smoothstep(1.02 - 0.72 * break_, 1.30 - 0.62 * break_, web + lace * 0.8);
	foam = clamp(foam + smoothstep(0.75, 1.15, bed.b * calm) * 0.6, 0.0, 1.0);
	c = mix(c, SUN_LIGHT * 0.26 * lit + SKY_LIGHT * (0.42 + 0.30 * f.a), foam) * mix(1.0, 0.55 + 0.75 * b.b * f.a + 0.25 * a.a, foam * smoothstep(0.3, 0.9, bed.g));
	ALBEDO = finish(air(c, world, eye, FRAGCOORD.xy));
	float shore = smoothstep(0.0, 0.05, deep) * smoothstep(0.02, 0.30, world.y);
	ALPHA = shore * clamp(max(max(body * 0.92, fres), foam * 0.95), 0.0, 1.0);
}
