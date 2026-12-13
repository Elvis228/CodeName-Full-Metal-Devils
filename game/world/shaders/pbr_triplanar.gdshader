// Shared world-space triplanar PBR for architecture and props. Consistent texel density by construction.
// Wetness (global) darkens porous albedo and lowers roughness, strongest on up-facing surfaces. Never metalness.
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

global uniform float wetness;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D orm_tex : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 tint : source_color = vec4(1.0);
uniform float tile_m = 2.0;
uniform float normal_strength = 1.0;
uniform float roughness_mul = 1.0;
uniform float roughness_add = 0.0;
uniform float metal_mul = 1.0;
uniform float ao_strength = 1.0;
uniform float wet_response = 1.0;
uniform float blend_sharpness = 6.0;
uniform vec3 uv_offset = vec3(0.0);

varying vec3 wpos;
varying vec3 wnrm;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz + uv_offset;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 n = normalize(wnrm);
	vec3 s = sign(n + vec3(1e-4));
	vec3 w = pow(abs(n), vec3(blend_sharpness));
	w /= (w.x + w.y + w.z);
	vec2 uvx = vec2(-wpos.z * s.x, -wpos.y) / tile_m;
	vec2 uvy = vec2(wpos.x * s.y, -wpos.z) / tile_m;
	vec2 uvz = vec2(wpos.x * s.z, -wpos.y) / tile_m;
	vec3 a = texture(albedo_tex, uvx).rgb * w.x + texture(albedo_tex, uvy).rgb * w.y + texture(albedo_tex, uvz).rgb * w.z;
	vec3 orm = texture(orm_tex, uvx).rgb * w.x + texture(orm_tex, uvy).rgb * w.y + texture(orm_tex, uvz).rgb * w.z;
	vec3 tx = texture(normal_tex, uvx).rgb * 2.0 - 1.0;
	vec3 ty = texture(normal_tex, uvy).rgb * 2.0 - 1.0;
	vec3 tz = texture(normal_tex, uvz).rgb * 2.0 - 1.0;
	// UDN-style: add world-space perturbations to the geometric normal (keeps curved surfaces smooth).
	vec3 dx = vec3(0.0, tx.y, -s.x * tx.x);
	vec3 dy = vec3(s.y * ty.x, 0.0, ty.y);
	vec3 dz = vec3(s.z * tz.x, tz.y, 0.0);
	vec3 nw = normalize(n + normal_strength * (dx * w.x + dy * w.y + dz * w.z));
	float rough = clamp(orm.g * roughness_mul + roughness_add, 0.02, 1.0);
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
