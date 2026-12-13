extends "res://tests/test_case.gd"


func test_scan_cooldown() -> void:
	var a := AugmentModel.new()
	check(a.try_scan().ok, "first scan")
	check(a.scanning(), "scan active")
	eq(a.try_scan().reason, "cooldown", "cooldown blocks")
	a.tick(AugmentModel.SCAN_DURATION + 0.01)
	check(not a.scanning(), "scan expires")
	a.tick(AugmentModel.SCAN_COOLDOWN)
	check(a.try_scan().ok, "scan available after cooldown")
	done()


func test_heam_limits_burst() -> void:
	var a := AugmentModel.new()
	check(a.try_burst().ok, "burst 1")
	eq(a.speed_multiplier(), AugmentModel.BURST_SPEED_MULT, "speed boosted")
	a.tick(AugmentModel.BURST_DURATION + 0.01)
	eq(a.speed_multiplier(), 1.0, "boost ends")
	check(a.try_burst().ok, "burst 2 (70 stress)")
	a.tick(AugmentModel.BURST_DURATION + 0.01)
	eq(a.try_burst().reason, "heam_limit", "third burst refused by HEAM limiter")
	a.tick(20.0)
	eq(a.heam, 0.0, "stress decays to zero")
	check(a.try_burst().ok, "burst available after recovery")
	done()


func test_stability_and_ejection() -> void:
	var s := fresh_state()
	var ejected := false
	for i in 40:
		var r := s.domain_pull_lever(i % 3)
		if r.ejected:
			ejected = true
			break
	check(ejected, "repeated pulls exhaust stability -> ejection")
	s.domain_eject_reset()
	eq(s.puzzle.lanes, DomainPuzzle.INITIAL, "lanes reset after ejection")
	eq(s.augments.stability, AugmentModel.STABILITY_MAX, "stability restored for next dive")
	check(not s.network.is_restored("relay.vela_07"), "relay still faulted")
	done()


func test_puzzle_coupling_and_determinism() -> void:
	var p := DomainPuzzle.new()
	p.cycle(0)
	eq(p.lanes, [2, 0, 0] as Array[int], "lever A advances A and B")
	p.cycle(2)
	eq(p.lanes, [2, 0, 1] as Array[int], "lever C advances only C")
	p.reset()
	var sol := p.solution()
	eq(sol, [2, 2, 2] as Array[int], "known minimal pull counts from initial state")
	check(not p.commit(), "cannot commit before matching")
	for lever in 3:
		for _i in sol[lever]:
			p.cycle(lever)
	check(p.matches_target() and p.commit(), "solution commits")
	check(not p.cycle(0), "solved puzzle is locked")
	done()


func test_wrong_commit_costs_stability() -> void:
	var s := fresh_state()
	var before := s.augments.stability
	var r := s.domain_commit()
	check(not r.ok and r.reason == "charter_mismatch", "mismatch refused")
	check(s.augments.stability < before, "wrong commit costs stability")
	done()
