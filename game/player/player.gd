class_name Player
extends CharacterBody3D
## First-person controller: mouse look, interaction ray, optic scan pulse (player/optic_scan.gd) + burst, the
## cyberdeck in hand (jack-in prompt at domain ports, DAEMON targeting and upload), restrained head bob, camera
## feel, first-person augmented forearm. Movement and parkour live in Locomotion (player/locomotion.gd); this node turns
## keyboard, autopilot or test controls into a Locomotion.Intent each physics tick. Layer 2; collides with
## world (1), NPCs (4), see-through fences (16).

signal target_changed(target: Interactable)
signal footstep(surface: String, loud: bool)
signal deck_toggled(out: bool)
signal daemon_landed(daemon: String, target: Node)

const DAEMON_CONE := 7.0       # degrees: aim cone to lock a DAEMON target
const DAEMON_HOLD_CONE := 14.0 # degrees: an upload survives small aim drift

const EYE := 1.62
const EYE_CROUCH := 1.05
const EYE_SLIDE := 0.92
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
var _arm_rest := Vector3(0.24, -0.30, -0.06)
var _arm_deck := Vector3(0.20, -0.25, -0.14)
var scan: OpticScan
## Cyberdeck in hand: jack-in prompt at domain ports, DAEMON aim and upload.
var deck_out: bool = false
var deck_view: Node3D
var deck_label: Label3D
var daemon_target: Node3D = null
var daemon_refusal: String = ""   # why the thing under the reticle can't be targeted ("" when fine)
var upload: Dictionary = {}       # {"daemon", "target", "t", "need"} while a DAEMON uploads
# Autopilot (route tests / demos): walks with the real controller and collisions toward a point.
var auto_target: Vector3 = Vector3.INF
var auto_run: bool = false
var auto_crouch: bool = false
var harness_unseen: bool = false  # set only by the capture harness (core/dev_harness.gd)
var falls_recovered: int = 0     # times the out-of-level safety net put the player back
var _safe_pos := Vector3.INF     # last ground the player stood on (physical world)
var force_mouse_look: bool = false  # tests only: headless runs have no real cursor to capture
var motor: Locomotion
## Tests only: simulated controls {"move": Vector2, "run": bool, "crouch": bool, "jump": bool, "burst": bool}.
## Presses are the rising edges of the held values, exactly like keys.
var sim: Dictionary = {}
var _prev_jump: bool = false
var _prev_crouch: bool = false
var _prev_burst: bool = false
var _dip: float = 0.0
var _dip_v: float = 0.0
var _roll: float = 0.0


func _ready() -> void:
	motor = Locomotion.new(self)
	motor.landed.connect(_on_landed)
	motor.slid.connect(func() -> void: footstep.emit(_surface(), true))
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
	scan = OpticScan.new()
	scan.name = "OpticScan"
	add_child(scan)
	scan.setup(self, cam)
	deck_view = _build_deck_view()
	cam.add_child(deck_view)


func eye_position() -> Vector3:
	return head.global_position


func set_pose(xf: Transform3D) -> void:
	global_position = xf.origin
	var f := -xf.basis.z
	_yaw = atan2(-f.x, -f.z)
	_pitch = asin(clampf(f.y, -1.0, 1.0))
	rotation = Vector3(0, _yaw, 0)
	head.rotation = Vector3(_pitch, 0, 0)
	reset_motion()


## Stops all movement and parkour (teleports, checkpoint loads, harness resets).
func reset_motion() -> void:
	velocity = Vector3.ZERO
	motor.reset()
	sim = {}
	_prev_jump = false
	_prev_crouch = false
	_prev_burst = false
	_dip = 0.0
	_dip_v = 0.0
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
	reset_motion()


func pose_dict() -> Dictionary:
	return {"pos": [global_position.x, global_position.y, global_position.z], "yaw": _yaw, "pitch": _pitch, "crouch": crouching}


func apply_pose_dict(d: Dictionary) -> void:
	var p: Array = d.get("pos", [0, 0, 0])
	global_position = Vector3(p[0], p[1], p[2])
	_yaw = float(d.get("yaw", 0.0))
	_pitch = float(d.get("pitch", 0.0))
	rotation = Vector3(0, _yaw, 0)
	head.rotation = Vector3(_pitch, 0, 0)
	reset_motion()


## Mouse look reads motion before the GUI does. A captured cursor sits at the window centre, so any HUD control
## there would otherwise swallow every motion event (the v0.1 crosshair did exactly that).
func _input(event: InputEvent) -> void:
	if not input_enabled or not (event is InputEventMouseMotion):
		return
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and not force_mouse_look:
		return
	var m := event as InputEventMouseMotion
	var s := deg_to_rad(Settings.mouse_sensitivity)
	_yaw -= m.relative.x * s
	_pitch -= m.relative.y * s * (-1.0 if Settings.invert_y else 1.0)
	_pitch = clampf(_pitch, deg_to_rad(-86), deg_to_rad(86))
	rotation.y = _yaw
	head.rotation.x = _pitch


func _unhandled_input(event: InputEvent) -> void:
	if not input_enabled:
		return
	if event.is_action_pressed("interact"):
		if target != null:
			_arm_show = 0.8
			if not try_jack_in():
				target.interact(self)
	elif event.is_action_pressed("scan"):
		do_scan()
	elif event.is_action_pressed("burst"):
		do_burst()
	elif event.is_action_pressed("deck"):
		toggle_deck()
	elif event.is_action_pressed("daemon"):
		deploy_daemon()
	elif event.is_action_pressed("daemon_next"):
		cycle_daemon(1)
	elif deck_out and event is InputEventMouseButton and (event as InputEventMouseButton).pressed \
			and (event as InputEventMouseButton).button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		cycle_daemon(-1 if (event as InputEventMouseButton).button_index == MOUSE_BUTTON_WHEEL_UP else 1)
	elif deck_out:
		# With the deck in hand, 1-4 pick a DAEMON directly (in dialogue and panels the UI takes those keys first).
		for i in 4:
			if event.is_action_pressed("dialogue_%d" % (i + 1)):
				select_daemon(i)
				break


## Kinetic burst (HEAM-limited). In mid-air with Kinetic dash it also throws the player forward.
func do_burst() -> bool:
	var r := WorldState.state.augments.try_burst()
	if r.ok:
		_arm_show = 1.2
		var dashed := motor.air_dash(-cam.global_transform.basis.z)
		WorldState.notify.emit("Kinetic dash" if dashed else "Kinetic burst", "aug")
		return true
	if r.reason == "heam_limit":
		WorldState.notify.emit("HEAM limiter — augment load too high", "warning")
	return false


## Optic scan: a pulse sweeps out and lights up points of interest as it reaches them. What it reveals depends on
## the ocular firmware tier (DeckModel.optics()). No arm animation: it is the implant, not the hand.
func do_scan() -> bool:
	var o: Dictionary = WorldState.state.deck.optics()
	var r := WorldState.state.augments.try_scan(float(o.get("cooldown", AugmentModel.SCAN_COOLDOWN)), float(o.get("duration", AugmentModel.SCAN_DURATION)))
	if not r.ok:
		WorldState.notify.emit("Optic scan recharging (%.0fs)" % float(r.get("remaining", 0.0)), "warning")
		return false
	var n := scan.start(o, eye_position())
	var people := scan.count_kind("person")
	WorldState.notify.emit("Optic scan · Mk %s · %d signature%s%s" % ["I".repeat(int(o.get("tier", 1))), n, "" if n == 1 else "s",
		(" · %d people" % people) if people > 0 else ""], "aug")
	return true


# ----------------------------------------------------------------------------------------- cyberdeck
func toggle_deck() -> void:
	set_deck_out(not deck_out)


func set_deck_out(v: bool) -> void:
	if v and WorldState.state.current_domain != "physical":
		return
	if v == deck_out:
		return
	deck_out = v
	if not v:
		_cancel_upload("")
		daemon_target = null
	if v and not WorldState.state.get_flag("deck_hint_shown"):
		WorldState.state.set_flag("deck_hint_shown", true)
		var dk := WorldState.state.deck
		var names: Array = dk.daemons.map(func(x: String) -> String: return dk.daemon_name(x))
		WorldState.notify.emit("Cyberdeck out — %d DAEMONs loaded: %s. [T], mouse wheel or 1–%d to choose · [R] upload into a target's implants · [E] jack in at a WaveOS port · [Tab] loadout" % [
			names.size(), ", ".join(names), names.size()], "aug")
	deck_toggled.emit(v)
	_refresh_target_prompt()


## With the deck out, the terminal under the reticle has a domain port: open the local-domain hack view.
func try_jack_in() -> bool:
	if not deck_out or target == null or target.net_node == "":
		return false
	if WorldState.state.network.domain_of(target.net_node).is_empty():
		return false
	var gr := SceneRouter.root
	if gr != null and gr.has_method("open_hack"):
		gr.call("open_hack", target.net_node)
		return true
	return WorldState.state.hack_begin(target.net_node).ok


func jack_in_prompt() -> String:
	if not deck_out or target == null or target.net_node == "":
		return ""
	var dom := WorldState.state.network.domain_of(target.net_node)
	if dom.is_empty():
		return ""
	return "Jack in — %s%s" % [dom.get("name", "local domain"), " (secured)" if dom.get("secured", false) else ""]


func cycle_daemon(step: int) -> void:
	var d := WorldState.state.deck
	if not deck_out or not upload.is_empty():
		return
	if d.select_next(step) != "":
		_announce_daemon()


## Picks the i-th loaded DAEMON (keys 1-4 with the deck out). False if there is none or an upload is running.
func select_daemon(i: int) -> bool:
	var d := WorldState.state.deck
	if not deck_out or not upload.is_empty() or i < 0 or i >= d.daemons.size():
		return false
	d.select(d.daemons[i])
	_announce_daemon()
	return true


func _announce_daemon() -> void:
	var d := WorldState.state.deck
	var st := d.stats(d.selected)
	WorldState.notify.emit("DAEMON %d/%d · %s — %s · %d cycles%s" % [d.daemons.find(d.selected) + 1, d.daemons.size(), st.name, st.target, st.cost,
		("  [" + ", ".join(st.ic.map(func(x: String) -> String: return d.ic_name(x))) + "]") if not (st.ic as Array).is_empty() else ""], "aug")


## Starts uploading the selected DAEMON into the targeted guard's cyberware. Returns a reason on refusal.
func deploy_daemon() -> String:
	var s := WorldState.state
	if not deck_out:
		return "deck_away"
	if not upload.is_empty():
		return "busy"
	if daemon_target == null:
		if daemon_refusal != "":
			WorldState.notify.emit(daemon_refusal, "warning")
			return "refused"
		WorldState.notify.emit("No cyberware target in range", "warning")
		return "no_target"
	var id := s.deck.selected
	var ok := s.deck.can_deploy(id)
	if not ok.ok:
		WorldState.notify.emit("Deck buffer low — %s needs %d cycles" % [s.deck.daemon_name(id), int(ok.get("need", 0))], "warning")
		return str(ok.reason)
	var st := s.deck.stats(id)
	upload = {"daemon": id, "target": daemon_target, "t": 0.0, "need": float(st.upload)}
	return ""


func _cancel_upload(msg: String) -> void:
	if upload.is_empty():
		return
	upload = {}
	if msg != "":
		WorldState.notify.emit(msg, "warning")


func _update_daemon(dt: float) -> void:
	if not deck_out:
		return
	var s := WorldState.state
	var st := s.deck.stats(s.deck.selected)
	daemon_target = _find_daemon_target(float(st.range), DAEMON_CONE)
	if upload.is_empty():
		return
	var tgt: Node3D = upload.target
	var hold := tgt == daemon_target or (is_instance_valid(tgt) and _aim_ok(tgt, float(s.deck.stats(upload.daemon).range) * 1.1, DAEMON_HOLD_CONE))
	if not hold:
		_cancel_upload("Upload lost — keep the target in view")
		return
	upload.t = float(upload.t) + dt
	if float(upload.t) >= float(upload.need):
		var id: String = upload.daemon
		upload = {}
		if not s.deck.spend(id):
			WorldState.notify.emit("Deck buffer low", "warning")
			return
		var fx := s.deck.stats(id)
		tgt.call("apply_daemon", str(fx.effect), float(fx.duration), bool(fx.quiet), global_position)
		s.set_flag("used_daemon", true)
		WorldState.notify.emit("DAEMON %s → %s · %.0fs%s" % [fx.name, tgt.get("display_name"), fx.duration, " · ghosted" if fx.quiet else ""], "aug")
		daemon_landed.emit(id, tgt)


## Closest guard to the reticle within `cone` degrees and `rng` metres, in line of sight. Civilians and talkers in
## the cone set daemon_refusal instead: DAEMONs are for security cyberware only (prototype rule, non-lethal brief).
func _find_daemon_target(rng: float, cone: float) -> Node3D:
	daemon_refusal = ""
	var best: Node3D = null
	var best_a := cone
	for g: Node in get_tree().get_nodes_in_group("guards"):
		var a := _aim_angle(g as Node3D, rng)
		if a < best_a:
			best_a = a
			best = g
	if best == null:
		for n: Node in get_tree().get_nodes_in_group("civilians") + get_tree().get_nodes_in_group("npcs"):
			if _aim_angle(n as Node3D, rng) < cone:
				daemon_refusal = "Refused — civilian cyberware is off-limits"
				break
	return best


func _aim_ok(n: Node3D, rng: float, cone: float) -> bool:
	return _aim_angle(n, rng) < cone


## Degrees between the view axis and the target's chest, or INF when out of range, hidden or not processing.
func _aim_angle(n: Node3D, rng: float) -> float:
	if n == null or not is_instance_valid(n) or not n.is_visible_in_tree():
		return INF
	var eye := eye_position()
	var chest := n.global_position + Vector3(0, 1.35, 0)
	var to := chest - eye
	if to.length() > rng:
		return INF
	var a := rad_to_deg((-cam.global_transform.basis.z).angle_to(to.normalized()))
	if a > DAEMON_HOLD_CONE:
		return INF
	var q := PhysicsRayQueryParameters3D.create(eye, chest, 1)
	q.exclude = [get_rid()]
	if not get_world_3d().direct_space_state.intersect_ray(q).is_empty():
		return INF
	return a


func _refresh_target_prompt() -> void:
	target_changed.emit(target)


func _build_deck_view() -> Node3D:
	var root := Node3D.new()
	root.name = "DeckView"
	var body := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.17, 0.022, 0.115)
	body.mesh = bm
	body.material_override = MaterialLibrary.get_mat("plastic_black")
	root.add_child(body)
	var screen := MeshInstance3D.new()
	var sm := BoxMesh.new()
	sm.size = Vector3(0.12, 0.002, 0.07)
	screen.mesh = sm
	screen.position = Vector3(0, 0.012, -0.012)
	var smat := StandardMaterial3D.new()
	smat.albedo_color = Color(0.01, 0.03, 0.035)
	smat.emission_enabled = true
	smat.emission = Color(0.05, 0.25, 0.24)
	smat.emission_energy_multiplier = 0.6
	smat.roughness = 0.25
	screen.material_override = smat
	root.add_child(screen)
	# Live readout on the deck screen: every loaded DAEMON (selected marked) and the buffer (updated in _update_arm).
	deck_label = Label3D.new()
	deck_label.position = Vector3(-0.03, 0.0135, -0.012)  # left-aligned text starts at the origin: shift it so the block sits centred
	deck_label.rotation_degrees = Vector3(-90, 0, 0)
	deck_label.pixel_size = 0.00019
	deck_label.font_size = 40
	deck_label.outline_size = 0
	deck_label.modulate = Color(0.5, 1.0, 0.92)
	deck_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	deck_label.width = 500.0
	deck_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	deck_label.shaded = false
	deck_label.double_sided = false
	deck_label.text = ""
	root.add_child(deck_label)
	var strip := MeshInstance3D.new()
	var tm := BoxMesh.new()
	tm.size = Vector3(0.15, 0.004, 0.006)
	strip.mesh = tm
	strip.position = Vector3(0, 0.012, 0.045)
	strip.material_override = MaterialLibrary.get_mat("led_green")
	root.add_child(strip)
	for mi: Node in root.get_children():
		if mi is GeometryInstance3D:
			(mi as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.position = Vector3(-0.07, -0.62, -0.44)
	root.rotation_degrees = Vector3(52, 14, -4)
	root.visible = false
	return root


func _physics_process(dt: float) -> void:
	var aug := WorldState.state.augments
	var it := _intent()
	motor.parkour = auto_target == Vector3.INF
	motor.speed_mult = aug.speed_multiplier()
	motor.step(it, dt)
	_fall_guard()
	var hv := Vector3(velocity.x, 0, velocity.z)
	_bob(hv.length() if motor.mode == Locomotion.M.GROUND else 0.0, dt, it.run)
	_update_eye(dt)
	_camera_fx(dt, hv.length())
	_update_target()
	_update_daemon(dt)
	_update_arm(dt)


## Safety net for the open parkour: should the player ever end up below the level (a gap no probe caught), put them
## back on the last ground they stood on. Physical world only; the Deep Sea domain has its own floors.
const OOB_Y := -6.0


func _fall_guard() -> void:
	if WorldState.state.current_domain != "physical":
		_safe_pos = Vector3.INF
		return
	if is_on_floor() and motor.mode == Locomotion.M.GROUND:
		_safe_pos = global_position
	elif global_position.y < OOB_Y and _safe_pos != Vector3.INF:
		global_position = _safe_pos
		reset_motion()
		falls_recovered += 1
		WorldState.notify.emit("Lost your footing — back on solid ground", "warning")


## This tick's controls: test simulation, else keyboard (when input is enabled), then the autopilot on top.
func _intent() -> Locomotion.Intent:
	var it := Locomotion.Intent.new()
	var jump := false
	var crouch := false
	var burst := false
	if not sim.is_empty():
		it.move = sim.get("move", Vector2.ZERO)
		it.run = bool(sim.get("run", false))
		crouch = bool(sim.get("crouch", false))
		jump = bool(sim.get("jump", false))
		burst = bool(sim.get("burst", false))
	elif input_enabled:
		it.move = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
		it.run = Input.is_action_pressed("run")
		crouch = Input.is_action_pressed("crouch")
		jump = Input.is_action_pressed("jump")
		# Catch taps shorter than a physics tick too.
		it.jump_pressed = Input.is_action_just_pressed("jump")
		it.crouch_pressed = Input.is_action_just_pressed("crouch")
	if auto_target != Vector3.INF:
		var to := auto_target - global_position
		to.y = 0.0
		it.move = Vector2.ZERO
		if to.length() > 0.12:
			var wd := to.normalized()
			_yaw = atan2(-wd.x, -wd.z)
			rotation.y = _yaw
			it.move = Vector2(0, -1) * clampf(to.length() / 0.5, 0.3, 1.0)
		it.run = auto_run
		crouch = auto_crouch
	it.run = it.run and it.move.y < 0.0
	it.crouch = crouch
	it.jump = jump
	it.jump_pressed = it.jump_pressed or (jump and not _prev_jump)
	it.crouch_pressed = it.crouch_pressed or (crouch and not _prev_crouch)
	if burst and not _prev_burst:
		do_burst()
	_prev_jump = jump
	_prev_crouch = crouch
	_prev_burst = burst
	return it


func step_up(motion: Vector3) -> void:
	_try_step_up(motion)


func _on_landed(impact: float) -> void:
	if impact > 2.5:
		_dip_v -= clampf(impact * 0.09, 0.0, 1.1)
	if impact > 4.0:
		footstep.emit(_surface(), impact > 7.0)


## Camera feel on the camera node (mouse look owns the head): landing dip spring, wall-run and slide lean,
## scripted-move pitch, and a subtle FOV widening with speed (Settings: speed FOV).
func _camera_fx(dt: float, hspeed: float) -> void:
	var k := 140.0
	_dip_v += (-k * _dip - 2.0 * sqrt(k) * 0.8 * _dip_v) * dt
	_dip = clampf(_dip + _dip_v * dt, -0.3, 0.08)
	_roll = lerpf(_roll, deg_to_rad(motor.camera_roll()), 1.0 - exp(-dt * 9.0))
	cam.position = Vector3(0, _dip, 0)
	cam.rotation = Vector3(motor.camera_pitch(), 0, _roll)
	var aug := WorldState.state.augments
	var fx := clampf((hspeed - Locomotion.WALK) / 5.0, 0.0, 1.0) * 7.0 if Settings.speed_fov else 0.0
	var fov_t := Settings.fov + fx + (4.0 if aug.bursting() else 0.0)
	cam.fov = lerpf(cam.fov, fov_t, 1.0 - exp(-dt * 6.0))


func _update_eye(dt: float) -> void:
	var eye_t := EYE
	if motor.mode == Locomotion.M.SLIDE:
		eye_t = EYE_SLIDE
	elif crouching and motor.mode in [Locomotion.M.GROUND, Locomotion.M.AIR, Locomotion.M.ROLL]:
		eye_t = EYE_CROUCH
	_eye_h = move_toward(_eye_h, eye_t, dt * 4.5)


func _try_step_up(motion: Vector3) -> void:
	var h := StepUp.apply(self, motion, STEP_MAX, RADIUS * 0.5)
	if h > 0.0:
		_step_smooth = minf(_step_smooth + h, STEP_MAX)


## Crouch capsule. Standing up only happens with headroom; `dt` is unused (kept for call symmetry).
func update_crouch(want: bool, _dt: float) -> void:
	if want != crouching:
		if not want and not can_stand():
			want = true
		crouching = want
		capsule.height = HEIGHT_CROUCH if crouching else HEIGHT
		shape.position.y = capsule.height * 0.5


func can_stand() -> bool:
	var space := get_world_3d().direct_space_state
	var q := PhysicsShapeQueryParameters3D.new()
	var s := CapsuleShape3D.new()
	s.radius = RADIUS - 0.02
	s.height = HEIGHT
	q.shape = s
	q.transform = Transform3D(Basis(), global_position + Vector3(0, HEIGHT * 0.5 + 0.05, 0))
	q.collision_mask = 1 | 16
	q.exclude = [get_rid()]
	return space.intersect_shape(q, 1).is_empty()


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


## The forearm shows for interactions, the kinetic burst and while the deck is in hand (the scan needs no hand).
func _update_arm(dt: float) -> void:
	var k := clampf(dt * 10.0, 0, 1)
	var sway := Vector3(sin(_bob_t * 0.5) * 0.006, absf(sin(_bob_t)) * 0.006, 0)
	if deck_view != null:
		var dp := Vector3(-0.07, -0.215, -0.44) if deck_out else Vector3(-0.07, -0.62, -0.44)
		if not upload.is_empty():
			dp += Vector3(0, 0.012, -0.02) * sin(float(upload.t) * 30.0) * 0.3
		deck_view.position = deck_view.position.lerp(dp + sway, k)
		deck_view.visible = deck_view.position.y > -0.55
		if deck_view.visible and deck_label != null:
			# Every loaded DAEMON on the deck's own screen, the selected one marked.
			var dk := WorldState.state.deck
			var lines: Array[String] = []
			for i in dk.daemons.size():
				var id: String = dk.daemons[i]
				lines.append("%s%d %s" % ["> " if id == dk.selected else "  ", i + 1, dk.daemon_name(id)])
			lines.append("buf %.1f/%d" % [dk.buffer, int(dk.buffer_max())])
			if not upload.is_empty():
				lines.append("UPLOAD %d%%" % int(100.0 * float(upload.t) / maxf(float(upload.need), 0.01)))
			deck_label.text = "\n".join(lines)
	if arm == null:
		return
	var aug := WorldState.state.augments
	if aug.bursting():
		_arm_show = maxf(_arm_show, 0.3)
	_arm_show = maxf(0.0, _arm_show - dt)
	var show := _arm_show > 0.0 or deck_out or Settings.has_arg("show-arm")
	var target_pos := (_arm_deck if deck_out else _arm_rest) if show else _arm_rest + Vector3(0, -0.4, 0.05)
	var target_rot := Vector3(18, 22, -6) if deck_out else Vector3(6, 10, 0)
	arm.position = arm.position.lerp(target_pos, k)
	arm.rotation_degrees = arm.rotation_degrees.lerp(target_rot, k)
	arm.visible = arm.position.y > -0.62
	arm.position += sway * dt * 10.0


func set_zone(z: String, inside: bool) -> void:
	zones[z] = inside
