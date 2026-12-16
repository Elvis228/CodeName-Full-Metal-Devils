extends RefCounted
## Route automation through the real level: the player walks with its real controller and collisions
## (autopilot), dialogue goes through the UI's dialogue code, devices through Interactable.perform / the
## WaveOS panel code, the guard perceives with its real FSM. Run headless with --fixed-fps for speed:
##   godot --headless --fixed-fps 60 --path game -- --autoplay=all --artifact-dir=...
## Writes tests/routes.json and tests/routes.junit.xml under the artifact dir. Returns failure count.

const DeepSeaS := preload("res://deep_sea/deep_sea_domain.gd")

var h: Node
var gr: Node
var cases: Array = []
var _cur: Dictionary = {}
var _gp: RefCounted
var _dk: RefCounted

const ROUTES := ["social", "stealth", "digital", "late_switch", "late_switch_physical", "alarm_recover", "caught_reset",
	"save_load", "scale_data", "audio", "mouse_look", "movement", "slide", "parkour", "wallrun", "edges",
	"scan_tiers", "deck_hack", "hack_trace", "daemons", "deck_ui", "restart"]
## Gameplay-pass routes (movement, parkour, scan, deck, DAEMONs) live in core/gameplay_routes.gd.
const GameplayRoutes := preload("res://core/gameplay_routes.gd")
const DeckRoutes := preload("res://core/deck_routes.gd")
## "restart" presses the completion screen's real Restart button, which reloads the whole scene and frees this
## harness. It always runs last: it leaves a probe on the WorldState autoload, and the harness of the reloaded scene
## calls finish_restart() to check the fresh game and write the results.
const RESTART_PROBE := "restart_probe"


func run(harness: Node, route: String) -> int:
	h = harness
	gr = h.gr
	var list: Array = ROUTES.duplicate() if route == "all" or route == "true" else Array(route.split(","))
	if list.has("restart"):
		list.erase("restart")
		list.append("restart")
	for r: String in list:
		h.reset_state()
		await _settle()
		_cur = {"name": r, "checks": [], "log": [], "ok": true, "t0": Time.get_ticks_msec()}
		cases.append(_cur)
		if _gp == null:
			_gp = GameplayRoutes.new(self)
			_dk = DeckRoutes.new(self)
		var target: Object = null
		for m: Object in [self, _gp, _dk]:
			if m.has_method("_r_" + r):
				target = m
				break
		if target == null:
			_check(false, "unknown route %s" % r)
			continue
		await target.call("_r_" + r)
		if WorldState.has_meta(RESTART_PROBE):
			return -1  # the scene is reloading; the next harness finishes the suite
		_cur["ms"] = Time.get_ticks_msec() - int(_cur["t0"])
		print("ROUTE %-22s %s  (%d checks, %d ms)" % [r, "PASS" if _cur.ok else "FAIL", _cur.checks.size(), _cur.ms])
	var failed := 0
	for c: Dictionary in cases:
		if not c.ok:
			failed += 1
	_write(failed)
	return failed


# ------------------------------------------------------------------------------------ helpers
func _log(s: String) -> void:
	_cur.log.append("[%.1fs] %s" % [(Time.get_ticks_msec() - int(_cur.t0)) / 1000.0, s])


func _check(ok: bool, desc: String) -> bool:
	_cur.checks.append({"desc": desc, "ok": ok})
	if not ok:
		_cur.ok = false
		print("  FAIL: " + desc)
	return ok


func _settle(n: int = 4) -> void:
	for i in n:
		await gr.get_tree().physics_frame


func _wait(t: float) -> void:
	await gr.get_tree().create_timer(t, true, true).timeout


func S() -> GameState:
	return WorldState.state


func _p() -> Player:
	return gr.player


## Teleport (only used to start a case at a known place, never to skip a guarded path).
func _place(feet: Vector3, look: Vector3) -> void:
	_p().look_from(feet + Vector3(0, 1.62, 0), look)
	await _settle(3)


## Walk through waypoints with the real controller. Fails the case if stuck.
func _walk(points: Array, run: bool = false, crouch: bool = false, label: String = "") -> bool:
	var p := _p()
	p.auto_run = run
	p.auto_crouch = crouch
	for wp: Vector3 in points:
		p.auto_target = wp
		var best := INF
		var stuck := 0.0
		var t := 0.0
		var detours := 0
		while true:
			await gr.get_tree().physics_frame
			var dt := 1.0 / Engine.physics_ticks_per_second
			t += dt
			var d := Vector2(p.global_position.x - wp.x, p.global_position.z - wp.z).length()
			if d < 0.3:
				break
			if d < best - 0.05:
				best = d
				stuck = 0.0
			else:
				stuck += dt
			# Sidestep a person in the way (bystanders freeze during an alert), as a player would.
			if stuck > 0.5 and detours < 4:
				var npc := _blocking_npc(p)
				if npc != null:
					detours += 1
					await _sidestep(p, wp, npc)
					p.auto_target = wp
					best = INF
					stuck = 0.0
					continue
			if stuck > 3.0 or t > 60.0 or gr.get("_caught_busy"):
				p.auto_target = Vector3.INF
				_check(false, "walk%s reached %s (stuck at %s, %.2f m away; vel %s floor %s paused %s modal '%s' wall %s)" % [" " + label if label != "" else "", str(wp),
					str(p.global_position.snapped(Vector3.ONE * 0.01)), d, str(p.velocity.snapped(Vector3.ONE * 0.01)), p.is_on_floor(),
					gr.get_tree().paused, str(gr.ui.get("modal")), _last_wall(p)])
				return false
	p.auto_target = Vector3.INF
	p.auto_crouch = false
	await _settle(2)
	return true


func _blocking_npc(p: CharacterBody3D) -> Node3D:
	for i in p.get_slide_collision_count():
		var o := p.get_slide_collision(i).get_collider() as CollisionObject3D
		if o != null and (o.collision_layer & 4) != 0:
			return o
	return null


func _sidestep(p: CharacterBody3D, wp: Vector3, npc: Node3D) -> void:
	var fwd := Vector3(wp.x - p.global_position.x, 0, wp.z - p.global_position.z).normalized()
	var side := Vector3(-fwd.z, 0, fwd.x)
	if (npc.global_position - p.global_position).dot(side) > 0.0:
		side = -side
	var det := p.global_position + side * 0.85 + fwd * 0.2
	_log("sidestep around %s" % npc.get_parent().name)
	p.auto_target = det
	var t := 0.0
	while t < 1.5:
		await gr.get_tree().physics_frame
		t += 1.0 / Engine.physics_ticks_per_second
		if Vector2(p.global_position.x - det.x, p.global_position.z - det.z).length() < 0.25:
			break
	p.auto_target = wp


func _last_wall(p: CharacterBody3D) -> String:
	for i in p.get_slide_collision_count():
		var c := p.get_slide_collision(i)
		if c.get_normal().y < 0.7:
			var o := c.get_collider() as Node
			return "%s/%s n=%s" % [o.get_parent().name if o and o.get_parent() else "?", o.name if o else "?", str(c.get_normal().snapped(Vector3.ONE * 0.01))]
	return "none"


func _area(id: String) -> Interactable:
	return h.entity(id)


## Talk through the UI dialogue code, choosing by text fragments; returns the transcript.
func _talk(id: String, picks: Array) -> Array:
	var a := _area(id)
	var out: Array = []
	if a == null:
		_check(false, "dialogue target %s exists" % id)
		return out
	gr.ui.open_dialogue(a)
	var ui: Node = gr.ui
	var guard := 0
	while ui.modal == "dialogue" and guard < 20:
		guard += 1
		var r: DialogueRunner = ui.runner
		out.append(r.text().substr(0, 60))
		var ch := r.choices()
		if ch.is_empty():
			ui._dlg_continue()
			break
		var idx := 0
		if not picks.is_empty():
			var want: String = picks.pop_front()
			idx = -1
			for i in ch.size():
				if (ch[i].text as String).findn(want) >= 0:
					idx = i
					break
			if idx < 0:
				_check(false, "dialogue %s offers choice containing '%s' (have %s)" % [id, want, str(ch.map(func(c: Dictionary) -> String: return c.text))])
				ui.close_dialogue()
				return out
		ui._dlg_choose(idx)
	if ui.modal == "dialogue":
		ui.close_dialogue()
	if ui.modal == "complete":
		ui.complete.visible = false
		ui.modal = ""
	gr.set_player_input(false)
	return out


## Use a WaveOS panel action through the panel code (checks the action is offered and enabled).
func _panel(id: String, action: String) -> Dictionary:
	var a := _area(id)
	if a == null:
		_check(false, "panel target %s exists" % id)
		return {}
	var offered := false
	for act: Dictionary in a.get_actions():
		if act.id == action and act.get("enabled", true):
			offered = true
	if not _check(offered, "%s offers enabled action '%s'" % [id, action]):
		return {}
	gr.ui.open_panel(a)
	var r := {}
	var conn := func(aid: String, res: Dictionary) -> void:
		if aid == action:
			r.merge(res)
	a.performed.connect(conn)
	gr.ui._panel_do(action)
	if a.performed.is_connected(conn):
		a.performed.disconnect(conn)
	if gr.ui.modal == "panel":
		gr.ui.close_panel()
	gr.set_player_input(false)
	return r


func _use(id: String, action: String) -> Dictionary:
	var a := _area(id)
	if a == null:
		_check(false, "device %s exists" % id)
		return {}
	return a.perform(action, _p())


func _guard() -> Node:
	var g := gr.get_tree().get_nodes_in_group("guards")
	return g[0] if not g.is_empty() else null


func _accept_mission() -> void:
	await _place(Vector3(22.0, 0.12, -9.4), Vector3(22.4, 1.5, -12.5))
	await _walk([Vector3(22.3, 0.12, -10.6)], false, false, "to liaison")
	_talk("npc.liaison", ["contract", "How do I get in", "back"])
	_check(S().mission.stage == "accepted", "mission accepted via liaison dialogue (stage=%s)" % S().mission.stage)


func _report(choice: String) -> void:
	await _place(Vector3(22.0, 0.12, -9.4), Vector3(22.4, 1.5, -12.5))
	await _walk([Vector3(22.3, 0.12, -10.6)], false, false, "back to liaison")
	var pick := "[Full report]" if choice == "public" else "[Discreet report]"
	_talk("npc.liaison", [pick])
	_check(S().mission.stage == "complete", "mission complete after %s report (stage=%s)" % [choice, S().mission.stage])
	_check(S().mission.report_choice == choice, "report choice recorded = %s" % choice)
	_check(S().credits == 400, "reward granted once: credits=%d" % S().credits)
	var again := S().file_report("public")
	_check(not again.ok and again.reason == "already_reported", "second report refused (%s)" % again.get("reason", ""))
	_check(S().credits == 400, "no double reward: credits=%d" % S().credits)
	_check(bool(S().get_flag("complete_shown")), "mission-complete screen shown")


func _flags(exp: Dictionary) -> void:
	var f := S().mission.route_flags
	for k: String in exp:
		var v: bool = S().mission.unnoticed() if k == "unnoticed" else bool(f.get(k, false))
		_check(v == exp[k], "flag %s == %s (got %s)" % [k, exp[k], v])


# --------------------------------------------------------------------------------- routes
## Social / authorised: token from the contractor, presented at WaveOS A-01, front door, hands-on restore.
func _r_social() -> void:
	await _accept_mission()
	await _place(Vector3(56.0, 0.0, 0.6), Vector3(62.5, 1.6, 2.5))
	await _walk([Vector3(61.3, 0.0, 2.2)], false, false, "to contractor")
	_talk("npc.contractor", ["Naledi", "Candidate licence", "Thanks"])
	_check(S().tokens.has("tok.contractor_scoped"), "contractor granted scoped token")
	await _walk([Vector3(63.0, 0.0, 0.5), Vector3(65.5, 0.12, 0.5), Vector3(68.6, 0.12, 2.9)], false, false, "through gate to terminal")
	var g := _guard()
	_check(g != null and g.suspicion < 0.3, "guard does not react to a credentialed contractor tech (suspicion %.2f)" % (g.suspicion if g else -1.0))
	_check(S().network.is_locked("lock.annex_front"), "front maglock engaged before presenting token")
	var r := _panel("term.annex_front", "present")
	_check(r.get("ok", false), "WaveOS A-01 accepts token")
	_check(not S().network.is_locked("lock.annex_front"), "front maglock released (authorised)")
	_use("door.annex_front", "toggle")
	await _settle(40)
	_check(gr.street.get_node("Entities/door_annex_front").is_open, "front door opens")
	await _walk([Vector3(69.4, 0.12, 2.0), Vector3(71.6, 0.12, 2.0), Vector3(78.2, 0.12, 0.6)], false, false, "into annex to relay")
	_check(bool(S().get_flag("entered_annex")), "annex interior zone registered entry")
	_use("relay.vela_07", "inspect")
	_check(bool(S().get_flag("relay_diagnosed")) and S().notes.has("note.relay_fault"), "relay inspected, fault noted")
	var rr := _use("relay.vela_07", "restore")
	_check(rr.get("ok", false), "relay restored by hand")
	_check(S().mission.stage == "relay_restored", "stage relay_restored")
	_check(S().network.domain_state(GameState.DOMAIN_ID) == "online", "Civic Exchange back online (shared component)")
	_flags({"authorized": true, "stealth_entry": false, "digital": false, "physical_restore": true, "alarm_triggered": false})
	await _report("public")


## Stealth: maintenance override from the walkway, side door, never seen.
func _r_stealth() -> void:
	await _accept_mission()
	await _place(Vector3(33.5, 0.0, 4.0), Vector3(36.0, 1.6, 5.3))
	await _walk([Vector3(35.4, 0.12, 5.3), Vector3(42.2, 3.72, 5.3), Vector3(60.9, 3.72, 5.3)], false, false, "up stair and along walkway")
	_check(_p().global_position.y > 3.5, "on the walkway deck (y=%.2f)" % _p().global_position.y)
	var r := _use("brk.maglock", "toggle")
	_check(r.get("ok", false) and not S().network.breaker_closed("brk.maglock"), "maglock circuit isolated")
	_check(not S().network.is_locked("lock.annex_side"), "side maglock released (fail-safe on power loss)")
	_check(S().notes.has("note.maintenance_override"), "override noted in journal")
	# Wait for the guard to be at the south end before crossing the landing / side stair.
	var g := _guard()
	var waited := 0.0
	while waited < 40.0 and not (g.global_position.z < -2.0 and g.state == 0):
		await _wait(0.25)
		waited += 0.25
	_log("guard at %s after %.1fs" % [str(g.global_position.snapped(Vector3.ONE * 0.1)), waited])
	await _walk([Vector3(66.8, 3.72, 6.6), Vector3(68.2, 3.72, 7.8), Vector3(74.6, 0.12, 7.8), Vector3(76.9, 0.12, 6.8)], false, true, "landing and side stair (crouched)")
	_use("door.annex_side", "toggle")
	await _settle(40)
	await _walk([Vector3(76.95, 0.12, 5.4), Vector3(77.0, 0.12, 3.5), Vector3(78.2, 0.12, 0.6)], false, false, "through side door to relay")
	_use("relay.vela_07", "inspect")
	var rr := _use("relay.vela_07", "restore")
	_check(rr.get("ok", false), "relay restored by hand")
	_check(S().network.alarm_level == 0, "no alarm raised")
	_flags({"authorized": false, "stealth_entry": true, "unnoticed": true, "digital": false, "alarm_triggered": false})
	await _report("discreet")


## Digital: dive booth → Civic Exchange → impossible transition → levers → commit → jack out.
func _r_digital() -> void:
	await _accept_mission()
	await _place(Vector3(18.3, 0.12, -11.9), Vector3(18.3, 1.0, -13.8))
	var r := _panel("booth.cafe_dive", "dive")
	await _wait(2.5)
	_check(S().current_domain == "civic_exchange", "dived into the Civic Exchange (domain=%s)" % S().current_domain)
	var d: Node3D = gr.domain
	var L := func(v: Vector3) -> Vector3: return d.to_global(v)
	_talk("npc.usher_7", ["Why", "How"])
	_check(S().notes.has("note.lane_b_private"), "USHER-7 explains lane B")
	await _walk([L.call(Vector3(0, 0, 4)), L.call(Vector3(0, 0, -11.5)), L.call(Vector3(0, 0, -17.4)), L.call(Vector3(3.0, 0, -17.5))], false, false, "foyer into colonnade")
	var y0 := _p().global_position.y
	await _walk([L.call(Vector3(6.5, 0, -17.5))], false, false, "across the threshold")
	var y1 := _p().global_position.y
	_check(y1 < y0 - 30.0 and bool(S().get_flag("found_hall")), "impossible transition moved the diver 40 m down without a load (y %.1f → %.1f)" % [y0, y1])
	var H: Vector3 = DeepSeaS.HALL
	await _walk([L.call(H + Vector3(9, 0, -20.5)), L.call(H + Vector3(9, 0, -27.0)), L.call(H + Vector3(7.3, 0, -30.5)),
		L.call(H + Vector3(7.3, 0, -34.0)), L.call(H + Vector3(9, 0, -36.6))], false, false, "into relay hall, around the commit plinth")
	var sol := S().puzzle.solution()
	_log("solution %s from %s" % [str(sol), str(S().puzzle.lanes)])
	for i in 3:
		for k in sol[i]:
			_use("domain.lever_%d" % i, "pull")
	_check(S().puzzle.matches_target(), "lane table matches charter")
	var c := _use("domain.commit", "commit")
	_check(c.get("ok", false), "commit accepted")
	_check(S().network.is_restored(GameState.RELAY_ID), "relay restored from the domain")
	var exp_stab := 100.0 - DomainPuzzle.MOVE_COST * (sol[0] + sol[1] + sol[2]) - DomainPuzzle.COMMIT_COST
	_check(is_equal_approx(S().augments.stability, exp_stab), "stability cost applied (%.0f == %.0f)" % [S().augments.stability, exp_stab])
	await _walk([L.call(H + Vector3(15.2, 0, -29.6))], false, false, "to exit beacon")
	_use("domain.exit", "exit")
	await _wait(2.5)
	_check(S().current_domain == "physical", "jacked out to the physical world")
	_check(_p().global_position.distance_to(Vector3(18.3, 0.12, -11.9)) < 1.0, "returned to the booth pose (%s)" % str(_p().global_position.snapped(Vector3.ONE * 0.01)))
	_flags({"authorized": false, "stealth_entry": false, "digital": true, "physical_restore": false, "alarm_triggered": false})
	await _report("discreet")


## Late switch A: prepare the stealth route (isolate the breaker), then change plan and dive instead.
func _r_late_switch() -> void:
	await _accept_mission()
	await _place(Vector3(60.0, 3.72, 5.3), Vector3(61.0, 4.6, 6.0))
	_use("brk.maglock", "toggle")
	_check(not S().network.is_locked("lock.annex_side"), "stealth prep: side maglock released")
	await _place(Vector3(18.3, 0.12, -11.9), Vector3(18.3, 1.0, -13.8))
	_panel("booth.cafe_dive", "dive")
	await _wait(2.5)
	for i in 3:
		for k in S().puzzle.solution()[i]:
			_use("domain.lever_%d" % i, "pull")
	_check(_use("domain.commit", "commit").get("ok", false), "digital restore after switching plans")
	_use("domain.exit", "exit")
	await _wait(2.5)
	var relay: Interactable = _area("relay.vela_07")
	_check(relay.scan_text().contains("ONLINE"), "annex cabinet reflects the digital restore (%s)" % relay.scan_text())
	var restore_enabled := true
	for a: Dictionary in relay.get_actions():
		if a.id == "restore":
			restore_enabled = a.enabled
	_check(not restore_enabled, "hands-on restore now unavailable (already restored)")
	_check(not S().network.is_locked("lock.annex_side"), "isolated circuit stays isolated (world state persists)")
	_flags({"digital": true, "authorized": false, "stealth_entry": false})
	await _report("public")


## Late switch B: start diving (two pulls, jack out), then finish physically — lanes stay coherent.
func _r_late_switch_physical() -> void:
	await _accept_mission()
	await _place(Vector3(18.3, 0.12, -11.9), Vector3(18.3, 1.0, -13.8))
	_panel("booth.cafe_dive", "dive")
	await _wait(2.5)
	_use("domain.lever_0", "pull")
	_use("domain.lever_2", "pull")
	var lanes_mid := S().puzzle.lanes.duplicate()
	_use("domain.exit", "exit")
	await _wait(2.5)
	_check(S().puzzle.lanes == lanes_mid, "lane pulls persist after jacking out (%s)" % str(S().puzzle.lanes))
	S().grant_token("tok.contractor_scoped")
	_check(S().authorize_lock("lock.annex_front").ok, "switch to authorised route")
	await _place(Vector3(77.6, 0.12, -0.6), Vector3(79.8, 1.2, 0.0))
	_use("relay.vela_07", "inspect")
	_check(_use("relay.vela_07", "restore").get("ok", false), "hands-on restore after a partial dive")
	_check(S().puzzle.matches_target() and S().puzzle.solved, "domain lane table now matches the charter too")
	_flags({"physical_restore": true, "digital": false, "authorized": true})


## Alarm → search → recover (no catch, no death).
func _r_alarm_recover() -> void:
	await _accept_mission()
	var g := _guard()
	await _place(Vector3(66.2, 0.12, 1.2), Vector3(66.5, 1.5, -3.0))
	g.global_position = Vector3(66.4, 0.12, -2.2)
	g.rotation.y = 0.0  # facing +Z, toward the trespasser
	var t := 0.0
	while t < 8.0 and S().network.alarm_level < 2:
		await _wait(0.2)
		t += 0.2
	_check(S().network.alarm_level == 2, "trespasser seen → ALERT alarm (after %.1fs)" % t)
	_check(S().mission.route_flags.alarm_triggered, "alarm_triggered route flag set")
	await _walk([Vector3(63.0, 0.0, 0.5), Vector3(48.0, 0.0, -1.0), Vector3(22.0, 0.0, -3.0), Vector3(22.0, 0.12, -6.8), Vector3(22.0, 0.12, -9.6), Vector3(20.6, 0.12, -10.4)], true, false, "flee west into the cafe")
	t = 0.0
	while t < 40.0 and S().network.alarm_level > 0:
		await _wait(0.5)
		t += 0.5
	_check(S().network.alarm_level == 0, "search ends and security stands down (%.1fs)" % t)
	_check(S().mission.route_flags.alarm_triggered, "alarm remains on the record after recovery")
	_check(not bool(S().get_flag("caught_count")), "not caught")


## Caught → checkpoint restored (no death); the record keeps the alarm.
func _r_caught_reset() -> void:
	await _accept_mission()
	await _settle(4)
	var ck := SaveService.read_slot("checkpoint")
	_check(ck.ok and str(ck.state.mission.stage) == "accepted", "checkpoint saved at mission accept")
	var g := _guard()
	await _place(Vector3(66.6, 0.12, 0.0), Vector3(66.5, 1.5, -3.0))
	g.global_position = Vector3(66.5, 0.12, -1.8)
	g.rotation.y = 0.0
	var t := 0.0
	while t < 20.0 and not gr.get("_caught_busy"):
		await _wait(0.2)
		t += 0.2
	_check(bool(gr.get("_caught_busy")), "guard closes in and catches the player (%.1fs)" % t)
	t = 0.0
	while t < 10.0 and gr.get("_caught_busy"):
		await _wait(0.2)
		t += 0.2
	_check(S().mission.stage == "accepted", "checkpoint restored: stage accepted")
	_check(_p().global_position.distance_to(Vector3(22.3, 0.12, -10.6)) < 1.5, "player back at the checkpoint pose (%s)" % str(_p().global_position.snapped(Vector3.ONE * 0.01)))
	_check(S().network.alarm_level == 0, "alarm cleared after reset")
	_check(S().mission.route_flags.alarm_triggered and int(S().get_flag("caught_count")) == 1, "being caught stays on the record")
	_check(g.state != 2, "guard back on patrol")


## Save/load in the physical world and mid-dive; corrupt save rejected.
func _r_save_load() -> void:
	await _accept_mission()
	S().grant_token("tok.contractor_scoped")
	S().authorize_lock("lock.annex_front")
	await _place(Vector3(68.6, 0.12, 2.9), Vector3(70, 1.4, 3.2))
	var pos := _p().global_position
	_check(SaveService.save_game("route_test") == OK, "physical save written")
	_use("relay.vela_07", "inspect")
	S().restore_relay("physical")
	await _place(Vector3(10, 0.0, 0), Vector3(20, 1.5, 0))
	var r := SaveService.load_game("route_test")
	await _settle(3)
	_check(r.ok, "physical save loads")
	_check(not S().network.is_restored(GameState.RELAY_ID), "relay state rolled back by load")
	_check(S().tokens.has("tok.contractor_scoped") and S().network.is_authorized("lock.annex_front"), "token + authorisation restored")
	_check(_p().global_position.distance_to(pos) < 0.2, "player pose restored")
	# Mid-dive save resumes at the booth with the lane pulls and stability intact.
	await _place(Vector3(18.3, 0.12, -11.9), Vector3(18.3, 1.0, -13.8))
	_panel("booth.cafe_dive", "dive")
	await _wait(2.5)
	_use("domain.lever_1", "pull")
	var lanes := S().puzzle.lanes.duplicate()
	var stab := S().augments.stability
	_check(SaveService.save_game("route_test_dive") == OK, "mid-dive save written")
	_use("domain.exit", "exit")
	await _wait(2.5)
	S().puzzle.reset()
	r = SaveService.load_game("route_test_dive")
	await _settle(3)
	_check(r.ok and S().current_domain == "physical", "mid-dive save resumes in the physical world")
	_check(S().puzzle.lanes == lanes and is_equal_approx(S().augments.stability, stab), "lane pulls and stability preserved")
	_check(_p().global_position.distance_to(Vector3(18.3, 0.12, -11.9)) < 1.0, "resumes at the booth return anchor")
	# Corrupt file is rejected and the running game is untouched.
	var f := FileAccess.open(SaveService.slot_path("route_corrupt"), FileAccess.WRITE)
	f.store_string("{\"format\": \"noen-save\", \"version\": 1, \"state\": ")
	f.close()
	var before := S().to_dict()
	var bad := SaveService.load_game("route_corrupt")
	_check(not bad.ok, "corrupt save rejected (%s)" % bad.get("error", ""))
	_check(JSON.stringify(S().to_dict()) == JSON.stringify(before), "running game unchanged after rejected load")


## Scale-readiness: a new lock + door + terminal declared only in data bind to the shared rules.
func _r_scale_data() -> void:
	var extra := GameState.load_json("res://data/levels/scale_demo.json")
	_check(not extra.is_empty(), "scale demo data present")
	var net := S().network
	for id: String in extra.get("network_nodes", {}):
		net.nodes[id] = extra.network_nodes[id]
	_check(net.validate().is_empty(), "network validates with data-only additions %s" % str(net.validate()))
	var holder := Node3D.new()
	holder.name = "ScaleDemo"
	gr.street.add_child(holder)
	var k := KitBuilder.new(holder, 3)
	var spawned := 0
	for e: Dictionary in extra.get("entities", []):
		var n := EntityFactory.spawn(e, k)
		if n != null:
			holder.add_child(n)
			spawned += 1
	_check(spawned == extra.get("entities", []).size(), "spawned %d data-only entities" % spawned)
	await _settle(2)
	_check(net.is_locked("lock.demo_store"), "new maglock engaged")
	S().grant_token("tok.contractor_scoped")
	var term := _area("term.demo_store")
	var acts := term.get_actions() if term != null else []
	_check(term != null and acts.size() > 0 and acts[0].enabled, "new terminal offers token presentation")
	var r := term.perform("present", _p()) if term != null else {}
	_check(r.get("ok", false) and not net.is_locked("lock.demo_store"), "new terminal authorises the new lock with existing rules")
	_check(_area("door.demo_store") != null and not _area("door.demo_store").get_parent().call("locked"), "new door reads the shared lock state")
	holder.queue_free()


## Audio smoke: every synthesised stream loads; ambience beds crossfade street ↔ interior ↔ Deep Sea.
## (Machine check only: this host has no audio device, so nothing here proves how it sounds.)
func _r_audio() -> void:
	var ad: AudioDirector = gr.audio
	_check(ad != null, "audio director present")
	if ad == null:
		return
	var names := {}
	for f: String in DirAccess.get_files_at("res://assets/runtime/audio/"):
		var base := f.trim_suffix(".import").trim_suffix(".remap")
		if base.ends_with(".wav"):
			names[base] = true
	var bad: Array = []
	for base: String in names:
		var st := load("res://assets/runtime/audio/" + base) as AudioStream
		if st == null or st.get_length() <= 0.0:
			bad.append(base)
	var n := names.size()
	_check(n >= 37 and bad.is_empty(), "%d audio streams load (bad: %s)" % [n, str(bad)])
	await _place(Vector3(10.0, 0.0, 0.0), Vector3(20.0, 1.5, 0.0))
	await _wait(2.5)
	_check(ad.bed_level["rain_street"] > 0.8 and ad.bed_level["rain_interior"] < 0.05, "street: open rain bed (%.2f / %.2f)" % [ad.bed_level["rain_street"], ad.bed_level["rain_interior"]])
	await _place(Vector3(22.0, 0.12, -9.4), Vector3(22.4, 1.5, -12.5))
	await _wait(2.5)
	_check(ad.bed_level["rain_interior"] > 0.6 and ad.bed_level["rain_street"] < 0.05, "cafe: muffled rain crossfade (%.2f / %.2f)" % [ad.bed_level["rain_interior"], ad.bed_level["rain_street"]])
	await _place(Vector3(18.3, 0.12, -11.9), Vector3(18.3, 1.0, -13.8))
	_panel("booth.cafe_dive", "dive")
	await _wait(3.5)
	_check(ad.bed_level["domain"] > 0.8 and ad.bed_level["cafe"] < 0.2, "Deep Sea: drone in, physical beds out (%.2f / %.2f)" % [ad.bed_level["domain"], ad.bed_level["cafe"]])
	_use("domain.exit", "exit")
	await _wait(3.5)
	_check(ad.bed_level["domain"] < 0.2, "jack-out: drone fades (%.2f)" % ad.bed_level["domain"])


## Mouse look through the real input path: a motion event pushed into the viewport at the screen centre (where a
## captured cursor sits) must pass the HUD and reach the player. Headless runs cannot capture a cursor, so the
## player's capture check is forced; everything else is the shipped path.
func _r_mouse_look() -> void:
	var p := _p()
	gr.ui.set_hud_visible(true)
	p.input_enabled = true
	p.force_mouse_look = true
	await _settle(2)
	var vp := gr.get_viewport()
	# No visible HUD control at the screen centre may stop mouse events (that is where a captured cursor sits).
	var centre := vp.get_visible_rect().get_center()
	var blockers: Array = []
	for c in gr.ui.find_children("*", "Control", true, false):
		var ctl := c as Control
		if ctl.is_visible_in_tree() and ctl.mouse_filter == Control.MOUSE_FILTER_STOP and ctl.get_global_rect().has_point(centre):
			blockers.append(str(ctl.get_path()).get_file())
	_check(blockers.is_empty(), "no HUD control at the screen centre swallows mouse events %s" % str(blockers))
	var yaw0 := p.rotation.y
	var pitch0 := p.head.rotation.x
	var ev := InputEventMouseMotion.new()
	ev.position = (gr.ui.get("crosshair") as Control).get_global_rect().get_center()  # exactly where the cursor is held
	ev.relative = Vector2(120, -40)
	vp.push_input(ev, true)
	await _settle(2)
	_check(absf(p.rotation.y - yaw0) > 0.05, "motion at the screen centre turns the view (yaw %.3f -> %.3f)" % [yaw0, p.rotation.y])
	_check(p.head.rotation.x > pitch0 + 0.02, "moving the mouse up pitches the view up (%.3f -> %.3f)" % [pitch0, p.head.rotation.x])
	var yaw1 := p.rotation.y
	ev = InputEventMouseMotion.new()
	ev.position = Vector2(60, 60)  # over the objective panel in the top-left corner
	ev.relative = Vector2(-80, 0)
	vp.push_input(ev, true)
	await _settle(2)
	_check(absf(p.rotation.y - yaw1) > 0.03, "motion over a HUD panel still turns the view (yaw %.3f -> %.3f)" % [yaw1, p.rotation.y])
	p.force_mouse_look = false
	p.input_enabled = false


## Restart: finish a contract for real, then press the completion screen's own "Restart mission" button.
func _r_restart() -> void:
	await _r_social()
	# _talk() closes the completion panel so later routes are not blocked; reopen it the way GameRoot does.
	gr.ui.call("show_mission_complete")
	await _settle(10)
	var panel: Control = gr.ui.get("complete")
	_check(panel != null and panel.visible, "completion screen open before restart")
	var btn: Button = null
	if panel != null:
		for b in panel.find_children("*", "Button", true, false):
			if (b as Button).text == "Restart mission":
				btn = b
	if not _check(btn != null, "completion screen offers 'Restart mission'"):
		return
	_log("pressing Restart mission")
	WorldState.set_meta(RESTART_PROBE, {"cases": cases, "old_root": gr.get_instance_id(),
		"credits": S().credits, "stage": S().mission.stage, "flags": S().flags.size()})
	btn.pressed.emit()


## Second half of "restart", run by the harness of the reloaded scene.
func finish_restart(harness: Node) -> int:
	h = harness
	gr = h.gr
	var probe: Dictionary = WorldState.get_meta(RESTART_PROBE)
	WorldState.remove_meta(RESTART_PROBE)
	cases = probe["cases"]
	_cur = cases[cases.size() - 1]
	_log("reloaded scene running")
	_check(gr.get_instance_id() != int(probe["old_root"]), "Restart reloaded the scene (new GameRoot)")
	_check(not gr.get_tree().paused, "game not paused after restart")
	_check(S().mission.stage == "not_started", "fresh contract: stage %s (was %s)" % [S().mission.stage, probe["stage"]])
	_check(S().credits == 0, "credits reset: %d (was %d)" % [S().credits, probe["credits"]])
	# Keys starting with "_" are world presentation (light preset, rain) that GameRoot stores with every pose
	# capture; they are not gameplay or route flags.
	var left: Array = S().flags.keys().filter(func(k: String) -> bool: return not k.begins_with("_"))
	_check(left.is_empty(), "gameplay and route flags cleared: %s (had %d; presentation keys ignored)" % [str(left), probe["flags"]])
	_check(S().mission.report_choice == "" and S().tokens.is_empty(), "no report or token carried over")
	_check(not (gr.ui.get("complete") as Control).visible, "completion screen closed")
	_check(_p() != null and _p().is_inside_tree(), "player present in the new scene")
	_cur["ms"] = Time.get_ticks_msec() - int(_cur["t0"])
	print("ROUTE %-22s %s  (%d checks, %d ms)" % [_cur.name, "PASS" if _cur.ok else "FAIL", _cur.checks.size(), _cur.ms])
	var failed := 0
	for c: Dictionary in cases:
		if not c.ok:
			failed += 1
	_write(failed)
	return failed


# -------------------------------------------------------------------------------------- stress
## Robustness loops: repeated dives, ejections, save/load, door and alarm spam, scan spam.
## Checks state coherence and that node/object counts return to baseline (no leaks across transitions).
func stress(harness: Node) -> int:
	h = harness
	gr = h.gr
	h.reset_state()
	await _settle()
	_cur = {"name": "stress", "checks": [], "log": [], "ok": true, "t0": Time.get_ticks_msec(), "metrics": {}}
	cases.append(_cur)
	var nodes0 := Performance.get_monitor(Performance.OBJECT_NODE_COUNT)
	var objs0 := Performance.get_monitor(Performance.OBJECT_COUNT)
	# 1. Dive / jack-out cycles.
	var cycles := int(Settings.arg("stress-dives", "10"))
	await _place(Vector3(18.3, 0.12, -11.9), Vector3(18.3, 1.0, -13.8))
	var dive_ok := 0
	for i in cycles:
		await gr.enter_domain()
		var inside := S().current_domain == "civic_exchange"
		await gr.return_to_physical("")
		if inside and S().current_domain == "physical" and _p().global_position.distance_to(Vector3(18.3, 0.12, -11.9)) < 1.0:
			dive_ok += 1
	_check(dive_ok == cycles, "%d/%d dive cycles returned to the booth pose" % [dive_ok, cycles])
	await _settle(10)
	var nodes1 := Performance.get_monitor(Performance.OBJECT_NODE_COUNT)
	_check(absf(nodes1 - nodes0) <= 12, "node count stable across dives (%d → %d)" % [nodes0, nodes1])
	# 2. Forced ejections: spend all stability on lever pulls, three times.
	var ejects := 0
	for i in 3:
		await gr.enter_domain()
		var guard_n := 0
		while S().current_domain == "civic_exchange" and guard_n < 40:
			_use("domain.lever_%d" % (guard_n % 3), "pull")
			guard_n += 1
			await _settle(1)
			if gr.transitioning:
				while gr.transitioning:
					await _settle(1)
		if S().current_domain == "physical" and is_equal_approx(S().augments.stability, AugmentModel.STABILITY_MAX) and not S().puzzle.solved:
			ejects += 1
	_check(ejects == 3, "%d/3 stability exhaustions ejected safely (lanes reset, stability restored)" % ejects)
	_check(S().puzzle.lanes == DomainPuzzle.INITIAL, "lane table reset after ejection")
	# 3. Save/load round trips.
	var rt_ok := 0
	S().grant_token("tok.contractor_scoped")
	S().set_breaker("brk.maglock", false)
	for i in 40:
		S().set_flag("stress_iter", i)
		if SaveService.save_game("stress") != OK:
			continue
		# Saving first captures the live pose/lighting into state; compare against that snapshot.
		var before := JSON.stringify(S().to_dict())
		var r := SaveService.load_game("stress")
		var after := JSON.stringify(S().to_dict())
		if r.ok and after == before:
			rt_ok += 1
		elif i == 0:
			var k := 0
			while k < mini(before.length(), after.length()) and before[k] == after[k]:
				k += 1
			_log("round-trip first difference at %d: …%s… vs …%s…" % [k, before.substr(maxi(0, k - 40), 80), after.substr(maxi(0, k - 40), 80)])
	_check(rt_ok == 40, "%d/40 save/load round trips identical" % rt_ok)
	# 4. Door spam on an authorised lock (tween interruption).
	S().authorize_lock("lock.annex_front")
	var door: Node = h.entity_node("door.annex_front")
	var open0: bool = door.get("is_open")
	for i in 60:
		_use("door.annex_front", "toggle")
		await _settle(1 + i % 3)
	await _settle(90)
	_check(door.get("is_open") == open0, "door state consistent after 60 rapid toggles (even count)")
	var hinge_y: float = door.get_node("Hinge").rotation_degrees.y
	_check(open0 or absf(hinge_y) < 1.0, "interrupted tweens settle closed (hinge %.1f°)" % hinge_y)
	# 5. Alarm loops: flags stay coherent, guards return to patrol.
	for i in 25:
		S().network.raise_alarm(1 + i % 2)
		await _settle(1)
		S().network.clear_alarm()
	await _settle(4)
	_check(S().network.alarm_level == 0 and S().mission.route_flags.alarm_triggered, "alarm loops end cleared with the record kept")
	# 6. Relay inspect spam is idempotent; one restore only.
	for i in 50:
		_use("relay.vela_07", "inspect")
	var r1 := _use("relay.vela_07", "restore")
	var r2 := _use("relay.vela_07", "restore")
	_check(r1.get("ok", false) and not r2.get("ok", true), "single restore under spam (second refused)")
	_check(S().notes.count("note.relay_fault") == 1, "fault note recorded once")
	# 7. Scan spam respects the cooldown; labels do not accumulate.
	var scans := 0
	for i in 30:
		if _p().do_scan():
			scans += 1
		await _settle(2)
	_check(scans == 1, "scan cooldown enforced under spam (%d accepted)" % scans)
	await _wait(AugmentModel.SCAN_DURATION + 0.5)
	_check(not _p().scan.active and _p().scan.contacts.is_empty() and _p().scan.get("_overlaid").is_empty(), "scan contacts and highlights cleared after the scan window")
	h.reset_state()
	await _settle(20)
	var nodes2 := Performance.get_monitor(Performance.OBJECT_NODE_COUNT)
	var objs2 := Performance.get_monitor(Performance.OBJECT_COUNT)
	_check(absf(nodes2 - nodes0) <= 12, "node count back to baseline (%d → %d)" % [nodes0, nodes2])
	_cur.metrics = {"nodes_start": nodes0, "nodes_end": nodes2, "objects_start": objs0, "objects_end": objs2,
		"static_mem_mb": Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0, "dive_cycles": cycles}
	_cur["ms"] = Time.get_ticks_msec() - int(_cur["t0"])
	print("STRESS %s (%d checks, %d ms) %s" % ["PASS" if _cur.ok else "FAIL", _cur.checks.size(), _cur.ms, JSON.stringify(_cur.metrics)])
	var dir: String = h.out_dir.path_join("tests")
	DirAccess.make_dir_recursive_absolute(dir)
	h.write_json(dir.path_join("stress.json"), {"suite": "stress", "build_id": h.build_id, "utc": Time.get_datetime_string_from_system(true), "case": _cur})
	return 0 if _cur.ok else 1


# -------------------------------------------------------------------------------------- output
func _write(failed: int) -> void:
	var dir: String = h.out_dir.path_join("tests")
	DirAccess.make_dir_recursive_absolute(dir)
	var summary := {"suite": "routes", "build_id": h.build_id, "utc": Time.get_datetime_string_from_system(true),
		"mode": "headless" if DisplayServer.get_name() == "headless" else DisplayServer.get_name(),
		"fixed_fps": Engine.max_fps, "cases": cases, "failed": failed, "total": cases.size()}
	h.write_json(dir.path_join("routes.json"), summary)
	var x := "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n<testsuite name=\"routes\" tests=\"%d\" failures=\"%d\">\n" % [cases.size(), failed]
	for c: Dictionary in cases:
		x += "  <testcase classname=\"routes\" name=\"%s\" time=\"%.2f\">" % [c.name, float(c.get("ms", 0)) / 1000.0]
		if not c.ok:
			var msgs: Array = []
			for ch: Dictionary in c.checks:
				if not ch.ok:
					msgs.append(str(ch.desc).xml_escape())
			x += "<failure message=\"%s\"/>" % "; ".join(msgs)
		x += "</testcase>\n"
	x += "</testsuite>\n"
	var f := FileAccess.open(dir.path_join("routes.junit.xml"), FileAccess.WRITE)
	f.store_string(x)
	f.close()
