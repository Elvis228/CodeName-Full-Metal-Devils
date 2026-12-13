extends CharacterBody3D
## Annex security guard. Native FSM: PATROL → SUSPICIOUS → ALERT (alarm) → SEARCH → RETURN.
## Perception: vision cone + range + line-of-sight ray (fences are see-through, layer 16).
## Only trespass matters: the player must be inside the restricted yard without a scoped credential.
## Catching the player never kills: the game root restores the checkpoint (see GameRoot.on_player_caught).

enum S { PATROL, SUSPICIOUS, ALERT, SEARCH, RETURN }

const VIEW_HALF_ANGLE := deg_to_rad(52.0)
const VIEW_RANGE := 16.0
const VIEW_RANGE_CROUCH := 9.0
const NEAR_SENSE := 2.0           # always notices a trespasser this close, any facing
const SENSE_PERIOD := 0.15
const FILL_NEAR := 1.25           # suspicion / s at point blank
const FILL_FAR := 0.32            # suspicion / s at max range
const DECAY := 0.22
const SUSPICIOUS_AT := 0.3
const WALK := 1.45
const CHASE := 3.9
const CATCH_DIST := 1.25
const SEARCH_TIME := 9.0
const LOSE_TIME := 3.0

var id: String = ""
var display_name: String = "Annex security"
var state: int = S.PATROL
var suspicion: float = 0.0
var sees_player: bool = false
var last_known: Vector3 = Vector3.ZERO
var patrol: Array[Vector3] = []
var wait_time: float = 2.5
var visual: CharacterVisual
var agent: NavigationAgent3D
var indicator: Label3D
var _pi: int = 0
var _wait: float = 0.0
var _sense_t: float = 0.0
var _lost_t: float = 0.0
var _search_t: float = 0.0
var _look_t: float = 0.0
var _cleared_said: bool = false
var _home_yaw: float = 0.0


func setup(d: Dictionary, k: KitBuilder) -> void:
	id = str(d.id)
	display_name = str(d.get("name", display_name))
	add_to_group("guards")
	add_to_group("scannable")
	set_meta("scan_label", func() -> String: return "%s · %s" % [display_name, state_name()])
	collision_layer = 4
	collision_mask = 1 | 16
	for p: Array in d.get("patrol", []):
		patrol.append(Vector3(p[0], p[1], p[2]))
	wait_time = float(d.get("wait", 2.5))
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.3
	cap.height = 1.78
	cs.shape = cap
	cs.position = Vector3(0, 0.89, 0)
	add_child(cs)
	visual = CharacterVisual.new()
	add_child(visual)
	visual.setup(d.get("look", {}), k, hash(id))
	agent = NavigationAgent3D.new()
	agent.radius = 0.35
	agent.height = 1.8
	agent.path_desired_distance = 0.5
	agent.target_desired_distance = 0.4
	agent.avoidance_enabled = false
	add_child(agent)
	indicator = Label3D.new()
	indicator.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	indicator.no_depth_test = true
	indicator.font_size = 96
	indicator.pixel_size = 0.004
	indicator.outline_size = 18
	indicator.position = Vector3(0, 2.25, 0)
	indicator.visible = false
	add_child(indicator)


func state_name() -> String:
	return ["patrolling", "suspicious", "ALERT", "searching", "returning"][state]


func _ready() -> void:
	_home_yaw = rotation.y
	_set_target(patrol[0] if patrol.size() > 0 else global_position)


func _player() -> Node3D:
	var gr := SceneRouter.root
	if gr == null or not ("player" in gr):
		return null
	return gr.player


func _trespassing(p: Node3D) -> bool:
	if p.get("harness_unseen") == true:  # dev capture harness only: still frames must not race the guard
		return false
	var gr := SceneRouter.root
	if gr == null or not gr.has_method("player_in_zone") or not gr.player_in_zone("restricted"):
		return false
	return not _cleared()


func _cleared() -> bool:
	var s := WorldState.state
	return s.tokens.has("tok.contractor_scoped") or s.network.is_authorized("lock.annex_front")


func _eye() -> Vector3:
	return global_position + Vector3(0, 1.62, 0)


func _can_see(p: Node3D) -> bool:
	var target: Vector3 = p.call("eye_position") if p.has_method("eye_position") else p.global_position + Vector3(0, 1.4, 0)
	var chest := target - Vector3(0, 0.45, 0)
	var to := chest - _eye()
	var dist := to.length()
	var crouch: bool = p.get("crouching") == true
	var rng := VIEW_RANGE_CROUCH if crouch else VIEW_RANGE
	if dist > rng:
		return false
	var fwd := global_transform.basis.z
	if dist > NEAR_SENSE and fwd.angle_to(to) > VIEW_HALF_ANGLE:
		return false
	var space := get_world_3d().direct_space_state
	for t: Vector3 in [target, chest]:
		var q := PhysicsRayQueryParameters3D.create(_eye(), t, 1)
		q.exclude = [get_rid()]
		if space.intersect_ray(q).is_empty():
			return true
	return false


func _sense(dt: float) -> void:
	var p := _player()
	sees_player = false
	if p == null or WorldState.state.current_domain != "physical":
		return
	if not _trespassing(p):
		if _cleared() and not _cleared_said and _can_see(p) and global_position.distance_to(p.global_position) < 6.0:
			_cleared_said = true
			WorldState.notify.emit("Guard: \"Contractor's tech? Go on, the cabinet's inside.\"", "info")
		return
	if _can_see(p):
		sees_player = true
		last_known = p.global_position
		var dist := global_position.distance_to(p.global_position)
		var f := clampf(1.0 - dist / VIEW_RANGE, 0.0, 1.0)
		var rate := lerpf(FILL_FAR, FILL_NEAR, f)
		if p.get("crouching") == true:
			rate *= 0.55
		suspicion = minf(1.0, suspicion + rate * dt)


func _physics_process(dt: float) -> void:
	if WorldState.state.current_domain != "physical":
		return
	_sense_t += dt
	if _sense_t >= SENSE_PERIOD:
		_sense(_sense_t)
		_sense_t = 0.0
	if not sees_player and state != S.ALERT:
		suspicion = maxf(0.0, suspicion - DECAY * dt)
	match state:
		S.PATROL:
			if suspicion >= SUSPICIOUS_AT:
				_enter(S.SUSPICIOUS)
			else:
				_patrol(dt)
		S.SUSPICIOUS:
			_face(last_known, dt)
			_move_toward_stop()
			if suspicion >= 1.0:
				_enter(S.ALERT)
			elif suspicion <= 0.02:
				_enter(S.RETURN)
		S.ALERT:
			var p := _player()
			if sees_player:
				_lost_t = 0.0
			else:
				_lost_t += dt
			_set_target(last_known)
			_move(CHASE, dt)
			if p != null and sees_player and global_position.distance_to(p.global_position) < CATCH_DIST:
				_catch()
			elif _lost_t > LOSE_TIME:
				_enter(S.SEARCH)
		S.SEARCH:
			_search_t += dt
			if sees_player and suspicion >= 0.6:
				_enter(S.ALERT)
			elif global_position.distance_to(last_known) > 0.8:
				_set_target(last_known)
				_move(WALK * 1.4, dt)
			else:
				_look_t += dt
				rotation.y += sin(_look_t * 1.4) * dt * 1.6
				visual.pose = CharacterVisual.Pose.STAND
				velocity = Vector3.ZERO
			if _search_t > SEARCH_TIME:
				_enter(S.RETURN)
		S.RETURN:
			if suspicion >= SUSPICIOUS_AT:
				_enter(S.SUSPICIOUS)
			else:
				_set_target(patrol[_pi])
				_move(WALK, dt)
				if _arrived():
					_enter(S.PATROL)
	_update_indicator()


func _enter(s: int) -> void:
	var prev := state
	state = s
	var net := WorldState.state.network
	match s:
		S.SUSPICIOUS:
			WorldState.notify.emit("Guard: \"Hey — who's that?\"", "warning")
		S.ALERT:
			suspicion = 1.0
			_lost_t = 0.0
			net.raise_alarm(NetworkGraph.ALARM_ALERT)
			WorldState.notify.emit("ALARM — annex security alerted", "alarm")
		S.SEARCH:
			_search_t = 0.0
			_look_t = 0.0
			suspicion = 0.5
			# Search keeps level 1: alarm_level only decreases via clear_alarm, so drop then re-raise.
			net.clear_alarm()
			net.raise_alarm(NetworkGraph.ALARM_SEARCH)
			WorldState.notify.emit("Security is searching the yard", "warning")
		S.RETURN:
			if prev == S.SEARCH:
				net.clear_alarm()
				WorldState.notify.emit("Security stood down — the yard is quiet again", "info")
		S.PATROL:
			_set_target(patrol[_pi])


func _catch() -> void:
	velocity = Vector3.ZERO
	state = S.RETURN
	suspicion = 0.0
	var gr := SceneRouter.root
	if gr != null and gr.has_method("on_player_caught"):
		gr.on_player_caught(self)


## Called after a checkpoint restore.
func reset_to_patrol() -> void:
	state = S.PATROL
	suspicion = 0.0
	sees_player = false
	_pi = 0
	_wait = 0.0
	if patrol.size() > 0:
		global_position = patrol[0]
	velocity = Vector3.ZERO
	_set_target(patrol[0] if patrol.size() > 0 else global_position)


func _patrol(dt: float) -> void:
	if patrol.is_empty():
		return
	if _wait > 0.0:
		_wait -= dt
		visual.pose = CharacterVisual.Pose.STAND
		velocity = Vector3.ZERO
		# Scan around while waiting.
		rotation.y += sin(_wait * 1.3) * dt * 0.5
		return
	_set_target(patrol[_pi])
	_move(WALK, dt)
	if _arrived():
		_pi = (_pi + 1) % patrol.size()
		_wait = wait_time


func _set_target(p: Vector3) -> void:
	if agent.target_position.distance_squared_to(p) > 0.04:
		agent.target_position = p


func _arrived() -> bool:
	var t := agent.target_position
	return Vector2(global_position.x - t.x, global_position.z - t.z).length() < 0.5


func _move_toward_stop() -> void:
	velocity = Vector3.ZERO
	visual.pose = CharacterVisual.Pose.STAND


func _move(speed: float, dt: float) -> void:
	var next := agent.get_next_path_position()
	var to := next - global_position
	to.y = 0
	if to.length() < 0.05 or agent.is_navigation_finished():
		to = agent.target_position - global_position
		to.y = 0
	if to.length() < 0.05:
		velocity = Vector3.ZERO
		visual.pose = CharacterVisual.Pose.STAND
		return
	var dir := to.normalized()
	velocity.x = dir.x * speed
	velocity.z = dir.z * speed
	velocity.y = 0.0 if is_on_floor() else velocity.y - 12.0 * dt
	StepUp.apply(self, Vector3(velocity.x, 0, velocity.z) * dt, 0.3, 0.15)
	move_and_slide()
	rotation.y = lerp_angle(rotation.y, atan2(dir.x, dir.z), clampf(dt * 6.0, 0, 1))
	visual.pose = CharacterVisual.Pose.WALK
	visual.speed = speed


func _face(p: Vector3, dt: float) -> void:
	var to := p - global_position
	rotation.y = lerp_angle(rotation.y, atan2(to.x, to.z), clampf(dt * 4.0, 0, 1))
	visual.look_target = p + Vector3(0, 1.5, 0)


func _update_indicator() -> void:
	match state:
		S.SUSPICIOUS:
			indicator.visible = true
			indicator.text = "?"
			indicator.modulate = Color(1.0, 0.8, 0.2).lerp(Color(1.0, 0.3, 0.2), suspicion)
		S.ALERT:
			indicator.visible = true
			indicator.text = "!"
			indicator.modulate = Color(1.0, 0.25, 0.2)
		S.SEARCH:
			indicator.visible = true
			indicator.text = "?"
			indicator.modulate = Color(1.0, 0.55, 0.2)
		_:
			indicator.visible = false
	if state != S.SUSPICIOUS:
		visual.look_target = Vector3.INF
