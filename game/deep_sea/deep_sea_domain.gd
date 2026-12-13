extends Node3D
## The Civic Exchange (Deep Sea domain, INVENTED_TEST). Foyer plaza with the charter and USHER-7, an
## S-bend colonnade with an impossible transition (seamless teleport to a relay hall hanging 40 m below
## the foyer), and the relay hall with three coupled lane levers and a commit plinth.
## All puzzle state lives in GameState.puzzle / augments.stability; this scene only reflects it.

const ORIGIN := Vector3(2000, 0, 0)
const HALL := Vector3(0, -40, 0)           # relay hall offset from the foyer (local)
const THRESHOLD_X := 4.5                   # teleport line inside the middle leg of the S-bend
const SPAWN := Vector3(0, 1.62, 11.5)
const SPAWN_LOOK := Vector3(0, 1.6, 0)

var k: KitBuilder
var player: Player
var levers: Array[Node3D] = []
var lane_labels: Array[Label3D] = []
var hall_screen: ScreenDisplay
var foyer_screen: ScreenDisplay
var usher: Node3D
var usher_core: MeshInstance3D
var beams: Array[MeshInstance3D] = []
var _in_hall: bool = false
var _t: float = 0.0
var _lights_hall: Array[Light3D] = []

const LANE_COLORS := [Color(0.45, 0.95, 0.85), Color(0.95, 0.75, 0.3), Color(1.0, 0.35, 0.35)]


func _ready() -> void:
	k = KitBuilder.new(self, 7071)
	_foyer()
	_corridor(Vector3.ZERO, true)
	_corridor(HALL, false)
	_hall()
	_usher()
	WorldState.state_changed.connect(sync_from_state)
	sync_from_state()


# ------------------------------------------------------------------------------------------ build
func _foyer() -> void:
	# Floating civic platform; underside visible from the hall below.
	k.box(Vector3(0, -0.6, 3), Vector3(26, 1.2, 26), "civic_stone")
	k.box(Vector3(0, -4.5, 3), Vector3(20, 7.0, 20), "stone_civic", false)
	k.box(Vector3(0, -10.0, 3), Vector3(10, 5.0, 10), "stone_civic", false)
	# Entry arch behind the spawn (the way citizens arrive) and colonnades.
	k.place("civic_arch", Vector3(0, 0, 15.6), 180, {})
	k.collider(Vector3(0, 3, 16.2), Vector3(5, 6, 0.4))
	for x: float in [-10.0, 10.0]:
		for i in 6:
			var z := 13.0 - i * 4.0
			k.place("civic_column", Vector3(x, 0, z), 0, {})
			k.collider(Vector3(x, 2.4, z), Vector3(0.6, 4.8, 0.6))
		k.box(Vector3(x, 4.95, -7.0 + 10.0), Vector3(1.0, 0.3, 22), "stone_civic", false)
	for p: Vector3 in [Vector3(-6, 0, 8), Vector3(6, 0, 8), Vector3(-6, 0, 2), Vector3(6, 0, 2)]:
		k.place("civic_bench", p, 90 if p.x < 0 else -90, {})
		k.collider(p + Vector3(0, 0.25, 0), Vector3(0.5, 0.5, 2.0))
	# Charter plaque (target lane table) facing the spawn.
	k.place("plaque_frame", Vector3(-3.0, 0, -6.0), 0, {})
	k.box(Vector3(-3.0, 0.7, -6.25), Vector3(2.0, 1.4, 0.4), "stone_civic")
	k.box(Vector3(-3.0, 1.5, -6.06), Vector3(1.9, 1.3, 0.08), "stone_civic", false)
	k.sign("charter", Vector2(1.6, 1.0), Vector3(-3.0, 1.5, -6.0 + 0.012), 0, 0.6)
	# Live lane mirror next to the charter.
	foyer_screen = ScreenDisplay.new()
	add_child(foyer_screen)
	foyer_screen.setup(Vector2(1.9, 1.1), Vector2i(640, 370), 1.6)
	foyer_screen.position = Vector3(3.0, 1.6, -6.0 + 0.05)
	k.box(Vector3(3.0, 0.7, -6.25), Vector3(2.0, 1.4, 0.4), "stone_civic")
	k.box(Vector3(3.0, 1.6, -6.03), Vector3(2.05, 1.25, 0.04), "bronze", false)
	# Corridor mouth arch at the north edge of the foyer.
	k.place("civic_arch", Vector3(0, 0, -9.95), 0, {})
	k.box(Vector3(-6.5, 2.5, -10.4), Vector3(9, 5, 0.8), "brick_civic")
	k.box(Vector3(6.5, 2.5, -10.4), Vector3(9, 5, 0.8), "brick_civic")
	# Jack-out beacon near spawn.
	_beacon(Vector3(3.5, 0, 12.0))
	# Soft key lights.
	k.omni(Vector3(0, 6, 4), Color(0.45, 0.9, 1.0), 2.5, 22.0, true)
	k.omni(Vector3(0, 3, -6), Color(0.6, 1.0, 0.95), 1.6, 10.0)
	# Light shafts (visual only).
	for x: float in [-6.0, 0.0, 6.0]:
		beams.append(_beam(Vector3(x, 14, -2 + absf(x) * 0.5), 0.8, 28.0))
	# Floating data motes.
	add_child(_motes(Vector3(0, 4, 2), Vector3(14, 5, 14), 600))
	# Distant drifting archive fragments: layered silhouettes that give the void depth and scale.
	add_child(_fragments(Vector3(0, -6, 0), 70, 24.0, 90.0, 7))


func _corridor(base: Vector3, foyer_side: bool) -> void:
	# S-bend: leg1 north (x 0, z -10 → -16), leg2 east (z -17.5, x 0 → 9), leg3 north (x 9, z -19 → -25).
	var floor_y := -0.3
	var h := 4.2
	var cells := [Vector2(0, -11.5), Vector2(0, -14.5), Vector2(0, -17.5), Vector2(3, -17.5), Vector2(6, -17.5),
		Vector2(9, -17.5), Vector2(9, -20.5), Vector2(9, -23.5)]
	for c: Vector2 in cells:
		k.box(base + Vector3(c.x, floor_y, c.y), Vector3(3.0, 0.6, 3.0), "civic_stone")
		k.box(base + Vector3(c.x, h + 0.2, c.y), Vector3(3.0, 0.4, 3.0), "stone_civic")
	var walls := [
		[Vector3(-1.7, 0, -14.7), Vector3(0.4, h, 9.4)],    # leg1 west + corner 1 west
		[Vector3(1.7, 0, -12.8), Vector3(0.4, h, 5.6)],     # leg1 east
		[Vector3(6.2, 0, -15.8), Vector3(9.4, h, 0.4)],     # leg2 + corner 2, +Z side
		[Vector3(2.8, 0, -19.2), Vector3(9.4, h, 0.4)],     # leg2 + corner 1, -Z side
		[Vector3(10.7, 0, -21.05), Vector3(0.4, h, 10.9)],  # corner 2 + leg3 east
		[Vector3(7.3, 0, -22.75), Vector3(0.4, h, 7.5)],    # leg3 west
	]
	for w: Array in walls:
		var p: Vector3 = w[0]
		var s: Vector3 = w[1]
		k.box(base + p + Vector3(0, s.y * 0.5, 0), s, "brick_civic")
	# Pilasters and sconces repeat identically in both copies (seamless teleport depends on it).
	for c: Vector2 in cells:
		k.omni(base + Vector3(c.x, 3.6, c.y), Color(0.55, 0.95, 1.0), 0.9, 5.0)
	k.place("civic_arch", base + Vector3(9, 0, -25.0), 0, {})
	if not foyer_side:
		# The hall copy's leg1 is never reachable (crossing back teleports): cap it.
		k.box(base + Vector3(0, h * 0.5, -10.2), Vector3(3.4, h, 0.4), "brick_civic")
	else:
		k.box(base + Vector3(9, h * 0.5, -25.4), Vector3(3.4, h, 0.4), "brick_civic")


func _hall() -> void:
	var b := HALL
	k.box(b + Vector3(9, -0.6, -36), Vector3(26, 1.2, 22), "civic_stone")
	k.box(b + Vector3(9, -5.0, -36), Vector3(18, 8.0, 14), "stone_civic", false)
	for i in 3:
		var x := 3.0 + i * 6.0
		var console := Node3D.new()
		console.position = b + Vector3(x, 0, -38)
		add_child(console)
		k.place("domain_console", Vector3.ZERO, 0, {}, console)
		EntityFactory.solid(console, Vector3(0.7, 1.1, 0.6), Vector3(0, 0.55, 0), false)
		var pivot := Node3D.new()
		pivot.position = Vector3(0, 1.12, 0.12)
		console.add_child(pivot)
		k.place("domain_lever", Vector3.ZERO, 0, {}, pivot)
		levers.append(pivot)
		var lab := Label3D.new()
		lab.font_size = 48
		lab.pixel_size = 0.005
		lab.position = Vector3(0, 2.0, 0.0)
		lab.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
		lab.outline_size = 10
		console.add_child(lab)
		lane_labels.append(lab)
		var area := Interactable.new()
		console.add_child(area)
		var lane := i
		area.setup("domain.lever_%d" % i, "Lane lever %s" % ["A", "B", "C"][i], Vector3(1.0, 1.6, 1.2), Vector3(0, 0.9, 0.4))
		area.prompt_fn = func() -> String:
			return "Pull lever %s (−%d stability)" % [["A", "B", "C"][lane], int(DomainPuzzle.MOVE_COST)]
		area.actions_fn = func() -> Array: return [{"id": "pull", "label": "Pull", "enabled": not WorldState.state.puzzle.solved}]
		area.perform_fn = func(_a: String, _actor: Node) -> Dictionary: return _pull(lane)
		area.scan_fn = func() -> String:
			var p := WorldState.state.puzzle
			var drives: Array = DomainPuzzle.COUPLING[lane]
			return "Lever %s · drives lane%s %s" % [["A", "B", "C"][lane], "s" if drives.size() > 1 else "", " + ".join(drives.map(func(j: int) -> String: return ["A", "B", "C"][j]))]
		k.omni(b + Vector3(x, 3.0, -37), Color(0.5, 0.95, 1.0), 1.4, 7.0)
	# Commit plinth.
	var plinth := Node3D.new()
	plinth.position = b + Vector3(9, 0, -32)
	add_child(plinth)
	k.box(Vector3(0, 0.5, 0), Vector3(1.2, 1.0, 1.2), "stone_civic", false, plinth)
	k.box(Vector3(0, 1.03, 0), Vector3(0.9, 0.06, 0.9), "bronze", false, plinth)
	k.box(Vector3(0, 1.07, 0), Vector3(0.6, 0.02, 0.6), "domain_glow", false, plinth)
	EntityFactory.solid(plinth, Vector3(1.2, 1.0, 1.2), Vector3(0, 0.5, 0), false)
	var ca := Interactable.new()
	plinth.add_child(ca)
	ca.setup("domain.commit", "Commit lane table", Vector3(1.6, 1.4, 1.6), Vector3(0, 0.7, 0))
	ca.prompt_fn = func() -> String: return "Commit lane table to the relay (−%d stability)" % int(DomainPuzzle.COMMIT_COST)
	ca.actions_fn = func() -> Array: return [{"id": "commit", "label": "Commit", "enabled": not WorldState.state.puzzle.solved}]
	ca.perform_fn = func(_a: String, _actor: Node) -> Dictionary: return _commit()
	# Big lane-table screen on the north edge.
	hall_screen = ScreenDisplay.new()
	add_child(hall_screen)
	hall_screen.setup(Vector2(7.0, 3.0), Vector2i(1050, 450), 1.8)
	hall_screen.position = b + Vector3(9, 3.2, -45.5)
	k.box(b + Vector3(9, 3.2, -45.7), Vector3(7.4, 3.4, 0.3), "stone_civic")
	k.box(b + Vector3(9, 0.9, -45.7), Vector3(2, 1.8, 0.8), "stone_civic")
	for x: float in [-2.0, 20.0]:
		for z: float in [-28.0, -36.0, -44.0]:
			k.place("civic_column", b + Vector3(x, 0, z), 0, {})
			k.collider(b + Vector3(x, 2.4, z), Vector3(0.6, 4.8, 0.6))
	_beacon(b + Vector3(16, 0, -29))
	var l := k.omni(b + Vector3(9, 7, -36), Color(0.45, 0.85, 1.0), 3.0, 24.0, true)
	_lights_hall.append(l)
	add_child(_motes(b + Vector3(9, 4, -36), Vector3(14, 5, 12), 500))
	add_child(_fragments(b + Vector3(9, 0, -36), 50, 26.0, 85.0, 11))
	for x: float in [3.0, 9.0, 15.0]:
		beams.append(_beam(b + Vector3(x, 12, -38), 0.5, 22.0))
	# Guard rails of light at platform edges (readability of the void edge).
	for z: float in [-25.2, -46.8]:
		k.box(b + Vector3(9, 0.03, z), Vector3(26, 0.06, 0.08), "domain_glow", false)
	for x: float in [-3.9, 21.9]:
		k.box(b + Vector3(x, 0.03, -36), Vector3(0.08, 0.06, 22), "domain_glow", false)
	# Invisible edge walls (no falling into the void).
	k.collider(b + Vector3(9, 2, -47.3), Vector3(27, 4, 0.4))
	k.collider(b + Vector3(-4.3, 2, -36), Vector3(0.4, 4, 23))
	k.collider(b + Vector3(22.3, 2, -36), Vector3(0.4, 4, 23))
	k.collider(b + Vector3(1.5, 2, -24.9), Vector3(13, 4, 0.4))
	k.collider(b + Vector3(16.5, 2, -24.9), Vector3(11, 4, 0.4))
	k.collider(Vector3(-13.3, 2, 3), Vector3(0.4, 4, 26))
	k.collider(Vector3(13.3, 2, 3), Vector3(0.4, 4, 26))
	k.collider(Vector3(0, 2, 16.6), Vector3(27, 4, 0.4))


func _usher() -> void:
	usher = Node3D.new()
	usher.name = "USHER-7"
	usher.position = Vector3(-4.5, 0, 0.5)
	usher.rotation_degrees.y = 35
	add_child(usher)
	# Original construct: stacked bronze rings around a glowing core, faceted mask, no limbs.
	var core := MeshInstance3D.new()
	var cm := CapsuleMesh.new()
	cm.radius = 0.16
	cm.height = 1.3
	core.mesh = cm
	core.position = Vector3(0, 1.35, 0)
	core.material_override = MaterialLibrary.get_mat("domain_glow")
	usher.add_child(core)
	usher_core = core
	for i in 5:
		var ring := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = 0.24 - i * 0.012
		tm.outer_radius = 0.3 - i * 0.012
		tm.rings = 24
		tm.ring_segments = 8
		ring.mesh = tm
		ring.position = Vector3(0, 0.85 + i * 0.26, 0)
		ring.rotation_degrees = Vector3(8 * (i % 2 * 2 - 1), 0, 0)
		ring.material_override = MaterialLibrary.get_mat("bronze")
		ring.name = "Ring%d" % i
		usher.add_child(ring)
	var mask := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.17
	sm.height = 0.36
	sm.radial_segments = 8
	sm.rings = 4
	mask.mesh = sm
	mask.position = Vector3(0, 2.22, 0.02)
	mask.scale = Vector3(0.9, 1.15, 0.8)
	mask.material_override = MaterialLibrary.get_mat("bronze")
	usher.add_child(mask)
	for s: float in [-1.0, 1.0]:
		var eye := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.06, 0.015, 0.02)
		eye.mesh = bm
		eye.position = Vector3(s * 0.055, 2.25, 0.15)
		eye.material_override = MaterialLibrary.get_mat("led_teal")
		usher.add_child(eye)
	var lamp := OmniLight3D.new()
	lamp.position = Vector3(0, 1.6, 0.4)
	lamp.light_color = Color(0.5, 1.0, 0.95)
	lamp.light_energy = 1.2
	lamp.omni_range = 4.0
	usher.add_child(lamp)
	EntityFactory.solid(usher, Vector3(0.7, 2.4, 0.7), Vector3(0, 1.2, 0), false)
	var area := Interactable.new()
	usher.add_child(area)
	area.setup("npc.usher_7", "USHER-7", Vector3(1.0, 2.4, 1.0), Vector3(0, 1.2, 0))
	area.dialogue_path = "res://data/dialogue/usher.json"
	area.speaker_node = usher
	area.prompt_fn = func() -> String: return "Speak with USHER-7"
	area.scan_fn = func() -> String: return "USHER-7 · civic construct · read-only"
	area.anchor = Vector3(0, 2.7, 0)


func _beacon(p: Vector3) -> void:
	var n := Node3D.new()
	n.position = p
	add_child(n)
	k.box(Vector3(0, 0.45, 0), Vector3(0.5, 0.9, 0.5), "stone_civic", true, n)
	var orb := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.18
	sm.height = 0.36
	orb.mesh = sm
	orb.position = Vector3(0, 1.15, 0)
	orb.material_override = MaterialLibrary.get_mat("led_amber")
	n.add_child(orb)
	var area := Interactable.new()
	n.add_child(area)
	area.setup("domain.exit", "Exit beacon", Vector3(0.9, 1.6, 0.9), Vector3(0, 0.8, 0))
	area.prompt_fn = func() -> String: return "Jack out — return to the booth"
	area.actions_fn = func() -> Array: return [{"id": "exit", "label": "Jack out", "enabled": true}]
	area.perform_fn = func(_a: String, _actor: Node) -> Dictionary:
		SceneRouter.return_to_physical("")
		return {"ok": true, "message": ""}


var _beam_mat: ShaderMaterial

## Additive light shaft. Fades at the silhouette (view-angle falloff) and toward both ends so the
## cylinder never shows a hard edge — it should read as light in water, not as a glass tube. fog_disabled matters:
## fog is mixed into additive fragments too, which would add a flat fog-coloured slab over the whole footprint.
func _beam_material() -> ShaderMaterial:
	if _beam_mat != null:
		return _beam_mat
	var sh := Shader.new()
	sh.code = """shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
uniform vec3 tint : source_color = vec3(0.25, 0.7, 0.75);
uniform float strength = 0.07;
varying float v_t;
void vertex() { v_t = UV.y; }
void fragment() {
	float facing = abs(dot(normalize(NORMAL), normalize(VIEW)));
	float rim = pow(facing, 2.5);
	float ends = smoothstep(0.0, 0.25, v_t) * smoothstep(1.0, 0.6, v_t);
	ALBEDO = tint * strength * rim * ends;
}
"""
	_beam_mat = ShaderMaterial.new()
	_beam_mat.shader = sh
	return _beam_mat


func _beam(top: Vector3, r: float, length: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = r
	cm.bottom_radius = r * 1.6
	cm.height = length
	cm.cap_top = false
	cm.cap_bottom = false
	mi.mesh = cm
	mi.material_override = _beam_material()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = top - Vector3(0, length * 0.5, 0)
	add_child(mi)
	return mi


func _fragments(center: Vector3, count: int, r_min: float, r_max: float, seed_: int) -> Node3D:
	var root := Node3D.new()
	root.name = "Fragments"
	root.position = center
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_
	var body := StandardMaterial3D.new()
	body.albedo_color = Color(0.02, 0.06, 0.08)
	body.roughness = 0.4
	body.metallic = 0.3
	var edge := StandardMaterial3D.new()
	edge.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	edge.albedo_color = Color(0.35, 0.95, 0.9)
	var mm_body := MultiMesh.new()
	mm_body.transform_format = MultiMesh.TRANSFORM_3D
	mm_body.mesh = BoxMesh.new()
	mm_body.instance_count = count
	var mm_edge := MultiMesh.new()
	mm_edge.transform_format = MultiMesh.TRANSFORM_3D
	mm_edge.mesh = BoxMesh.new()
	mm_edge.instance_count = count
	for i in count:
		var pos := Vector3.ZERO
		for attempt in 20:
			var a := rng.randf() * TAU
			var r := rng.randf_range(r_min, r_max)
			pos = Vector3(cos(a) * r, rng.randf_range(-30.0, 26.0), sin(a) * r)
			var l := center + pos
			# Keep clear of the walkable space: foyer platform, S-bend corridor and the relay hall below it.
			var in_foyer := absf(l.x) < 19.0 and l.z > -16.0 and l.z < 22.0
			var in_path := l.x > -10.0 and l.x < 24.0 and l.z > -54.0 and l.z <= -16.0
			if not in_foyer and not in_path:
				break
		var sz := Vector3(rng.randf_range(2.0, 9.0), rng.randf_range(0.3, 1.6), rng.randf_range(2.0, 7.0))
		var basis := Basis.from_euler(Vector3(rng.randf_range(-0.4, 0.4), rng.randf() * TAU, rng.randf_range(-0.3, 0.3)))
		mm_body.set_instance_transform(i, Transform3D(basis.scaled_local(sz), pos))
		# A thin lit seam along one edge of each slab.
		var seam := Transform3D(basis.scaled_local(Vector3(sz.x * 1.002, 0.14, 0.14)), pos + basis * Vector3(0, sz.y * 0.5, sz.z * 0.5))
		mm_edge.set_instance_transform(i, seam)
	for pair: Array in [[mm_body, body], [mm_edge, edge]]:
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = pair[0]
		mmi.material_override = pair[1]
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mmi)
	return root


func _motes(center: Vector3, extents: Vector3, amount: int) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = amount
	p.lifetime = 8.0
	p.preprocess = 8.0
	p.position = center
	p.visibility_aabb = AABB(-extents * 1.2, extents * 2.4)
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = extents
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 30.0
	pm.initial_velocity_min = 0.05
	pm.initial_velocity_max = 0.25
	pm.gravity = Vector3.ZERO
	pm.scale_min = 0.5
	pm.scale_max = 1.4
	p.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(0.025, 0.025)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.albedo_color = Color(0.6, 1.0, 0.95)
	m.emission_enabled = true
	m.emission = Color(0.5, 1.0, 0.95)
	m.emission_energy_multiplier = 3.0
	q.material = m
	p.draw_pass_1 = q
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return p


# ------------------------------------------------------------------------------------- gameplay
func _pull(lane: int) -> Dictionary:
	var s := WorldState.state
	var r := s.domain_pull_lever(lane)
	if not r.ok:
		return {"ok": false, "message": "The lever will not move (%s)." % r.get("reason", "")}
	var t := create_tween()
	t.tween_property(levers[lane], "rotation:x", deg_to_rad(55), 0.18)
	t.tween_property(levers[lane], "rotation:x", 0.0, 0.35)
	if r.ejected:
		SceneRouter.return_to_physical("ejected")
		return {"ok": true, "message": ""}
	s.state_changed.emit()
	return {"ok": true, "message": "Lane table: %s · stability %d%%" % [_lanes_text(), int(s.augments.stability)]}


func _commit() -> Dictionary:
	var s := WorldState.state
	var r := s.domain_commit()
	if r.get("ejected", false):
		SceneRouter.return_to_physical("ejected")
		return {"ok": false, "message": ""}
	if r.ok:
		s.state_changed.emit()
		return {"ok": true, "message": "Lane table committed. Relay VELA-07 restored from the domain."}
	match str(r.get("reason", "")):
		"charter_mismatch":
			s.state_changed.emit()
			return {"ok": false, "message": "The relay rejects the table — it does not match the charter. (−%d stability)" % int(DomainPuzzle.MOVE_COST)}
		"insufficient_stability":
			return {"ok": false, "message": "Not enough stability to commit. Jack out to reset."}
	return {"ok": false, "message": "Commit refused (%s)." % r.get("reason", "")}


func _lanes_text() -> String:
	var p := WorldState.state.puzzle
	return " · ".join(["A " + p.lane_name(0), "B " + p.lane_name(1), "C " + p.lane_name(2)])


func sync_from_state() -> void:
	var s := WorldState.state
	var p := s.puzzle
	var solved := s.network.is_restored(GameState.RELAY_ID)
	for i in 3:
		var ok: bool = p.lanes[i] == DomainPuzzle.TARGET[i]
		lane_labels[i].text = "LANE %s\n%s" % [["A", "B", "C"][i], p.lane_name(i)]
		lane_labels[i].modulate = LANE_COLORS[p.lanes[i]]
		lane_labels[i].outline_modulate = Color(0, 0, 0, 0.8) if ok else Color(0.4, 0.0, 0.0, 0.9)
	var lines: Array = []
	for i in 3:
		var ok2: bool = p.lanes[i] == DomainPuzzle.TARGET[i]
		lines.append("LANE %s   %-8s  charter %-8s %s" % [["A", "B", "C"][i], p.lane_name(i), DomainPuzzle.STATE_NAMES[DomainPuzzle.TARGET[i]], "✓" if ok2 else "✗"])
	lines.append("")
	lines.append("Stability %d%%   ·   pulls %d   ·   %s" % [int(s.augments.stability), p.moves, "COMMITTED" if solved else "uncommitted"])
	var accent := Color(0.42, 0.88, 0.82) if solved else Color(0.95, 0.68, 0.22)
	hall_screen.set_content("RELAY VELA-07 · LANE TABLE", lines, "levers: A drives A+B · B drives B+C · C drives C", accent)
	foyer_screen.set_content("CIVIC EXCHANGE · STATUS", [
		"Service: %s" % ("ONLINE" if solved else "DEGRADED"),
		"Public traffic: %s" % ("arriving" if solved else "dropped at lane B"),
		"Relay hall: through the long arch",
		"Stability: %d%%" % int(s.augments.stability)], "read the charter on the left", accent)
	if usher_core != null:
		(usher_core.material_override as StandardMaterial3D).emission_energy_multiplier = 4.0 if solved else 2.5


func on_enter(p: Player) -> void:
	player = p
	_in_hall = false
	p.look_from(to_global(SPAWN), to_global(SPAWN_LOOK))
	sync_from_state()


func on_exit() -> void:
	player = null


func _physics_process(dt: float) -> void:
	_t += dt
	if usher != null:
		usher.position.y = sin(_t * 1.1) * 0.06
		for i in 5:
			var r := usher.get_node_or_null("Ring%d" % i) as Node3D
			if r != null:
				r.rotation.y = _t * (0.4 + i * 0.13) * (1 if i % 2 == 0 else -1)
	if player == null:
		return
	var lp := to_local(player.global_position)
	# Impossible transition: crossing the line in the S-bend's middle leg moves you between the identical
	# corridor copies (foyer ↔ hall 40 m below). Velocity and view are preserved — no fade, no load.
	if not _in_hall and lp.y > -5.0 and lp.z < -16.0 and lp.z > -19.0 and lp.x > THRESHOLD_X:
		player.global_position += HALL
		player.reset_physics_interpolation()
		_in_hall = true
		WorldState.state.set_flag("found_hall", true)
	elif _in_hall and lp.y < -30.0 and lp.z < -16.0 and lp.z > -19.0 and lp.x < THRESHOLD_X:
		player.global_position -= HALL
		player.reset_physics_interpolation()
		_in_hall = false
	# Safety net: anything falling into the void returns to the foyer.
	if lp.y < -70.0:
		player.look_from(to_global(SPAWN), to_global(SPAWN_LOOK))
		_in_hall = false
