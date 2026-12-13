extends "res://tests/test_case.gd"


func test_social_route_converges() -> void:
	var s := fresh_state()
	eq(s.mission.stage, "not_started", "start")
	s.apply_effects([{"accept_mission": true}])
	eq(s.mission.stage, "accepted", "accepted")
	s.grant_token("tok.contractor_scoped")
	check(s.authorize_lock("lock.annex_front").ok, "door authorised")
	s.on_entered_annex("front")
	s.inspect_relay()
	check(s.notes.has("note.relay_fault"), "diagnosis note")
	check(s.restore_relay("physical").ok, "restored")
	eq(s.mission.stage, "relay_restored", "stage advanced by shared relay")
	var r := s.file_report("public")
	check(r.ok, "report ok")
	eq(s.credits, 400, "reward credits")
	eq(s.mission.stage, "complete", "complete")
	check(s.mission.route_flags.authorized and not s.mission.route_flags.stealth_entry, "authorized only")
	check(not s.mission.unnoticed(), "authorised entry is not 'unnoticed'")
	done()


func test_stealth_route_unnoticed() -> void:
	var s := fresh_state()
	s.apply_effects([{"accept_mission": true}])
	s.set_breaker("brk.maglock", false)
	s.on_entered_annex("side")
	check(s.mission.route_flags.stealth_entry, "stealth entry flagged")
	check(s.restore_relay("physical").ok, "restored by hand")
	check(s.mission.unnoticed(), "unnoticed when no alarm")
	check(s.file_report("discreet").ok, "report")
	eq(s.mission.report_choice, "discreet", "discreet choice stored")
	done()


func test_stealth_with_alarm_is_not_unnoticed() -> void:
	var s := fresh_state()
	s.apply_effects([{"accept_mission": true}])
	s.set_breaker("brk.maglock", false)
	s.network.raise_alarm(2)
	s.network.clear_alarm()
	s.on_entered_annex("side")
	s.restore_relay("physical")
	check(s.mission.route_flags.alarm_triggered, "alarm flag")
	check(not s.mission.unnoticed(), "not unnoticed")
	check(s.mission.route_summary().size() >= 3, "summary lists entry, restore and alarm")
	done()


func test_digital_route_requires_puzzle() -> void:
	var s := fresh_state()
	s.apply_effects([{"accept_mission": true}])
	eq(s.restore_relay("digital").reason, "domain_access_not_authorised", "digital restore gated by puzzle")
	var sol := s.puzzle.solution()
	eq(sol.size(), 3, "solver finds a solution")
	for lever in 3:
		for _i in sol[lever]:
			s.domain_pull_lever(lever)
	check(s.puzzle.matches_target(), "lanes match charter")
	var r := s.domain_commit()
	check(r.ok, "commit restores relay: %s" % r.reason)
	check(s.mission.route_flags.digital, "digital flag")
	eq(s.mission.stage, "relay_restored", "converged")
	done()


func test_reward_granted_once_across_routes() -> void:
	var s := fresh_state()
	s.apply_effects([{"accept_mission": true}])
	s.grant_token("tok.contractor_scoped")
	s.authorize_lock("lock.annex_front")
	s.restore_relay("physical")
	# Late switch: also try the digital route after the physical fix.
	var sol := s.puzzle.solution()
	for lever in 3:
		for _i in sol[lever]:
			s.domain_pull_lever(lever)
	var r := s.domain_commit()
	check(not r.ok, "digital restore after physical restore does not double-apply")
	check(s.file_report("public").ok, "first report")
	var again := s.file_report("discreet")
	eq(again.reason, "already_reported", "second report refused")
	eq(s.credits, 400, "credits granted exactly once")
	eq(s.standing, 1, "standing granted exactly once")
	done()


func test_out_of_order_restore_before_accept() -> void:
	var s := fresh_state()
	s.set_breaker("brk.maglock", false)
	s.on_entered_annex("side")
	s.restore_relay("physical")
	eq(s.mission.stage, "not_started", "not started yet")
	s.apply_effects([{"accept_mission": true}])
	eq(s.mission.stage, "relay_restored", "accepting after fix jumps to report stage")
	check(s.file_report("public").ok, "can report")
	done()


func test_report_requires_restore() -> void:
	var s := fresh_state()
	s.apply_effects([{"accept_mission": true}])
	eq(s.file_report("public").reason, "relay_not_restored", "cannot report early")
	eq(s.credits, 0, "no reward")
	done()


func test_objective_text_per_stage() -> void:
	var s := fresh_state()
	for st in MissionModel.STAGES:
		s.mission.stage = st
		check(s.mission.objective_text() != "", "objective text for %s" % st)
	done()


func test_physical_restore_syncs_domain_lane_table() -> void:
	var s := fresh_state()
	s.apply_effects([{"accept_mission": true}])
	check(not s.puzzle.matches_target(), "lanes start off charter")
	s.domain_pull_lever(0)
	var before := s.augments.stability
	check(s.restore_relay("physical").ok, "restored by hand mid-dive")
	eq(s.puzzle.lanes, DomainPuzzle.TARGET, "hall lane table mirrors the cabinet")
	check(s.puzzle.solved, "puzzle marked solved")
	eq(s.domain_pull_lever(1).reason, "solved", "levers locked after a hands-on restore")
	eq(s.domain_commit().reason, "already", "no second commit")
	eq(s.augments.stability, before, "no stability spent after restore")
	eq(s.mission.stage, "relay_restored", "single stage advance")
	var copy := fresh_state()
	copy.apply_dict(s.to_dict())
	check(copy.puzzle.solved and copy.puzzle.matches_target(), "synced lanes survive save/load")
	done()
