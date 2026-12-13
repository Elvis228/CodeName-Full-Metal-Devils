extends "res://tests/test_case.gd"

const DIALOGUES := ["res://data/dialogue/liaison.json", "res://data/dialogue/contractor.json", "res://data/dialogue/usher.json"]


func test_dialogue_files_valid() -> void:
	var notes := GameState.load_json("res://data/notes.json")
	for p: String in DIALOGUES:
		var d := DialogueRunner.load_file(p)
		check(not d.is_empty(), "%s loads" % p)
		eq(DialogueRunner.validate(d).size(), 0, "%s references: %s" % [p, DialogueRunner.validate(d)])
		# Every note an effect grants must exist in notes.json
		for id: String in d.get("nodes", {}):
			var effects: Array = d.nodes[id].get("effects", []).duplicate()
			for ch: Dictionary in d.nodes[id].get("choices", []):
				effects.append_array(ch.get("effects", []))
			for e: Dictionary in effects:
				if e.has("add_note"):
					check(notes.has(e.add_note), "note %s defined" % e.add_note)
	done()


func test_liaison_conversation_accepts_contract() -> void:
	var s := fresh_state()
	var r := DialogueRunner.new(DialogueRunner.load_file(DIALOGUES[0]), s)
	check(r.start(), "starts")
	eq(r.node_id, "intro", "intro entry")
	check(s.get_flag("met_liaison"), "met flag set on entry")
	r.choose(1)  # contract
	eq(r.node_id, "contract", "contract node")
	r.choose(0)  # accept
	eq(s.mission.stage, "accepted", "mission accepted via dialogue effect")
	eq(r.node_id, "routes", "routes node")
	check(not r.choose(0), "conversation ends")
	done()


func test_contractor_token_and_alarm_reaction() -> void:
	var s := fresh_state()
	var d := DialogueRunner.load_file(DIALOGUES[1])
	var r := DialogueRunner.new(d, s)
	r.start()
	eq(r.choices().size(), 2, "Naledi option hidden before contract accepted")
	s.apply_effects([{"accept_mission": true}])
	r = DialogueRunner.new(d, s)
	r.start()
	eq(r.choices().size(), 3, "Naledi option visible after contract accepted")
	r.choose(0)
	r.choose(0)
	check(s.tokens.has("tok.contractor_scoped"), "token granted")
	var s2 := fresh_state()
	s2.apply_effects([{"accept_mission": true}])
	s2.network.raise_alarm(2)
	var r2 := DialogueRunner.new(d, s2)
	r2.start()
	eq(r2.node_id, "alarm", "contractor reacts to alarm")
	done()


func test_liaison_reacts_to_alarm_and_restoration() -> void:
	var s := fresh_state()
	var d := DialogueRunner.load_file(DIALOGUES[0])
	s.apply_effects([{"accept_mission": true}])
	s.network.raise_alarm(1)
	var r := DialogueRunner.new(d, s)
	r.start()
	eq(r.node_id, "progress_alarm", "liaison alarm variant")
	s.restore_relay("physical")
	r = DialogueRunner.new(d, s)
	r.start()
	eq(r.node_id, "report", "report node after restoration")
	eq(r.choices().size(), 2, "two report choices")
	r.choose(1)
	eq(s.mission.report_choice, "discreet", "discreet report filed through dialogue")
	done()


func test_save_roundtrip() -> void:
	var s := fresh_state()
	s.apply_effects([{"accept_mission": true}, {"set_flag": "x"}])
	s.grant_token("tok.contractor_scoped")
	s.set_breaker("brk.maglock", false)
	s.authorize_lock("lock.annex_front")
	s.puzzle.cycle(0)
	s.augments.heam = 42.0
	s.current_domain = "deep_sea"
	s.player_pose = {"pos": [1.0, 2.0, 3.0], "yaw": 0.5, "pitch": -0.1}
	s.return_pose = {"pos": [4.0, 0.0, 5.0], "yaw": 1.0, "pitch": 0.0}
	var text := SaveCodec.encode(s.to_dict(), {"slot": "t"})
	var r := SaveCodec.decode(text)
	check(r.ok, "decode ok: %s" % r.error)
	var s2 := fresh_state()
	s2.apply_dict(r.state)
	eq(s2.mission.stage, "accepted", "stage")
	check(s2.tokens.has("tok.contractor_scoped"), "tokens")
	check(not s2.network.breaker_closed("brk.maglock"), "breaker state")
	check(s2.network.is_authorized("lock.annex_front"), "authorisation")
	eq(s2.puzzle.lanes, s.puzzle.lanes, "puzzle lanes")
	eq(s2.augments.heam, 42.0, "heam")
	eq(s2.current_domain, "deep_sea", "domain")
	eq(s2.return_pose.pos, [4.0, 0.0, 5.0], "return anchor")
	check(s2.get_flag("x"), "flags")
	done()


func test_save_corruption_rejected() -> void:
	eq(SaveCodec.decode("").error, "empty", "empty")
	check(SaveCodec.decode("{not json").error.begins_with("parse"), "garbage")
	eq(SaveCodec.decode("[1,2]").error, "not_object", "array")
	eq(SaveCodec.decode('{"format":"other","version":1}').error, "wrong_format", "foreign")
	eq(SaveCodec.decode('{"format":"noen-save","version":99,"state":{}}').error, "unsupported_version 99", "future version")
	eq(SaveCodec.decode('{"format":"noen-save","version":1,"state":{"x":1}}').error, "missing_state", "truncated state")
	done()


func test_atomic_write_and_corrupt_file() -> void:
	var dir := OS.get_user_data_dir().path_join("test_saves")
	var path := dir.path_join("slot.json")
	var s := fresh_state()
	eq(SaveCodec.write_atomic(path, SaveCodec.encode(s.to_dict())), OK, "first write")
	eq(SaveCodec.write_atomic(path, SaveCodec.encode(s.to_dict())), OK, "overwrite")
	check(not FileAccess.file_exists(path + ".tmp") and not FileAccess.file_exists(path + ".bak"), "no temp leftovers")
	check(SaveCodec.read(path).ok, "read back")
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string('{"format":"noen-save","version":1,"state":{"mission":')
	f.close()
	check(not SaveCodec.read(path).ok, "truncated file rejected safely")
	DirAccess.remove_absolute(path)
	done()


func test_unknown_ids_in_save_ignored() -> void:
	var s := fresh_state()
	var d := s.to_dict()
	d.network.states["node.from_future"] = {"on": true}
	d.network.authorized["lock.removed"] = "tok.x"
	var s2 := fresh_state()
	s2.apply_dict(d)
	check(not s2.network.has_node_id("node.from_future"), "unknown node ignored")
	check(not s2.network.is_authorized("lock.removed"), "unknown lock ignored")
	done()
