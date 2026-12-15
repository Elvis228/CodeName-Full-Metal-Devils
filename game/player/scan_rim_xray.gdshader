// Optic scan highlight seen through walls (firmware Mk II+): drawn without the depth test, dimmer, with a scanline.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, depth_test_disabled, cull_back, fog_disabled, shadows_disabled;

uniform vec4 tint : source_color = vec4(0.35, 1.0, 0.9, 1.0);
uniform float strength = 1.0;

void fragment() {
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 1.8);
	float lines = 0.6 + 0.4 * step(0.5, fract(FRAGCOORD.y * 0.25));
	ALBEDO = tint.rgb;
	ALPHA = clamp((0.05 + rim * 0.45) * lines * strength, 0.0, 1.0);
}
