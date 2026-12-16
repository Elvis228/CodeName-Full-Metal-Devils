// Street/pavement ground: world XZ mapping, puddle mask, wet roughness response and rain ripples.
// Dry: rough asphalt/concrete. Wet: darker, glossier; puddles near-mirror but only where the mask says so.
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

global uniform float wetness;
global uniform float rain_amount;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D orm_tex : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D puddle_tex : hint_default_black, filter_linear_mipmap, repeat_enable;
uniform vec4 tint : source_color = vec4(1.0);
uniform float tile_m = 4.0;
uniform float puddle_tile_m = 9.0;
uniform float puddle_amount = 1.0;
uniform float street_gutter = 0.0;
uniform float normal_strength = 1.0;
uniform float ripple_scale = 7.5;

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

// Expanding ring ripples from jittered cell centres; returns xz slope.
vec2 ripples(vec2 p, float t) {
	const float ring_half_width = 3.14 / 14.0;
	vec2 acc = vec2(0.0);
	vec2 cell = floor(p);
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 c = cell + vec2(float(i), float(j));
			float h = hash12(c);
			vec2 centre = c + vec2(hash12(c + 7.1), hash12(c + 3.7));
			float phase = fract(t * (0.9 + h * 0.5) + h);
			vec2 d = p - centre;
			float ring = phase * 1.1;
			float inner = max(ring - ring_half_width, 0.0);
			float outer = ring + ring_half_width;
			float distance_squared = dot(d, d);
			// The smooth envelope is zero outside the annulus.
			if (distance_squared <= inner * inner || distance_squared >= outer * outer) {
				continue;
			}
			float r = sqrt(distance_squared);
			float x = (r - ring) * 14.0;
			float env = (1.0 - phase) * (1.0 - phase) * (1.0 - smoothstep(0.0, 1.0, abs(x) / 3.14));
			acc += d / max(r, 1e-3) * cos(x) * env * step(1e-3, r);
		}
	}
	return acc;
}

void fragment() {
	vec2 uv = vec2(wpos.x, -wpos.z) / tile_m;
	vec3 a = texture(albedo_tex, uv).rgb * tint.rgb;
	vec3 orm = texture(orm_tex, uv).rgb;
	vec3 tn = texture(normal_tex, uv).rgb * 2.0 - 1.0;
	float mask = texture(puddle_tex, vec2(wpos.x, -wpos.z) / puddle_tile_m).r;
	float gutter = smoothstep(3.05, 3.95, abs(wpos.z)) * street_gutter;
	float pm = mask * puddle_amount * mix(0.63, 1.18, gutter) + gutter * 0.075;
	float wet = clamp(wetness, 0.0, 1.0);
	float puddle = smoothstep(0.15, 0.55, pm) * wet;
	float damp = wet * (0.75 + 0.25 * smoothstep(0.0, 0.3, pm));
	a *= mix(1.0, 0.55, damp);
	a = mix(a, a * 0.55 + vec3(0.004, 0.005, 0.006), puddle);
	float rough = orm.g;
	rough = mix(rough, rough * 0.62, damp);
	rough = mix(rough, 0.065, puddle);
	vec3 nw = normalize(vec3(tn.x * normal_strength, 1.0, tn.y * normal_strength));
	nw = normalize(mix(nw, vec3(0.0, 1.0, 0.0), clamp(puddle * 0.92 + damp * 0.18, 0.0, 1.0)));
	// Fine circular waves are only resolvable in near-camera standing water.
	float ripple = rain_amount * smoothstep(0.08, 0.38, puddle) * (1.0 - smoothstep(9.0, 22.0, length(VERTEX)));
	if (ripple > 0.001) {
		vec2 r = ripples(wpos.xz * ripple_scale, TIME * 1.3) * 0.12 * ripple;
		nw = normalize(nw + vec3(r.x, 0.0, r.y));
	}
	ALBEDO = a;
	ROUGHNESS = clamp(rough, 0.02, 1.0);
	METALLIC = 0.0;
	SPECULAR = 0.5;
	AO = orm.r;
	AO_LIGHT_AFFECT = 0.2;
	NORMAL = normalize((VIEW_MATRIX * vec4(nw, 0.0)).xyz);
}
