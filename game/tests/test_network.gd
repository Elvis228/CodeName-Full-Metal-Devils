extends "res://tests/test_case.gd"


func test_network_data_validates() -> void:
	var s := fresh_state()
	eq(s.validate().size(), 0, "network + mission references valid: %s" % [s.validate()])
	done()


func test_power_propagation_and_fail_safe_locks() -> void:
	var n := fresh_state().network
	check(n.is_powered("relay.vela_07"), "relay powered at start")
	check(n.is_locked("lock.annex_front"), "front lock engaged at start")
	check(n.is_locked("lock.annex_side"), "side lock engaged at start")
	var changed: Array[String] = []
	n.node_changed.connect(func(id: String) -> void: changed.append(id))
	check(n.set_breaker("brk.maglock", false), "breaker opens")
	check(not n.set_breaker("brk.maglock", false), "re-opening is a no-op")
	check(not n.is_powered("lock.annex_side"), "side lock unpowered")
	check(not n.is_locked("lock.annex_side"), "fail-safe: unpowered maglock releases")
	check(n.is_powered("relay.vela_07"), "relay feed is separate from maglock circuit")
	check(changed.has("lock.annex_side") and changed.has("lock.annex_front"), "downstream change signals emitted")
	n.set_breaker("brk.maglock", true)
	check(n.is_locked("lock.annex_side"), "lock re-engages when circuit restored")
	done()


func test_power_source_off_cuts_everything() -> void:
	var n := fresh_state().network
	n.nodes["pwr.annex_main"]["on"] = false
	eq(n.relay_state("relay.vela_07"), "unpowered", "relay unpowered")
	var r := n.restore_relay("relay.vela_07", "physical")
	check(not r.ok and r.reason == "unpowered", "cannot restore unpowered relay")
	done()


func test_token_scopes() -> void:
	var s := fresh_state()
	var n := s.network
	var r := n.authorize("lock.annex_front", "tok.contractor_scoped", [])
	eq(r.reason, "token_not_held", "token must be held")
	r = s.authorize_lock("lock.annex_front")
	eq(r.reason, "no_token", "no token in inventory")
	s.grant_token("tok.contractor_scoped")
	r = s.authorize_lock("lock.annex_front")
	check(r.ok, "scoped token authorises front lock")
	check(not n.is_locked("lock.annex_front"), "front door unlocked after authorisation")
	check(n.is_locked("lock.annex_side"), "side lock unaffected")
	check(s.mission.route_flags.authorized, "authorized route flag recorded")
	n.token_defs["tok.limited"] = {"scopes": ["cafe.only"]}
	r = n.authorize("lock.annex_side", "tok.limited", ["tok.limited"])
	eq(r.reason, "scope_denied", "out-of-scope token refused")
	done()


func test_relay_restore_idempotent_and_domain_follows() -> void:
	var n := fresh_state().network
	eq(n.relay_state("relay.vela_07"), "fault", "relay starts faulted")
	eq(n.domain_state("domain.civic_exchange"), "degraded", "domain degraded while relay faulted")
	var i := n.inspect_relay("relay.vela_07")
	eq(i.fault, "lane_b_private", "fault identified")
	check(n.restore_relay("relay.vela_07", "physical").ok, "physical restore ok")
	eq(n.restore_relay("relay.vela_07", "digital").reason, "already_restored", "second restore refused")
	eq(n.domain_state("domain.civic_exchange"), "online", "domain online after restore")
	eq(n.inspect_relay("relay.vela_07").fault, "", "no fault after restore")
	done()


func test_alarm_levels() -> void:
	var s := fresh_state()
	var levels: Array[int] = []
	s.network.alarm_changed.connect(func(l: int) -> void: levels.append(l))
	s.network.raise_alarm(1)
	s.network.raise_alarm(1)
	s.network.raise_alarm(2)
	s.network.clear_alarm()
	eq(levels, [1, 2, 0] as Array[int], "alarm escalation sequence")
	check(s.mission.route_flags.alarm_triggered, "alarm flag persists after clear")
	done()
