// Distant high-city towers: clean glass curtain walls with procedural lit windows. Cheap, no textures.
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_lambert, specular_schlick_ggx;

uniform vec4 glass_color : source_color = vec4(0.05, 0.07, 0.10, 1.0);
uniform vec4 window_color : source_color = vec4(1.0, 0.82, 0.6, 1.0);
uniform vec4 accent_color : source_color = vec4(0.45, 0.85, 0.95, 1.0);
uniform float lit_fraction = 0.28;
uniform float floor_h = 4.0;
uniform float bay_w = 3.0;
uniform float emission_energy = 1.4;
uniform float seed = 0.0;
uniform float accent_band = 0.0;
global uniform float practicals;

varying vec3 wpos;
varying vec3 onrm;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	onrm = NORMAL;
}

float h21(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7)) + seed * 17.0) * 43758.5453);
}

void fragment() {
	float horiz = abs(onrm.x) > 0.5 ? wpos.z : wpos.x;
	vec2 cell = vec2(floor(horiz / bay_w), floor(wpos.y / floor_h));
	vec2 f = vec2(fract(horiz / bay_w), fract(wpos.y / floor_h));
	float frame = step(0.08, f.x) * step(f.x, 0.92) * step(0.18, f.y) * step(f.y, 0.88);
	float lit = step(1.0 - lit_fraction, h21(cell)) * frame;
	float warmth = h21(cell + 13.0);
	vec3 wc = mix(window_color.rgb, vec3(0.75, 0.85, 1.0), step(0.7, warmth));
	float band = accent_band > 0.0 ? (1.0 - step(0.06, abs(fract(wpos.y / (floor_h * accent_band)) - 0.5))) : 0.0;
	ALBEDO = glass_color.rgb;
	ROUGHNESS = 0.12;
	METALLIC = 0.6;
	float night = clamp(practicals, 0.0, 1.0);
	EMISSION = (wc * lit * (0.6 + 0.4 * h21(cell + 5.0)) * mix(0.05, 1.0, night) + accent_color.rgb * band * mix(0.08, 0.35, night)) * emission_energy;
	if (abs(onrm.y) > 0.5) {
		// Deck soffits and roofs: dark structure with sparse downlights on an xz grid
		// (the facade window pattern smeared into stripes on horizontal faces).
		vec2 g = wpos.xz / 6.0;
		vec2 gf = fract(g) - 0.5;
		float dot_ = 1.0 - smoothstep(0.05, 0.11, length(gf));
		float on = step(0.55, h21(floor(g) + 31.0));
		ALBEDO = glass_color.rgb * 0.6;
		ROUGHNESS = 0.7;
		METALLIC = 0.2;
		EMISSION = window_color.rgb * dot_ * on * mix(0.0, 1.0, night) * emission_energy * 0.8;
	}
}
