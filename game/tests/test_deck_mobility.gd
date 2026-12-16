extends "res://tests/test_case.gd"
## Gameplay-pass models: cyberdeck (DAEMONs, IC, buffer, optics), local-domain hack sessions, network overrides
## and lights, and the mobility tree. Pure model tests: no scene.


func test_deck_data_validates() -> void:
	var s := fresh_state()
	eq(s.deck.validate().size(), 0, "deck data valid: %s" % [s.deck.validate()])
	eq(s.mobility.validate().size(), 0, "mobility data valid: %s" % [s.mobility.validate()])
	eq(s.deck.daemons.size(), 3, "three DAEMONs at start")
	eq(s.deck.optics_tier, 1, "optic firmware Mk I at start")
	eq(s.credits, 0, "no credits at start")
	done()


func test_ic_modifies_daemon_stats() -> void:
	var d := fresh_state().deck
	var base := d.stats("blindspot")
	check(d.slot_ic("blindspot", "ic.persist").ok, "PERSIST slots")
	check(is_equal_approx(d.stats("blindspot").duration, base.duration * 1.6), "PERSIST x1.6 duration")
	var full := d.slot_ic("blindspot", "ic.ghost")
	check(not full.ok and full.reason == "full", "one IC slot per DAEMON on this deck")
	check(d.slot_ic("vertigo", "ic.persist").ok and d.ic_holder("ic.persist") == "vertigo", "IC moves between DAEMONs")
	check((d.loadout["blindspot"] as Array).is_empty(), "moved IC leaves its old slot")
	d.slot_ic("hush", "ic.overclock")
	var h := d.stats("hush")
	check(is_equal_approx(h.upload, 0.7) and h.cost == 4, "OVERCLOCK halves upload and adds a cycle (%.2f, %d)" % [h.upload, h.cost])
	d.slot_ic("blindspot", "ic.ghost")
	check(d.stats("blindspot").quiet, "GHOST makes the DAEMON quiet")
	var r2 := d.slot_ic("vertigo", "ic.longshot")
	check(not r2.ok and r2.reason == "full" and not d.stats("vertigo").ic.has("ic.longshot"), "a full DAEMON refuses a second IC")
	check(d.unslot_ic("vertigo", "ic.persist") and d.slot_ic("vertigo", "ic.longshot").ok, "unslot then slot")
	check(is_equal_approx(d.stats("vertigo").range, 18.0 * 1.8), "LONGSHOT x1.8 range")
	check(not d.slot_ic("vertigo", "ic.nope").ok, "unknown IC refused")
	done()


func test_buffer_spend_and_regen() -> void:
	var d := fresh_state().deck
	eq(d.buffer, d.buffer_max(), "buffer full at start")
	check(d.spend("blindspot") and is_equal_approx(d.buffer, d.buffer_max() - 3.0), "spend 3 cycles")
	check(d.spend("blindspot"), "second spend")
	check(not d.can_deploy("blindspot").ok and d.can_deploy("blindspot").reason == "buffer", "buffer too low for a third")
	var b := d.buffer
	check(not d.spend("blindspot") and is_equal_approx(d.buffer, b), "refused spend costs nothing")
	d.tick(4.0)
	check(is_equal_approx(d.buffer, b + 1.0), "regen 0.25/s")
	d.tick(1000.0)
	eq(d.buffer, d.buffer_max(), "regen caps at max")
	eq(d.select_next(), "vertigo", "select next")
	eq(d.select_next(-1), "blindspot", "select previous")
	done()


func test_deck_save_roundtrip() -> void:
	var s := fresh_state()
	s.deck.slot_ic("hush", "ic.ghost")
	s.deck.set_optics_tier(3)
	s.deck.buffer = 2.5
	s.deck.selected = "hush"
	var dict := s.to_dict()
	var t := fresh_state()
	t.apply_dict(dict)
	eq(t.deck.ic_holder("ic.ghost"), "hush", "loadout restored")
	eq(t.deck.optics_tier, 3, "firmware restored")
	check(is_equal_approx(t.deck.buffer, 2.5), "buffer restored")
	eq(t.deck.selected, "hush", "selection restored")
	done()


func test_optics_purchase() -> void:
	var s := fresh_state()
	var r := s.buy_optics()
	check(not r.ok and r.reason == "credits", "Mk II needs credits")
	s.credits = 400
	check(s.buy_optics().ok and s.deck.optics_tier == 2 and s.credits == 250, "Mk II for 150")
	check(s.buy_optics().ok and s.deck.optics_tier == 3 and s.credits == 0, "Mk III for 250")
	r = s.buy_optics()
	check(not r.ok and r.reason == "max", "nothing past Mk III")
	check(s.deck.optics().get("links", false) and s.deck.optics().get("xray", false), "Mk III: links and x-ray")
	done()


func test_hack_session_rules() -> void:
	var s := fresh_state()
	check(not s.hack_begin("relay.vela_07").ok, "no domain on a relay")
	check(s.hack_begin("term.yard_ctrl").ok, "Y-03 session opens")
	check(not s.hack_begin("term.annex_front").ok, "one session at a time")
	var ids: Array = s.hack_actions().map(func(a: Dictionary) -> String: return str(a.id))
	check(ids.has("y03.flood_off") and not ids.has("y03.flood_on"), "conditional actions show one side: %s" % [ids])
	var r := s.hack_do("y03.flood_off")
	check(r.ok and not s.network.light_on("light.yard_flood"), "floodlight off")
	check(s.hack_do("y03.flood_off").reason == "unavailable", "the off side is gone once the light is off")
	check(s.hack_do("y03.patrol").ok and s.notes.has("note.patrol_pattern"), "info action adds its note")
	check(not s.hack_do("y03.patrol").ok, "read once")
	s.hack_end()
	check(s.hack.is_empty() and s.hack_do("y03.page").reason == "no_session", "session ended")
	check(s.get_flag("used_deck") == true, "deck use recorded")
	done()


func test_secured_trace_raises_search() -> void:
	var s := fresh_state()
	s.augments.stability = 100.0
	var events: Array = []
	s.world_event.connect(func(k: String, d: Dictionary) -> void: events.append([k, d]))
	s.hack_begin("term.annex_front")
	s.hack_do("a01.spoof")
	check(s.network.is_overridden("lock.annex_front") and not s.network.is_locked("lock.annex_front"), "spoof releases the lock")
	s.hack_do("a01.relock")
	check(s.network.is_locked("lock.annex_front"), "relock re-engages")
	check(s.hack_do("a01.read_log").ok, "read the access log")
	eq(s.network.alarm_level, 0, "no alarm under the trace limit (trace %.0f)" % float(s.hack.trace))
	var r := s.hack_do("a01.spoof")
	check(r.ok and r.traced, "second spoof takes the trace past 100 (45 + 5 + 10 + 45)")
	check(s.hack.is_empty(), "session dropped at full trace")
	eq(s.network.alarm_level, NetworkGraph.ALARM_SEARCH, "secured domain flags security")
	check(events.size() == 1 and events[0][0] == "trace" and events[0][1].terminal == "term.annex_front", "trace event names the terminal")
	check(s.mission.route_flags.alarm_triggered, "run marked as noticed")
	done()


func test_stability_gates_actions() -> void:
	var s := fresh_state()
	s.augments.stability = 10.0
	s.hack_begin("term.annex_front")
	var spoof: Dictionary = {}
	for a: Dictionary in s.hack_actions():
		if a.id == "a01.spoof":
			spoof = a
	check(not spoof.is_empty() and not spoof.enabled and spoof.reason == "stability too low", "spoof needs 15 stability")
	check(not s.hack_do("a01.spoof").ok and s.network.is_locked("lock.annex_front"), "refused action changes nothing")
	done()


func test_network_overrides_and_lights_save() -> void:
	var s := fresh_state()
	s.network.override_lock("lock.annex_front", true)
	s.network.set_light("light.yard_flood", false)
	var t := fresh_state()
	t.apply_dict(s.to_dict())
	check(t.network.is_overridden("lock.annex_front") and not t.network.is_locked("lock.annex_front"), "override saved")
	check(not t.network.light_on("light.yard_flood"), "light state saved")
	check(not t.network.override_lock("lock.annex_front", true), "double override is a no-op")
	check(not t.network.override_lock("light.yard_flood", true), "only locks can be overridden")
	var u := fresh_state()
	u.network.nodes["pwr.annex_main"]["on"] = false
	check(not u.network.light_on("light.yard_flood"), "a switched-on light with no power reads off")
	done()


func test_mobility_tree_rules() -> void:
	var s := fresh_state()
	var m := s.mobility
	eq(m.points, 3, "three points at start")
	check(m.has("sprint") and m.has("slide") and m.has("mantle"), "innate abilities")
	check(m.has("climb") and m.has("clamber"), "ledge grab and clamber-over are innate")
	check(m.unlock("climb").reason == "unknown", "innate abilities are not bought (%s)" % m.unlock("climb").reason)
	check(not m.has("wall_climb"), "running wall grab must be learned")
	var r := m.can_unlock("quick_climb")
	check(not r.ok and r.reason == "requires:wall_climb", "quick climb requires the wall grab (%s)" % r.reason)
	check(m.unlock("wall_climb").ok and m.points == 2, "wall grab costs 1")
	check(m.unlock("quick_climb").ok and m.points == 1, "quick climb costs 1")
	check(m.unlock("wall_run").ok and m.points == 0, "wall run costs 1")
	r = m.can_unlock("vault")
	check(not r.ok and r.reason == "points", "out of points")
	check(not m.unlock("wall_climb").ok, "no double unlock")
	check(m.award("stage:accepted", 1) and not m.award("stage:accepted", 1), "awards pay once per key")
	var t := fresh_state()
	t.apply_dict(s.to_dict())
	check(t.mobility.has("quick_climb") and t.mobility.points == 1, "mobility survives a save")
	check(not t.mobility.award("stage:accepted", 1), "a loaded save never pays a stage twice")
	# A save from the first gameplay pass bought Climb (now innate): the point comes back, nothing else changes.
	var old := fresh_state()
	old.mobility.apply_dict({"unlocked": ["climb", "wall_climb"], "points": 0, "awarded": []})
	check(old.mobility.has("climb") and old.mobility.has("wall_climb") and old.mobility.points == 1,
		"old save: Climb refunded (points %d)" % old.mobility.points)
	done()


func test_stage_awards_points() -> void:
	var s := fresh_state()
	var p0 := s.mobility.points
	s.mission.accept()
	eq(s.mobility.points, p0 + 1, "accepting the contract pays 1 point")
	done()
