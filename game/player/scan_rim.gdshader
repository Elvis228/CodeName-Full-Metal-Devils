// Optic scan highlight on a point of interest in line of sight: a fresnel rim plus a faint fill.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_back, fog_disabled, shadows_disabled;

uniform vec4 tint : source_color = vec4(0.35, 1.0, 0.9, 1.0);
uniform float strength = 1.0;

void fragment() {
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.2);
	ALBEDO = tint.rgb;
	ALPHA = clamp((0.04 + rim * 0.6) * strength, 0.0, 1.0);
}
