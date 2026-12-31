shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, blend_mix;
// The world steps back while you look at what you hold, and light breaks out behind a discovery.
uniform float dark = 0.0;
uniform float burst = 0.0;
uniform vec2 middle = vec2(0.0);

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	p.x *= VIEWPORT_SIZE.x / VIEWPORT_SIZE.y;
	float d = length(p - middle);
	float a = atan(p.y - middle.y, p.x - middle.x);
	float rays = 0.5 + 0.25 * sin(a * 9.0 + TIME * 0.21) + 0.25 * sin(a * 14.0 - TIME * 0.17 + 1.3);
	float glow = burst * (exp(-d * 2.6) * 1.1 + rays * exp(-d * 1.5) * 0.55);
	vec3 gold = vec3(1.0, 0.70, 0.34) * glow;
	float shade = dark * (0.62 + 0.26 * smoothstep(0.2, 1.6, d));
	ALBEDO = clamp(mix(vec3(0.018, 0.022, 0.040), gold, clamp(glow, 0.0, 1.0)), 0.0, 1.0);
	ALPHA = clamp(shade + glow * 0.55, 0.0, 0.97);
}
