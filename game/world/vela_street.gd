extends Node3D
## Vela Street (proposed adaptation — not canonical geography). Built deterministically from the kit.
## Coordinates: X along the street (west 0 → east 70), street centre z=0, south facades z=-6 (face +Z),
## north facades z=+6 (face -Z). Cafe x16..28 (south), annex x70..82 at the east end behind a fenced yard.
## Mission logic lives in GameState; this script only builds geometry and spawns data-driven entities.

signal built

const SOUTH := -1
const NORTH := 1
const ENTITIES_PATH := "res://data/levels/vela_street.json"
const FacadeBatch := preload("res://world/facade_batch.gd")

var k: KitBuilder
var markers: Dictionary = {}
var zones: Dictionary = {}
var nav_region: NavigationRegion3D
var entities: Node3D
var npcs: Node3D
var street_lamps: Array[Light3D] = []
var window_lights: Array[Light3D] = []
var build_ms: int = 0


func _ready() -> void:
	var t0 := Time.get_ticks_msec()
	k = KitBuilder.new(self)
	entities = Node3D.new()
	entities.name = "Entities"
	add_child(entities)
	npcs = Node3D.new()
	npcs.name = "NPCs"
	add_child(npcs)
	_ground()
	_south_side()
	_north_side()
	_cafe()
	_annex()
	_spawn_entities(["floodlight"], [])  # light fixtures keep their place in the shadow budget
	_walkway()
	_west_end()
	_dressing()
	_skyline()
	_probes()
	_markers()
	_zones()
	_spawn_entities([], ["floodlight"])
	_navmesh()
	build_ms = Time.get_ticks_msec() - t0
	print("VelaStreet built in %d ms: %s" % [build_ms, k.stats])
	built.emit()


# ------------------------------------------------------------------------------------------- ground
func _ground() -> void:
	# Market lane (asphalt) and raised pavements; curb height 0.12 m.
	k.box(Vector3(35, -0.1, 0), Vector3(118, 0.2, 8.0), "ground:asphalt")
	k.box(Vector3(35, -0.04, -5.0), Vector3(118, 0.32, 2.0), "ground:pavement")
	k.box(Vector3(35, -0.04, 5.0), Vector3(118, 0.32, 2.0), "ground:pavement")
	for s in [-1.0, 1.0]:
		k.box(Vector3(35, 0.0, s * 4.03), Vector3(118, 0.24, 0.12), "concrete_dark", false)
	for inlet: Vector2 in [Vector2(8.9, -3.78), Vector2(23.7, -3.78), Vector2(31.4, 3.78), Vector2(49.2, -3.78), Vector2(61.5, 3.78)]:
		k.place("storm_grate", Vector3(inlet.x, 0.002, inlet.y))
	# Yard + side passage + interiors
	k.box(Vector3(73, -0.04, 1.75), Vector3(18, 0.32, 15.5), "ground:pavement")
	# Distant ground for view areas
	k.box(Vector3(35, -0.3, 0), Vector3(400, 0.2, 400), "concrete_dark", false)


# --------------------------------------------------------------------------------------- buildings
## Generic street building: modules along the facade line, a mass box behind, parapet and roof clutter.
func _building(x0: float, x1: float, side: int, floors: int, ground: Array, upper: Array, wall_mat: String, extra: Dictionary = {}) -> void:
	var facade := Node3D.new()
	facade.name = "Facade_%d_%d" % [side, int(x0)]
	k.props.add_child(facade)
	var z := 6.0 * side if not extra.has("z") else float(extra["z"])
	var rot := 0.0 if side == SOUTH else 180.0
	var depth := float(extra.get("depth", 10.0))
	var trim := str(extra.get("trim", "concrete_dark"))
	var ov := {"M_wall": wall_mat, "M_trim": trim}
	if extra.has("clad"):
		ov["M_clad"] = extra["clad"]
	var n := int(round((x1 - x0) / 4.0))
	var h := 3.6 + 3.2 * (floors - 1)
	for i in n:
		var x := x0 + 2.0 + 4.0 * i
		var g: String = ground[i % ground.size()]
		if g != "":
			var gov := ov.duplicate()
			gov["M_inner"] = "plaster_warm"
			gov["M_fabric"] = extra.get("fabric", "canvas_red")
			if g == "facade_plain":
				k.place(g, Vector3(x, 0, z), rot, gov, facade, Vector3(1, 3.6 / 3.2, 1))
			else:
				k.place(g, Vector3(x, 0, z), rot, gov, facade)
				if g == "facade_shop":
					k.omni(Vector3(x, 2.3, z + side * 0.8), Color(1.0, 0.72, 0.45), 2.2, 6.0)
		for f in range(1, floors):
			var u: String = upper[(i + f) % upper.size()]
			var uov := ov.duplicate()
			uov["M_curtain"] = "window_lit" if k.rng.randf() < 0.35 else ("window_lit_cool" if k.rng.randf() < 0.15 else "window_dark")
			k.place(u, Vector3(x, 3.6 + 3.2 * (f - 1), z), rot, uov, facade)
		k.place("parapet", Vector3(x, h, z), rot, ov, facade)
	# Keep the backing mass behind the shop shelves and window curtains.
	var setback := 1.72
	var mass_depth := depth + 0.28 - setback
	var zc := z + side * (setback + mass_depth * 0.5)
	var backing_center := Vector3((x0 + x1) * 0.5, h * 0.5, zc)
	var backing_size := Vector3(x1 - x0, h, mass_depth)
	k.box(backing_center, backing_size, wall_mat, false, facade)
	k.box(Vector3((x0 + x1) * 0.5, h + 0.4, zc), Vector3(x1 - x0 - 0.1, 0.8, mass_depth - 0.1), "concrete_dark", false, facade)
	FacadeBatch.bake(facade)
	# Facade collision proxy (player cannot enter shop recesses).
	k.collider(Vector3((x0 + x1) * 0.5, h * 0.5, z + (-0.15 if side == SOUTH else 0.15)), Vector3(x1 - x0, h, 0.3))
	# Roof clutter (deterministic)
	for r in int(extra.get("roof_items", 2)):
		var rx := k.rng.randf_range(x0 + 1.5, x1 - 1.5)
		var rz := zc + k.rng.randf_range(-depth * 0.3, depth * 0.3)
		var pick: String = ["water_tank", "roof_vent", "sat_dish", "ac_unit"][k.rng.randi() % 4]
		k.place(pick, Vector3(rx, h + 0.8, rz), k.rng.randf_range(0, 360))


func _south_side() -> void:
	_building(-24, -12, SOUTH, 3, ["facade_shop", "facade_plain"], ["facade_window", "facade_cladding"], "concrete_slate")
	_building(-12, 0, SOUTH, 4, ["facade_plain", "facade_shop"], ["facade_window"], "concrete_ochre")
	_building(0, 8, SOUTH, 3, ["facade_shop", "facade_plain"], ["facade_window", "facade_window", "facade_plain"], "concrete_rust", {"roof_items": 3})
	_building(8, 16, SOUTH, 2, ["facade_shop", "facade_shop"], ["service_louver", "facade_cladding"], "concrete_teal", {"clad": "corrugated_blue", "fabric": "canvas_teal"})
	_building(28, 36, SOUTH, 4, ["facade_shop", "facade_shop"], ["facade_window", "facade_plain"], "concrete_ochre", {"roof_items": 3})
	_building(38, 50, SOUTH, 3, ["facade_shop", "facade_plain", "facade_shop"], ["facade_window", "facade_cladding", "facade_window"], "concrete_slate", {"fabric": "canvas_teal"})
	_building(50, 62, SOUTH, 5, ["facade_plain", "facade_plain", "facade_shop"], ["facade_window", "facade_window", "facade_plain"], "concrete_rust", {"roof_items": 3})
	_building(62, 70, SOUTH, 2, ["facade_plain", "facade_plain"], ["facade_cladding"], "concrete_slate", {"clad": "corrugated_grey"})
	# Alley gap x36..38: blocked a few metres in, dressed.
	k.box_mm(Vector3(36, 0, -16.5), Vector3(38, 6, -16.2), "concrete_dark")
	k.place("fence_panel", Vector3(36.0, 0, -9.0), 90, {})
	k.collider_see(Vector3(37, 1.1, -9.0), Vector3(2.0, 2.2, 0.2))
	k.place("barrel", Vector3(36.6, 0, -8.0))
	k.place("crate", Vector3(37.4, 0, -7.4), 20)
	k.place("crate", Vector3(37.3, 0.32, -7.5), 35)
	k.box_mm(Vector3(36, 0, -16.5), Vector3(36.05, 9, -6.0), "concrete_dark", false)
	k.box_mm(Vector3(37.95, 0, -16.5), Vector3(38, 9, -6.0), "concrete_dark", false)
	k.collider(Vector3(36.0, 2, -11), Vector3(0.1, 4, 10))
	k.collider(Vector3(38.0, 2, -11), Vector3(0.1, 4, 10))


func _north_side() -> void:
	_building(-24, -12, NORTH, 4, ["facade_plain", "facade_shop"], ["facade_window", "facade_plain"], "concrete_rust")
	_building(-12, 0, NORTH, 3, ["facade_shop", "facade_plain"], ["facade_cladding", "facade_window"], "concrete_teal")
	_building(0, 12, NORTH, 3, ["facade_shop", "facade_plain", "facade_shop"], ["facade_window", "facade_window", "facade_cladding"], "concrete_teal", {"fabric": "canvas_teal"})
	_building(12, 24, NORTH, 2, ["facade_shop", "facade_shop", "facade_shop"], ["facade_cladding", "service_louver", "service_louver"], "concrete_slate", {"clad": "corrugated_grey"})
	_building(24, 36, NORTH, 3, ["facade_plain", "facade_shop", "facade_plain"], ["facade_window", "facade_plain", "facade_window"], "concrete_ochre", {"roof_items": 3})
	_building(36, 48, NORTH, 3, ["facade_plain", "facade_plain", "facade_shop"], ["facade_window", "facade_cladding"], "concrete_slate")
	_building(48, 56, NORTH, 4, ["facade_shop", "facade_plain"], ["facade_window", "facade_window", "facade_plain"], "concrete_rust")
	_building(56, 64, NORTH, 3, ["facade_plain", "facade_plain"], ["facade_cladding", "facade_window"], "concrete_teal", {"clad": "corrugated_blue"})
	# Corner piece x64..66 at z=6, then N7 steps back to z=9.5 behind the annex side passage.
	k.box_mm(Vector3(64, 0, 6.0), Vector3(66, 9.6, 16.0), "concrete_slate")
	_building(66, 86, NORTH, 3, ["facade_plain"], ["facade_plain", "facade_window"], "concrete_slate", {"z": 9.5})
	k.box_mm(Vector3(65.95, 0, 6.0), Vector3(66.05, 9.6, 9.5), "concrete_slate")


# --------------------------------------------------------------------------------------- Bluenight
func _cafe() -> void:
	var z0 := -6.0
	var zb := -15.0
	var inside := LightingRig.CAFE_INTERIOR_LAYER
	# Front wall with two windows and the door; skins: outer slate, inner warm plaster.
	k.wall("x", z0 - 0.15, 16.0, 28.0, 0.0, 3.6, 0.3, "concrete_slate", "plaster_warm", 1.0,
		[[16.6, 20.7, 0.7, 2.7], [21.4, 22.6, 0.0, 2.2], [23.3, 27.4, 0.7, 2.7]], inside)
	k.wall("x", zb - 0.15, 16.0, 28.0, 0.0, 3.6, 0.3, "concrete_slate", "plaster_warm", -1.0, [], inside)
	k.wall("z", 16.15, zb - 0.3, z0, 0.0, 3.6, 0.3, "concrete_slate", "plaster_warm", -1.0, [], inside)
	k.wall("z", 27.85, zb - 0.3, z0, 0.0, 3.6, 0.3, "concrete_slate", "plaster_warm", 1.0, [], inside)
	k.place("window_frame_wide", Vector3(18.65, 0.7, z0), 0, {"M_frame": "metal_dark", "M_glass": "glass_clear", "M_trim": "concrete_dark"})
	k.place("window_frame_wide", Vector3(25.35, 0.7, z0), 0, {"M_frame": "metal_dark", "M_glass": "glass_clear", "M_trim": "concrete_dark"})
	k.place("door_frame", Vector3(22.0, 0, z0), 0, {"M_frame": "wood_dark"})
	# Floor, ceiling
	k.box_mm(Vector3(16.3, -0.1, zb), Vector3(27.7, 0.12, z0 - 0.3), "floor_tiles").layers = inside
	k.box_mm(Vector3(16.0, 3.4, zb - 0.3), Vector3(28.0, 3.6, z0), "plaster_dim").layers = inside
	# Upper floors + mass
	for f in 2:
		for i in 3:
			k.place("facade_window", Vector3(18.0 + 4.0 * i, 3.6 + 3.2 * f, z0), 0, {"M_wall": "concrete_slate", "M_curtain": "window_lit" if (i + f) % 2 == 0 else "window_dark"})
	for i in 3:
		k.place("parapet", Vector3(18.0 + 4.0 * i, 10.0, z0), 0, {"M_wall": "concrete_slate"})
	k.box(Vector3(22, 6.8, -11.05), Vector3(12, 6.4, 8.5), "concrete_slate", false)
	k.place("water_tank", Vector3(19.5, 10.0, -11.0), 0)
	k.place("ac_unit", Vector3(25.5, 5.2, z0 - 0.0), 0)
	# Sign + awnings + entrance lamp
	k.sign("bluenight", Vector2(3.4, 0.85), Vector3(22.0, 3.0, z0 + 0.06), 0, 2.4)
	k.place("awning", Vector3(18.65, 3.05, z0), 0, {"M_fabric": "canvas_teal"})
	k.place("awning", Vector3(25.35, 3.05, z0), 0, {"M_fabric": "canvas_teal"})
	for x in [18.65, 25.35]:
		k.box(Vector3(x, 0.62, z0 + 0.035), Vector3(4.24, 0.14, 0.16), "civic_stone", false)
		k.box(Vector3(x, 0.23, z0 + 0.018), Vector3(4.24, 0.31, 0.06), "brick_dark", false)
	k.sign("notice_clinic", Vector2(0.42, 0.56), Vector3(21.0, 1.5, z0 + 0.02), -3)
	k.sign("notice_cat", Vector2(0.42, 0.56), Vector3(23.0, 1.45, z0 + 0.02), 2)
	k.omni(Vector3(22.0, 2.6, z0 + 0.7), Color(1.0, 0.7, 0.42), 1.6, 5.0)
	# --- Interior dressing
	var interior := Node3D.new()
	interior.name = "CafeInterior"
	k.props.add_child(interior)
	var warm := Color(1.0, 0.68, 0.4)
	k.place("cafe_counter", Vector3(23.5, 0.12, -11.2), 0, {}, interior)
	k.collider(Vector3(23.5, 0.55, -11.55), Vector3(4.1, 1.1, 0.75))
	k.collider(Vector3(25.2, 0.55, -12.4), Vector3(0.7, 1.1, 2.2))
	k.place("brewing_station", Vector3(23.2, 0.12, -14.4), 0, {}, interior)
	k.collider(Vector3(23.2, 0.6, -14.7), Vector3(2.4, 1.2, 0.6))
	k.place("shelf_jars", Vector3(23.2, 1.75, zb), 0, {}, interior)
	k.sign("menu", Vector2(0.9, 1.35), Vector3(19.9, 1.85, zb + 0.02), 0, 0.5, interior)
	for i in 4:
		k.place("stool", Vector3(22.0 + 0.8 * i, 0.12, -10.65), 0, {}, interior)
	for i in 3:
		var bz := -8.3 - 2.3 * i
		k.place("booth_bench", Vector3(16.3, 0.12, bz), 90, {}, interior)
		k.place("cafe_table", Vector3(17.55, 0.12, bz), 0, {}, interior)
		k.collider(Vector3(16.6, 0.5, bz), Vector3(0.6, 1.0, 1.8))
		k.collider(Vector3(17.55, 0.4, bz), Vector3(0.7, 0.8, 0.7))
	for p: Vector3 in [Vector3(20.6, 0.12, -8.6), Vector3(20.8, 0.12, -12.6)]:
		k.place("cafe_table", p, 0, {}, interior)
		k.place("cafe_chair", p + Vector3(-0.65, 0, 0), 90, {}, interior)
		k.place("cafe_chair", p + Vector3(0.65, 0, 0), -90, {}, interior)
		k.collider(p + Vector3(0, 0.4, 0), Vector3(1.9, 0.8, 0.8))
	k.sign("dive_booth", Vector2(1.3, 0.32), Vector3(18.3, 2.35, -13.77), 0, 1.6, interior)
	k.place("repair_bench", Vector3(27.1, 0.12, -8.2), -90, {}, interior)
	k.collider(Vector3(27.3, 0.45, -8.2), Vector3(0.65, 0.9, 1.6))
	# Back door (kitchen, closed)
	k.place("door_leaf_steel", Vector3(26.4, 0.12, zb + 0.02), 180, {"M_door": "wood_dark"}, interior)
	# Pendant lamps + practical lights
	for p: Vector3 in [Vector3(22.4, 3.4, -11.0), Vector3(24.2, 3.4, -11.0), Vector3(20.7, 3.4, -8.6), Vector3(20.8, 3.4, -12.6), Vector3(17.6, 3.4, -10.6)]:
		k.place("pendant_lamp", p, 0, {"M_shade": "enamel_green"}, interior)
	# Use the atlas filter for these overlapping pools at the cafe threshold.
	k.omni(Vector3(23.3, 2.45, -11.2), warm, 2.2, 6.5, true, 0.0)
	k.omni(Vector3(20.7, 2.45, -9.5), warm, 1.6, 6.0, true, 0.0)
	k.omni(Vector3(17.8, 2.45, -12.0), warm, 1.1, 5.0, false)
	k.omni(Vector3(23.2, 1.8, -14.3), Color(1.0, 0.75, 0.5), 0.6, 3.0)
	k.omni(Vector3(18.3, 1.3, -14.0), Color(0.35, 0.85, 0.8), 0.5, 2.5)
	# Low painted wall lining and a timber rail behind the seating.
	k.box(Vector3(22.0, 0.63, -15.00), Vector3(11.4, 1.0, 0.036), "cafe_dado", false, interior)
	k.box(Vector3(22.0, 1.13, -14.97), Vector3(11.4, 0.06, 0.057), "wood_dark", false, interior)
	k.box(Vector3(16.31, 0.63, -10.59), Vector3(0.035, 1.0, 8.56), "cafe_dado", false, interior)
	k.box(Vector3(16.34, 1.13, -10.59), Vector3(0.057, 0.06, 8.56), "wood_dark", false, interior)
	for mesh: MeshInstance3D in interior.find_children("*", "MeshInstance3D", true, false):
		mesh.layers = inside


# ----------------------------------------------------------------------------------------- annex
func _annex() -> void:
	# Shell x70..82, z-6..6, h 4.5; front door on west wall (z 1.4..2.6), side door on north wall (x 76.4..77.6)
	var h := 4.5
	k.wall("z", 70.15, -6.0, 6.0, 0.0, h, 0.3, "concrete_slate", "concrete_dark", -1.0, [[-4.6, 0.4, 0.0, 3.45], [1.4, 2.6, 0.0, 2.2]])
	k.wall("z", 81.85, -6.0, 6.0, 0.0, h, 0.3, "concrete_slate", "concrete_dark", 1.0)
	k.wall("x", 5.85, 70.0, 82.0, 0.0, h, 0.3, "concrete_slate", "concrete_dark", 1.0, [[76.4, 77.6, 0.0, 2.2]])
	k.wall("x", -5.85, 70.0, 82.0, 0.0, h, 0.3, "concrete_slate", "concrete_dark", -1.0)
	k.box_mm(Vector3(70.3, -0.1, -5.7), Vector3(81.7, 0.12, 5.7), "epoxy_floor")
	k.box_mm(Vector3(70.0, h - 0.15, -6.0), Vector3(82.0, h, 6.0), "concrete_dark")
	k.box_mm(Vector3(69.8, h, -6.2), Vector3(82.2, h + 0.5, 6.2), "concrete_dark", false)
	k.place("roller_door", Vector3(70.0, 0.0, -2.1), -90, {"M_shutter": "shutter", "M_trim": "metal_dark"})
	k.collider(Vector3(70.0, 1.75, -2.1), Vector3(0.3, 3.5, 5.0))
	k.place("door_frame", Vector3(70.0, 0.0, 2.0), -90, {"M_frame": "metal_yellow"})
	k.place("door_frame", Vector3(77.0, 0.0, 6.0), 180, {"M_frame": "metal_yellow"})
	k.sign("annex", Vector2(2.2, 0.82), Vector3(69.82, 3.0, 2.0), -90, 0.0)
	k.place("pipe_bundle", Vector3(70.0, 3.9, 0.0), -90, {"M_pipe": "metal_yellow"})
	k.place("ac_unit", Vector3(69.98, 3.2, -5.0), -90)
	k.box(Vector3(69.89, 4.33, 0.0), Vector3(0.23, 0.27, 12.0), "housing_grey", false)
	k.box(Vector3(69.98, 0.57, 4.95), Vector3(0.067, 1.14, 2.1), "brick_dark", false)
	k.box(Vector3(69.95, 1.15, 4.95), Vector3(0.11, 0.07, 2.1), "concrete_dark", false)
	k.sign("runoff", Vector2(0.56, 0.31), Vector3(69.954, 1.42, 4.75), -90)
	# Floodlight over the yard: a networked entity (light.yard_flood, data/levels/vela_street.json).
	# Bulkhead lamp over the front door / WaveOS A-01 (keeps the social-route approach readable).
	var bulk := k.box(Vector3(69.82, 2.62, 2.0), Vector3(0.12, 0.14, 0.32), "window_lit", false)
	bulk.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	k.omni(Vector3(69.45, 2.55, 2.3), Color(1.0, 0.86, 0.66), 1.6, 5.5, true, 0.1)
	# Interior: relay cabinet, console, bench, shelving, cable tray, fluorescent lights
	for dz in [-1.6, 1.6]:
		k.box(Vector3(80.0, 1.0, dz), Vector3(0.8, 2.0, 0.9), "housing_grey")
		k.box(Vector3(79.58, 1.6, dz), Vector3(0.02, 0.5, 0.6), "rubber", false)
	k.box_mm(Vector3(73.5, 0.12, -5.7), Vector3(76.5, 0.9, -4.9), "wood_dark")
	for x in [74.0, 75.6]:
		k.place("crate", Vector3(x, 0.9, -5.3), 10)
	for i in 3:
		k.box_mm(Vector3(71.0 + i * 0.0, 0.12 + i * 0.75, 3.8), Vector3(73.8, 0.16 + i * 0.75, 5.6), "metal_dark")
	for x in [71.05, 73.75]:
		for zz in [3.85, 5.55]:
			k.box(Vector3(x, 1.1, zz), Vector3(0.05, 2.2, 0.05), "metal_dark", false)
	k.collider(Vector3(72.4, 1.1, 4.7), Vector3(2.8, 2.2, 1.8))
	k.place("barrel", Vector3(71.6, 0.16, 4.3))
	k.place("gas_bottle", Vector3(72.6, 0.91, 4.4))
	for x in [71.5, 74.5, 77.5, 80.5]:
		k.place("cable_tray", Vector3(x, 3.82, 0.0))
	for z in [-4.9, -2.45, 0.0, 2.45, 4.9]:
		k.box(Vector3(81.66, 2.35, z), Vector3(0.12, 4.0, 0.12), "concrete_slate", false)
	for x in [72.3, 75.2, 78.1, 80.9]:
		k.box(Vector3(x, 4.18, 0.0), Vector3(0.19, 0.20, 11.35), "concrete_dark", false)
	for x in [72.5, 76.0, 79.5]:
		k.box(Vector3(x, 4.1, -2.5), Vector3(1.3, 0.06, 0.12), "led_off", false)
		var tube := k.box(Vector3(x, 4.06, -2.5), Vector3(1.2, 0.03, 0.06), "window_lit_cool", false)
		tube.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		k.box(Vector3(x, 4.1, 2.5), Vector3(1.3, 0.06, 0.12), "led_off", false)
		var tube2 := k.box(Vector3(x, 4.06, 2.5), Vector3(1.2, 0.03, 0.06), "window_lit_cool", false)
		tube2.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	k.omni(Vector3(76.0, 3.92, -2.5), Color(0.94, 0.94, 0.89), 2.35, 8.8, true, 0.23)
	k.omni(Vector3(72.5, 3.89, 2.5), Color(0.86, 0.91, 0.98), 1.35, 6.5)
	k.omni(Vector3(79.5, 3.89, 2.5), Color(0.91, 0.94, 1.0), 1.6, 7.0)
	k.omni(Vector3(79.0, 1.4, 0.0), Color(0.3, 0.9, 0.5), 0.35, 2.5)
	_annex_dressing()
	# Hazard floor stripes around the cabinet
	for zz in [-2.3, 2.3]:
		k.box(Vector3(78.9, 0.125, zz), Vector3(2.2, 0.01, 0.12), "metal_yellow", false)
	# --- Yard: fence line x=64 from z -6 to 9.5 with an open pedestrian gate at z -0.5..1.5
	var z := -6.0
	while z < 9.5:
		if z >= -0.5 and z < 1.5:
			z = 1.5
			continue
		var w: float = minf(2.5, 9.5 - z)
		if z < -0.5 and z + w > -0.5:
			w = -0.5 - z
		k.place("fence_panel", Vector3(64.0, 0.12, z), -90, {}, null, Vector3(w / 2.5, 1, 1))
		z += w
	k.collider_see(Vector3(64.0, 1.2, -3.25), Vector3(0.15, 2.4, 5.5))
	k.collider_see(Vector3(64.0, 1.2, 5.5), Vector3(0.15, 2.4, 8.0))
	# Gate leaf swung open against the fence (visual)
	k.place("fence_panel", Vector3(64.1, 0.12, 1.5), -170, {}, null, Vector3(0.8, 1, 1))
	k.sign("annex", Vector2(1.2, 0.45), Vector3(63.92, 1.6, -2.0), -90)
	# Side passage east closure
	k.box_mm(Vector3(81.7, 0, 6.0), Vector3(82.0, 4.0, 9.5), "concrete_slate")
	# Yard clutter (cover for stealth play)
	k.place("barrel", Vector3(66.0, 0.12, -4.8))
	k.place("barrel", Vector3(66.7, 0.12, -5.2))
	k.collider(Vector3(66.35, 0.45, -5.0), Vector3(1.4, 0.9, 0.9))
	k.place("crate", Vector3(67.6, 0.12, 4.6), 15)
	k.place("crate", Vector3(67.6, 0.44, 4.6), 40)
	k.collider(Vector3(67.6, 0.4, 4.6), Vector3(0.8, 0.8, 0.6))
	# CCTV pole (dressing)
	k.box(Vector3(65.0, 2.0, 5.6), Vector3(0.1, 4.0, 0.1), "metal_dark", false)
	k.box(Vector3(65.2, 3.9, 5.6), Vector3(0.35, 0.14, 0.16), "plastic_white", false)
	# Side passage dressing
	k.place("pipe_bundle", Vector3(75.0, 2.6, 6.0), 180, {"M_pipe": "metal_teal"})
	k.place("ac_unit", Vector3(79.5, 2.8, 6.0), 180)
	k.omni(Vector3(77.0, 2.7, 6.6), Color(0.85, 0.9, 1.0), 0.9, 6.0)
	k.box(Vector3(77.0, 2.6, 6.1), Vector3(0.4, 0.12, 0.2), "window_lit_cool", false)


## Lived-in maintenance clutter and warm task lighting, so the annex reads as a working room rather than a box.
func _annex_dressing() -> void:
	# Workbench task lamp (warm), hanging over the change-ticket clipboard.
	k.box(Vector3(75.0, 3.78, -5.1), Vector3(0.01, 1.15, 0.01), "rubber", false)
	k.place("pendant_lamp", Vector3(75.0, 3.2, -5.1), 0, {"M_shade": "enamel_green"})
	k.omni(Vector3(75.0, 2.2, -5.0), Color(1.0, 0.72, 0.42), 1.3, 4.0, true, 0.15)
	# Bench clutter: toolbox, multimeter, coffee flask, spare routing cards.
	k.box(Vector3(73.95, 1.02, -5.35), Vector3(0.48, 0.22, 0.24), "plastic_red", false)
	k.box(Vector3(73.95, 1.14, -5.35), Vector3(0.5, 0.03, 0.06), "metal_dark", false)
	k.box(Vector3(76.05, 0.95, -5.45), Vector3(0.1, 0.05, 0.17), "plastic_black", false, null, Vector3(0, 12, 0))
	k.box(Vector3(76.05, 0.975, -5.48), Vector3(0.07, 0.005, 0.06), "screen_glow", false, null, Vector3(0, 12, 0))
	k.box(Vector3(76.3, 1.03, -5.15), Vector3(0.08, 0.22, 0.08), "steel_brushed", false)
	for i in 3:
		k.box(Vector3(74.7 + i * 0.13, 0.915, -5.05), Vector3(0.1, 0.012, 0.16), "pcb_green", false, null, Vector3(0, -8 + i * 9, 0))
	# Pegboard with hanging tools above the bench.
	k.box(Vector3(75.0, 1.75, -5.8), Vector3(2.6, 1.0, 0.03), "plastic_white", false)
	for i in 7:
		k.box(Vector3(74.0 + i * 0.32, 1.7 + (i % 2) * 0.12, -5.76), Vector3(0.04, 0.32 + (i % 3) * 0.06, 0.02), "metal_dark" if i % 2 == 0 else "plastic_red", false)
	# Lockers along the south wall, east of the bench.
	for i in 4:
		var x := 78.1 + i * 0.62
		k.box(Vector3(x, 1.0, -5.42), Vector3(0.6, 1.95, 0.5), "metal_teal", false)
		k.box(Vector3(x, 1.0, -5.165), Vector3(0.012, 1.9, 0.012), "metal_dark", false)
		for v in 3:
			k.box(Vector3(x, 1.65 + v * 0.06, -5.165), Vector3(0.36, 0.015, 0.01), "metal_dark", false)
	k.collider(Vector3(79.03, 1.0, -5.42), Vector3(2.5, 1.95, 0.5))
	# Cable tray along the north wall with drops to the cabinet.
	k.box(Vector3(78.0, 3.3, 5.45), Vector3(7.5, 0.06, 0.3), "metal_dark", false)
	for i in 5:
		k.box(Vector3(74.6 + i * 1.6, 3.37, 5.45), Vector3(1.4, 0.07, 0.22), "rubber", false)
	k.box(Vector3(80.4, 1.8, 0.0), Vector3(0.12, 0.06, 0.12), "rubber", false)
	# Floor mat at the front door and a coiled cable on the floor.
	k.box(Vector3(71.2, 0.128, 2.0), Vector3(1.2, 0.012, 1.6), "rubber", false)
	k.box(Vector3(78.9, 0.14, 3.6), Vector3(0.5, 0.04, 0.5), "plastic_black", false)
	# Safety notices (generic, no real logos).
	k.box(Vector3(81.68, 1.6, -2.9), Vector3(0.02, 0.5, 0.36), "metal_yellow", false)
	k.box(Vector3(81.66, 1.6, -2.9), Vector3(0.02, 0.42, 0.3), "plastic_white", false)
	# Warm emergency-exit style strip over the side door (no text).
	var strip := k.box(Vector3(77.0, 2.42, 5.66), Vector3(0.9, 0.08, 0.05), "led_green", false)
	strip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


# --------------------------------------------------------------------------------------- walkway
func _walkway() -> void:
	# Steel stair up along +X at the north facade (x 36 → 41.4, z 4.7..5.9), deck at y=3.6
	k.place("stairs_steel", Vector3(36.0, 0.12, 5.3), -90, {"M_grate": "metal_dark", "M_rail": "metal_yellow"})
	var ramp_len := sqrt(5.4 * 5.4 + 3.6 * 3.6)
	k.collider(Vector3(38.7, 1.8 + 0.12 - 0.1, 5.3), Vector3(ramp_len, 0.2, 1.2), Vector3(0, 0, rad_to_deg(atan2(3.6, 5.4))))
	k.collider_see(Vector3(38.7, 2.4, 4.6), Vector3(5.6, 4.8, 0.1))
	for i in 6:
		var x := 43.4 + 4.0 * i
		k.place("walkway_4m", Vector3(x, 3.72, 4.6), 180, {"M_grate": "metal_dark", "M_rail": "metal_yellow"})
	k.collider(Vector3(53.4, 3.67, 5.3), Vector3(24.0, 0.1, 1.4))
	k.collider_see(Vector3(53.4, 4.4, 4.6), Vector3(24.0, 1.4, 0.08))
	# Landing x 65.4..68.5 spanning z 4.6..8.4 (over the fence), then stair down eastward into the passage
	k.box_mm(Vector3(65.4, 3.62, 4.6), Vector3(68.5, 3.72, 8.4), "metal_dark")
	for p: Vector3 in [Vector3(65.5, 1.8, 4.7), Vector3(68.4, 1.8, 4.7), Vector3(68.4, 1.8, 7.1)]:
		k.box(p, Vector3(0.12, 3.6, 0.12), "metal_dark", false)
	k.box(Vector3(66.95, 4.25, 4.62), Vector3(3.1, 0.05, 0.05), "metal_yellow", false)
	k.box(Vector3(68.48, 4.25, 5.85), Vector3(0.05, 0.05, 2.5), "metal_yellow", false)
	k.collider_see(Vector3(66.95, 4.4, 4.6), Vector3(3.1, 1.4, 0.08))
	k.collider_see(Vector3(68.5, 4.4, 5.85), Vector3(0.08, 1.4, 2.5))
	k.place("stairs_steel", Vector3(73.9, 0.12, 7.8), 90, {"M_grate": "metal_dark", "M_rail": "metal_yellow"})
	k.collider(Vector3(71.2, 1.8 + 0.12 - 0.1, 7.8), Vector3(ramp_len, 0.2, 1.2), Vector3(0, 0, -rad_to_deg(atan2(3.6, 5.4))))
	k.collider_see(Vector3(71.2, 2.4, 7.15), Vector3(5.6, 4.8, 0.08))
	# Utility box with the maglock isolator on the facade at the walkway (x 61, z 6)
	k.omni(Vector3(60.0, 5.6, 5.2), Color(1.0, 0.75, 0.45), 0.8, 5.0)
	k.box(Vector3(60.0, 5.9, 5.85), Vector3(0.35, 0.12, 0.2), "bulb_warm", false)


func _west_end() -> void:
	for z in [-3.0, 0.0, 3.0]:
		k.place("jersey_barrier", Vector3(0.6, 0.0, z), 90 + k.rng.randf_range(-6, 6), {"M_concrete": "concrete_raw"})
	k.collider(Vector3(0.4, 1.5, 0), Vector3(0.6, 3.0, 12.0))
	k.place("fence_panel", Vector3(0.2, 0.12, -6.0), -90, {}, null, Vector3(0.8, 1, 1))
	k.place("fence_panel", Vector3(0.2, 0.12, 4.0), -90, {}, null, Vector3(0.8, 1, 1))
	var post := k.box(Vector3(1.0, 0.75, 1.5), Vector3(0.08, 1.5, 0.08), "metal_dark", false)
	k.sign("closed", Vector2(1.2, 0.4), Vector3(1.05, 1.3, 1.5), 90)
	post.name = "ClosedSignPost"


# -------------------------------------------------------------------------------------- dressing
func _dressing() -> void:
	# Market stalls (north row in front of the market hall, and two on the south pavement)
	for i in 3:
		var x := 14.0 + 3.6 * i
		k.place("stall", Vector3(x, 0.12, 3.0), 180, {"M_fabric": ["canvas_red", "canvas_teal", "canvas_red"][i], "M_produce_a": ["produce_red", "produce_orange", "produce_red"][i]})
		k.collider(Vector3(x, 0.6, 3.0), Vector3(2.5, 1.2, 1.9))
		k.omni(Vector3(x, 1.9, 2.7), Color(1.0, 0.72, 0.45), 0.9, 4.0)
	for x in [33.0, 45.0]:
		k.place("stall", Vector3(x, 0.12, -3.2), 0, {"M_fabric": "canvas_teal"})
		k.collider(Vector3(x, 0.6, -3.2), Vector3(2.5, 1.2, 1.9))
		k.omni(Vector3(x, 1.9, -2.9), Color(1.0, 0.72, 0.45), 0.9, 4.0)
	# Shop signage
	k.sign("noodles", Vector2(2.4, 0.6), Vector3(2.0, 3.25, -5.84), 0, 1.4)
	k.sign("repairs", Vector2(2.4, 0.6), Vector3(10.0, 3.25, -5.84), 0, 1.1)
	k.sign("produce", Vector2(2.4, 0.6), Vector3(30.0, 3.25, -5.84), 0, 0.9)
	k.sign("water", Vector2(2.4, 0.6), Vector3(40.0, 3.25, -5.84), 0, 1.0)
	k.sign("market", Vector2(4.4, 0.82), Vector3(18.0, 4.0, 5.82), 180, 1.3)
	k.sign("acid_rain", Vector2(1.0, 0.5), Vector3(44.0, 1.8, 5.84), 180, 0.0)
	k.sign("acid_rain", Vector2(1.0, 0.5), Vector3(7.0, 1.8, -5.84), 0, 0.0)
	# Awnings over a few shopfronts
	for a: Array in [[2.0, SOUTH, "canvas_red"], [10.0, SOUTH, "canvas_teal"], [30.0, SOUTH, "canvas_red"], [42.0, SOUTH, "canvas_teal"], [6.0, NORTH, "canvas_red"], [30.0, NORTH, "canvas_teal"], [50.0, NORTH, "canvas_red"]]:
		var s: int = a[1]
		k.place("awning", Vector3(a[0], 3.05, 6.0 * s), 0.0 if s == SOUTH else 180.0, {"M_fabric": a[2]})
	# Overhead cables across the street
	for c: Array in [[5.0, 7.2], [14.5, 6.6], [26.0, 7.8], [39.0, 7.0], [52.0, 7.4], [60.0, 6.4]]:
		k.place("cables_span", Vector3(c[0], c[1], 0.0), 90 + k.rng.randf_range(-8, 8))
	# Pipes and conduits along facades
	for p: Array in [[6.0, SOUTH, 3.3], [46.0, SOUTH, 3.3], [26.0, NORTH, 3.4], [58.0, NORTH, 6.9]]:
		k.place("pipe_bundle", Vector3(p[0], p[2], 6.0 * p[1]), 0.0 if p[1] == SOUTH else 180.0)
	# Street lamps (sodium) — main light sources at blue hour
	for l: Array in [[4.0, SOUTH], [20.0, NORTH], [33.0, SOUTH], [45.5, SOUTH], [58.0, SOUTH]]:
		var s: int = l[1]
		var z := 5.4 * s
		k.place("streetlamp", Vector3(l[0], 0.12, z), 0.0 if s == SOUTH else 180.0)
		var lamp := k.spot(Vector3(l[0], 5.95, z + (1.3 if s == SOUTH else -1.3)), Vector3(l[0], 0.0, z + (3.6 if s == SOUTH else -3.6)), Color(1.0, 0.62, 0.3), 16.0, 16.0, 64.0, true)
		street_lamps.append(lamp)
		k.collider(Vector3(l[0], 3.0, z), Vector3(0.16, 6.0, 0.16))
	k.sign("street_rennys", Vector2(0.9, 0.19), Vector3(4.0, 2.6, -5.33), 0)
	k.sign("street_festival", Vector2(0.9, 0.19), Vector3(47.0, 2.6, 5.33), 180)
	# Clutter: crates, barrels, chairs, gas bottles (deterministic)
	var clutter := [["crate", Vector3(3.6, 0.12, -4.7), 12], ["crate", Vector3(3.9, 0.44, -4.75), 30], ["plastic_chair", Vector3(1.6, 0.12, -4.6), 160],
		["plastic_table", Vector3(2.4, 0.12, -4.4), 0], ["plastic_chair", Vector3(3.0, 0.12, -4.1), 200], ["barrel", Vector3(8.6, 0.12, -5.4), 0],
		["gas_bottle", Vector3(11.3, 0.12, -5.55), 0], ["gas_bottle", Vector3(11.6, 0.12, -5.5), 0], ["crate", Vector3(28.6, 0.12, -5.3), 5],
		["crate", Vector3(29.2, 0.12, -5.4), -8], ["barrel", Vector3(49.0, 0.12, -5.3), 0], ["crate", Vector3(43.0, 0.12, 5.3), 25],
		["plastic_chair", Vector3(52.0, 0.12, 5.2), 70], ["crate", Vector3(24.8, 0.12, 5.3), 0], ["barrel", Vector3(35.0, 0.12, 5.4), 0],
		["crate", Vector3(57.2, 0.12, -5.2), 40], ["gas_bottle", Vector3(56.6, 0.12, -5.5), 0]]
	for c: Array in clutter:
		k.place(c[0], c[1], c[2])
		k.collider(c[1] + Vector3(0, 0.4, 0), Vector3(0.6, 0.8, 0.6))


# -------------------------------------------------------------------------------------- skyline
func _skyline() -> void:
	var sky := Node3D.new()
	sky.name = "Skyline"
	add_child(sky)
	var shader := preload("res://world/shaders/skyline_tower.gdshader")
	# [x, z, width, depth, height, lit fraction, accent band]
	var towers := [
		[230, -60, 46, 40, 260, 0.30, 0], [300, 70, 60, 50, 380, 0.22, 12], [380, -150, 40, 40, 300, 0.25, 0],
		[480, 20, 70, 60, 460, 0.18, 10], [160, 120, 34, 34, 210, 0.35, 0], [120, -170, 38, 30, 240, 0.28, 0],
		[60, 260, 50, 44, 330, 0.24, 14], [-40, 320, 44, 44, 280, 0.3, 0], [140, 340, 56, 50, 420, 0.2, 9],
		[-120, -300, 50, 40, 300, 0.26, 0], [30, -280, 44, 40, 260, 0.3, 11], [-200, 120, 40, 40, 230, 0.33, 0],
		[560, -120, 80, 60, 520, 0.16, 8], [260, 280, 40, 40, 300, 0.27, 0]]
	var i := 0
	for t: Array in towers:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(t[2], t[4], t[3])
		mi.mesh = bm
		mi.position = Vector3(t[0], t[4] * 0.5 - 10.0, t[1])
		var m := ShaderMaterial.new()
		m.shader = shader
		m.set_shader_parameter("lit_fraction", t[5])
		m.set_shader_parameter("seed", float(i))
		m.set_shader_parameter("accent_band", float(t[6]))
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		sky.add_child(mi)
		# Aviation light
		var cap := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 1.4
		sm.height = 2.8
		cap.mesh = sm
		cap.material_override = MaterialLibrary.get_mat("led_red")
		cap.position = Vector3(t[0], t[4] - 9.0, t[1])
		sky.add_child(cap)
		i += 1
	# High-city deck (the upper city) and transition-elevator shafts
	var deck := MeshInstance3D.new()
	var dm := BoxMesh.new()
	dm.size = Vector3(520, 14, 260)
	deck.mesh = dm
	deck.position = Vector3(420, 150, 40)
	var dmat := ShaderMaterial.new()
	dmat.shader = shader
	dmat.set_shader_parameter("lit_fraction", 0.5)
	dmat.set_shader_parameter("floor_h", 3.0)
	dmat.set_shader_parameter("bay_w", 2.0)
	dmat.set_shader_parameter("window_color", Color(0.7, 0.85, 1.0))
	deck.material_override = dmat
	deck.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sky.add_child(deck)
	for sx in [220.0, 300.0, 380.0]:
		var shaft := MeshInstance3D.new()
		var shm := BoxMesh.new()
		shm.size = Vector3(8, 160, 8)
		shaft.mesh = shm
		shaft.position = Vector3(sx, 70, -30 + sx * 0.1)
		var smat := ShaderMaterial.new()
		smat.shader = shader
		smat.set_shader_parameter("lit_fraction", 0.0)
		smat.set_shader_parameter("accent_band", 3.0)
		smat.set_shader_parameter("accent_color", Color(0.4, 0.8, 0.95))
		shaft.material_override = smat
		sky.add_child(shaft)
	# Elevated rail viaduct crossing the eastern sky
	var rail := MeshInstance3D.new()
	var rm := BoxMesh.new()
	rm.size = Vector3(6, 3, 900)
	rail.mesh = rm
	rail.position = Vector3(140, 58, 0)
	rail.material_override = MaterialLibrary.get_mat("concrete_dark")
	sky.add_child(rail)
	for zz in range(-400, 401, 60):
		var pier := MeshInstance3D.new()
		var pm := BoxMesh.new()
		pm.size = Vector3(4, 70, 4)
		pier.mesh = pm
		pier.position = Vector3(140, 22, zz)
		pier.material_override = MaterialLibrary.get_mat("concrete_dark")
		sky.add_child(pier)
	var train := MeshInstance3D.new()
	var trm := BoxMesh.new()
	trm.size = Vector3(4, 3, 120)
	train.mesh = trm
	train.position = Vector3(140, 61, -60)
	train.material_override = MaterialLibrary.get_mat("window_lit_cool")
	train.name = "Train"
	sky.add_child(train)
	# Mid-distance lower-city blocks beyond the street ends (silhouettes)
	for b: Array in [[-60, 0, 30, 18, 40], [-90, 30, 40, 24, 50], [110, -40, 30, 22, 36], [96, 40, 24, 30, 28], [-70, -40, 30, 20, 44]]:
		var mi2 := MeshInstance3D.new()
		var bm2 := BoxMesh.new()
		bm2.size = Vector3(b[2], b[4], b[3])
		mi2.mesh = bm2
		mi2.position = Vector3(b[0], b[4] * 0.5, b[1])
		var m2 := ShaderMaterial.new()
		m2.shader = shader
		m2.set_shader_parameter("lit_fraction", 0.4)
		m2.set_shader_parameter("glass_color", Color(0.06, 0.06, 0.07))
		m2.set_shader_parameter("emission_energy", 0.9)
		m2.set_shader_parameter("seed", 50.0 + b[0])
		mi2.material_override = m2
		sky.add_child(mi2)


func _probes() -> void:
	for p: Array in [[Vector3(14, 4, 0), Vector3(30, 9, 13)], [Vector3(44, 4, 0), Vector3(30, 9, 13)], [Vector3(66, 4, 1.5), Vector3(14, 9, 16)]]:
		var rp := ReflectionProbe.new()
		rp.position = p[0]
		rp.size = p[1]
		rp.update_mode = ReflectionProbe.UPDATE_ONCE
		rp.box_projection = true
		rp.max_distance = 120.0
		add_child(rp)
	for p: Array in [[Vector3(22, 1.8, -10.6), Vector3(11.4, 3.5, 8.8), true], [Vector3(76, 2.2, 0), Vector3(11.4, 4.4, 11.4), true]]:
		var rp := ReflectionProbe.new()
		rp.position = p[0]
		rp.size = p[1]
		rp.interior = p[2]
		rp.box_projection = true
		rp.update_mode = ReflectionProbe.UPDATE_ONCE
		rp.ambient_mode = ReflectionProbe.AMBIENT_COLOR
		rp.ambient_color = Color(0.22, 0.15, 0.1) if p[0].x < 50 else Color(0.16, 0.155, 0.15)
		rp.ambient_color_energy = 0.6 if p[0].x < 50 else 0.75
		add_child(rp)
		# Carve the exterior's blue volumetric haze out of interiors (negative-density fog volume).
		var fv := FogVolume.new()
		fv.position = p[0]
		fv.size = p[1] - Vector3(0.2, 0.0, 0.2)
		fv.shape = RenderingServer.FOG_VOLUME_SHAPE_BOX
		var fm := FogMaterial.new()
		fm.density = -1.0
		fm.edge_fade = 0.05
		fv.material = fm
		add_child(fv)


# --------------------------------------------------------------------------- markers & zones
func _markers() -> void:
	var eye := 1.65
	var m := {
		"spawn": [Vector3(5.0, eye, 0.6), Vector3(20.0, eye, -1.5)],
		"street_main": [Vector3(4.0, 2.2, 1.4), Vector3(40.0, 3.0, -1.5)],
		"market_eye": [Vector3(11.0, eye + 0.12, 0.8), Vector3(17.0, 1.3, 3.2)],
		"skyline": [Vector3(30.0, 1.9, -1.0), Vector3(140.0, 60.0, 30.0)],
		"cafe_entry": [Vector3(22.0, eye + 0.12, 1.2), Vector3(22.0, 2.0, -7.0)],
		"cafe_interior": [Vector3(26.6, eye + 0.12, -7.2), Vector3(19.0, 1.2, -13.0)],
		"annex_exterior": [Vector3(60.0, eye + 0.12, -1.2), Vector3(70.0, 1.8, 1.0)],
		"annex_interior": [Vector3(71.3, eye + 0.12, 3.6), Vector3(80.0, 1.2, -0.5)],
		"terminal": [Vector3(68.8, 1.55, 3.0), Vector3(69.9, 1.45, 3.15)],
		"relay": [Vector3(77.6, 1.5, -0.9), Vector3(79.4, 1.3, 0.0)],
		"walkway": [Vector3(44.0, 3.72 + eye, 5.3), Vector3(66.0, 2.5, 3.0)],
		"material_lab": [Vector3(22.0, 1.4, -3.2), Vector3(18.6, 1.2, -6.0)],
		"return_anchor": [Vector3(18.3, eye + 0.12, -12.6), Vector3(18.3, 1.2, -14.0)],
		"checkpoint": [Vector3(56.0, eye, 0.0), Vector3(40.0, eye, 0.0)],
		"char_stage": [Vector3(22.0, eye, -9.0), Vector3(22.5, 1.2, -12.6)],
	}
	for n: String in m:
		markers[n] = k.marker("M_" + n, m[n][0], m[n][1])


## Area3D zones used by the game (restricted yard/passage/annex, interiors for ambience/rain).
func _zones() -> void:
	var defs := {
		"restricted": [Vector3(73, 2.0, 1.75), Vector3(18, 4.5, 15.5)],
		"annex_interior": [Vector3(76, 2.0, 0), Vector3(11.4, 4.2, 11.4)],
		"cafe_interior": [Vector3(22, 1.7, -10.65), Vector3(11.4, 3.4, 8.7)],
	}
	for n: String in defs:
		var a := Area3D.new()
		a.name = "Zone_" + n
		a.monitorable = false
		a.collision_layer = 0
		a.collision_mask = 2  # player layer
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = defs[n][1]
		cs.shape = bs
		a.add_child(cs)
		a.position = defs[n][0]
		add_child(a)
		zones[n] = a


# ---------------------------------------------------------------------------- data-driven entities
func _spawn_entities(only: Array, skip: Array) -> void:
	var data := GameState.load_json(ENTITIES_PATH)
	for e: Dictionary in data.get("entities", []):
		var t := str(e.get("type", ""))
		if (not only.is_empty() and not only.has(t)) or skip.has(t):
			continue
		var n := EntityFactory.spawn(e, k)
		if n != null:
			entities.add_child(n)


func _navmesh() -> void:
	nav_region = NavigationRegion3D.new()
	nav_region.name = "Navigation"
	var nm := NavigationMesh.new()
	nm.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	nm.geometry_source_geometry_mode = NavigationMesh.SOURCE_GEOMETRY_GROUPS_WITH_CHILDREN
	nm.geometry_source_group_name = &"nav_source"
	nm.agent_radius = 0.5
	nm.agent_height = 1.8
	nm.agent_max_climb = 0.3
	nm.agent_max_slope = 40.0
	nm.cell_size = 0.25
	nm.cell_height = 0.1
	nm.filter_baking_aabb = AABB(Vector3(-2, -1, -16), Vector3(88, 10, 27))
	nav_region.navigation_mesh = nm
	add_child(nav_region)
	nav_region.bake_navigation_mesh(false)


func marker_xform(name: String) -> Transform3D:
	var m: Marker3D = markers.get(name)
	return m.global_transform if m != null else Transform3D.IDENTITY
