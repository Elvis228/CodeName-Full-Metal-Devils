class_name LightingRig
extends Node3D
## Lighting/atmosphere presets: "blue_hour" (wet, rain, practicals on — the art-direction target),
## "daylight" (dry, overcast-bright sun; practicals off) and "domain" (Deep Sea). Rain is a camera-following
## GPU particle volume plus global shader uniforms `wetness` and `rain_amount` read by the materials.

var env_node: WorldEnvironment
var env: Environment
var sun: DirectionalLight3D
var rain: GPUParticles3D
var preset: String = ""
var rain_on: bool = true
var street_lamps: Array[Light3D] = []
var window_lights: Array[Light3D] = []
var _sky_mat: ProceduralSkyMaterial
var _wet_target: float = 1.0
var _rain_target: float = 1.0
var _wet: float = 1.0
var _rain: float = 1.0

const CAFE_INTERIOR_LAYER := 1 << 1  # Static surfaces enclosed by the cafe shell.

const PRESETS := {
	"blue_hour": {
		"sky_top": Color(0.05, 0.1, 0.24), "sky_horizon": Color(0.46, 0.44, 0.55), "ground_bottom": Color(0.03, 0.035, 0.05),
		"ground_horizon": Color(0.3, 0.28, 0.33), "sky_energy": 1.2,
		"sun_color": Color(0.55, 0.65, 0.95), "sun_energy": 0.45, "sun_rot": Vector3(-18, -128, 0),
		"ambient": Color(0.34, 0.4, 0.56), "ambient_energy": 0.9, "exposure": 1.75,
		"fog_density": 0.014, "fog_albedo": Color(0.55, 0.62, 0.78), "fog_emission": Color(0.045, 0.055, 0.085),
		"fog_aniso": 0.45, "depth_fog": Color(0.22, 0.25, 0.35), "depth_fog_density": 0.0085,
		"glow": 0.85, "lamps": 1.0, "windows": 1.0,
	},
	"daylight": {
		"sky_top": Color(0.32, 0.5, 0.78), "sky_horizon": Color(0.72, 0.76, 0.8), "ground_bottom": Color(0.12, 0.12, 0.12),
		"ground_horizon": Color(0.55, 0.56, 0.56), "sky_energy": 1.0,
		"sun_color": Color(1.0, 0.94, 0.84), "sun_energy": 3.2, "sun_rot": Vector3(-52, -38, 0),
		"ambient": Color(0.62, 0.68, 0.78), "ambient_energy": 0.7, "exposure": 0.92,
		"fog_density": 0.0028, "fog_albedo": Color(0.85, 0.87, 0.9), "fog_emission": Color(0, 0, 0),
		"fog_aniso": 0.6, "depth_fog": Color(0.62, 0.68, 0.76), "depth_fog_density": 0.0022,
		"glow": 0.25, "lamps": 0.0, "windows": 0.25,
	},
	"domain": {
		"sky_top": Color(0.0, 0.02, 0.05), "sky_horizon": Color(0.02, 0.12, 0.16), "ground_bottom": Color(0.0, 0.01, 0.02),
		"ground_horizon": Color(0.02, 0.1, 0.13), "sky_energy": 1.0,
		"sun_color": Color(0.6, 0.95, 1.0), "sun_energy": 0.38, "sun_rot": Vector3(-52, 28, 0),
		"ambient": Color(0.25, 0.55, 0.62), "ambient_energy": 0.36, "exposure": 1.25,
		"fog_density": 0.018, "fog_albedo": Color(0.3, 0.75, 0.8), "fog_emission": Color(0.0, 0.03, 0.045),
		"fog_aniso": 0.35, "depth_fog": Color(0.008, 0.05, 0.07), "depth_fog_density": 0.028,
		"glow": 1.2, "lamps": 0.0, "windows": 0.0,
	},
}


func _ready() -> void:
	env_node = WorldEnvironment.new()
	env = Environment.new()
	var sky := Sky.new()
	_sky_mat = ProceduralSkyMaterial.new()
	_sky_mat.sun_angle_max = 20.0
	_sky_mat.sky_curve = 0.12
	_sky_mat.ground_curve = 0.05
	sky.sky_material = _sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_256
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_white = 12.0
	env.ssr_enabled = true
	env.ssr_max_steps = 48
	env.ssr_fade_in = 0.2
	env.ssr_fade_out = 2.5
	env.ssr_depth_tolerance = 0.25
	env.ssao_enabled = true
	env.ssao_radius = 1.2
	env.ssao_intensity = 1.6
	env.ssao_power = 1.4
	env.ssil_enabled = true
	env.ssil_radius = 4.0
	env.ssil_intensity = 0.8
	env.glow_enabled = true
	env.glow_normalized = true
	env.glow_bloom = 0.04
	env.glow_hdr_threshold = 1.1
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	env.set_glow_level(0, 0.0)
	env.set_glow_level(1, 0.6)
	env.set_glow_level(2, 1.0)
	env.set_glow_level(3, 0.8)
	env.set_glow_level(4, 0.5)
	env.volumetric_fog_enabled = true
	env.volumetric_fog_length = 110.0
	env.volumetric_fog_detail_spread = 2.0
	env.volumetric_fog_ambient_inject = 0.35
	env.volumetric_fog_temporal_reprojection_enabled = true
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env.fog_sky_affect = 0.35
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.06
	env.adjustment_saturation = 1.05
	apply_quality()
	Settings.changed.connect(apply_quality)
	env_node.environment = env
	add_child(env_node)
	sun = DirectionalLight3D.new()
	sun.name = "Sun"
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_max_distance = 120.0
	sun.shadow_blur = 1.5
	sun.light_angular_distance = 0.6
	add_child(sun)
	_make_rain()


func _make_rain() -> void:
	rain = GPUParticles3D.new()
	rain.name = "Rain"
	rain.amount = 9000
	rain.lifetime = 1.1
	rain.preprocess = 1.1
	rain.fixed_fps = 60
	rain.visibility_aabb = AABB(Vector3(-18, -14, -18), Vector3(36, 30, 36))
	rain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(16, 1, 16)
	pm.direction = Vector3(0.12, -1, 0.05)
	pm.spread = 2.0
	pm.initial_velocity_min = 13.0
	pm.initial_velocity_max = 16.0
	pm.gravity = Vector3(0, -4, 0)
	# Drops die on contact with a camera-following heightfield, so awnings, roofs and
	# interiors (cafe, annex) stay dry while rain outside a window still reads.
	pm.collision_mode = ParticleProcessMaterial.COLLISION_HIDE_ON_CONTACT
	rain.collision_base_size = 0.02
	rain.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(0.007, 0.36)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(0.75, 0.82, 0.95, 0.13)
	# Fade streaks that pass right in front of the lens (they read as solid white bars otherwise).
	m.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	m.distance_fade_min_distance = 1.2
	m.distance_fade_max_distance = 5.0
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.billboard_keep_scale = true
	m.disable_receive_shadows = true
	m.vertex_color_use_as_albedo = false
	m.proximity_fade_enabled = false
	# Stretch along velocity: Y-billboard keeps streaks upright.
	m.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	q.material = m
	rain.draw_pass_1 = q
	rain.position = Vector3(0, 12, 0)
	add_child(rain)
	var hf := GPUParticlesCollisionHeightField3D.new()
	hf.name = "RainOcclusion"
	hf.size = Vector3(36, 40, 36)
	hf.resolution = GPUParticlesCollisionHeightField3D.RESOLUTION_512
	hf.update_mode = GPUParticlesCollisionHeightField3D.UPDATE_MODE_WHEN_MOVED
	hf.follow_camera_enabled = true
	add_child(hf)


## Quality profile. "quality" (default): everything on. "performance": SSR and SSIL off (the costliest
## screen-space passes); fog, haze, glow and SSAO stay, because they carry the look (brief: cut scope before
## key visual characteristics). Diagnostics: --env-off=ssr,ssao,ssil,glow,vfog forces individual effects off.
func apply_quality() -> void:
	var off := str(Settings.arg("env-off", "")).split(",", false)
	var prof := str(Settings.arg("profile", Settings.quality))
	if prof == "performance":
		off.append_array(PackedStringArray(["ssr", "ssil"]))
	env.ssr_enabled = not off.has("ssr")
	env.ssao_enabled = not off.has("ssao")
	env.ssil_enabled = not off.has("ssil")
	env.glow_enabled = not off.has("glow")
	env.volumetric_fog_enabled = not off.has("vfog")


## Camera cut (teleport, load, world swap): drop the volumetric-fog temporal history for two frames so the
## froxel grid does not smear the previous view into the new one (blocky screen-aligned patches otherwise).
func camera_cut() -> void:
	if not env.volumetric_fog_enabled or not env.volumetric_fog_temporal_reprojection_enabled:
		return
	env.volumetric_fog_temporal_reprojection_enabled = false
	await get_tree().process_frame
	await get_tree().process_frame
	env.volumetric_fog_temporal_reprojection_enabled = true


func _apply_light_filters(blue_hour: bool) -> void:
	var directional_quality := int(ProjectSettings.get_setting("rendering/lights_and_shadows/directional_shadow/soft_shadow_filter_quality"))
	var ssil := "rendering/environment/ssil/"
	var blur_passes := int(ProjectSettings.get_setting(ssil + "blur_passes"))
	if blue_hour:
		# Preserve the dusk sun's filter radius and the indirect-light contribution.
		directional_quality = mini(directional_quality, RenderingServer.SHADOW_QUALITY_SOFT_LOW)
		blur_passes = mini(blur_passes, 2)
	RenderingServer.directional_soft_shadow_filter_set_quality(directional_quality as RenderingServer.ShadowQuality)
	RenderingServer.environment_set_ssil_quality(
		ProjectSettings.get_setting(ssil + "quality"), ProjectSettings.get_setting(ssil + "half_size"),
		ProjectSettings.get_setting(ssil + "adaptive_target"), blur_passes,
		ProjectSettings.get_setting(ssil + "fadeout_from"), ProjectSettings.get_setting(ssil + "fadeout_to"))


func apply_preset(name_: String, with_rain: bool = true, instant: bool = true) -> void:
	if not PRESETS.has(name_):
		push_warning("LightingRig: unknown preset %s" % name_)
		return
	preset = name_
	var p: Dictionary = PRESETS[name_]
	_sky_mat.sky_top_color = p.sky_top
	_sky_mat.sky_horizon_color = p.sky_horizon
	_sky_mat.ground_bottom_color = p.ground_bottom
	_sky_mat.ground_horizon_color = p.ground_horizon
	_sky_mat.sky_energy_multiplier = p.sky_energy
	_sky_mat.ground_energy_multiplier = p.sky_energy
	sun.light_color = p.sun_color
	sun.light_energy = p.sun_energy
	sun.rotation_degrees = p.sun_rot
	sun.light_volumetric_fog_energy = 1.0 if name_ == "daylight" else 0.6
	# At blue hour the practicals provide the soft local shadows. Keep the sun's 12 m
	# near split, use one far cascade, and filter both without a contact-hardening search.
	var blue_hour := name_ == "blue_hour"
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS if blue_hour else DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_max_distance = 72.0 if blue_hour else 120.0
	sun.directional_shadow_split_1 = 12.0 / sun.directional_shadow_max_distance
	sun.light_angular_distance = 0.0 if blue_hour else 0.6
	# At blue hour the sun faces the cafe's closed rear and roof. Skip direct sun on
	# the static interior receivers while keeping them in every light's caster mask.
	sun.light_cull_mask = 0xFFFFFFFF ^ CAFE_INTERIOR_LAYER if blue_hour else 0xFFFFFFFF
	env.ssr_max_steps = 32 if blue_hour else 48
	_apply_light_filters(blue_hour)
	env.ambient_light_color = p.ambient
	env.ambient_light_energy = p.ambient_energy
	env.ambient_light_sky_contribution = 0.55
	env.tonemap_exposure = p.exposure
	env.volumetric_fog_density = p.fog_density
	env.volumetric_fog_albedo = p.fog_albedo
	env.volumetric_fog_emission = p.fog_emission
	env.volumetric_fog_anisotropy = p.fog_aniso
	env.fog_light_color = p.depth_fog
	env.fog_density = p.depth_fog_density
	env.glow_intensity = p.glow
	for l in street_lamps:
		if is_instance_valid(l):
			l.visible = float(p.lamps) > 0.0
	for l in window_lights:
		if is_instance_valid(l):
			l.light_energy = l.get_meta("base_energy", l.light_energy) * float(p.windows)
	rain_on = with_rain and name_ == "blue_hour"
	_wet_target = 1.0 if name_ == "blue_hour" else 0.0
	_rain_target = 1.0 if rain_on else 0.0
	if not with_rain and name_ == "blue_hour":
		_wet_target = 0.75  # recently rained
	if instant:
		_wet = _wet_target
		_rain = _rain_target
	_push_globals()
	MaterialLibrary.set_practicals(float(p.lamps), float(p.windows))
	RenderingServer.global_shader_parameter_set("practicals", float(p.windows))


func set_rain(on: bool) -> void:
	apply_preset(preset, on, false)


func _push_globals() -> void:
	RenderingServer.global_shader_parameter_set("wetness", _wet)
	RenderingServer.global_shader_parameter_set("rain_amount", _rain)
	rain.emitting = _rain > 0.05
	rain.visible = _rain > 0.05


func _process(dt: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam != null:
		rain.global_position = cam.global_position + Vector3(0, 11, 0)
	if absf(_wet - _wet_target) > 0.001 or absf(_rain - _rain_target) > 0.001:
		_wet = move_toward(_wet, _wet_target, dt * 0.25)
		_rain = move_toward(_rain, _rain_target, dt * 0.8)
		_push_globals()
