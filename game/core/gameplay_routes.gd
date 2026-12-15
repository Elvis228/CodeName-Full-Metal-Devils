extends RefCounted
## Gameplay-pass routes, run by RouteRunner exactly like the mission routes (same report, same JUnit file).
## Movement and parkour cases use a test course built in code far above the street (tests only, never shipped
## content); the player is driven through Player.sim, the same intent path the keyboard uses.

const O := Vector3(35.0, 200.0, 0.0)  # course origin: floor top, high above Vela Street
const DT := 1.0 / 60.0

var rr: RefCounted  # the RouteRunner (helpers, report)
var gr: Node
var course: Node3D


func _init(runner: RefCounted) -> void:
	rr = runner


func _check(ok: bool, desc: String) -> bool:
	if not ok and gr != null and gr.player != null:
		desc += "  [mode %s, events %s]" % [gr.player.motor.mode_name(), str(gr.player.motor.events)]
	return rr.call("_check", ok, desc)


func _log(s: String) -> void:
	rr.call("_log", s)


func S() -> GameState:
	return WorldState.state


func _p() -> Player:
	return gr.player


func _frames(n: int) -> void:
	for i in n:
		await gr.get_tree().physics_frame


# ------------------------------------------------------------------------------------ the course
func _course() -> void:
	gr = rr.get("gr")
	if course != null and is_instance_valid(course):
		return
	course = Node3D.new()
	course.name = "TestCourse"
	course.position = O
	gr.add_child(course)
	_box(Vector3(2.5, -0.25, 30.0), Vector3(90.0, 0.5, 75.0))        # floor, top at y 0
	_box(Vector3(0.0, 1.45, 8.0), Vector3(0.3, 0.3, 3.0))            # lane 1: slide bar, underside 1.3 m
	_box(Vector3(3.0, 0.55, 16.0), Vector3(6.0, 1.1, 3.0))           # lane 2: 1.1 m box (mantle)
	_box(Vector3(4.0, 1.2, 24.0), Vector3(8.0, 2.4, 3.0))            # lane 3: 2.4 m block (climb)
	_box(Vector3(4.0, 1.75, 32.0), Vector3(8.0, 3.5, 3.0))           # lane 4: 3.5 m block (running wall grab)
	_box(Vector3(0.2, 0.45, 40.0), Vector3(0.4, 0.9, 3.0))           # lane 5: 0.9 m x 0.4 m low wall (vault)
	_box(Vector3(5.0, 2.5, 50.0), Vector3(24.0, 5.0, 0.4))           # lane 6: long wall, face at z 49.8 (wall run)
	_box(Vector3(-10.0, 2.0, 58.0), Vector3(20.0, 4.0, 3.0))         # lane 7: 4 m platform, edge at x 0 (drops)
	_box(Vector3(0.1, 1.2, 64.0), Vector3(0.2, 2.4, 3.0), 16)        # lane 8: see-through fence panel across the lane, 2.4 m
	await _frames(3)


func _box(center: Vector3, size: Vector3, layer: int = 1) -> void:
	var b := StaticBody3D.new()
	b.collision_layer = layer
	b.collision_mask = 0
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	b.add_child(cs)
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	b.add_child(mi)
	b.position = center
	course.add_child(b)


## Stand at a course point facing +X with the given abilities (and nothing else).
func _start(local: Vector3, abilities: Array = [], dir: Vector3 = Vector3(1, 0, 0)) -> void:
	var p := _p()
	p.input_enabled = false
	p.auto_target = Vector3.INF
	S().mobility.grant_all = false
	S().mobility.unlocked.assign(abilities)
	S().augments.heam = 0.0
	S().augments.burst_left = 0.0
	var eye := O + local + Vector3(0, 1.62, 0)
	p.look_from(eye, eye + dir)
	p.update_crouch(false, 0.0)
	await _frames(4)
	p.motor.events.clear()


func _hold(c: Dictionary, t: float) -> void:
	_p().sim = c
	await _frames(int(round(t / DT)))


func _hspeed() -> float:
	return Vector2(_p().velocity.x, _p().velocity.z).length()


func _local() -> Vector3:
	return _p().global_position - O


func _ev(e: String) -> bool:
	return _p().motor.events.has(e)


const FWD := Vector2(0, -1)


## Run (or walk) up to speed, jump, optionally let go of everything at take-off, and measure the jump.
func _measure_jump(run: bool, release: bool) -> Dictionary:
	var p := _p()
	await _start(Vector3(-30, 0, 0))
	await _hold({"move": FWD, "run": run}, 1.2)
	var v0 := _hspeed()
	var take := p.global_position
	await _hold({"move": FWD, "run": run, "jump": true}, DT)
	var v_take := _hspeed()
	p.sim = {"move": Vector2.ZERO if release else FWD, "run": run and not release, "jump": true}
	var t := 0.0
	var v_land := 0.0
	while t < 2.5:
		await _frames(1)
		t += DT
		if t > 0.1 and p.is_on_floor():
			v_land = _hspeed()
			break
	var land := p.global_position
	p.sim = {}
	return {"v0": v0, "v_take": v_take, "v_land": v_land, "air": t,
		"dist": Vector2(land.x - take.x, land.z - take.z).length()}


# ------------------------------------------------------------------------------------------ movement
func _r_movement() -> void:
	await _course()
	var p := _p()
	# Acceleration and stopping are quick but not instant.
	await _start(Vector3(-30, 0, 0))
	await _hold({"move": FWD, "run": true}, 0.1)
	var s1 := _hspeed()
	_check(s1 > 1.5 and s1 < 4.8, "from rest: %.2f m/s after 0.1 s (smooth, not instant)" % s1)
	await _hold({"move": FWD, "run": true}, 1.0)
	var s_run := _hspeed()
	_check(absf(s_run - Locomotion.RUN) < 0.15, "sprint settles at %.2f m/s" % s_run)
	await _hold({"move": Vector2.ZERO}, 0.25)
	_check(_hspeed() < 0.6, "letting go stops within 0.25 s (%.2f m/s)" % _hspeed())
	# Jumps: momentum carries even with every key released at take-off.
	var walk := await _measure_jump(false, false)
	var run := await _measure_jump(true, false)
	var run_rel := await _measure_jump(true, true)
	_log("walk-jump %s" % str(walk))
	_log("run-jump %s" % str(run))
	_log("run-jump, keys released %s" % str(run_rel))
	_check(run.v_take > run.v0 + 0.5, "sprint take-off adds speed (%.2f -> %.2f m/s)" % [run.v0, run.v_take])
	_check(run_rel.dist >= 3.6, "run-jump with keys released still carries %.2f m (>= 3.6)" % run_rel.dist)
	_check(run_rel.v_land >= 0.9 * run_rel.v_take, "momentum kept in the air: %.2f -> %.2f m/s" % [run_rel.v_take, run_rel.v_land])
	_check(run.dist >= 1.4 * walk.dist, "run-jump %.2f m vs walk-jump %.2f m" % [run.dist, walk.dist])
	# Coyote time: a jump pressed just after running off an edge still counts.
	for late: float in [0.07, 0.25]:
		await _start(Vector3(-4, 4, 58))
		p.sim = {"move": FWD, "run": true}
		var t := 0.0
		while p.is_on_floor() and t < 3.0:
			await _frames(1)
			t += DT
		await _hold({"move": FWD, "run": true}, late)
		await _hold({"move": FWD, "run": true, "jump": true}, DT * 2)
		var jumped := p.velocity.y > 2.0
		if late < 0.1:
			_check(jumped, "coyote: jump %.2f s after leaving the edge works (vy %.2f)" % [late, p.velocity.y])
		else:
			_check(not jumped, "coyote window ends: jump %.2f s late does nothing (vy %.2f)" % [late, p.velocity.y])
		await _hold({"move": Vector2.ZERO}, 1.4)
	# Jump buffer: pressed just before touching down, the jump fires on landing.
	await _start(Vector3(-30, 0, 0))
	await _hold({"move": Vector2.ZERO, "jump": true}, DT * 2)
	p.sim = {"move": Vector2.ZERO}
	var t2 := 0.0
	while t2 < 1.5 and not (p.velocity.y < 0.0 and _local().y < 0.22):
		await _frames(1)
		t2 += DT
	await _hold({"move": Vector2.ZERO, "jump": true}, DT * 6)
	_check(p.velocity.y > 2.0, "jump buffer: early press jumps on landing (vy %.2f)" % p.velocity.y)
	p.sim = {}
	await _frames(60)


# ------------------------------------------------------------------------------------------- slide
func _r_slide() -> void:
	await _course()
	var p := _p()
	# Standing, the bar blocks; a slide goes under it fast.
	await _start(Vector3(-8, 0, 8))
	await _hold({"move": FWD, "run": true}, 2.5)
	_check(_local().x < -0.2, "standing up, the 1.3 m bar blocks (x %.2f)" % _local().x)
	await _start(Vector3(-14, 0, 8))
	p.sim = {"move": FWD, "run": true}
	while _local().x < -3.4:
		await _frames(1)
	var v0 := _hspeed()
	await _hold({"move": FWD, "run": true, "crouch": true}, DT * 3)
	var peak := _hspeed()
	_check(p.motor.mode == Locomotion.M.SLIDE and p.crouching, "crouch at a sprint starts a slide (mode %s)" % p.motor.mode_name())
	_check(peak >= v0 + 1.2, "slide entry boost: %.2f -> %.2f m/s" % [v0, peak])
	var t := 0.0
	var passed := -1.0
	var min_speed_early := 99.0
	while t < 1.6:
		await _frames(1)
		t += DT
		if t < 0.6:
			min_speed_early = minf(min_speed_early, _hspeed())
		if passed < 0.0 and _local().x > 0.5:
			passed = t
	_check(min_speed_early > 4.5, "slide holds speed: min %.2f m/s over the first 0.6 s" % min_speed_early)
	_check(passed > 0.0 and passed < 0.9, "slid under the bar in %.2f s" % passed)
	await _hold({"move": FWD, "run": true}, 0.6)
	_check(not p.crouching, "released crouch: standing again past the bar")
	# Slide-jump launches with the slide's speed.
	await _start(Vector3(-30, 0, 0))
	await _hold({"move": FWD, "run": true}, 1.2)
	await _hold({"move": FWD, "run": true, "crouch": true}, 0.2)
	var take := p.global_position
	await _hold({"move": FWD, "run": true, "crouch": true, "jump": true}, DT)
	var v_take := _hspeed()
	p.sim = {"move": Vector2.ZERO, "jump": true}
	var air := 0.0
	while air < 2.0:
		await _frames(1)
		air += DT
		if air > 0.1 and p.is_on_floor():
			break
	var d := Vector2(p.global_position.x - take.x, p.global_position.z - take.z).length()
	_check(_ev("slide_jump") and v_take >= 6.4, "slide-jump take-off at %.2f m/s" % v_take)
	_check(d >= 4.4, "slide-jump carries %.2f m with keys released" % d)
	# Power slide (skill) goes further.
	var dist := {}
	for skills: Array in [[], ["slide_boost"]]:
		await _start(Vector3(-30, 0, 0), skills)
		await _hold({"move": FWD, "run": true}, 1.2)
		var x0 := _local().x
		p.sim = {"move": FWD, "crouch": true}
		var tt := 0.0
		await _frames(2)
		while p.motor.mode == Locomotion.M.SLIDE and tt < 4.0:
			await _frames(1)
			tt += DT
		dist[str(skills)] = _local().x - x0
	_log("slide distance %s" % str(dist))
	_check(dist["[\"slide_boost\"]"] > dist["[]"] + 1.0, "Power slide goes further: %.2f m vs %.2f m" % [dist["[\"slide_boost\"]"], dist["[]"]])
	p.sim = {}


# ----------------------------------------------------------------------------------------- parkour
## Run at an obstacle on a lane and press jump at `jump_x`; returns the feet position after `t` seconds.
func _attempt(lane_z: float, skills: Array, jump_x: float, t: float, start_x: float = -6.0) -> Vector3:
	var p := _p()
	await _start(Vector3(start_x, 0, lane_z), skills)
	p.sim = {"move": FWD, "run": true}
	var guard := 0.0
	while _local().x < jump_x and guard < 4.0:
		await _frames(1)
		guard += DT
	await _hold({"move": FWD, "run": true, "jump": true}, 0.1)
	await _hold({"move": FWD, "run": true}, t)
	p.sim = {}
	return _local()


func _r_parkour() -> void:
	await _course()
	var p := _p()
	var at: Vector3
	# Mantle (innate): 1.1 m box.
	at = await _attempt(16, [], -1.0, 0.9)
	_check(_ev("mantle") and absf(at.y - 1.1) < 0.08 and at.x > 0.1, "mantle onto a 1.1 m box (feet %s)" % str(at.snapped(Vector3.ONE * 0.01)))
	# Climb: 2.4 m block is out of reach without it, climbable with it.
	at = await _attempt(24, [], -1.2, 1.4)
	_check(at.y < 0.3 and not _ev("hang"), "2.4 m ledge out of reach without Climb (feet y %.2f)" % at.y)
	at = await _attempt(24, ["climb"], -1.2, 1.6)
	_check(_ev("hang") and _ev("climb_up") and absf(at.y - 2.4) < 0.08, "Climb: catch, hang, climb a 2.4 m ledge (feet y %.2f)" % at.y)
	# Hang without pushing: stays hanging; crouch drops.
	await _start(Vector3(-6, 0, 24), ["climb"])
	p.sim = {"move": FWD, "run": true}
	while _local().x < -1.2:
		await _frames(1)
	await _hold({"move": FWD, "run": true, "jump": true}, 0.1)
	var hung := false
	var tt := 0.0
	while tt < 1.0 and not hung:
		await _hold({"move": FWD, "jump": true}, DT)
		tt += DT
		hung = p.motor.mode == Locomotion.M.HANG
	await _hold({"move": Vector2.ZERO}, 0.8)
	_check(p.motor.mode == Locomotion.M.HANG, "let go of forward: keep hanging (mode %s)" % p.motor.mode_name())
	await _hold({"move": Vector2.ZERO, "crouch": true}, 0.8)
	_check(_ev("drop") and _local().y < 0.3, "crouch drops from the ledge (feet y %.2f)" % _local().y)
	# Running wall grab: 3.5 m block.
	at = await _attempt(32, ["climb"], -1.4, 1.6)
	_check(at.y < 0.3, "3.5 m ledge out of reach with Climb only (feet y %.2f)" % at.y)
	at = await _attempt(32, ["climb", "wall_climb"], -1.4, 1.8)
	_check(_ev("wall_climb") and absf(at.y - 3.5) < 0.08, "Running wall grab: up a 3.5 m wall (feet y %.2f)" % at.y)
	# Low wall: without Speed vault a slow clamber; with it you clear it and keep running.
	await _start(Vector3(-8, 0, 40))
	p.sim = {"move": FWD, "run": true}
	while _local().x < -1.0:
		await _frames(1)
	var v_cl := _hspeed()
	await _hold({"move": FWD, "run": true, "jump": true}, 0.1)
	var t_cl := 0.1
	while p.motor.mode == Locomotion.M.VAULT and t_cl < 2.0:
		await _frames(1)
		t_cl += DT
	_check(_ev("clamber") and not _ev("vault") and _local().x > 0.7, "no Speed vault: clamber over the low wall (feet %s)" % str(_local().snapped(Vector3.ONE * 0.01)))
	_check(t_cl >= 0.5, "a clamber is slow: %.2f s, %.2f m/s in" % [t_cl, v_cl])
	await _start(Vector3(-8, 0, 40), ["vault"])
	p.sim = {"move": FWD, "run": true}
	while _local().x < -1.0:
		await _frames(1)
	var v_in := _hspeed()
	await _hold({"move": FWD, "run": true, "jump": true}, 0.1)
	var t_vault := 0.1
	while p.motor.mode == Locomotion.M.VAULT and t_vault < 1.5:
		await _frames(1)
		t_vault += DT
	await _frames(2)
	_check(_ev("vault") and _local().x > 0.7 and _local().y < 0.1, "Speed vault clears the 0.9 m wall (feet %s)" % str(_local().snapped(Vector3.ONE * 0.01)))
	_check(_hspeed() >= 0.8 * v_in and t_vault < 0.8, "vault keeps speed: %.2f -> %.2f m/s in %.2f s" % [v_in, _hspeed(), t_vault])
	# Fences (see-through layer) are never climbable.
	at = await _attempt(64, ["climb", "wall_climb"], -1.4, 1.6)
	_check(at.x < 0.0 and at.y < 0.3, "fence panel is not climbable (feet %s)" % str(at.snapped(Vector3.ONE * 0.01)))
	p.sim = {}


func _wallrun_try(skills: Array, jump_out: bool) -> Dictionary:
	var p := _p()
	await _start(Vector3(-14, 0, 49.15), skills)
	p.sim = {"move": FWD, "run": true}
	while _local().x < -6.0:
		await _frames(1)
	await _hold({"move": FWD, "run": true, "jump": true}, DT * 2)
	var x0 := _local().x
	var air := 0.0
	var roll := 0.0
	var vz_out := 0.0
	p.sim = {"move": FWD, "run": true}
	while air < 2.5:
		await _frames(1)
		air += DT
		roll = maxf(roll, absf(p.cam.rotation.z))
		if jump_out and p.motor.mode == Locomotion.M.WALL_RUN and p.motor._mode_t > 0.4:
			await _hold({"move": FWD, "run": true, "jump": true}, DT * 2)
			vz_out = -p.velocity.z  # the wall faces -Z
			jump_out = false
		if air > 0.1 and p.is_on_floor():
			break
	p.sim = {}
	return {"air": air, "travel": _local().x - x0, "roll_deg": rad_to_deg(roll), "out": vz_out}


func _r_wallrun() -> void:
	await _course()
	var p := _p()
	var plain := await _wallrun_try([], false)
	_check(not _ev("wall_run") and plain.air < 0.9, "no Wall run: an ordinary jump (%.2f s in the air)" % plain.air)
	var wr := await _wallrun_try(["wall_run"], false)
	_log("wall run %s" % str(wr))
	_check(_ev("wall_run") and wr.air > 1.1 and wr.travel > 6.0, "Wall run: %.2f s off the ground, %.2f m along the wall" % [wr.air, wr.travel])
	_check(wr.roll_deg > 6.0, "camera leans during the wall run (%.1f°)" % wr.roll_deg)
	var kick := await _wallrun_try(["wall_run"], true)
	var jump := await _wallrun_try(["wall_run", "wall_jump"], true)
	_check(kick.out > 1.5 and kick.out < 4.0, "jump without Wall jump: small push-off (%.2f m/s)" % kick.out)
	_check(jump.out >= 4.0, "Wall jump: strong kick off the wall (%.2f m/s)" % jump.out)
	# Drops: a 4 m fall staggers; with Breakfall roll the momentum survives.
	for skills: Array in [[], ["vault", "roll"]]:
		await _start(Vector3(-6, 4, 58), skills)
		p.sim = {"move": FWD, "run": true}
		var t := 0.0
		while t < 3.0:
			await _frames(1)
			t += DT
			if _local().y < 0.05 and p.is_on_floor():
				break
		await _hold({"move": FWD, "run": true}, 0.2)
		var spd := _hspeed()
		if skills.is_empty():
			_check(_ev("stagger") and spd < 4.0, "4 m drop without a roll: stagger (%.2f m/s after 0.2 s)" % spd)
		else:
			_check(_ev("roll") and not _ev("stagger") and spd > 4.5, "Breakfall roll keeps momentum (%.2f m/s after 0.2 s)" % spd)
	# Kinetic dash: burst at the top of a jump throws you forward.
	for skills: Array in [[], ["slide_boost", "air_dash"]]:
		await _start(Vector3(-30, 0, 0), skills)
		await _hold({"move": FWD}, 0.6)
		await _hold({"move": FWD, "jump": true}, 0.3)
		await _hold({"move": FWD, "jump": true, "burst": true}, DT * 2)
		var spd := _hspeed()
		if skills.is_empty():
			_check(not _ev("air_dash") and spd < 5.0, "burst in the air without Kinetic dash: no dash (%.2f m/s)" % spd)
		else:
			_check(_ev("air_dash") and spd >= 8.0, "Kinetic dash: %.2f m/s in the air" % spd)
		await _hold({"move": Vector2.ZERO}, 1.0)
	p.sim = {}
