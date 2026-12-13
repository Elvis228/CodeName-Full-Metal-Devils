class_name GameState
extends RefCounted
## Single source of truth for world state. Pure data + rules; no nodes, no rendering.
## The WorldState autoload owns one instance; tests construct their own.

signal flag_changed(flag: String, value: Variant)
signal state_changed
signal notify(text: String, kind: String)

const SAVE_VERSION := 1
const NETWORK_PATH := "res://data/network.json"
const MISSION_PATH := "res://data/mission_quiet_signal.json"
const RELAY_ID := "relay.vela_07"
const DOMAIN_ID := "domain.civic_exchange"

var flags: Dictionary = {}
var credits: int = 0
var standing: int = 0
var tokens: Array[String] = []
var notes: Array[String] = []
var current_domain: String = "physical"
var player_pose: Dictionary = {}
var return_pose: Dictionary = {}
var network: NetworkGraph
var mission: MissionModel
var augments: AugmentModel
var puzzle: DomainPuzzle
var _network_data: Dictionary
var _mission_data: Dictionary


static func load_json(path: String) -> Dictionary:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		push_error("GameState: cannot open %s" % path)
		return {}
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	return parsed if parsed is Dictionary else {}


func _init(network_data: Dictionary = {}, mission_data: Dictionary = {}) -> void:
	_network_data = network_data if not network_data.is_empty() else load_json(NETWORK_PATH)
	_mission_data = mission_data if not mission_data.is_empty() else load_json(MISSION_PATH)
	new_game()


func new_game() -> void:
	flags.clear()
	credits = 0
	standing = 0
	tokens.clear()
	notes.clear()
	current_domain = "physical"
	player_pose = {}
	return_pose = {}
	network = NetworkGraph.new(_network_data)
	mission = MissionModel.new(_mission_data)
	augments = AugmentModel.new()
	puzzle = DomainPuzzle.new()
	network.node_changed.connect(_on_node_changed)
	network.alarm_changed.connect(_on_alarm_changed)
	mission.stage_changed.connect(func(_s: String) -> void: state_changed.emit())
	state_changed.emit()


func validate() -> Array[String]:
	var errors := network.validate()
	if not network.has_node_id(str(_mission_data.get("relay", ""))):
		errors.append("mission relay %s not in network" % _mission_data.get("relay", ""))
	return errors


# --- Flags ---------------------------------------------------------------------------------------

func get_flag(flag: String) -> Variant:
	return flags.get(flag, false)


func set_flag(flag: String, value: Variant = true) -> void:
	if flags.get(flag) == value:
		return
	flags[flag] = value
	flag_changed.emit(flag, value)
	state_changed.emit()


func add_note(note_id: String) -> bool:
	if notes.has(note_id):
		return false
	notes.append(note_id)
	state_changed.emit()
	return true


func grant_token(token_id: String) -> bool:
	if tokens.has(token_id):
		return false
	tokens.append(token_id)
	notify.emit("Token received: %s" % network.token_defs.get(token_id, {}).get("label", token_id), "info")
	state_changed.emit()
	return true


# --- Conditions & effects (shared by dialogue, interactables and mission data) -------------------

func eval_cond(cond: Variant) -> bool:
	if cond == null:
		return true
	if not cond is Dictionary:
		return bool(cond)
	var c: Dictionary = cond
	for key: String in c:
		var v: Variant = c[key]
		var ok := true
		match key:
			"flag": ok = bool(get_flag(str(v)))
			"not_flag": ok = not bool(get_flag(str(v)))
			"has_token": ok = tokens.has(str(v))
			"not_token": ok = not tokens.has(str(v))
			"has_note": ok = notes.has(str(v))
			"relay_restored": ok = network.is_restored(str(v)) == true
			"relay_not_restored": ok = not network.is_restored(str(v))
			"stage": ok = mission.stage == str(v)
			"stage_in": ok = (v as Array).has(mission.stage)
			"route": ok = bool(mission.route_flags.get(str(v), false))
			"alarm_raised": ok = (network.alarm_level > 0) == bool(v)
			"all":
				for sub: Variant in v:
					if not eval_cond(sub):
						ok = false
						break
			"any":
				ok = false
				for sub: Variant in v:
					if eval_cond(sub):
						ok = true
						break
			"not": ok = not eval_cond(v)
			_:
				push_warning("GameState: unknown condition key %s" % key)
				ok = false
		if not ok:
			return false
	return true


func apply_effects(effects: Array) -> void:
	for e: Variant in effects:
		if not e is Dictionary:
			continue
		var d: Dictionary = e
		if d.has("set_flag"):
			set_flag(str(d["set_flag"]), d.get("value", true))
		if d.has("grant_token"):
			grant_token(str(d["grant_token"]))
		if d.has("add_note"):
			add_note(str(d["add_note"]))
		if d.has("accept_mission"):
			if mission.accept():
				notify.emit("Contract accepted: %s" % _mission_data.get("title", ""), "objective")
		if d.has("report"):
			file_report(str(d["report"]))
		if d.has("notify"):
			notify.emit(str(d["notify"]), "info")


# --- Route actions (all routes mutate the same network + mission) ---------------------------------

func authorize_lock(lock_id: String) -> Dictionary:
	var tok := network.best_token_for(lock_id, tokens)
	if tok == "":
		return {"ok": false, "reason": "no_token"}
	var r := network.authorize(lock_id, tok, tokens)
	if r.ok:
		mission.set_route_flag("authorized")
		state_changed.emit()
	return r


func set_breaker(breaker_id: String, closed: bool) -> bool:
	var changed := network.set_breaker(breaker_id, closed)
	if changed:
		state_changed.emit()
	return changed


## Called by the annex trigger when the player crosses into the annex interior.
func on_entered_annex(via: String) -> void:
	set_flag("entered_annex", true)
	if via == "side" and not network.is_authorized("lock.annex_side"):
		mission.set_route_flag("stealth_entry")
	elif via == "front" and not network.is_authorized("lock.annex_front") and not network.is_powered("lock.annex_front"):
		mission.set_route_flag("stealth_entry")
	state_changed.emit()


func inspect_relay() -> Dictionary:
	var r := network.inspect_relay(RELAY_ID)
	if r.get("fault", "") != "":
		add_note("note.relay_fault")
		set_flag("relay_diagnosed", true)
	return r


func restore_relay(method: String) -> Dictionary:
	if method == "digital" and not puzzle.solved:
		return {"ok": false, "reason": "domain_access_not_authorised"}
	var r := network.restore_relay(RELAY_ID, method)
	if r.ok and method == "physical":
		# The cabinet and the domain levers edit the same lane table: a hands-on reset writes the charter
		# table, so the Civic Exchange hall shows the restored lanes too (late route switches stay coherent).
		puzzle.lanes.assign(DomainPuzzle.TARGET)
		puzzle.solved = true
		puzzle.changed.emit()
	return r


func _on_node_changed(id: String) -> void:
	if id == RELAY_ID and network.is_restored(RELAY_ID) and not mission.relay_restored_seen:
		mission.on_relay_restored(str(network.nodes[RELAY_ID].get("restored_by", "physical")))
		notify.emit("Relay VELA-07 online — public lanes restored", "objective")
	state_changed.emit()


func _on_alarm_changed(level: int) -> void:
	if level > 0:
		mission.set_route_flag("alarm_triggered")
	state_changed.emit()


func file_report(choice: String) -> Dictionary:
	var r := mission.file_report(choice)
	if r.ok:
		var reward: Dictionary = r.reward
		credits += int(reward.get("credits", 0))
		standing += int(reward.get("standing", 0))
		notify.emit("Contract closed. +%d cr" % int(reward.get("credits", 0)), "objective")
		state_changed.emit()
	return r


# --- Deep Sea puzzle wrappers (stability is the cost model) ---------------------------------------

## Returns {"ok", "ejected"}.
func domain_pull_lever(lever: int) -> Dictionary:
	if puzzle.solved:
		return {"ok": false, "ejected": false, "reason": "solved"}
	if not puzzle.cycle(lever):
		return {"ok": false, "ejected": false, "reason": "bad_lever"}
	var alive := augments.spend_stability(DomainPuzzle.MOVE_COST)
	return {"ok": true, "ejected": not alive}


func domain_commit() -> Dictionary:
	if puzzle.solved:
		return {"ok": false, "ejected": false, "reason": "already"}
	if not puzzle.matches_target():
		var alive := augments.spend_stability(DomainPuzzle.MOVE_COST)
		return {"ok": false, "ejected": not alive, "reason": "charter_mismatch"}
	if not augments.can_afford_stability(DomainPuzzle.COMMIT_COST):
		return {"ok": false, "ejected": false, "reason": "insufficient_stability"}
	augments.spend_stability(DomainPuzzle.COMMIT_COST)
	puzzle.commit()
	var r := restore_relay("digital")
	return {"ok": r.ok, "ejected": false, "reason": r.reason}


## Stability exhausted: the construct is pushed out; the unsolved lane state resets (no death, no loss).
func domain_eject_reset() -> void:
	if not puzzle.solved:
		puzzle.reset()
	augments.reset_stability()
	set_flag("ejected_once", true)


# --- Persistence ----------------------------------------------------------------------------------

func to_dict() -> Dictionary:
	return {
		"flags": flags.duplicate(true), "credits": credits, "standing": standing,
		"tokens": tokens.duplicate(), "notes": notes.duplicate(),
		"current_domain": current_domain, "player_pose": player_pose.duplicate(true),
		"return_pose": return_pose.duplicate(true),
		"network": network.to_dict(), "mission": mission.to_dict(),
		"augments": augments.to_dict(), "puzzle": puzzle.to_dict(),
	}


func apply_dict(d: Dictionary) -> void:
	new_game()
	flags = (d.get("flags", {}) as Dictionary).duplicate(true)
	# JSON has one number type: restore whole-number flag values (counters) as ints so a load is exact.
	for k: String in flags:
		var v: Variant = flags[k]
		if v is float and is_finite(v) and float(v) == floorf(v) and absf(v) < 1e15:
			flags[k] = int(v)
	credits = int(d.get("credits", 0))
	standing = int(d.get("standing", 0))
	tokens.assign((d.get("tokens", []) as Array).map(func(v): return str(v)))
	notes.assign((d.get("notes", []) as Array).map(func(v): return str(v)))
	current_domain = str(d.get("current_domain", "physical"))
	player_pose = d.get("player_pose", {})
	return_pose = d.get("return_pose", {})
	network.apply_dict(d.get("network", {}))
	mission.apply_dict(d.get("mission", {}))
	augments.apply_dict(d.get("augments", {}))
	puzzle.apply_dict(d.get("puzzle", {}))
	state_changed.emit()
