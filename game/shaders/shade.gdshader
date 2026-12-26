shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, blend_mix, depth_draw_never;
// The soft dark patch under a thing that lies on the ground.
void fragment() {
	float d = length(UV - 0.5) * 2.0;
	ALBEDO = vec3(0.03, 0.022, 0.03);
	ALPHA = 0.55 * smoothstep(1.0, 0.15, d);
}
