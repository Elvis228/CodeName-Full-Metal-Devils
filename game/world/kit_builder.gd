class_name KitBuilder
extends RefCounted
## Helper used by level scripts to place kit GLBs, build box geometry with matching collision proxies,
## and add lights/signs. Render meshes never become colliders: every collider is an explicit box.

const MODELS := "res://assets/runtime/models/"
const LAYER_SEE_THROUGH := 16

static var _scenes: Dictionary = {}

var root: Node3D
var body: StaticBody3D          # all static collision proxies (also the navmesh source)
var see_body: StaticBody3D      # see-through blockers (fences, grilles): block movement, not sight (layer 16)
var bound_body: StaticBody3D    # level boundaries: block like walls, never an edge for parkour (group no_climb)
var bound_see_body: StaticBody3D  # boundary fences: see-through and never climbable
var geo: Node3D                 # static render geometry
var props: Node3D
var lights: Node3D
var rng := RandomNumberGenerator.new()
var shadow_budget: int = 6      # max shadow-casting local lights per level
var stats := {"glb": 0, "boxes": 0, "colliders": 0, "lights": 0, "shadow_lights": 0}


func _init(level_root: Node3D, seed: int = 2207) -> void:
	root = level_root
	rng.seed = seed
	body = StaticBody3D.new()
	body.name = "StaticCollision"
	body.add_to_group("nav_source")
	root.add_child(body)
	see_body = StaticBody3D.new()
	see_body.name = "SeeThroughCollision"
	see_body.collision_layer = LAYER_SEE_THROUGH
	see_body.collision_mask = 0
	see_body.add_to_group("nav_source")
	root.add_child(see_body)
	bound_body = StaticBody3D.new()
	bound_body.name = "BoundaryCollision"
	bound_body.collision_mask = 0
	bound_see_body = StaticBody3D.new()
	bound_see_body.name = "BoundarySeeThroughCollision"
	bound_see_body.collision_layer = LAYER_SEE_THROUGH
	bound_see_body.collision_mask = 0
	for b: StaticBody3D in [bound_body, bound_see_body]:
		b.add_to_group("nav_source")
		b.add_to_group("no_climb")
		root.add_child(b)
	geo = _group("Geometry")
	props = _group("Props")
	lights = _group("Lights")


func _group(n: String) -> Node3D:
	var g := Node3D.new()
	g.name = n
	root.add_child(g)
	return g


static func scene(asset: String) -> PackedScene:
	if not _scenes.has(asset):
		_scenes[asset] = load(MODELS + asset + ".glb")
	return _scenes[asset]


## Place a kit asset. rot_y in degrees. overrides: slot -> MaterialLibrary name.
func place(asset: String, pos: Vector3, rot_y: float = 0.0, overrides: Dictionary = {}, parent: Node3D = null, scl: Vector3 = Vector3.ONE) -> Node3D:
	var ps := scene(asset)
	if ps == null:
		push_error("KitBuilder: missing asset %s" % asset)
		return Node3D.new()
	var n: Node3D = ps.instantiate()
	n.position = pos
	n.rotation_degrees.y = rot_y
	n.scale = scl
	(parent if parent != null else props).add_child(n)
	MaterialLibrary.apply(n, overrides)
	stats.glb += 1
	return n


## Collision-only box (centre + size), optionally rotated about Y (degrees) or X.
func collider(center: Vector3, size: Vector3, rot: Vector3 = Vector3.ZERO) -> CollisionShape3D:
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	cs.position = center
	cs.rotation_degrees = rot
	body.add_child(cs)
	stats.colliders += 1
	return cs


## Collider that blocks movement but not guard line of sight (chain-link fences).
func collider_see(center: Vector3, size: Vector3, rot: Vector3 = Vector3.ZERO) -> CollisionShape3D:
	var cs := collider(center, size, rot)
	body.remove_child(cs)
	see_body.add_child(cs)
	return cs


## Level-boundary collider: blocks movement like any wall, but parkour never treats it as an edge
## (Locomotion.is_no_climb). Mark it in the world too (razor_wire) so the rule is readable.
func collider_bound(center: Vector3, size: Vector3, see_through: bool = false, rot: Vector3 = Vector3.ZERO) -> CollisionShape3D:
	var cs := collider(center, size, rot)
	body.remove_child(cs)
	(bound_see_body if see_through else bound_body).add_child(cs)
	return cs


## Concertina razor wire along the top of a boundary, from `a` to `b` (both at the wire's base): one MultiMesh of
## tilted rings, so the "not climbable" rule is visible.
func razor_wire(a: Vector3, b: Vector3, radius: float = 0.2) -> MultiMeshInstance3D:
	var run := b - a
	var len := run.length()
	var n := maxi(2, int(len / 0.22))
	var ring := TorusMesh.new()
	ring.inner_radius = radius - 0.012
	ring.outer_radius = radius
	ring.rings = 18
	ring.ring_segments = 4
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = ring
	mm.instance_count = n
	var along := run / len
	# TorusMesh lies in XZ (axis Y); turn its axis onto the wire, then tilt every other ring for the concertina look.
	var base := Basis(Quaternion(Vector3.UP, along))
	for i in n:
		var t := (float(i) + 0.5) / float(n)
		var tilt := Basis(Vector3.RIGHT, deg_to_rad(18.0 if i % 2 == 0 else -18.0))
		mm.set_instance_transform(i, Transform3D(base * tilt, a + run * t + Vector3.UP * radius))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = MaterialLibrary.get_mat("steel_brushed")
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.name = "RazorWire"
	geo.add_child(mi)
	return mi


## Render box (+ collider unless collide=false). mat: MaterialLibrary name or "ground:<kind>".
func box(center: Vector3, size: Vector3, mat: String, collide: bool = true, parent: Node3D = null, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.position = center
	mi.rotation_degrees = rot
	if mat.begins_with("ground:"):
		mi.material_override = MaterialLibrary.ground(mat.substr(7))
	else:
		mi.material_override = MaterialLibrary.get_mat(mat)
	(parent if parent != null else geo).add_child(mi)
	stats.boxes += 1
	if collide:
		if parent != null:
			# Parent-relative geometry: give it its own body under the parent so the collider follows the
			# parent's transform (the shared static body lives in the kit root's frame).
			var sb := StaticBody3D.new()
			sb.collision_layer = body.collision_layer
			sb.collision_mask = 0
			sb.add_to_group("nav_source")
			parent.add_child(sb)
			var cs := CollisionShape3D.new()
			var bs := BoxShape3D.new()
			bs.size = size
			cs.shape = bs
			cs.position = center
			cs.rotation_degrees = rot
			sb.add_child(cs)
			stats.colliders += 1
		else:
			collider(center, size, rot)
	return mi


func box_mm(mn: Vector3, mx: Vector3, mat: String, collide: bool = true, parent: Node3D = null) -> MeshInstance3D:
	return box((mn + mx) * 0.5, mx - mn, mat, collide, parent)


## Axis-aligned wall with rectangular openings and two material skins.
## axis "x": wall runs along X at z=c, thickness t spans [c - t*(side<0?1:0) ...]. For simplicity the wall
## occupies [c - t/2, c + t/2]; skin_out faces +normal_sign side.
## openings: Array of [start_along, end_along, bottom, top] in world units along the wall axis.
func wall(axis: String, c: float, a0: float, a1: float, y0: float, y1: float, t: float, mat_out: String, mat_in: String, out_sign: float, openings: Array = []) -> void:
	var cuts: Array = openings.duplicate()
	cuts.sort_custom(func(p, q): return p[0] < q[0])
	var segs: Array = []  # [a0, a1, y0, y1]
	var cursor := a0
	for o: Array in cuts:
		if o[0] > cursor:
			segs.append([cursor, o[0], y0, y1])
		if o[2] > y0:
			segs.append([o[0], o[1], y0, o[2]])
		if o[3] < y1:
			segs.append([o[0], o[1], o[3], y1])
		cursor = o[1]
	if cursor < a1:
		segs.append([cursor, a1, y0, y1])
	for s: Array in segs:
		var la: float = s[1] - s[0]
		var h: float = s[3] - s[2]
		var mid_a: float = (s[0] + s[1]) * 0.5
		var mid_y: float = (s[2] + s[3]) * 0.5
		for skin in 2:
			var off := (t * 0.25) * (1.0 if skin == 0 else -1.0) * out_sign
			var m := mat_out if skin == 0 else mat_in
			var center := Vector3(mid_a, mid_y, c + off) if axis == "x" else Vector3(c + off, mid_y, mid_a)
			var size := Vector3(la, h, t * 0.5) if axis == "x" else Vector3(t * 0.5, h, la)
			box(center, size, m, false)
		var cc := Vector3(mid_a, mid_y, c) if axis == "x" else Vector3(c, mid_y, mid_a)
		var cz := Vector3(la, h, t) if axis == "x" else Vector3(t, h, la)
		collider(cc, cz)


func omni(pos: Vector3, color: Color, energy: float, rng_m: float, shadow: bool = false, size: float = 0.1) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.position = pos
	l.light_color = color
	l.light_energy = energy
	l.omni_range = rng_m
	l.omni_attenuation = 1.4
	l.light_size = size
	if shadow and stats.shadow_lights < shadow_budget:
		l.shadow_enabled = true
		l.shadow_blur = 1.5
		stats.shadow_lights += 1
	lights.add_child(l)
	stats.lights += 1
	return l


func spot(pos: Vector3, look_at_pos: Vector3, color: Color, energy: float, rng_m: float, angle: float, shadow: bool = false) -> SpotLight3D:
	var l := SpotLight3D.new()
	lights.add_child(l)
	l.position = pos
	l.look_at_from_position(pos, look_at_pos, Vector3.UP if absf((look_at_pos - pos).normalized().y) < 0.99 else Vector3.FORWARD)
	l.light_color = color
	l.light_energy = energy
	l.spot_range = rng_m
	l.spot_angle = angle
	l.spot_attenuation = 1.2
	if shadow and stats.shadow_lights < shadow_budget:
		l.shadow_enabled = true
		stats.shadow_lights += 1
	stats.lights += 1
	return l


## Textured sign quad (faces +Z before rotation).
func sign(tex_name: String, size: Vector2, pos: Vector3, rot_y: float, emissive: float = 0.0, parent: Node3D = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = size
	mi.mesh = q
	mi.material_override = MaterialLibrary.sign_mat(tex_name, emissive)
	mi.position = pos
	mi.rotation_degrees.y = rot_y
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	(parent if parent != null else props).add_child(mi)
	return mi


func marker(name: String, pos: Vector3, look: Vector3) -> Marker3D:
	var m := Marker3D.new()
	m.name = name
	root.add_child(m)
	m.position = pos
	m.look_at_from_position(pos, look, Vector3.UP)
	return m
