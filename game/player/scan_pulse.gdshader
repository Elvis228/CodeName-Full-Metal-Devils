// Optic scan pulse: a full-screen quad that reconstructs world position from the depth buffer and draws an
// expanding ring (and a short-lived grid wash) out from the scan origin. Forward+ (reverse-Z depth in [0, 1]).
shader_type spatial;
render_mode unshaded, cull_disabled, depth_test_disabled, depth_draw_never, blend_add, fog_disabled, shadows_disabled;

uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
uniform vec3 origin = vec3(0.0);
uniform float radius = 0.0;
uniform float width = 2.2;
uniform float max_range = 16.0;
uniform float ring_fade = 1.0;
uniform float grid_fade = 1.0;
uniform vec4 tint : source_color = vec4(0.3, 1.0, 0.88, 1.0);

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

void fragment() {
	float depth = texture(depth_tex, SCREEN_UV).r;
	vec3 ndc = vec3(SCREEN_UV * 2.0 - 1.0, depth);
	vec4 view = INV_PROJECTION_MATRIX * vec4(ndc, 1.0);
	view.xyz /= view.w;
	vec3 world = (INV_VIEW_MATRIX * vec4(view.xyz, 1.0)).xyz;
	float d = length(world - origin);
	float cam_d = length(view.xyz);
	float sky = step(depth, 0.000001);
	float in_range = 1.0 - smoothstep(max_range * 0.9, max_range, d);
	float behind = step(d, radius);
	float band = (1.0 - smoothstep(0.0, width, radius - d)) * behind;   // glow trailing the wavefront
	float edge = 1.0 - smoothstep(0.0, 0.16, abs(radius - d));          // the wavefront itself
	// One-pixel grid on surfaces, metre spacing. An axis that does not vary across the surface (a floor's height)
	// is skipped, so flat ground at a whole metre never floods with colour.
	vec3 w = world;
	vec3 fw = max(fwidth(w), vec3(1e-5));
	vec3 gl = abs(fract(w - 0.5) - 0.5) / fw;
	gl = mix(gl, vec3(1e4), step(fw, vec3(0.0015)));
	// Depth edges (thin bars, silhouettes) jump many centimetres per pixel: no grid there, or fences turn to stripes.
	gl = mix(gl, vec3(1e4), step(vec3(0.12), fw));
	float line = 1.0 - clamp(min(gl.x, min(gl.y, gl.z)), 0.0, 1.0);
	float near_fade = smoothstep(1.5, 5.0, cam_d);                       // keep the view right ahead clear
	float grid = line * behind * near_fade;
	float a = (band * 0.10 + edge * 0.5) * ring_fade + grid * 0.22 * grid_fade;
	ALBEDO = tint.rgb;
	ALPHA = clamp(a * in_range * (1.0 - sky), 0.0, 1.0);
}
