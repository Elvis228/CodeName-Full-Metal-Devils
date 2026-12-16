// Shared world-space triplanar PBR for architecture and props. Consistent texel density by construction.
// Wetness (global) darkens porous albedo and lowers roughness, strongest on up-facing surfaces. Never metalness.
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

global uniform float wetness;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D orm_tex : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grime_tex : hint_default_black, filter_linear_mipmap, repeat_enable;
uniform vec4 tint : source_color = vec4(1.0);
uniform float tile_m = 2.0;
uniform float normal_strength = 1.0;
uniform float roughness_mul = 1.0;
uniform float roughness_add = 0.0;
uniform float metal_mul = 1.0;
uniform float ao_strength = 1.0;
uniform float wet_response = 1.0;
uniform float blend_sharpness = 6.0;
uniform float weathering = 0.0;
uniform vec3 uv_offset = vec3(0.0);

varying vec3 wpos;
varying vec3 wnrm;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz + uv_offset;
	wnrm = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

// Transform the normal perturbation from a projection plane into world space.
mat3 sample_plane(vec2 uv, vec2 dx, vec2 dy, vec3 u, vec3 v) {
	vec2 perturbation = textureGrad(normal_tex, uv, dx, dy).rg * 2.0 - 1.0;
	return mat3(textureGrad(albedo_tex, uv, dx, dy).rgb,
		textureGrad(orm_tex, uv, dx, dy).rgb, u * perturbation.x + v * perturbation.y);
}

void fragment() {
	vec3 n = normalize(wnrm);
	vec3 s = sign(n + vec3(1e-4));
	vec3 w = pow(abs(n), vec3(blend_sharpness));
	w /= (w.x + w.y + w.z);
	vec3 p = wpos / tile_m;
	// Evaluate gradients before branching. Flat faces sample one axis; bevels still blend the planes.
	vec3 dx = dFdx(p);
	vec3 dy = dFdy(p);
	w *= step(vec3(0.002), w);
	w /= w.x + w.y + w.z;
	mat3 layers = mat3(0.0);
	if (w.x > 0.0) {
		vec2 flip = vec2(-s.x, -1.0);
		layers += w.x * sample_plane(p.zy * flip, dx.zy * flip, dy.zy * flip,
			vec3(0.0, 0.0, -s.x), vec3(0.0, 1.0, 0.0));
	}
	if (w.y > 0.0) {
		vec2 flip = vec2(s.y, -1.0);
		layers += w.y * sample_plane(p.xz * flip, dx.xz * flip, dy.xz * flip,
			vec3(s.y, 0.0, 0.0), vec3(0.0, 0.0, 1.0));
	}
	if (w.z > 0.0) {
		vec2 flip = vec2(s.z, -1.0);
		layers += w.z * sample_plane(p.xy * flip, dx.xy * flip, dy.xy * flip,
			vec3(s.z, 0.0, 0.0), vec3(0.0, 1.0, 0.0));
	}
	vec3 a = layers[0];
	vec3 orm = layers[1];
	vec3 nw = normalize(n + normal_strength * layers[2]);
	float rough = clamp(orm.g * roughness_mul + roughness_add, 0.02, 1.0);
	if (weathering > 0.0) {
		// Sample slower runoff variation along the dominant wall plane.
		vec2 runoff_uv = vec2(mix(wpos.x, wpos.z, w.x) * 0.30, wpos.y * 0.16);
		float stain = smoothstep(0.27, 0.68, texture(grime_tex, runoff_uv).r);
		float splashback = (1.0 - smoothstep(0.14, 0.85, wpos.y)) * 0.23;
		float deposit = weathering * (stain * 0.25 + splashback) * (1.0 - abs(n.y));
		a *= 1.0 - deposit;
		rough += deposit * 0.22;
	}
	float wet = clamp(wetness * wet_response * mix(0.3, 1.0, smoothstep(0.25, 0.9, n.y)), 0.0, 1.0);
	a *= mix(1.0, 0.64, wet);
	rough = mix(rough, min(rough, 0.22), wet * 0.8);
	nw = normalize(mix(nw, n, wet * 0.35));
	ALBEDO = a * tint.rgb;
	ROUGHNESS = rough;
	METALLIC = clamp(orm.b * metal_mul, 0.0, 1.0);
	AO = mix(1.0, orm.r, ao_strength);
	AO_LIGHT_AFFECT = 0.3;
	NORMAL = normalize((VIEW_MATRIX * vec4(nw, 0.0)).xyz);
}
