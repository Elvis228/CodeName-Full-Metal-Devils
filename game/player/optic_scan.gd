class_name OpticScan
extends Node
## Optic scan as a cyberware effect, not an animation: a depth-reading pulse sweeps out from the player and each
## point of interest lights up (rim overlay on its meshes, a bracket on the HUD) as the wavefront reaches it.
## What the scan can see comes from the ocular firmware tier (data/deck.json "optics", DeckModel.optics()):
##   tier 1 — devices in line of sight; tier 2 — people too, and through walls; tier 3 — details and network links.
## Contacts are plain dictionaries so routes and the HUD (ui/scan_hud.gd) read the same data.

const PULSE_SPEED := 30.0   # m/s wavefront
const RING_WIDTH := 2.2
const LOS_EVERY := 0.25
const C_DEVICE := Color(0.35, 1.0, 0.9)
const C_PERSON := Color(1.0, 0.72, 0.3)
const C_EVIDENCE := Color(1.0, 0.86, 0.35)

static var _rim_mats: Dictionary = {}

var player: Node3D
var cam: Camera3D
var pulse: MeshInstance3D
var pulse_mat: ShaderMaterial
var optics: Dictionary = {}
var contacts: Array[Dictionary] = []
var links: Array = []         # [[contact index a, contact index b], ...] (tier 3)
var active: bool = false
var t: float = 0.0
var origin: Vector3 = Vector3.ZERO
var _los_t: float = 0.0
var _overlaid: Array[MeshInstance3D] = []


func setup(p: Node3D, camera: Camera3D) -> void:
	player = p
	cam = camera
	pulse = MeshInstance3D.new()
	pulse.name = "ScanPulse"
	var q := QuadMesh.new()
	q.size = Vector2(2, 2)
	pulse.mesh = q
	pulse_mat = ShaderMaterial.new()
	pulse_mat.shader = load("res://player/scan_pulse.gdshader")
	pulse.material_override = pulse_mat
	pulse.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pulse.custom_aabb = AABB(Vector3(-5000, -5000, -5000), Vector3(10000, 10000, 10000))
	pulse.position = Vector3(0, 0, -0.5)
	pulse.visible = false
	cam.add_child(pulse)


## Starts a pulse from the eye. Gathers every contact the firmware allows.
func start(o: Dictionary, eye: Vector3) -> int:
	stop()
	optics = o
	origin = eye
	t = 0.0
	active = true
	_gather(eye)
	pulse.visible = true
	pulse_mat.set_shader_parameter("origin", origin)
	pulse_mat.set_shader_parameter("max_range", float(o.get("range", 16.0)))
	_update_pulse()
	return contacts.size()


func stop() -> void:
	active = false
	for mi in _overlaid:
		if is_instance_valid(mi):
			mi.material_overlay = null
	_overlaid.clear()
	contacts.clear()
	links.clear()
	if pulse != null:
		pulse.visible = false


func revealed_count() -> int:
	var n := 0
	for c in contacts:
		if c.revealed:
			n += 1
	return n


func count_kind(kind: String) -> int:
	var n := 0
	for c in contacts:
		if c.kind == kind:
			n += 1
	return n


func has_contact(node: Node) -> bool:
	for c in contacts:
		if c.node == node:
			return true
	return false


func _process(dt: float) -> void:
	if not active:
		return
	t += dt
	var aug: AugmentModel = WorldState.state.augments
	if not aug.scanning():
		stop()
		return
	for c in contacts:
		if not c.revealed and t >= float(c.appear):
			c.revealed = true
			_overlay(c)
	_los_t -= dt
	if _los_t <= 0.0:
		_los_t = LOS_EVERY
		_refresh_visibility()
	var fade := clampf(aug.scan_active / 0.6, 0.0, 1.0)
	for k: String in _rim_mats:
		(_rim_mats[k] as ShaderMaterial).set_shader_parameter("strength", fade)
	_update_pulse()


func _update_pulse() -> void:
	var rng := float(optics.get("range", 16.0))
	var front := t * PULSE_SPEED
	# The ring runs out to the firmware's range and fades as it gets there; the grid wash lingers a moment.
	var ring_fade := 1.0 - clampf((front - rng * 0.85) / (rng * 0.3), 0.0, 1.0)
	pulse_mat.set_shader_parameter("radius", front)
	pulse_mat.set_shader_parameter("ring_fade", ring_fade)
	pulse_mat.set_shader_parameter("grid_fade", clampf(1.0 - t / 1.4, 0.0, 1.0))
	pulse.visible = ring_fade > 0.0 or t < 1.4


# ------------------------------------------------------------------------------------------- contacts
func anchor_of(c: Dictionary) -> Vector3:
	var n := c.node as Node3D
	if n is Interactable:
		return n.to_global((n as Interactable).scan_anchor())
	return n.global_position + Vector3(0, float(c.get("top", 0.3)), 0)


func _gather(eye: Vector3) -> void:
	var tree := get_tree()
	var rng := float(optics.get("range", 16.0))
	var people := bool(optics.get("people", false))
	var xray := bool(optics.get("xray", false))
	var details := bool(optics.get("details", false))
	var seen := {}
	var cands: Array = []
	for n: Node in tree.get_nodes_in_group("interactables"):
		cands.append(n)
	for n: Node in tree.get_nodes_in_group("scannable"):
		cands.append(n)
	if people:
		for n: Node in tree.get_nodes_in_group("civilians"):
			cands.append(n)
	for n: Node in cands:
		var n3 := n as Node3D
		if n3 == null or seen.has(n3) or not n3.is_visible_in_tree():
			continue
		seen[n3] = true
		var c := _describe(n3)
		if c.is_empty() or (c.kind == "person" and not people):
			continue
		var at := anchor_of(c)
		var dist := at.distance_to(eye)
		if dist > rng:
			continue
		c.dist = dist
		c.occluded = not _clear(eye, at)
		if c.occluded and not xray:
			continue
		if not details:
			c.detail = ""
		c.appear = dist / PULSE_SPEED
		c.revealed = false
		contacts.append(c)
	contacts.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.dist < b.dist)
	if bool(optics.get("links", false)):
		_gather_links()


func _describe(n: Node3D) -> Dictionary:
	var c := {"node": n, "kind": "device", "label": "", "detail": "", "net": "", "root": null, "top": 0.3}
	if n is Interactable:
		var a := n as Interactable
		c.kind = a.scan_kind
		c.label = a.scan_text()
		c.detail = a.scan_detail()
		c.net = a.net_node
		var par := a.get_parent() as Node3D
		if par != null and par.has_meta("entity_id"):
			c.root = par
		if c.kind == "person" and par != null:
			c.node = par
			c.top = 2.05
	elif n.is_in_group("civilians"):
		c.kind = "person"
		c.label = "Civilian · no flagged implants"
		c.root = n
		c.top = 2.0
	elif n.has_meta("scan_label"):
		c.kind = str(n.get_meta("scan_kind", "person" if n.is_in_group("guards") else "device"))
		c.label = (n.get_meta("scan_label") as Callable).call()
		if n.has_meta("scan_detail"):
			c.detail = (n.get_meta("scan_detail") as Callable).call()
		c.net = str(n.get_meta("net_node", ""))
		c.root = n
		c.top = 2.05 if c.kind == "person" else 0.3
	if str(c.label) == "":
		return {}
	return c


func _gather_links() -> void:
	var net: NetworkGraph = WorldState.state.network
	var idx := {}
	for i in contacts.size():
		if contacts[i].net != "":
			idx[contacts[i].net] = i
	var done := {}
	for i in contacts.size():
		var id: String = contacts[i].net
		if id == "" or not net.nodes.has(id):
			continue
		var nd: Dictionary = net.nodes[id]
		var others: Array = (nd.get("links", []) as Array).duplicate()
		if nd.has("fed_by"):
			others.append(nd.fed_by)
		for o in others:
			if idx.has(o):
				var key := "%d-%d" % [mini(i, idx[o]), maxi(i, idx[o])]
				if not done.has(key) and idx[o] != i:
					done[key] = true
					links.append([i, idx[o]])


## True when nothing solid in the world sits between the eye and the anchor (the target's own housing is fine).
func _clear(eye: Vector3, at: Vector3) -> bool:
	var space := player.get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(eye, at, 1)
	q.exclude = [player.get_rid()]
	var hit := space.intersect_ray(q)
	return hit.is_empty() or (hit.position as Vector3).distance_to(at) < 0.7


func _refresh_visibility() -> void:
	var eye: Vector3 = player.call("eye_position")
	for c in contacts:
		if not is_instance_valid(c.node):
			continue
		var fresh := _describe(c.node)  # labels follow live state (a guard blinded mid-scan reads as blinded)
		if not fresh.is_empty():
			c.label = fresh.label
			c.detail = fresh.detail if bool(optics.get("details", false)) else ""
		var occ := not _clear(eye, anchor_of(c))
		if occ != c.occluded:
			c.occluded = occ
			if c.revealed:
				_overlay(c)


# -------------------------------------------------------------------------------------- mesh overlay
static func rim_mat(kind: String, xray: bool) -> ShaderMaterial:
	var key := "%s%s" % [kind, "_x" if xray else ""]
	if not _rim_mats.has(key):
		var m := ShaderMaterial.new()
		m.shader = load("res://player/scan_rim_xray.gdshader" if xray else "res://player/scan_rim.gdshader")
		var col := C_DEVICE
		if kind == "person":
			col = C_PERSON
		elif kind == "evidence":
			col = C_EVIDENCE
		m.set_shader_parameter("tint", col)
		m.set_shader_parameter("strength", 1.0)
		_rim_mats[key] = m
	return _rim_mats[key]


func _overlay(c: Dictionary) -> void:
	var root: Node = c.root
	if root == null or not is_instance_valid(root):
		return
	var mat := rim_mat(c.kind, c.occluded)
	for mi: Node in root.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if m.material_overlay == null or _overlaid.has(m):
			m.material_overlay = mat
			if not _overlaid.has(m):
				_overlaid.append(m)
