extends RefCounted
## Cyberdeck, DAEMON and optic-scan routes, run by RouteRunner like the mission routes (same report, same JUnit
## file). They play in Vela Street with the real player, guard, terminals and UI: deck in hand, jack in at a WaveOS
## port, upload DAEMONs into the guard's cyberware, scan with each ocular firmware tier.

const Y03_STAND := Vector3(62.8, 0.12, -4.75)
const Y03_SCREEN := Vector3(62.8, 1.52, -5.9)
const GATE_OUT := Vector3(61.6, 0.12, 0.6)

var rr: RefCounted
var gr: Node


func _init(runner: RefCounted) -> void:
	rr = runner


func _check(ok: bool, desc: String) -> bool:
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


func _wait(t: float) -> void:
	await gr.get_tree().create_timer(t, true, true).timeout


func _begin() -> void:
	gr = rr.get("gr")
	_p().input_enabled = true


func _guard() -> Node3D:
	var g := gr.get_tree().get_nodes_in_group("guards")
	return g[0] if not g.is_empty() else null


func _area(id: String) -> Interactable:
	for n in gr.get_tree().get_nodes_in_group("interactables"):
		if (n as Interactable).entity_id == id:
			return n
	return null


## Stand at `feet` and look at `look` (a teleport to start a case, never to skip a guarded path).
func _stand(feet: Vector3, look: Vector3) -> void:
	_p().look_from(feet + Vector3(0, 1.62, 0), look)
	await _frames(3)


func _aim(n: Node3D) -> void:
	var p := _p()
	p.look_from(p.eye_position(), n.global_position + Vector3(0, 1.35, 0))


## Keeps the reticle on `n` until the upload in progress finishes or `limit` seconds pass. Returns elapsed seconds.
func _hold_aim(n: Node3D, limit: float = 4.0) -> float:
	var t := 0.0
	while not _p().upload.is_empty() and t < limit:
		var pos := _p().global_position
		_aim(n)
		_p().global_position = pos
		await gr.get_tree().physics_frame
		t += 1.0 / Engine.physics_ticks_per_second
	return t


func _guard_in_view_from(feet: Vector3) -> bool:
	var g := _guard()
	await _stand(feet, g.global_position + Vector3(0, 1.35, 0))
	await _frames(2)
	return _p().daemon_target == g


## Waits (patrol keeps going) until the guard is targetable from `feet`. Returns false after `limit` seconds.
func _wait_for_guard_shot(feet: Vector3, limit: float = 30.0) -> bool:
	var t := 0.0
	while t < limit:
		if await _guard_in_view_from(feet):
			return true
		await _wait(0.25)
		t += 0.3
	return false


# ---------------------------------------------------------------------------------------- scan tiers
## Optic scan as a pulse: tier 1 devices in line of sight; tier 2 people and through walls; tier 3 details and
## network links. No arm raise. Firmware is bought with credits.
func _r_scan_tiers() -> void:
	_begin()
	var p := _p()
	var d := S().deck
	await _stand(Vector3(60.0, 0.12, -1.0), Vector3(70.0, 1.4, 1.0))
	_check(d.optics_tier == 1, "starts on optic firmware Mk I")
	_check(p.do_scan(), "Mk I scan fires")
	_check(is_equal_approx(S().augments.scan_cooldown, 12.0) and is_equal_approx(S().augments.scan_active, 4.0), "Mk I numbers from data (cooldown %.0f, active %.0f)" % [S().augments.scan_cooldown, S().augments.scan_active])
	_check(p.scan.active and p.scan.pulse.visible, "pulse quad shown")
	var c1 := p.scan.contacts.duplicate()
	_check(not c1.is_empty(), "Mk I finds devices (%d)" % c1.size())
	_check(p.scan.count_kind("person") == 0, "Mk I shows no people")
	var occl := c1.filter(func(c: Dictionary) -> bool: return c.occluded)
	_check(occl.is_empty(), "Mk I contacts are all in line of sight")
	_check(not p.scan.has_contact(_area("relay.vela_07")), "relay inside the annex not on a Mk I scan")
	await _wait(0.6)
	_check(p.scan.revealed_count() > 0 and p.scan.revealed_count() <= c1.size(), "contacts light up as the wavefront reaches them (%d)" % p.scan.revealed_count())
	_check(not p.scan.get("_overlaid").is_empty(), "rim highlight applied to point-of-interest meshes (%d)" % p.scan.get("_overlaid").size())
	_check(p.arm == null or not p.arm.visible, "no arm raise for the scan")
	_check(not p.do_scan(), "scan respects its cooldown")
	await _wait(4.0)
	_check(not p.scan.active and p.scan.contacts.is_empty() and p.scan.get("_overlaid").is_empty(), "scan ends: contacts and highlights cleared")
	# Firmware: no credits → refused; with credits → Mk II.
	var r := S().buy_optics()
	_check(not r.ok and r.reason == "credits", "firmware Mk II refused without credits (%s)" % r.get("reason", ""))
	S().credits = 150
	r = S().buy_optics()
	_check(r.ok and d.optics_tier == 2 and S().credits == 0, "firmware Mk II licensed for 150 cr")
	S().augments.scan_cooldown = 0.0
	_check(p.do_scan(), "Mk II scan fires")
	_check(p.scan.count_kind("person") > 0, "Mk II shows people (%d)" % p.scan.count_kind("person"))
	_check(p.scan.has_contact(_guard()), "Mk II tags the guard")
	_check(p.scan.has_contact(_area("relay.vela_07")), "Mk II sees the relay through the annex wall")
	var occ2 := p.scan.contacts.filter(func(c: Dictionary) -> bool: return c.occluded)
	_check(not occ2.is_empty(), "Mk II has through-wall contacts (%d)" % occ2.size())
	var gd := ""
	for c: Dictionary in p.scan.contacts:
		if c.node == _guard():
			gd = str(c.detail)
	_check(gd == "", "Mk II has no detail lines")
	_check(p.scan.links.is_empty(), "Mk II draws no network links")
	await _wait(6.5)
	d.set_optics_tier(3)
	S().augments.scan_cooldown = 0.0
	_check(p.do_scan(), "Mk III scan fires")
	_check(is_equal_approx(S().augments.scan_cooldown, 8.0), "Mk III recharge 8 s")
	for c: Dictionary in p.scan.contacts:
		if c.node == _guard():
			gd = str(c.detail)
	_check(gd != "", "Mk III shows guard detail: %s" % gd)
	_check(not p.scan.links.is_empty(), "Mk III traces network links (%d)" % p.scan.links.size())
	var labels: Array = p.scan.contacts.map(func(c: Dictionary) -> String: return str(c.label))
	_log("Mk III contacts: %s" % ", ".join(labels))


# ------------------------------------------------------------------------------------------- deck hack
## Y-03 (open domain): kill the floodlight, page the guard to the gate, read the patrol pattern. A-01 (secured):
## blind the guard with a DAEMON, spoof a service session, walk in through the front door — a hacked entry.
func _r_deck_hack() -> void:
	_begin()
	var p := _p()
	S().mission.accept()
	await _stand(Y03_STAND, Y03_SCREEN)
	_check(p.target != null and p.target.entity_id == "term.yard_ctrl", "Y-03 under the reticle (%s)" % (p.target.entity_id if p.target != null else "none"))
	_check(p.jack_in_prompt() == "", "no jack-in prompt with the deck stowed")
	_check(" ".join(p.target.get_info()).contains("PORT"), "Y-03 panel advertises its domain port")
	p.set_deck_out(true)
	await _frames(2)
	_check(p.jack_in_prompt().begins_with("Jack in"), "deck out: prompt is '%s'" % p.jack_in_prompt())
	_check(gr.ui.prompt.text.contains("Jack in"), "HUD prompt shows the jack-in")
	_check(p.try_jack_in() and gr.ui.modal == "hack" and str(S().hack.get("terminal", "")) == "term.yard_ctrl", "jacked into Y-03 (hack view open)")
	_check(not p.input_enabled, "player input paused while jacked in")
	var hv: Node = gr.ui.hack_view
	var stab0 := S().augments.stability
	var r: Dictionary = hv.call("do_action", "y03.flood_off")
	_check(r.ok and not S().network.light_on("light.yard_flood"), "floodlight killed from the domain")
	var flood: Node = gr.street.entities.get_node_or_null("light_yard_flood")
	_check(flood != null and not (flood.light as SpotLight3D).visible, "floodlight entity went dark")
	_check(is_equal_approx(S().augments.stability, stab0 - 6.0) and is_equal_approx(float(S().hack.trace), 20.0), "action cost: stability -6, trace 20")
	if gr.physical_preset == "blue_hour":
		_check(_guard().call("_yard_dark"), "guard knows the yard is dark (sight x%.1f)" % _guard().DARK_VIEW_MULT)
	var ids: Array = (hv.call("action_ids") as Array).map(func(a: Dictionary) -> String: return str(a.id))
	_check(ids.has("y03.flood_on") and not ids.has("y03.flood_off"), "toggle shows its other side (%s)" % ", ".join(ids))
	r = hv.call("do_action", "y03.page")
	await _frames(2)
	_check(r.ok and _guard().call("state_name") == "investigating", "PA page lures the guard (%s)" % _guard().call("state_name"))
	r = hv.call("do_action", "y03.patrol")
	_check(r.ok and S().notes.has("note.patrol_pattern"), "patrol pattern note from the CCTV buffer")
	var again: Dictionary = hv.call("do_action", "y03.patrol")
	_check(not again.ok, "read-once action refused the second time (%s)" % again.get("reason", ""))
	_check(S().network.alarm_level == 0, "open domain: no alarm whatever the trace (%.0f)" % float(S().hack.trace))
	gr.ui.close_hack()
	_check(gr.ui.modal == "" and S().hack.is_empty() and p.input_enabled, "jacked out cleanly")
	# A-01: blind the guard first (BLINDSPOT + PERSIST), then spoof a session and walk in the front.
	await _wait(10.5)  # the page wears off
	S().deck.slot_ic("blindspot", "ic.persist")
	S().deck.selected = "blindspot"
	_check(await _wait_for_guard_shot(GATE_OUT), "guard targetable from outside the gate")
	_check(p.deploy_daemon() == "", "BLINDSPOT upload started")
	await _hold_aim(_guard())
	_check(float(_guard().blind_t) > 8.0, "guard blinded for %.1fs (PERSIST)" % float(_guard().blind_t))
	await _stand(Vector3(68.9, 0.12, 3.25), Vector3(70.0, 1.5, 3.25))
	_check(p.target != null and p.target.entity_id == "term.annex_front", "A-01 under the reticle")
	_check(p.jack_in_prompt().contains("secured"), "A-01 prompt marks the domain secured")
	_check(p.try_jack_in(), "jacked into A-01")
	r = hv.call("do_action", "a01.spoof")
	_check(r.ok and S().network.is_overridden("lock.annex_front") and not S().network.is_locked("lock.annex_front"), "spoofed session released the maglock")
	_check(not S().network.is_authorized("lock.annex_front"), "no token was used")
	gr.ui.close_hack()
	p.set_deck_out(false)
	_area("door.annex_front").perform("toggle", p)
	await _frames(40)
	p.auto_run = false
	p.auto_crouch = false
	for wp: Vector3 in [Vector3(69.4, 0.12, 2.0), Vector3(71.6, 0.12, 2.0), Vector3(74.0, 0.12, 1.0)]:
		p.auto_target = wp
		var t := 0.0
		while p.global_position.distance_to(Vector3(wp.x, p.global_position.y, wp.z)) > 0.3 and t < 6.0:
			await gr.get_tree().physics_frame
			t += 1.0 / 60.0
	p.auto_target = Vector3.INF
	await _frames(4)
	var f := S().mission.route_flags
	_check(f.stealth_entry and not f.authorized, "front entry on a spoofed session counts as a quiet entry")
	_check(bool(S().get_flag("hacked_entry")), "hacked_entry recorded")
	_check(S().network.alarm_level == 0 and not f.alarm_triggered, "no alarm raised")


## Secured domain: pile on actions until the trace fills; WaveOS drops the session and security searches the door.
func _r_hack_trace() -> void:
	_begin()
	var p := _p()
	S().mission.accept()
	S().augments.stability = 100.0
	# Precondition, set explicitly so the route passes alone or in any order: the guard is at the far end of
	# its patrol, facing away and pausing, so the trace (not a sighting) is what sends security to the door.
	var g := _guard()
	g.call("reset_to_patrol")
	g.global_position = Vector3(68.9, 0.12, -4.8)
	g.rotation.y = PI
	g.set("_wait", 30.0)
	g.reset_physics_interpolation()
	await _stand(Vector3(68.9, 0.12, 3.25), Vector3(70.0, 1.5, 3.25))
	_check(not g.call("_can_see", p) and g.call("state_name") == "patrolling", "guard out of sight before the hack (%s)" % g.call("state_name"))
	p.set_deck_out(true)
	await _frames(2)
	_check(p.try_jack_in(), "jacked into A-01")
	var hv: Node = gr.ui.hack_view
	for id: String in ["a01.read_log", "a01.diag", "a01.spoof", "a01.relock"]:
		hv.call("do_action", id)
	_check(not S().hack.is_empty() and float(S().hack.trace) == 75.0, "session alive at trace 75")
	_check(S().notes.has("note.access_log"), "access log read")
	var r: Dictionary = hv.call("do_action", "a01.spoof")
	await _frames(3)
	_check(r.ok and r.traced, "trace filled on the second spoof")
	_check(S().hack.is_empty() and gr.ui.modal == "", "WaveOS dropped the session (hack view closed)")
	_check(S().network.alarm_level == 1, "security searching (alarm level %d)" % S().network.alarm_level)
	_check(g.call("state_name") == "searching", "guard searches (%s)" % g.call("state_name"))
	_check(g.last_known.distance_to(Vector3(68.8, 0.12, 3.25)) < 1.5, "search centred on the A-01 door (%s)" % str(g.last_known.snapped(Vector3.ONE * 0.1)))
	_check(S().mission.route_flags.alarm_triggered, "the run is no longer unnoticed")
	# The spoof that completed before the drop still stands; the hack is remembered across a save.
	_check(S().network.is_overridden("lock.annex_front"), "spoofed release stands after the drop")


# --------------------------------------------------------------------------------------------- DAEMONs
## BLINDSPOT, VERTIGO and HUSH against the guard's cyberware: aim, upload, effect, buffer, IC, trace-back.
func _r_daemons() -> void:
	_begin()
	var p := _p()
	var d := S().deck
	var g := _guard()
	_check(p.deploy_daemon() == "deck_away", "deck stowed: no DAEMON")
	p.set_deck_out(true)
	# Every loaded DAEMON is on screen while the deck is out, and the wheel / number keys choose between them.
	await _frames(3)
	var names: Array = d.daemons.map(func(x: String) -> String: return str(d.stats(x).name))
	var panel: String = (gr.ui.deck_list as RichTextLabel).get_parsed_text()
	var in_hand: String = p.deck_label.text
	_check(names.size() == 3 and names.all(func(n: String) -> bool: return panel.contains(n) and in_hand.contains(n)),
		"deck panel and the deck in hand list all %d DAEMONs %s" % [names.size(), str(names)])
	d.selected = d.daemons[0]
	var notes: Array[String] = []
	var on_note := func(t: String, _k: String) -> void: notes.append(t)
	WorldState.notify.connect(on_note)
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN
	wheel.pressed = true
	p._unhandled_input(wheel)
	_check(d.selected == d.daemons[1], "mouse wheel down: next DAEMON (%s)" % d.selected)
	wheel.button_index = MOUSE_BUTTON_WHEEL_UP
	p._unhandled_input(wheel)
	_check(d.selected == d.daemons[0], "mouse wheel up: previous DAEMON (%s)" % d.selected)
	var key := InputEventAction.new()
	key.action = "dialogue_3"
	key.pressed = true
	p._unhandled_input(key)
	await _frames(2)
	panel = (gr.ui.deck_list as RichTextLabel).get_parsed_text()
	var sel_line := ""
	for ln: String in panel.split("\n"):
		if ln.contains("▸"):
			sel_line = ln
	_check(d.selected == d.daemons[2] and sel_line.contains(names[2]), "key 3 picks the third DAEMON, marked in the panel (%s)" % sel_line.strip_edges())
	WorldState.notify.disconnect(on_note)
	_check(notes.size() == 3 and notes[2].begins_with("DAEMON 3/3 · " + names[2]), "each choice names the DAEMON on screen (%s)" % (notes[-1] if not notes.is_empty() else "none"))
	_check(await _wait_for_guard_shot(GATE_OUT), "guard targetable from outside the gate")
	d.selected = "blindspot"
	var buf0 := d.buffer
	_check(p.deploy_daemon() == "", "BLINDSPOT upload started")
	var took := await _hold_aim(g)
	_check(absf(took - 1.0) < 0.1, "upload took %.2fs (1.0 in data)" % took)
	_check(float(g.blind_t) > 5.5, "guard blinded (%.1fs)" % float(g.blind_t))
	_check(not g.call("_can_see", p), "a blinded guard cannot see the player")
	_check(d.buffer >= buf0 - 3.0 - 0.001 and d.buffer <= buf0 - 3.0 + 0.3, "buffer paid 3 cycles (%.2f → %.2f)" % [buf0, d.buffer])
	_check(str(g.call("daemon_status")).contains("BLINDSPOT"), "guard status shows the DAEMON (%s)" % g.call("daemon_status"))
	# Trace-back: without GHOST the guard comes looking where it came from.
	await _wait(6.2)
	await _frames(2)
	_check(g.call("state_name") == "investigating", "guard traces the intrusion back (%s)" % g.call("state_name"))
	_check(g.last_known.distance_to(p.global_position) < 1.0, "investigates the upload source")
	g.call("reset_to_patrol")
	# Upload lost when the target leaves the reticle.
	d.buffer = d.buffer_max()
	d.selected = "vertigo"
	_check(await _wait_for_guard_shot(GATE_OUT), "guard targetable again")
	_check(p.deploy_daemon() == "", "VERTIGO upload started")
	var bb := d.buffer
	await _frames(10)
	p.look_from(p.eye_position(), p.eye_position() + Vector3(-1, 0, 0))
	await _frames(3)
	_check(p.upload.is_empty() and d.buffer >= bb - 0.001 and float(g.stagger_t) == 0.0, "upload lost when aim leaves the target; nothing spent")
	# OVERCLOCK + GHOST: faster upload, no trace-back.
	d.slot_ic("vertigo", "ic.overclock")
	_check(d.stats("vertigo").upload < 0.45 and d.stats("vertigo").cost == 3, "OVERCLOCK: upload %.2fs, cost %d" % [d.stats("vertigo").upload, d.stats("vertigo").cost])
	d.buffer = d.buffer_max()
	_check(await _wait_for_guard_shot(GATE_OUT), "guard targetable again")
	p.deploy_daemon()
	took = await _hold_aim(g)
	_check(took < 0.5 and float(g.stagger_t) > 3.5, "VERTIGO landed in %.2fs; guard staggered %.1fs" % [took, float(g.stagger_t)])
	await _frames(20)
	_check(Vector3(g.velocity.x, 0, g.velocity.z).length() < 0.05, "staggered guard stands still")
	g.call("reset_to_patrol")
	d.unslot_ic("vertigo", "ic.overclock")
	_check(d.slot_ic("blindspot", "ic.ghost").ok and d.stats("blindspot").quiet, "GHOST slotted on BLINDSPOT")
	d.selected = "blindspot"
	d.buffer = d.buffer_max()
	_check(await _wait_for_guard_shot(GATE_OUT), "guard targetable again")
	p.deploy_daemon()
	await _hold_aim(g)
	await _wait(6.4)
	await _frames(2)
	_check(g.call("state_name") != "investigating", "GHOST: no trace-back when it ends (%s)" % g.call("state_name"))
	# HUSH: a jammed guard who spots the player cannot raise the alarm.
	g.call("reset_to_patrol")
	d.selected = "hush"
	d.buffer = d.buffer_max()
	_check(await _wait_for_guard_shot(GATE_OUT), "guard targetable again")
	p.deploy_daemon()
	await _hold_aim(g)
	_check(float(g.jam_t) > 10.0, "HUSH running (%.1fs)" % float(g.jam_t))
	g.call("_enter", 2)  # what spotting the player does
	_check(S().network.alarm_level == 0, "jammed guard cannot call in the alarm")
	g.call("reset_to_patrol")
	# Buffer: too few cycles → refused, nothing starts.
	d.buffer = 1.0
	_check(await _wait_for_guard_shot(GATE_OUT), "guard targetable again")
	_check(p.deploy_daemon() == "buffer" and p.upload.is_empty(), "short buffer refuses the upload")
	# Civilians are off-limits.
	d.buffer = d.buffer_max()
	var civ: Node3D = null
	for n in gr.get_tree().get_nodes_in_group("civilians"):
		if (n as Node3D).global_position.distance_to(Vector3(17.6, 0.12, 4.3)) < 1.0:
			civ = n
	await _stand(Vector3(17.6, 0.12, 0.5), civ.global_position + Vector3(0, 1.35, 0))
	await _frames(2)
	_check(p.daemon_target == null and p.daemon_refusal != "", "civilian under the reticle: %s" % p.daemon_refusal)
	_check(p.deploy_daemon() == "refused", "DAEMON refused on a civilian")
	_check(S().get_flag("used_daemon") == true, "DAEMON use recorded")


# ------------------------------------------------------------------------------------- deck screen + saves
## Tab opens the cyberdeck screen; spend a mobility point from the MOBILITY tab; deck, mobility, overrides and
## lights survive a save; a hack session ends when the player is caught.
func _r_deck_ui() -> void:
	_begin()
	var ui: Node = gr.ui
	var p := _p()
	ui.toggle_journal(0)
	_check(ui.modal == "deck" and ui.deck_screen.visible, "Tab opens the cyberdeck screen")
	var body: VBoxContainer = ui.deck_screen.body
	_check(_text_of(body).contains("JOURNAL"), "JOURNAL tab shows the journal")
	ui.deck_screen.set_tab(1)
	_check(_text_of(body).contains("BLINDSPOT") and _text_of(body).contains("INTRUSION COMMANDS"), "DECK tab lists DAEMONs and IC")
	ui.deck_screen.set_tab(2)
	var m := S().mobility
	var pts := m.points
	_check(_text_of(body).contains("Ledge grab") and _text_of(body).contains("Clamber over"), "MOBILITY tab lists ledge grab and clamber-over as innate")
	var b := _row_button(body, "Running wall grab")
	_check(b != null and not b.disabled, "MOBILITY tab offers Running wall grab (%s)" % (b.text if b != null else "none"))
	if b != null:
		b.pressed.emit()
	_check(m.has("wall_climb") and m.points == pts - 1, "Running wall grab learned from the screen (points %d → %d)" % [pts, m.points])
	var wb := _row_button(ui.deck_screen.body, "Wall jump")
	_check(wb != null and wb.disabled, "Wall jump locked until Wall run (%s)" % (wb.text if wb != null else "none"))
	ui.deck_screen.set_tab(3)
	_check(_text_of(ui.deck_screen.body).contains("OCULAR FIRMWARE"), "OPTICS tab renders")
	ui.toggle_journal()
	_check(ui.modal == "" and p.input_enabled, "Tab closes the screen")
	# Save/load: mobility, deck loadout and firmware, spoofed lock, dark floodlight.
	S().deck.slot_ic("hush", "ic.longshot")
	S().deck.set_optics_tier(2)
	S().network.override_lock("lock.annex_front", true)
	S().network.set_light("light.yard_flood", false)
	_check(SaveService.save_game("route_deck") == OK, "save written")
	S().deck.unslot_ic("hush", "ic.longshot")
	S().deck.set_optics_tier(1)
	S().network.override_lock("lock.annex_front", false)
	S().network.set_light("light.yard_flood", true)
	var lr := SaveService.load_game("route_deck")
	await _frames(3)
	_check(lr.ok, "save loads")
	_check(S().mobility.has("wall_climb"), "mobility unlock restored")
	_check(S().deck.ic_holder("ic.longshot") == "hush" and S().deck.optics_tier == 2, "deck loadout and firmware restored")
	_check(S().network.is_overridden("lock.annex_front") and not S().network.light_on("light.yard_flood"), "spoofed lock and dark floodlight restored")
	var flood: Node = gr.street.entities.get_node_or_null("light_yard_flood")
	_check(flood != null and not (flood.light as SpotLight3D).visible, "floodlight entity reflects the loaded state")
	# Caught mid-hack: the session ends, the deck is stowed.
	await _stand(Y03_STAND, Y03_SCREEN)
	p.set_deck_out(true)
	await _frames(2)
	_check(p.try_jack_in() and not S().hack.is_empty(), "jacked into Y-03")
	await gr.on_player_caught(_guard())
	_check(S().hack.is_empty() and ui.modal == "" and not p.deck_out, "caught: session ended, deck stowed")


func _text_of(n: Node) -> String:
	var t := ""
	for c in n.find_children("*", "", true, false):
		if c is RichTextLabel:
			t += (c as RichTextLabel).get_parsed_text() + "\n"
		elif c is Button:
			t += (c as Button).text + "\n"
	return t


func _row_button(body: Node, skill_name: String) -> Button:
	for row in body.get_children():
		if row is HBoxContainer and row.get_child_count() >= 2 and row.get_child(1) is RichTextLabel:
			if (row.get_child(1) as RichTextLabel).get_parsed_text().begins_with(skill_name):
				return row.get_child(0) as Button
	return null
