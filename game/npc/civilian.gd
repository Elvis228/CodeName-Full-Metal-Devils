extends Node3D
## Ambient civilian: stand / walk a waypoint loop / sit. Reacts to an alarm by stopping and looking east.

var mode: String = "stand"
var path: Array[Vector3] = []
var visual: CharacterVisual
var body: AnimatableBody3D
var _i: int = 0
var _wait: float = 0.0
var _speed: float = 1.2


func setup(d: Dictionary, k: KitBuilder) -> void:
	mode = str(d.get("mode", "stand"))
	add_to_group("civilians")
	for p: Array in d.get("path", []):
		path.append(Vector3(p[0], p[1], p[2]))
	visual = CharacterVisual.new()
	add_child(visual)
	var hid := hash(str(d.id))
	visual.setup(d.get("look", {}), k, hid)
	_speed = 1.05 + float(absi(hid) % 40) / 100.0
	if mode == "sit":
		visual.pose = CharacterVisual.Pose.SIT
	elif mode == "walk" and path.size() > 0:
		position = path[0]
		visual.pose = CharacterVisual.Pose.WALK
	if mode != "sit":
		body = AnimatableBody3D.new()
		body.sync_to_physics = false  # the civilian root moves; follow it (see net_door.gd)
		body.collision_layer = 4
		body.collision_mask = 0
		var cs := CollisionShape3D.new()
		var cap := CapsuleShape3D.new()
		cap.radius = 0.28
		cap.height = 1.7
		cs.shape = cap
		cs.position = Vector3(0, 0.85, 0)
		body.add_child(cs)
		add_child(body)


func _physics_process(dt: float) -> void:
	if mode != "walk" or path.size() < 2:
		return
	var alarm := WorldState.state.network.alarm_level
	if alarm >= NetworkGraph.ALARM_ALERT:
		visual.pose = CharacterVisual.Pose.STAND
		visual.look_target = Vector3(75, 1.6, 0)
		return
	visual.look_target = Vector3.INF
	if _wait > 0.0:
		_wait -= dt
		visual.pose = CharacterVisual.Pose.STAND
		return
	var target := path[_i]
	var to := target - position
	to.y = 0
	var dist := to.length()
	if dist < 0.15:
		var nxt := (_i + 1) % path.size()
		if path[nxt].distance_to(target) < 0.05:
			_wait = 3.0
		_i = nxt
		return
	# Yield to the player instead of shoving them.
	var cam := get_viewport().get_camera_3d()
	if cam != null:
		var rel := cam.global_position - global_position
		rel.y = 0
		if rel.length() < 1.1 and rel.dot(to.normalized()) > 0.0:
			visual.pose = CharacterVisual.Pose.STAND
			return
	var dir := to / dist
	position += dir * minf(_speed * dt, dist)
	rotation.y = lerp_angle(rotation.y, atan2(dir.x, dir.z), clampf(dt * 6.0, 0, 1))
	visual.pose = CharacterVisual.Pose.WALK
	visual.speed = _speed
