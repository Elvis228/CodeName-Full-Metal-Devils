class_name Player
extends CharacterBody3D
## First-person controller: walk/run/crouch/jump, mouse look, interaction ray, augment scan + burst,
## restrained head bob, first-person augmented forearm. Layer 2; collides with world (1), NPCs (4),
## see-through fences (16).

signal target_changed(target: Interactable)
signal footstep(surface: String, loud: bool)

const WALK := 3.1
const RUN := 5.3
const CROUCH := 1.6
const ACCEL := 12.0
const AIR_ACCEL := 3.0
const JUMP_V := 4.3
const GRAVITY := 12.0
const EYE := 1.62
const EYE_CROUCH := 1.05
const HEIGHT := 1.75
const HEIGHT_CROUCH := 1.15
const RADIUS := 0.32
const REACH := 2.6
const STEP_MAX := 0.35  # curbs, door sills, low ledges

var head: Node3D
var cam: Camera3D
var ray: RayCast3D
var arm: Node3D
var shape: CollisionShape3D
var capsule: CapsuleShape3D
var crouching: bool = false
var input_enabled: bool = true
var target: Interactable = null
var zones: Dictionary = {}
var _yaw: float = 0.0
var _pitch: float = 0.0
var _bob_t: float = 0.0
var _step_acc: float = 0.0
var _eye_h: float = EYE
var _step_smooth: float = 0.0  # camera lag after a step-up, decays to 0
var _arm_show: float = 0.0
var _scan_labels: Array[Node] = []
var _arm_rest := Vector3(0.24, -0.30, -0.06)
var _arm_scan := Vector3(0.17, -0.21, -0.16)
# Autopilot (route tests / demos): walks with the real controller and collisions toward a point.
var auto_target: Vector3 = Vector3.INF
var auto_run: bool = false
var auto_crouch: bool = false
var harness_unseen: bool = false  # set only by the capture harness (core/dev_harness.gd)


func _ready() -> void:
	collision_layer = 2
	collision_mask = 1 | 4 | 16
	floor_snap_length = 0.35
	floor_max_angle = deg_to_rad(46.0)
	floor_stop_on_slope = true
	capsule = CapsuleShape3D.new()
	capsule.radius = RADIUS
	capsule.height = HEIGHT
	shape = CollisionShape3D.new()
	shape.shape = capsule
	shape.position = Vector3(0, HEIGHT * 0.5, 0)
	add_child(shape)
	head = Node3D.new()
	head.name = "Head"
	head.position = Vector3(0, EYE, 0)
	add_child(head)
	cam = Camera3D.new()
	cam.name = "Camera"
	cam.fov = Settings.fov
	cam.keep_aspect = Camera3D.KEEP_HEIGHT
	cam.near = 0.03
	cam.far = 900.0
	head.add_child(cam)
	cam.current = true
	ray = RayCast3D.new()
	ray.target_position = Vector3(0, 0, -REACH)
	ray.collision_mask = 1 | 8
	ray.collide_with_areas = true
	ray.collide_with_bodies = true
	ray.exclude_parent = true
	cam.add_child(ray)
	ray.add_exception(self)
	var k_scene := KitBuilder.scene("arm_fp")
	if k_scene != null:
		arm = k_scene.instantiate()
		MaterialLibrary.apply(arm, {"M_skin": "skin_2"})
		cam.add_child(arm)
		arm.position = _arm_rest + Vector3(0, -0.4, 0)
		arm.rotation_degrees = Vector3(6, 10, 0)
		for mi in arm.find_children("*", "MeshInstance3D", true, false):
			(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		arm.visible = false


func eye_position() -> Vector3:
	return head.global_position


func set_pose(xf: Transform3D) -> void:
	global_position = xf.origin
	var f := -xf.basis.z
	_yaw = atan2(-f.x, -f.z)
	_pitch = asin(clampf(f.y, -1.0, 1.0))
	rotation = Vector3(0, _yaw, 0)
	head.rotation = Vector3(_pitch, 0, 0)
	velocity = Vector3.ZERO
	reset_physics_interpolation()


## Pose with explicit look target (used by markers and captures).
func look_from(pos_eye: Vector3, look: Vector3) -> void:
	var feet := pos_eye - Vector3(0, _eye_h, 0)
	var f := (look - pos_eye).normalized()
	global_position = feet
	_yaw = atan2(-f.x, -f.z)
	_pitch = asin(clampf(f.y, -1.0, 1.0))
	rotation = Vector3(0, _yaw, 0)
	head.rotation = Vector3(_pitch, 0, 0)
	velocity = Vector3.ZERO
	reset_physics_interpolation()


func pose_dict() -> Dictionary:
	return {"pos": [global_position.x, global_position.y, global_position.z], "yaw": _yaw, "pitch": _pitch, "crouch": crouching}


func apply_pose_dict(d: Dictionary) -> void:
	var p: Array = d.get("pos", [0, 0, 0])
	global_position = Vector3(p[0], p[1], p[2])
	_yaw = float(d.get("yaw", 0.0))
	_pitch = float(d.get("pitch", 0.0))
	rotation = Vector3(0, _yaw, 0)
	head.rotation = Vector3(_pitch, 0, 0)
	velocity = Vector3.ZERO
	reset_physics_interpolation()


func _unhandled_input(event: InputEvent) -> void:
	if not input_enabled:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var m := event as InputEventMouseMotion
		var s := deg_to_rad(Settings.mouse_sensitivity)
		_yaw -= m.relative.x * s
		_pitch -= m.relative.y * s * (-1.0 if Settings.invert_y else 1.0)
		_pitch = clampf(_pitch, deg_to_rad(-86), deg_to_rad(86))
		rotation.y = _yaw
		head.rotation.x = _pitch
	elif event.is_action_pressed("interact"):
		if target != null:
			_arm_show = 0.8
			target.interact(self)
	elif event.is_action_pressed("scan"):
		do_scan()
	elif event.is_action_pressed("burst"):
		var r := WorldState.state.augments.try_burst()
		if r.ok:
			_arm_show = 1.2
			WorldState.notify.emit("Kinetic burst", "aug")
		elif r.reason == "heam_limit":
			WorldState.notify.emit("HEAM limiter — augment load too high", "warning")


func do_scan() -> bool:
	var r := WorldState.state.augments.try_scan()
	if not r.ok:
		WorldState.notify.emit("Optic scan recharging (%.0fs)" % float(r.get("remaining", 0.0)), "warning")
		return false
	_arm_show = AugmentModel.SCAN_DURATION
	_clear_scan_labels()
	var origin := global_position
	for n: Node in get_tree().get_nodes_in_group("interactables") + get_tree().get_nodes_in_group("scannable"):
		var n3 := n as Node3D
		if n3 == null or not n3.is_visible_in_tree() or n3.global_position.distance_to(origin) > AugmentModel.SCAN_RANGE:
			continue
		var txt := ""
		if n is Interactable:
			txt = (n as Interactable).scan_text()
		elif n.has_meta("scan_label"):
			txt = (n.get_meta("scan_label") as Callable).call()
		if txt == "":
			continue
		var l := Label3D.new()
		l.text = txt
		l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		l.no_depth_test = true
		l.fixed_size = true
		l.pixel_size = 0.0009
		l.font_size = 22
		l.outline_size = 6
		l.modulate = Color(0.55, 1.0, 0.92)
		l.outline_modulate = Color(0.0, 0.08, 0.1, 0.9)
		l.render_priority = 10
		var top := 2.05 if n.is_in_group("npcs") or n.is_in_group("guards") else 0.45
		n3.add_child(l)
		l.position = Vector3(0, top, 0) if not (n is Interactable) else (n as Interactable).scan_anchor()
		_scan_labels.append(l)
	WorldState.notify.emit("Optic scan — %d signatures" % _scan_labels.size(), "aug")
	return true


func _clear_scan_labels() -> void:
	for l in _scan_labels:
		if is_instance_valid(l):
			l.queue_free()
	_scan_labels.clear()


func _physics_process(dt: float) -> void:
	var aug := WorldState.state.augments
	var want := Vector2.ZERO
	var running := false
	var want_crouch := crouching
	if input_enabled:
		want = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
		running = Input.is_action_pressed("run") and want.y < 0.0
		want_crouch = Input.is_action_pressed("crouch")
	if auto_target != Vector3.INF:
		var to := auto_target - global_position
		to.y = 0.0
		want = Vector2.ZERO
		if to.length() > 0.12:
			var wd := to.normalized()
			_yaw = atan2(-wd.x, -wd.z)
			rotation.y = _yaw
			want = Vector2(0, -1) * clampf(to.length() / 0.5, 0.3, 1.0)
		running = auto_run
		want_crouch = auto_crouch
	_update_crouch(want_crouch, dt)
	var speed := CROUCH if crouching else (RUN if running else WALK)
	speed *= aug.speed_multiplier()
	var dir := (transform.basis * Vector3(want.x, 0, want.y))
	dir.y = 0
	if dir.length() > 1.0:
		dir = dir.normalized()
	var hv := Vector3(velocity.x, 0, velocity.z)
	var a := ACCEL if is_on_floor() else AIR_ACCEL
	hv = hv.lerp(dir * speed, clampf(a * dt, 0.0, 1.0))
	velocity.x = hv.x
	velocity.z = hv.z
	if is_on_floor():
		if input_enabled and Input.is_action_just_pressed("jump") and not crouching:
			velocity.y = JUMP_V
	else:
		velocity.y -= GRAVITY * dt
	_try_step_up(Vector3(velocity.x, 0, velocity.z) * dt)
	move_and_slide()
	_bob(hv.length(), dt, running)
	_update_target()
	if not aug.scanning() and not _scan_labels.is_empty():
		_clear_scan_labels()
	# FOV: settings value, small kick while bursting.
	var fov_t := Settings.fov + (6.0 if aug.bursting() else 0.0)
	cam.fov = lerpf(cam.fov, fov_t, clampf(dt * 6.0, 0, 1))
	_update_arm(dt)


func _try_step_up(motion: Vector3) -> void:
	var h := StepUp.apply(self, motion, STEP_MAX, RADIUS * 0.5)
	if h > 0.0:
		_step_smooth = minf(_step_smooth + h, STEP_MAX)


func _update_crouch(want: bool, dt: float) -> void:
	if want != crouching:
		if not want:
			# Stand only with headroom.
			var space := get_world_3d().direct_space_state
			var q := PhysicsShapeQueryParameters3D.new()
			var s := CapsuleShape3D.new()
			s.radius = RADIUS - 0.02
			s.height = HEIGHT
			q.shape = s
			q.transform = Transform3D(Basis(), global_position + Vector3(0, HEIGHT * 0.5 + 0.05, 0))
			q.collision_mask = 1 | 16
			q.exclude = [get_rid()]
			if not space.intersect_shape(q, 1).is_empty():
				want = true
		crouching = want
		capsule.height = HEIGHT_CROUCH if crouching else HEIGHT
		shape.position.y = capsule.height * 0.5
	var eye_t := EYE_CROUCH if crouching else EYE
	_eye_h = move_toward(_eye_h, eye_t, dt * 4.0)


func _bob(hspeed: float, dt: float, running: bool) -> void:
	var amount := Settings.head_bob_amount if Settings.head_bob else 0.0
	var moving := is_on_floor() and hspeed > 0.4
	if moving:
		_bob_t += dt * hspeed * 2.1
		_step_acc += hspeed * dt
		var stride := 1.55 if running else 1.25
		if _step_acc > stride:
			_step_acc = 0.0
			footstep.emit(_surface(), running and not crouching)
	else:
		_bob_t = lerpf(_bob_t, roundf(_bob_t / PI) * PI, clampf(dt * 5.0, 0, 1))
	var by := absf(sin(_bob_t)) * 0.035 * amount
	var bx := sin(_bob_t * 0.5) * 0.02 * amount
	_step_smooth = move_toward(_step_smooth, 0.0, dt * 1.6)
	head.position = Vector3(bx, _eye_h + by - 0.035 * amount * 0.5 - _step_smooth, 0)


func _surface() -> String:
	if zones.get("cafe_interior", false):
		return "tile"
	if global_position.y > 2.0:
		return "metal"
	return "wet" if WorldState.state.flags.get("_rain", true) else "concrete"


func _update_target() -> void:
	var t: Interactable = null
	if input_enabled and ray.is_colliding():
		var c := ray.get_collider()
		if c is Interactable:
			t = c
	if t != target:
		target = t
		target_changed.emit(t)


func _update_arm(dt: float) -> void:
	if arm == null:
		return
	var aug := WorldState.state.augments
	if aug.scanning() or aug.bursting():
		_arm_show = maxf(_arm_show, 0.3)
	_arm_show = maxf(0.0, _arm_show - dt)
	var show := _arm_show > 0.0 or Settings.has_arg("show-arm")
	# While the optic scan runs the forearm is raised into view so the augmentation plates read.
	var raised := aug.scanning()
	var target_pos := (_arm_scan if raised else _arm_rest) if show else _arm_rest + Vector3(0, -0.4, 0.05)
	var target_rot := Vector3(24, 16, -10) if raised else Vector3(6, 10, 0)
	var k := clampf(dt * 10.0, 0, 1)
	arm.position = arm.position.lerp(target_pos, k)
	arm.rotation_degrees = arm.rotation_degrees.lerp(target_rot, k)
	arm.visible = arm.position.y > -0.62
	var sway := Vector3(sin(_bob_t * 0.5) * 0.006, absf(sin(_bob_t)) * 0.006, 0)
	arm.position += sway * dt * 10.0


func set_zone(z: String, inside: bool) -> void:
	zones[z] = inside
