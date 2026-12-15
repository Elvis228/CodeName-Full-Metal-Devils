class_name Locomotion
extends RefCounted
## Momentum movement and parkour for the Player.
##
## Ground: exponential acceleration toward the wish velocity. Speed above the current cap (a run-jump landing, a slide
## exit, the end of a burst) bleeds off over about a second instead of vanishing. Air: input steers and can add speed
## up to the wish speed, but never removes momentum, so a run-jump carries forward even with the keys released.
## Parkour modes are gated by MobilityModel (Deck → Mobility). Probes only see world collision (layer 1):
## see-through fences (16) and people (4) are never climbable, which keeps the annex yard's intended routes.

signal jumped
signal landed(impact: float)
signal slid
signal mode_changed(from: int, to: int)

enum M { GROUND, AIR, SLIDE, MANTLE, VAULT, HANG, CLIMB_UP, WALL_CLIMB, WALL_RUN, ROLL }
const MODE_NAMES: Array[String] = ["ground", "air", "slide", "mantle", "vault", "hang", "climb_up", "wall_climb", "wall_run", "roll"]


## One tick of controls. Filled from the keyboard, the autopilot or a test.
class Intent:
	var move := Vector2.ZERO      # Input.get_vector convention: y < 0 is forward
	var run := false
	var crouch := false
	var crouch_pressed := false
	var jump := false
	var jump_pressed := false


# Ground and air
const WALK := 3.2
const RUN := 5.6
const CROUCH := 1.7
const ACCEL_RATE := 11.0        # 1/s, exponential approach to the wish velocity
const STOP_RATE := 10.0         # 1/s with no input
const OVERSPEED_RATE := 2.2     # 1/s bleed of speed above the cap while still pushing that way
const TURN_RATE := 12.0         # 1/s, direction follow while above the cap
const AIR_ACCEL := 6.5          # m/s², only ever up to the wish speed
const AIR_STEER := 0.9          # 1/s, turns existing momentum toward the input without changing its size
const AIR_DRAG := 0.05          # 1/s
const JUMP_V := 4.5
const GRAVITY := 12.5           # rising with jump held
const HOP_GRAVITY := 22.0       # rising with jump released early: short hop
const FALL_GRAVITY := 15.5
const MAX_FALL := 32.0
const COYOTE := 0.12
const JUMP_BUFFER := 0.15
const SPRINT_JUMP_BOOST := 0.8  # m/s added along the run on take-off
const SPRINT_JUMP_CAP := 1.25   # × run speed
# Slide
const SLIDE_MIN := 4.2
const SLIDE_BOOST := 1.6
const SLIDE_BOOST_POWER := 2.6
const SLIDE_MAX := 8.6
const SLIDE_FRICTION := 2.6     # m/s²
const SLIDE_FRICTION_POWER := 1.7
const SLIDE_TIME := 1.0         # after this the slide brakes hard
const SLIDE_TIME_POWER := 1.6
const SLIDE_LATE_FRICTION := 7.0
const SLIDE_EXIT := 2.5
const SLIDE_STEER := 1.2
const SLIDE_REBOOST := 0.9      # s between boosted slides (no speed farming)
const SLIDE_JUMP_EXTRA := 0.4
const SLIDE_JUMP_EXTRA_POWER := 1.1
# Ledges and obstacles (heights are above the feet)
const LEDGE_MIN := 0.4
const MANTLE_GROUND_MAX := 1.35 # chest height, from standing with the jump key
const MANTLE_AIR_MAX := 1.0     # without Climb, mid-air catches stop here
const MANTLE_DIRECT_MAX := 1.2  # above this, Climb hangs first
const CLIMB_REACH := 2.05       # with Climb: hands above the head
const PROBE_REACH := 0.6
const VAULT_MIN := 0.45
const VAULT_MAX := 1.25
const VAULT_DEPTH := 1.3
const VAULT_SPEED := 3.6
const HANG_DROP := 1.55         # feet below the ledge top while hanging (eyes just over the edge)
# Walls
const WALL_PROBE := 0.42
const WALLRUN_MIN_SPEED := 4.0
const WALLRUN_SPEED := 6.2
const WALLRUN_TIME := 1.35
const WALLRUN_GRAVITY := 4.5
const WALLRUN_LIFT := 2.2
const WALLCLIMB_V := 6.0
const WALLCLIMB_GRAVITY := 9.0
const WALLCLIMB_TIME := 0.55
const WALLJUMP_OUT := 5.0
const WALLJUMP_UP := 5.0
const WALLKICK_OUT := 2.6       # push-off without Wall jump
const WALLKICK_UP := 3.0
# Landing
const HARD_LAND := 8.0          # m/s down (a drop of roughly 2 m)
const ROLL_TIME := 0.5
const STAGGER_TIME := 0.35
const DASH_SPEED := 8.5

var body: Player
var mode: int = M.GROUND
var parkour: bool = true        # off for the autopilot: route tests walk and must never vault by accident
var speed_mult: float = 1.0     # kinetic burst, set by the player every tick
var events: Array[String] = []  # recent events, newest last (tests and HUD)
var last_takeoff: Vector3 = Vector3.ZERO
var last_land: Vector3 = Vector3.ZERO
var _mode_t := 0.0
var _coyote := 0.0
var _buffer := 0.0
var _air_t := 0.0
var _jump_rising := false
var _slide_t := 0.0
var _slide_cd := 0.0
var _slide_power := false
var _stagger := 0.0
var _roll_t := 0.0
var _ledge_block := 0.0
var _hang_push := 0.0
var _ledge: Dictionary = {}
var _wall_n := Vector3.ZERO
var _wr_side := 0.0
var _wr_block_n := Vector3.ZERO
var _wr_block_t := 0.0
var _sc_from := Vector3.ZERO
var _sc_to := Vector3.ZERO
var _sc_peak := 0.0
var _sc_dur := 0.3
var _sc_exit := Vector3.ZERO
var _wc_used := false           # one running wall grab per airtime
var _wc_in := 0.6               # approach speed into the wall during a running wall grab
var _cap_tall: CapsuleShape3D
var _cap_low: CapsuleShape3D


func _init(b: Player) -> void:
	body = b
	_cap_tall = CapsuleShape3D.new()
	_cap_tall.radius = Player.RADIUS - 0.04
	_cap_tall.height = Player.HEIGHT
	_cap_low = CapsuleShape3D.new()
	_cap_low.radius = Player.RADIUS - 0.04
	_cap_low.height = Player.HEIGHT_CROUCH


func can(ability: String) -> bool:
	return parkour and WorldState.state.mobility.has(ability)


func mode_name() -> String:
	return MODE_NAMES[mode]


func reset() -> void:
	_set_mode(M.GROUND)
	_coyote = 0.0
	_buffer = 0.0
	_stagger = 0.0
	_jump_rising = false
	_wr_block_t = 0.0
	_ledge_block = 0.0


## 0..1 progress through a scripted move (mantle, vault, climb-up, roll); 0 otherwise. Drives camera cues.
func scripted_u() -> float:
	match mode:
		M.MANTLE, M.VAULT, M.CLIMB_UP:
			return clampf(_mode_t / _sc_dur, 0.0, 1.0)
		M.ROLL:
			return clampf(_mode_t / ROLL_TIME, 0.0, 1.0)
	return 0.0


## Camera roll in degrees: lean away from a wall being run, a slight lean in a slide.
func camera_roll() -> float:
	match mode:
		M.WALL_RUN:
			return -_wr_side * 11.0
		M.SLIDE:
			return 3.0
		M.MANTLE, M.CLIMB_UP:
			return 2.5 * sin(scripted_u() * PI)
	return 0.0


## Extra camera pitch in radians for scripted moves (look down over the edge, the dip of a roll).
func camera_pitch() -> float:
	var u := scripted_u()
	match mode:
		M.MANTLE, M.CLIMB_UP:
			return -0.14 * sin(u * PI)
		M.VAULT:
			return -0.08 * sin(u * PI)
		M.ROLL:
			return -0.55 * sin(u * PI)
	return 0.0


func sliding() -> bool:
	return mode == M.SLIDE


func _set_mode(m: int) -> void:
	if m == mode:
		return
	var from := mode
	mode = m
	_mode_t = 0.0
	mode_changed.emit(from, m)


func _event(e: String) -> void:
	events.append(e)
	if events.size() > 40:
		events.pop_front()


# ------------------------------------------------------------------------------------------- tick
func step(it: Intent, dt: float) -> void:
	_mode_t += dt
	_buffer = maxf(0.0, _buffer - dt)
	if it.jump_pressed:
		_buffer = JUMP_BUFFER
	_slide_cd = maxf(0.0, _slide_cd - dt)
	_stagger = maxf(0.0, _stagger - dt)
	_wr_block_t = maxf(0.0, _wr_block_t - dt)
	_ledge_block = maxf(0.0, _ledge_block - dt)
	match mode:
		M.MANTLE, M.VAULT, M.CLIMB_UP:
			_step_scripted(dt)
		M.HANG:
			_step_hang(it, dt)
		M.WALL_CLIMB:
			_step_wall_climb(it, dt)
		M.WALL_RUN:
			_step_wall_run(it, dt)
		M.SLIDE:
			_step_slide(it, dt)
		_:
			_step_free(it, dt)


func _wish(it: Intent) -> Vector3:
	var d := body.global_transform.basis * Vector3(it.move.x, 0.0, it.move.y)
	d.y = 0.0
	return d.limit_length(1.0)


func _cap(it: Intent) -> float:
	if mode == M.ROLL:
		return RUN * speed_mult  # a breakfall roll keeps the run
	var s := CROUCH if body.crouching else (RUN if it.run else WALK)
	return s * speed_mult * (0.4 if _stagger > 0.0 else 1.0)


func _step_free(it: Intent, dt: float) -> void:
	var was_floor := body.is_on_floor()
	var v := body.velocity
	var hv := Vector3(v.x, 0.0, v.z)
	if was_floor:
		_coyote = COYOTE
		_air_t = 0.0
		_wr_block_t = 0.0
		_wc_used = false
		if mode == M.AIR:
			_set_mode(M.GROUND)
	else:
		_coyote = maxf(0.0, _coyote - dt)
		_air_t += dt
		if mode == M.GROUND:
			_set_mode(M.AIR)
	if mode == M.ROLL:
		_roll_t -= dt
		if _roll_t <= 0.0:
			_set_mode(M.GROUND if was_floor else M.AIR)
	var grounded := was_floor or _coyote > 0.0
	# Crouch while sprinting: slide.
	if was_floor and mode != M.ROLL and it.crouch_pressed and hv.length() >= SLIDE_MIN and can("slide"):
		_enter_slide(hv, true)
		return
	body.update_crouch(it.crouch or mode == M.ROLL, dt)
	var wish := _wish(it)
	# Jump key on the ground: a vault, mantle or running wall grab takes the place of a plain jump.
	if _buffer > 0.0 and grounded and mode != M.ROLL and parkour:
		if _try_vault(hv, wish) or _try_mantle_ground(hv, wish) or _try_wall_climb(hv):
			return
	hv = _ground_move(hv, wish, _cap(it), dt) if was_floor else _air_move(hv, wish, _cap(it), dt)
	var airborne := not was_floor
	if _buffer > 0.0 and grounded and not body.crouching:
		hv = _jump(hv, it)
		v.y = JUMP_V
		airborne = true
	elif _buffer > 0.0 and not grounded and can("wall_jump"):
		var n := _touching_wall(hv)
		if n != Vector3.ZERO:
			_buffer = 0.0
			hv = (hv - n * hv.dot(n)) * 0.85 + n * WALLJUMP_OUT
			v.y = WALLJUMP_UP
			_jump_rising = false
			_wr_block_n = n
			_wr_block_t = 0.4
			_event("wall_jump")
			jumped.emit()
	if airborne:
		var g := FALL_GRAVITY
		if v.y > 0.0:
			g = GRAVITY if (not _jump_rising or it.jump) else HOP_GRAVITY
		v.y = maxf(v.y - g * dt, -MAX_FALL)
		if v.y <= 0.0:
			_jump_rising = false
		if was_floor:
			_set_mode(M.AIR)
		elif parkour:
			if _try_air_ledge(wish, hv):
				return
			if _air_t < 0.3 and v.y > 0.0 and _try_wall_climb(hv):
				return
			if _try_wall_run(hv, wish, v.y):
				return
	var vy_before := v.y
	body.velocity = Vector3(hv.x, v.y, hv.z)
	if was_floor and v.y <= 0.0:
		body.step_up(hv * dt)
	body.move_and_slide()
	if not was_floor and body.is_on_floor():
		_on_land(vy_before, it)


func _ground_move(hv: Vector3, wish: Vector3, cap: float, dt: float) -> Vector3:
	var spd := hv.length()
	if wish.length_squared() < 0.0001:
		return hv * exp(-STOP_RATE * dt) if spd > 0.05 else Vector3.ZERO
	if spd > cap + 0.05 and hv.dot(wish) > 0.0:
		# Above the cap but still pushing that way: keep the momentum and bleed it, turning with the input.
		var dir := (hv / spd).slerp(wish.normalized(), 1.0 - exp(-TURN_RATE * dt))
		return dir * (cap + (spd - cap) * exp(-OVERSPEED_RATE * dt))
	var target := wish * cap
	return target + (hv - target) * exp(-ACCEL_RATE * dt)


func _air_move(hv: Vector3, wish: Vector3, cap: float, dt: float) -> Vector3:
	if wish.length_squared() > 0.0001:
		var wd := wish.normalized()
		var add := cap * wish.length() - hv.dot(wd)
		if add > 0.0:
			hv += wd * minf(add, AIR_ACCEL * dt)
		var spd := hv.length()
		if spd > 0.5 and (hv / spd).dot(wd) > -0.1:
			hv = (hv / spd).slerp(wd, 1.0 - exp(-AIR_STEER * dt)) * spd
	return hv * exp(-AIR_DRAG * dt)


func _jump(hv: Vector3, it: Intent) -> Vector3:
	_buffer = 0.0
	_coyote = 0.0
	_jump_rising = true
	var spd := hv.length()
	if it.run and spd > WALK + 0.2:
		var cap := RUN * speed_mult * SPRINT_JUMP_CAP
		hv = hv / spd * maxf(spd, minf(spd + SPRINT_JUMP_BOOST, cap))
	last_takeoff = body.global_position
	_event("jump")
	jumped.emit()
	return hv


func _on_land(vy: float, it: Intent) -> void:
	var impact := -vy
	var hv := Vector3(body.velocity.x, 0.0, body.velocity.z)
	_jump_rising = false
	last_land = body.global_position
	_event("land")
	landed.emit(impact)
	if impact >= HARD_LAND:
		if can("roll") and hv.length() > 2.0:
			_set_mode(M.ROLL)
			_roll_t = ROLL_TIME
			_event("roll")
			return
		_stagger = STAGGER_TIME
		body.velocity.x *= 0.45
		body.velocity.z *= 0.45
		_event("stagger")
	elif it.crouch and hv.length() >= SLIDE_MIN and can("slide"):
		_enter_slide(hv, false)  # land straight into a slide, momentum kept
		return
	_set_mode(M.GROUND)


# ------------------------------------------------------------------------------------------ slide
func _enter_slide(hv: Vector3, boost: bool) -> void:
	_slide_power = can("slide_boost")
	var b := 0.0
	if boost and _slide_cd <= 0.0:
		b = SLIDE_BOOST_POWER if _slide_power else SLIDE_BOOST
	var spd := hv.length()
	spd = minf(spd + b, maxf(SLIDE_MAX, spd))
	var dir := hv.normalized()
	body.velocity = Vector3(dir.x * spd, minf(body.velocity.y, 0.0), dir.z * spd)
	body.update_crouch(true, 0.0)
	_slide_t = 0.0
	_set_mode(M.SLIDE)
	_event("slide")
	slid.emit()


func _end_slide(to: int) -> void:
	_slide_cd = SLIDE_REBOOST
	_set_mode(to)


func _step_slide(it: Intent, dt: float) -> void:
	body.update_crouch(true, dt)
	_slide_t += dt
	var v := body.velocity
	var hv := Vector3(v.x, 0.0, v.z)
	var on_floor := body.is_on_floor()
	var spd := hv.length()
	var dir := hv / spd if spd > 0.01 else -body.global_transform.basis.z
	if on_floor:
		_coyote = COYOTE
		# Slopes: gravity along the floor speeds a slide up downhill and slows it uphill.
		var n := body.get_floor_normal()
		var g := Vector3.DOWN * GRAVITY
		var along := g - n * n.dot(g)
		hv += Vector3(along.x, 0.0, along.z) * dt
		spd = hv.length()
		if spd > 0.01:
			dir = hv / spd
		var t_max := SLIDE_TIME_POWER if _slide_power else SLIDE_TIME
		var fr := (SLIDE_FRICTION_POWER if _slide_power else SLIDE_FRICTION) + (SLIDE_LATE_FRICTION if _slide_t > t_max else 0.0)
		spd = maxf(0.0, spd - fr * dt)
		var wish := _wish(it)
		if wish.length_squared() > 0.01 and wish.normalized().dot(dir) > -0.2:
			dir = dir.slerp(wish.normalized(), 1.0 - exp(-SLIDE_STEER * dt))
		hv = dir * spd
	else:
		_coyote = maxf(0.0, _coyote - dt)
		v.y = maxf(v.y - FALL_GRAVITY * dt, -MAX_FALL)
	if _buffer > 0.0 and (on_floor or _coyote > 0.0) and body.can_stand():
		# Slide-jump: stand up and launch with the slide's speed.
		body.update_crouch(false, 0.0)
		hv = dir * (spd + (SLIDE_JUMP_EXTRA_POWER if _slide_power else SLIDE_JUMP_EXTRA))
		v.y = JUMP_V
		_buffer = 0.0
		_coyote = 0.0
		_jump_rising = true
		last_takeoff = body.global_position
		_end_slide(M.AIR)
		_event("slide_jump")
		jumped.emit()
	elif not on_floor and _slide_t > 0.06:
		_end_slide(M.AIR)  # slid off an edge: keep going
	elif spd < SLIDE_EXIT:
		_end_slide(M.GROUND)
	elif not it.crouch and _slide_t > 0.25 and body.can_stand():
		_end_slide(M.GROUND)  # let go of crouch: back on your feet, momentum kept
	body.velocity = Vector3(hv.x, v.y, hv.z)
	if on_floor and v.y <= 0.0:
		body.step_up(hv * dt)
	body.move_and_slide()


# ---------------------------------------------------------------------------------------- probes
func _space() -> PhysicsDirectSpaceState3D:
	return body.get_world_3d().direct_space_state


func _ray(from: Vector3, to: Vector3, mask: int = 1) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(from, to, mask)
	q.exclude = [body.get_rid()]
	return _space().intersect_ray(q)


## A capsule standing at `feet` overlaps nothing (world, people, fences).
func capsule_free(feet: Vector3, low: bool = true) -> bool:
	var q := PhysicsShapeQueryParameters3D.new()
	var s := _cap_low if low else _cap_tall
	q.shape = s
	q.transform = Transform3D(Basis(), feet + Vector3(0.0, s.height * 0.5 + 0.03, 0.0))
	q.collision_mask = 1 | 4 | 16
	q.exclude = [body.get_rid()]
	return _space().intersect_shape(q, 1).is_empty()


## The near face and top of an obstacle in front: {"face", "n" (horizontal face normal), "top", "h"} or {}.
func _probe_edge(dir: Vector3, min_h: float, max_h: float, reach: float) -> Dictionary:
	dir = Vector3(dir.x, 0.0, dir.z)
	if dir.length_squared() < 0.0001:
		return {}
	dir = dir.normalized()
	var feet := body.global_position
	var face := {}
	var h := min_h + 0.05
	while h <= max_h + 0.01:
		var o := feet + Vector3.UP * h
		var hit := _ray(o, o + dir * (Player.RADIUS + reach))
		if not hit.is_empty() and absf((hit.normal as Vector3).y) < 0.5:
			face = hit
			break
		h += 0.2
	if face.is_empty():
		return {}
	var n := Vector3(face.normal.x, 0.0, face.normal.z).normalized()
	if n.dot(-dir) < 0.5:
		return {}  # glancing (more than 60° off): not this surface
	var fp: Vector3 = face.position
	for d: float in [0.12, 0.3]:
		var c := Vector3(fp.x, feet.y, fp.z) - n * d
		var top := _ray(c + Vector3.UP * (max_h + 0.3), c + Vector3.UP * (min_h - 0.05))
		if top.is_empty() or (top.normal as Vector3).y < 0.7:
			continue
		var th: float = (top.position as Vector3).y - feet.y
		if th < min_h or th > max_h:
			continue
		return {"face": fp, "n": n, "top": top.position, "h": th}
	return {}


## A ledge the player can stand on: the edge plus floor and crouch room on top, and no ceiling over the climb.
func find_ledge(dir: Vector3, min_h: float, max_h: float, reach: float = PROBE_REACH) -> Dictionary:
	var e := _probe_edge(dir, min_h, max_h, reach)
	if e.is_empty():
		return {}
	var feet := body.global_position
	var n: Vector3 = e.n
	var top: Vector3 = e.top
	var fp: Vector3 = e.face
	var land := Vector3(fp.x, top.y, fp.z) - n * (Player.RADIUS + 0.14)
	var floor_hit := _ray(land + Vector3.UP * 0.3, land + Vector3.DOWN * 0.3)
	if floor_hit.is_empty() or (floor_hit.normal as Vector3).y < 0.7:
		return {}  # thin wall: nothing to stand on
	land.y = (floor_hit.position as Vector3).y
	if not capsule_free(land):
		return {}
	if not _ray(feet + Vector3.UP * 1.2, Vector3(feet.x, top.y + 1.25, feet.z)).is_empty():
		return {}  # a ceiling over the approach
	e["land"] = land
	return e


func _probe_vault(dir: Vector3, reach: float) -> Dictionary:
	var e := _probe_edge(dir, VAULT_MIN, VAULT_MAX, reach)
	if e.is_empty():
		return {}
	var feet := body.global_position
	var into: Vector3 = -(e.n as Vector3)
	var fp: Vector3 = e.face
	var top_y: float = (e.top as Vector3).y
	var depth := -1.0
	var d := 0.15
	while d <= VAULT_DEPTH:
		var c := Vector3(fp.x, top_y, fp.z) + into * d
		if _ray(c + Vector3.UP * 0.1, c + Vector3.DOWN * 0.2).is_empty():
			depth = d
			break
		d += 0.1
	if depth < 0.0:
		return {}  # too deep to clear: mantle onto it instead
	var lx := Vector3(fp.x, feet.y, fp.z) + into * (depth + Player.RADIUS + 0.3)
	var g := _ray(Vector3(lx.x, top_y + 0.1, lx.z), lx + Vector3.DOWN * 0.9)
	if g.is_empty() or (g.normal as Vector3).y < 0.7:
		return {}
	var land: Vector3 = g.position
	if land.y > feet.y + 0.35 or not capsule_free(land):
		return {}
	if not capsule_free(Vector3(fp.x, top_y + 0.06, fp.z) + into * (depth * 0.5)):
		return {}  # no room to pass over the top
	return {"edge": e, "land": land, "top_y": top_y}


func _probe_side_wall(dir: Vector3) -> Dictionary:
	var feet := body.global_position
	var right := dir.cross(Vector3.UP).normalized()
	for side: float in [1.0, -1.0]:
		for hgt: float in [1.0, 1.45]:
			var o := feet + Vector3.UP * hgt
			var hit := _ray(o, o + right * side * (Player.RADIUS + WALL_PROBE))
			if not hit.is_empty() and absf((hit.normal as Vector3).y) < 0.25:
				return {"n": Vector3(hit.normal.x, 0.0, hit.normal.z).normalized(), "side": side}
	return {}


func _touching_wall(hv: Vector3) -> Vector3:
	if body.is_on_wall():
		var n := body.get_wall_normal()
		n.y = 0.0
		if n.length_squared() > 0.01:
			return n.normalized()
	var dir := hv.normalized() if hv.length_squared() > 0.25 else -body.global_transform.basis.z
	var w := _probe_side_wall(Vector3(dir.x, 0.0, dir.z).normalized())
	if not w.is_empty():
		return w.n
	var feet := body.global_position + Vector3.UP * 1.1
	var hit := _ray(feet, feet + dir * (Player.RADIUS + WALL_PROBE))
	if not hit.is_empty() and absf((hit.normal as Vector3).y) < 0.25:
		return Vector3(hit.normal.x, 0.0, hit.normal.z).normalized()
	return Vector3.ZERO


# --------------------------------------------------------------------------------- ledges, vault
func _try_vault(hv: Vector3, wish: Vector3) -> bool:
	if not can("vault") or hv.length() < VAULT_SPEED:
		return false
	var dir := hv.normalized()
	if wish.length_squared() > 0.01 and wish.normalized().dot(dir) < 0.5:
		return false
	var p := _probe_vault(dir, 0.55 + hv.length() * 0.06)
	if p.is_empty():
		return false
	var from := body.global_position
	var to: Vector3 = p.land
	var spd := hv.length()
	var dist := Vector2(to.x - from.x, to.z - from.z).length()
	var out := Vector3(to.x - from.x, 0.0, to.z - from.z).normalized()
	_begin_scripted(M.VAULT, to, clampf(dist / maxf(spd, 4.0), 0.28, 0.7), float(p.top_y) + 0.08, out * spd * 0.97)
	return true


## Without Speed vault a thin waist-high wall is still passable: a slow clamber that costs the momentum.
func _try_clamber(dir: Vector3) -> bool:
	var p := _probe_vault(dir, 0.75)
	if p.is_empty():
		return false
	var to: Vector3 = p.land
	var from := body.global_position
	var out := Vector3(to.x - from.x, 0.0, to.z - from.z).normalized()
	_begin_scripted(M.VAULT, to, 0.55 + float((p.edge as Dictionary).h) * 0.2, float(p.top_y) + 0.12, out * 1.5, "clamber")
	return true


func _try_mantle_ground(hv: Vector3, wish: Vector3) -> bool:
	if not can("mantle"):
		return false
	var dir := wish if wish.length_squared() > 0.01 else -body.global_transform.basis.z
	var l := find_ledge(dir, LEDGE_MIN, MANTLE_GROUND_MAX, PROBE_REACH)
	if l.is_empty():
		return _try_clamber(dir)
	_begin_mantle(l, hv.length())
	return true


func _try_air_ledge(wish: Vector3, hv: Vector3) -> bool:
	if _ledge_block > 0.0 or wish.length_squared() < 0.04 or not can("mantle"):
		return false
	var reach_max := CLIMB_REACH if can("climb") else MANTLE_AIR_MAX
	var l := find_ledge(wish.normalized(), LEDGE_MIN, reach_max, 0.42)
	if l.is_empty():
		# Jumped early at a low wall: vault it from the air (Speed vault keeps the run, otherwise a clamber).
		var dir := wish.normalized()
		var fast := can("vault") and hv.length() >= VAULT_SPEED and dir.dot(hv.normalized()) > 0.5
		var p := _probe_vault(dir, 0.45)
		if p.is_empty():
			return false
		var to: Vector3 = p.land
		var from := body.global_position
		var out := Vector3(to.x - from.x, 0.0, to.z - from.z).normalized()
		if fast:
			var spd := hv.length()
			_begin_scripted(M.VAULT, to, clampf(Vector2(to.x - from.x, to.z - from.z).length() / spd, 0.25, 0.6), float(p.top_y) + 0.08, out * spd * 0.97)
		else:
			_begin_scripted(M.VAULT, to, 0.55, float(p.top_y) + 0.12, out * 1.5, "clamber")
		return true
	if float(l.h) <= MANTLE_DIRECT_MAX:
		_begin_mantle(l, Vector2(body.velocity.x, body.velocity.z).length())
	else:
		_enter_hang(l)
	return true


func _begin_mantle(l: Dictionary, spd_in: float) -> void:
	var h: float = l.h
	var n: Vector3 = l.n
	_ledge = l
	_begin_scripted(M.MANTLE, l.land, 0.2 + h * 0.2, 0.0, -n * clampf(spd_in * 0.8, 1.2, RUN))


func _enter_hang(l: Dictionary) -> void:
	_ledge = l
	_wall_n = l.n
	_sc_from = body.global_position
	var fp: Vector3 = l.face
	_sc_to = Vector3(fp.x, (l.top as Vector3).y - HANG_DROP, fp.z) + _wall_n * (Player.RADIUS + 0.04)
	body.velocity = Vector3.ZERO
	_hang_push = 0.0
	_buffer = 0.0
	_set_mode(M.HANG)
	_event("hang")


func _step_hang(it: Intent, dt: float) -> void:
	var u := clampf(_mode_t / 0.12, 0.0, 1.0)
	body.global_position = _sc_from.lerp(_sc_to, 1.0 - (1.0 - u) * (1.0 - u))
	body.velocity = Vector3.ZERO
	if u < 1.0:
		return
	var wish := _wish(it)
	_hang_push = _hang_push + dt if wish.dot(-_wall_n) > 0.3 else 0.0
	if _buffer > 0.0 or _hang_push > 0.08:
		_begin_scripted(M.CLIMB_UP, _ledge.land, 0.5, 0.0, -_wall_n * 1.2)
	elif it.crouch_pressed or wish.dot(_wall_n) > 0.5:
		_ledge_block = 0.4
		body.velocity = _wall_n * 0.8
		_set_mode(M.AIR)
		_event("drop")


func _begin_scripted(kind: int, to: Vector3, dur: float, peak_y: float, exit_v: Vector3, ev: String = "") -> void:
	_sc_from = body.global_position
	_sc_to = to
	_sc_dur = maxf(dur, 0.12)
	_sc_peak = peak_y
	_sc_exit = exit_v
	_buffer = 0.0
	_coyote = 0.0
	body.velocity = Vector3.ZERO
	body.update_crouch(true, 0.0)  # tuck over the edge
	_set_mode(kind)
	_event(ev if ev != "" else MODE_NAMES[kind])


func _step_scripted(_dt: float) -> void:
	var u := clampf(_mode_t / _sc_dur, 0.0, 1.0)
	var p: Vector3
	if mode == M.VAULT:
		var flat := _sc_from.lerp(_sc_to, u)
		var y := lerpf(lerpf(_sc_from.y, _sc_peak, smoothstep(0.0, 0.35, u)), _sc_to.y, smoothstep(0.6, 1.0, u))
		p = Vector3(flat.x, y, flat.z)
	else:
		# Rise first, then roll over the edge.
		var r := minf(1.0, u / 0.7)
		var rise := 1.0 - (1.0 - r) * (1.0 - r)
		var over := smoothstep(0.3, 1.0, u)
		p = Vector3(lerpf(_sc_from.x, _sc_to.x, over), lerpf(_sc_from.y, _sc_to.y, rise), lerpf(_sc_from.z, _sc_to.z, over))
	body.global_position = p
	body.velocity = Vector3.ZERO
	if u >= 1.0:
		body.velocity = _sc_exit
		_coyote = COYOTE
		_set_mode(M.GROUND)


# ------------------------------------------------------------------------------------------ walls
func _try_wall_climb(hv: Vector3) -> bool:
	if not can("wall_climb") or _wc_used or hv.length() < 3.0:
		return false
	var dir := hv.normalized()
	var o := body.global_position + Vector3.UP * 1.1
	var hit := _ray(o, o + dir * (Player.RADIUS + 0.9))
	if hit.is_empty() or absf((hit.normal as Vector3).y) > 0.3:
		return false
	var n := Vector3(hit.normal.x, 0.0, hit.normal.z).normalized()
	if n.dot(-dir) < 0.8:
		return false  # more than ~37° off head-on: that is a wall run, not a climb
	_wall_n = n
	_buffer = 0.0
	_coyote = 0.0
	_wc_used = true
	_wc_in = maxf(hv.dot(-n), 0.6)  # keep closing in: an early jump may still be a metre out
	body.velocity = Vector3(-n.x * _wc_in, WALLCLIMB_V, -n.z * _wc_in)
	_set_mode(M.WALL_CLIMB)
	_event("wall_climb")
	jumped.emit()
	return true


func _step_wall_climb(it: Intent, dt: float) -> void:
	var v := body.velocity
	v.y -= WALLCLIMB_GRAVITY * dt
	var l := find_ledge(-_wall_n, LEDGE_MIN, CLIMB_REACH, 0.5)
	if not l.is_empty():
		if float(l.h) <= MANTLE_DIRECT_MAX:
			_begin_mantle(l, 2.0)
		else:
			_enter_hang(l)
		return
	if _buffer > 0.0 and can("wall_jump"):
		_buffer = 0.0
		body.velocity = _wall_n * WALLJUMP_OUT + Vector3.UP * WALLJUMP_UP
		_wr_block_n = _wall_n
		_wr_block_t = 0.4
		_set_mode(M.AIR)
		_event("wall_jump")
		jumped.emit()
		body.move_and_slide()
		return
	var o := body.global_position + Vector3.UP * 1.1
	var still := not _ray(o, o - _wall_n * (Player.RADIUS + 1.0)).is_empty()
	if _mode_t > WALLCLIMB_TIME or v.y < 0.5 or not still or _wish(it).dot(-_wall_n) < 0.2:
		_ledge_block = 0.0
		body.velocity = Vector3(_wall_n.x * 0.5, minf(v.y, 1.0), _wall_n.z * 0.5)
		_set_mode(M.AIR)
		body.move_and_slide()
		return
	body.velocity = Vector3(-_wall_n.x * _wc_in, v.y, -_wall_n.z * _wc_in)
	body.move_and_slide()


func _try_wall_run(hv: Vector3, wish: Vector3, vy: float) -> bool:
	if not can("wall_run") or _air_t < 0.06 or vy < -4.0:
		return false
	var spd := hv.length()
	if spd < WALLRUN_MIN_SPEED or wish.dot(hv / spd) < 0.3:
		return false
	var w := _probe_side_wall(hv / spd)
	if w.is_empty():
		return false
	var n: Vector3 = w.n
	if _wr_block_t > 0.0 and n.dot(_wr_block_n) > 0.9:
		return false
	var along := hv - n * hv.dot(n)
	along.y = 0.0
	if along.length() < 0.5 * spd:
		return false  # running into it rather than along it
	along = along.normalized()
	_wall_n = n
	_wr_side = w.side
	body.velocity = along * maxf(spd, WALLRUN_SPEED) + Vector3.UP * clampf(vy, WALLRUN_LIFT, WALLRUN_LIFT + 1.0)
	_set_mode(M.WALL_RUN)
	_event("wall_run")
	return true


func _leave_wall() -> void:
	_wr_block_n = _wall_n
	_wr_block_t = 0.6
	_set_mode(M.AIR)


func _step_wall_run(it: Intent, dt: float) -> void:
	var v := body.velocity
	var hv := Vector3(v.x, 0.0, v.z)
	var spd := hv.length()
	var along := hv / maxf(spd, 0.01)
	v.y -= WALLRUN_GRAVITY * dt
	var o := body.global_position + Vector3.UP * 1.1
	var hit := _ray(o, o - _wall_n * (Player.RADIUS + WALL_PROBE + 0.1))
	var lost := hit.is_empty() or absf((hit.normal as Vector3).y) > 0.25
	if not lost:
		_wall_n = Vector3(hit.normal.x, 0.0, hit.normal.z).normalized()
		along = (along - _wall_n * along.dot(_wall_n)).normalized()
	if _buffer > 0.0:
		_buffer = 0.0
		var full := can("wall_jump")
		body.velocity = along * spd * 0.92 + _wall_n * (WALLJUMP_OUT if full else WALLKICK_OUT) + Vector3.UP * (WALLJUMP_UP if full else WALLKICK_UP)
		_jump_rising = false
		_leave_wall()
		_event("wall_jump" if full else "wall_kick")
		jumped.emit()
		body.move_and_slide()
		return
	var wish := _wish(it)
	if lost or _mode_t > WALLRUN_TIME or wish.dot(along) < 0.1 or it.crouch_pressed or body.is_on_floor():
		body.velocity = along * spd + _wall_n * 0.6 + Vector3.UP * v.y
		_leave_wall()
		body.move_and_slide()
		return
	spd = maxf(spd - 0.4 * dt, WALLRUN_MIN_SPEED)
	var vy_before := v.y
	body.velocity = along * spd - _wall_n * 0.8 + Vector3.UP * v.y
	body.move_and_slide()
	if body.is_on_floor():
		_leave_wall()
		_on_land(vy_before, it)


## Kinetic dash: a mid-air burst throws the player along `fwd`. Returns false on the ground.
func air_dash(fwd: Vector3) -> bool:
	if not can("air_dash") or body.is_on_floor() or not (mode == M.AIR or mode == M.WALL_RUN):
		return false
	fwd.y = 0.0
	if fwd.length_squared() < 0.01:
		return false
	fwd = fwd.normalized()
	var spd := maxf(Vector2(body.velocity.x, body.velocity.z).length(), DASH_SPEED)
	body.velocity = fwd * spd + Vector3.UP * maxf(body.velocity.y, 1.2)
	if mode == M.WALL_RUN:
		_leave_wall()
	_event("air_dash")
	return true
