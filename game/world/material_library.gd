class_name MaterialLibrary
extends RefCounted
## Shared material instances, created once and reused everywhere (one shader, many parameter sets).
## Kit GLBs carry generic slot names (M_wall, M_trim, ...). `apply()` maps slots -> library materials,
## with per-instance overrides so a single module serves several colour variants.

const TEX := "res://assets/runtime/textures/"
const TRI_SHADER := preload("res://world/shaders/pbr_triplanar.gdshader")
const GROUND_SHADER := preload("res://world/shaders/ground_wet.gdshader")

## Triplanar texture sets: name -> [texture set, tile metres, tint, extra params]
const TRI := {
	"concrete_slate": ["concrete_slate", 2.0, Color(1, 1, 1), {}],
	"concrete_rust": ["concrete_rust", 2.0, Color(1, 1, 1), {}],
	"concrete_teal": ["concrete_teal", 2.0, Color(1, 1, 1), {}],
	"concrete_ochre": ["concrete_ochre", 2.0, Color(1, 1, 1), {}],
	"concrete_dark": ["concrete_slate", 2.0, Color(0.45, 0.47, 0.5), {}],
	"concrete_raw": ["pavement", 2.0, Color(1.05, 1.05, 1.05), {}],
	"corrugated_grey": ["corrugated_grey", 2.0, Color(1, 1, 1), {"normal_strength": 0.6}],
	"corrugated_blue": ["corrugated_blue", 2.0, Color(1, 1, 1), {"normal_strength": 0.6}],
	"shutter": ["corrugated_grey", 1.0, Color(0.85, 0.85, 0.85), {"normal_strength": 0.2}],
	"metal_dark": ["metal_dark", 1.0, Color(1, 1, 1), {}],
	"metal_yellow": ["metal_yellow", 1.0, Color(1, 1, 1), {}],
	"metal_teal": ["metal_teal", 1.0, Color(1, 1, 1), {}],
	"rust_steel": ["rust_steel", 1.0, Color(1, 1, 1), {}],
	"brick_red": ["brick_red", 2.0, Color(1, 1, 1), {}],
	"brick_dark": ["brick_dark", 2.0, Color(1, 1, 1), {}],
	"cafe_dado": ["concrete_teal", 2.0, Color(0.61, 0.74, 0.71), {"wet_response": 0.0}],
	"wood_stained": ["wood_stained", 1.0, Color(1, 1, 1), {"wet_response": 0.0}],
	"wood_dark": ["wood_stained", 1.0, Color(0.55, 0.5, 0.48), {"wet_response": 0.0}],
	"crate_wood": ["wood_stained", 0.8, Color(1.6, 1.45, 1.2), {"roughness_add": 0.3}],
	"floor_tiles": ["floor_tiles", 2.0, Color(1, 1, 1), {"wet_response": 0.0}],
	"plaster_warm": ["plaster_warm", 2.0, Color(1, 1, 1), {"wet_response": 0.0}],
	"plaster_dim": ["plaster_warm", 2.0, Color(0.6, 0.58, 0.55), {"wet_response": 0.0}],
	"canvas_red": ["canvas_red", 2.0, Color(1, 1, 1), {}],
	"canvas_teal": ["canvas_teal", 2.0, Color(1, 1, 1), {}],
	"epoxy_floor": ["epoxy_floor", 2.0, Color(1, 1, 1), {"wet_response": 0.0}],
	"civic_stone": ["civic_stone", 2.0, Color(1, 1, 1), {"wet_response": 0.0}],
	"housing_grey": ["metal_dark", 1.0, Color(1.9, 1.95, 2.0), {"roughness_mul": 0.85}],
	"brick_civic": ["brick_red", 2.0, Color(1, 1, 1), {"wet_response": 0.0}],
	"stone_civic": ["civic_stone", 2.0, Color(1, 1, 1), {"wet_response": 0.0}],
}

## Plain StandardMaterial3D presets: name -> params
const STD := {
	"glass_dark": {"albedo": Color(0.03, 0.035, 0.04, 0.55), "rough": 0.06, "metal": 0.0, "transparent": true},
	"glass_clear": {"albedo": Color(0.1, 0.11, 0.1, 0.18), "rough": 0.04, "metal": 0.0, "transparent": true},
	"glass_jar": {"albedo": Color(0.55, 0.6, 0.5, 0.35), "rough": 0.08, "transparent": true},
	"window_dark": {"albedo": Color(0.05, 0.05, 0.06), "rough": 0.8},
	"window_lit": {"albedo": Color(0.6, 0.45, 0.3), "rough": 0.9, "emission": Color(1.0, 0.62, 0.32), "energy": 1.6},
	"window_lit_cool": {"albedo": Color(0.4, 0.45, 0.5), "rough": 0.9, "emission": Color(0.62, 0.75, 0.95), "energy": 1.2},
	"rubber": {"albedo": Color(0.035, 0.035, 0.035), "rough": 0.7},
	"plastic_white": {"albedo": Color(0.62, 0.62, 0.6), "rough": 0.45},
	"plastic_black": {"albedo": Color(0.05, 0.05, 0.055), "rough": 0.5},
	"plastic_red": {"albedo": Color(0.5, 0.06, 0.04), "rough": 0.4},
	"plastic_blue": {"albedo": Color(0.08, 0.2, 0.4), "rough": 0.45},
	"chrome": {"albedo": Color(0.8, 0.8, 0.8), "rough": 0.14, "metal": 1.0},
	"steel_brushed": {"albedo": Color(0.62, 0.62, 0.62), "rough": 0.32, "metal": 1.0},
	"bronze": {"albedo": Color(0.55, 0.38, 0.2), "rough": 0.35, "metal": 1.0},
	"enamel_red": {"albedo": Color(0.42, 0.05, 0.04), "rough": 0.25},
	"enamel_green": {"albedo": Color(0.08, 0.22, 0.16), "rough": 0.3},
	"ceramic": {"albedo": Color(0.85, 0.83, 0.78), "rough": 0.2},
	"tin_a": {"albedo": Color(0.6, 0.15, 0.1), "rough": 0.35, "metal": 0.6},
	"tin_b": {"albedo": Color(0.15, 0.3, 0.45), "rough": 0.35, "metal": 0.6},
	"upholstery": {"albedo": Color(0.12, 0.16, 0.22), "rough": 0.85},
	"upholstery_red": {"albedo": Color(0.28, 0.07, 0.06), "rough": 0.85},
	"pcb_green": {"albedo": Color(0.05, 0.22, 0.12), "rough": 0.45},
	"produce_red": {"albedo": Color(0.55, 0.1, 0.06), "rough": 0.4},
	"produce_green": {"albedo": Color(0.25, 0.42, 0.1), "rough": 0.45},
	"produce_orange": {"albedo": Color(0.75, 0.38, 0.06), "rough": 0.45},
	"gas_red": {"albedo": Color(0.45, 0.07, 0.05), "rough": 0.4, "metal": 0.3},
	"signplate": {"albedo": Color(0.7, 0.7, 0.66), "rough": 0.5},
	"bulb_warm": {"albedo": Color(1, 0.8, 0.6), "emission": Color(1.0, 0.7, 0.4), "energy": 8.0},
	"lamp_sodium": {"albedo": Color(1, 0.7, 0.4), "emission": Color(1.0, 0.58, 0.25), "energy": 10.0},
	"led_teal": {"albedo": Color(0.2, 0.8, 0.75), "emission": Color(0.25, 0.95, 0.85), "energy": 6.0},
	"led_amber": {"albedo": Color(1, 0.6, 0.1), "emission": Color(1.0, 0.55, 0.08), "energy": 6.0},
	"led_green": {"albedo": Color(0.2, 1, 0.3), "emission": Color(0.2, 1.0, 0.3), "energy": 5.0},
	"led_red": {"albedo": Color(1, 0.1, 0.05), "emission": Color(1.0, 0.08, 0.04), "energy": 5.0},
	"led_red_dim": {"albedo": Color(0.35, 0.04, 0.03), "emission": Color(1.0, 0.08, 0.04), "energy": 0.6},
	"led_off": {"albedo": Color(0.05, 0.05, 0.05), "rough": 0.3},
	"screen_glow": {"albedo": Color(0.05, 0.12, 0.13), "emission": Color(0.18, 0.55, 0.55), "energy": 1.5},
	"domain_glow": {"albedo": Color(0.2, 0.5, 0.55), "emission": Color(0.35, 0.85, 0.9), "energy": 2.5},
	"aug_graphite": {"albedo": Color(0.08, 0.085, 0.09), "rough": 0.32, "metal": 0.7},
	"skin_1": {"albedo": Color(0.24, 0.13, 0.08), "rough": 0.55, "sss": 0.25},
	"skin_2": {"albedo": Color(0.36, 0.2, 0.12), "rough": 0.55, "sss": 0.25},
	"skin_3": {"albedo": Color(0.16, 0.09, 0.06), "rough": 0.55, "sss": 0.25},
	"skin_4": {"albedo": Color(0.55, 0.36, 0.25), "rough": 0.55, "sss": 0.25},
	"eye": {"albedo": Color(0.02, 0.015, 0.01), "rough": 0.05},
	"hair_black": {"albedo": Color(0.02, 0.018, 0.016), "rough": 0.7},
	"hair_grey": {"albedo": Color(0.25, 0.24, 0.23), "rough": 0.7},
	"cloth_navy": {"albedo": Color(0.05, 0.07, 0.12), "rough": 0.9},
	"cloth_olive": {"albedo": Color(0.18, 0.18, 0.1), "rough": 0.9},
	"cloth_rust": {"albedo": Color(0.35, 0.12, 0.06), "rough": 0.9},
	"cloth_ochre": {"albedo": Color(0.45, 0.3, 0.1), "rough": 0.9},
	"cloth_grey": {"albedo": Color(0.22, 0.22, 0.22), "rough": 0.9},
	"cloth_black": {"albedo": Color(0.03, 0.03, 0.035), "rough": 0.85},
	"cloth_denim": {"albedo": Color(0.08, 0.11, 0.18), "rough": 0.9},
	"cloth_teal": {"albedo": Color(0.06, 0.2, 0.2), "rough": 0.9},
	"cloth_apron": {"albedo": Color(0.24, 0.05, 0.06), "rough": 0.85},
	"hivis": {"albedo": Color(0.75, 0.55, 0.05), "rough": 0.7},
	"guard_uniform": {"albedo": Color(0.06, 0.07, 0.08), "rough": 0.75},
	"shoes": {"albedo": Color(0.04, 0.035, 0.03), "rough": 0.5},
}

## Default slot mapping for kit GLBs (overridable per instance).
const SLOTS := {
	"M_wall": "concrete_slate", "M_trim": "concrete_dark", "M_inner": "plaster_dim", "M_shutter": "shutter",
	"M_metal": "metal_dark", "M_wood": "wood_stained", "M_frame": "metal_dark", "M_glass": "glass_dark",
	"M_curtain": "window_dark", "M_clad": "corrugated_grey", "M_clad2": "corrugated_blue", "M_cable": "rubber",
	"M_door": "metal_teal", "M_signplate": "signplate", "M_fabric": "canvas_red", "M_crate": "crate_wood",
	"M_produce_a": "produce_red", "M_produce_b": "produce_green", "M_lamp": "bulb_warm", "M_barrel": "metal_teal",
	"M_gas": "gas_red", "M_plastic": "plastic_white", "M_appliance": "plastic_white", "M_tank": "plastic_black",
	"M_concrete": "concrete_raw", "M_lamp_sodium": "lamp_sodium", "M_housing": "housing_grey", "M_bezel": "rubber",
	"M_rubber": "rubber", "M_led_teal": "led_teal", "M_led_amber": "led_amber", "M_led_green": "led_green",
	"M_led_red": "led_red", "M_conduit": "metal_dark", "M_card": "pcb_green", "M_handle": "plastic_red",
	"M_counter_front": "wood_dark", "M_chrome": "chrome", "M_steel": "steel_brushed", "M_appliance_red": "enamel_red",
	"M_ceramic": "ceramic", "M_jar_glass": "glass_jar", "M_tin_a": "tin_a", "M_tin_b": "tin_b",
	"M_fabric_dark": "upholstery", "M_panel": "wood_dark", "M_screen_glow": "screen_glow", "M_shade": "enamel_green",
	"M_grate": "metal_dark", "M_rail": "metal_yellow", "M_pipe": "metal_teal", "M_brick": "brick_civic",
	"M_stone": "stone_civic", "M_bronze": "bronze", "M_glow_panel": "domain_glow", "M_glow_knob": "domain_glow",
	"M_skin": "skin_1", "M_aug": "aug_graphite", "M_top": "cloth_navy", "M_bottom": "cloth_grey", "M_shoes": "shoes",
	"M_hair": "hair_black", "M_eye": "eye",
}

static var _cache: Dictionary = {}
static var _ground: Dictionary = {}


static func tex(name: String) -> Texture2D:
	var p := TEX + name
	if not ResourceLoader.exists(p):
		push_warning("MaterialLibrary: missing texture %s" % p)
		return null
	return load(p)


static func get_mat(name: String) -> Material:
	if _cache.has(name):
		return _cache[name]
	var m: Material
	if TRI.has(name):
		var d: Array = TRI[name]
		var sm := ShaderMaterial.new()
		sm.shader = TRI_SHADER
		sm.set_shader_parameter("albedo_tex", tex(d[0] + "_albedo.jpg"))
		sm.set_shader_parameter("normal_tex", tex(d[0] + "_normal.png"))
		sm.set_shader_parameter("orm_tex", tex(d[0] + "_orm.jpg"))
		sm.set_shader_parameter("tile_m", d[1])
		sm.set_shader_parameter("tint", d[2])
		if name in ["concrete_slate", "concrete_rust", "concrete_teal", "concrete_ochre"]:
			sm.set_shader_parameter("grime_tex", tex("grime_mask.png"))
			sm.set_shader_parameter("weathering", 0.85)
		for k: String in d[3]:
			sm.set_shader_parameter(k, d[3][k])
		m = sm
	elif STD.has(name):
		m = _std(STD[name])
	else:
		push_warning("MaterialLibrary: unknown material %s" % name)
		m = _std({"albedo": Color(1, 0, 1)})
	m.resource_name = name
	_cache[name] = m
	return m


static func _std(p: Dictionary) -> StandardMaterial3D:
	var s := StandardMaterial3D.new()
	s.albedo_color = p.get("albedo", Color.WHITE)
	s.roughness = p.get("rough", 0.6)
	s.metallic = p.get("metal", 0.0)
	if p.get("transparent", false):
		s.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		s.cull_mode = BaseMaterial3D.CULL_DISABLED
	if p.has("emission"):
		s.emission_enabled = true
		s.emission = p["emission"]
		s.emission_energy_multiplier = p.get("energy", 1.0)
	if p.get("sss", 0.0) > 0.0:
		s.subsurf_scatter_enabled = true
		s.subsurf_scatter_strength = p["sss"]
	return s


## Scale emissive "practicals" for lighting presets (daylight turns street lamps off, windows dim).
static func set_practicals(lamps: float, windows: float) -> void:
	for n: String in ["lamp_sodium", "bulb_warm"]:
		var m := get_mat(n) as StandardMaterial3D
		m.emission_energy_multiplier = float(STD[n].get("energy", 1.0)) * maxf(lamps, 0.04)
	for n: String in ["window_lit", "window_lit_cool"]:
		var m := get_mat(n) as StandardMaterial3D
		m.emission_energy_multiplier = float(STD[n].get("energy", 1.0)) * windows
	for key: String in _cache:
		if key.begins_with("sign:") and not key.ends_with(":0.00"):
			var s := _cache[key] as StandardMaterial3D
			if not s.has_meta("base_energy"):
				s.set_meta("base_energy", s.emission_energy_multiplier)
			s.emission_energy_multiplier = float(s.get_meta("base_energy")) * lerpf(0.35, 1.0, lamps)


## Ground material (asphalt / pavement) with puddles and ripples.
static func ground(kind: String) -> Material:
	if _ground.has(kind):
		return _ground[kind]
	var sm := ShaderMaterial.new()
	sm.shader = GROUND_SHADER
	sm.set_shader_parameter("albedo_tex", tex(kind + "_albedo.jpg"))
	sm.set_shader_parameter("normal_tex", tex(kind + "_normal.png"))
	sm.set_shader_parameter("orm_tex", tex(kind + "_orm.jpg"))
	sm.set_shader_parameter("puddle_tex", tex("puddle_mask.png"))
	sm.set_shader_parameter("tile_m", 4.0 if kind == "asphalt" else 2.0)
	sm.set_shader_parameter("puddle_amount", 1.0 if kind == "asphalt" else 0.55)
	sm.set_shader_parameter("street_gutter", 1.0 if kind == "asphalt" else 0.0)
	_ground[kind] = sm
	return sm


## Sign quad material (UV-mapped texture, optionally emissive).
static func sign_mat(texture_name: String, emissive: float = 0.0) -> Material:
	var key := "sign:%s:%.2f" % [texture_name, emissive]
	if _cache.has(key):
		return _cache[key]
	var s := StandardMaterial3D.new()
	var t := tex("sign_%s.png" % texture_name)
	s.albedo_texture = t
	s.roughness = 0.55
	s.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	if texture_name == "wave_logo":
		s.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	if emissive > 0.0:
		s.emission_enabled = true
		s.emission_texture = t
		s.emission = Color.BLACK  # ADD operator: keep black so emission = texture * energy
		s.emission_energy_multiplier = emissive
	_cache[key] = s
	return s


## Replace imported placeholder materials by slot name. overrides: slot -> library name.
static func apply(node: Node, overrides: Dictionary = {}) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			for i in mi.mesh.get_surface_count():
				var src := mi.mesh.surface_get_material(i)
				var slot := src.resource_name if src != null else ""
				var lib := str(overrides.get(slot, SLOTS.get(slot, "")))
				if lib != "":
					mi.set_surface_override_material(i, get_mat(lib))
	for c in node.get_children():
		apply(c, overrides)
