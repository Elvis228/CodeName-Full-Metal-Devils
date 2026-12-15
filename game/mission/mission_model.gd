class_name MissionModel
extends RefCounted
## Data-driven state machine for "The Quiet Signal". Route-agnostic: every route converges on the relay.

signal stage_changed(stage: String)

const STAGES: Array[String] = ["not_started", "accepted", "relay_restored", "complete"]

var data: Dictionary = {}
var stage: String = "not_started"
var report_choice: String = ""
var reward_granted: bool = false
var relay_restored_seen: bool = false
## Distinct route flags preserved for the report and NPC reactions.
var route_flags: Dictionary = {
	"authorized": false,       # used a scoped token at a lock
	"stealth_entry": false,    # entered the annex while the maglock circuit was isolated
	"digital": false,          # restored the relay through the Deep Sea interface
	"physical_restore": false, # restored the relay by hand at the cabinet
	"alarm_triggered": false,  # security alarm was raised at any point
}


func _init(mission_data: Dictionary = {}) -> void:
	data = mission_data


func stage_index() -> int:
	return STAGES.find(stage)


func _set_stage(s: String) -> void:
	if s != stage:
		stage = s
		stage_changed.emit(stage)


func accept() -> bool:
	if stage != "not_started":
		return false
	# Out-of-order play: the relay may already be fixed before the contract is accepted.
	_set_stage("relay_restored" if relay_restored_seen else "accepted")
	return true


func set_route_flag(flag: String, value: bool = true) -> void:
	if route_flags.has(flag):
		route_flags[flag] = value


## Called once by GameState when the shared relay node reports restored (any route).
func on_relay_restored(method: String) -> void:
	relay_restored_seen = true
	set_route_flag("digital" if method == "digital" else "physical_restore")
	if stage == "accepted":
		_set_stage("relay_restored")


## "unnoticed" is derived: got in quietly and never raised an alarm.
func unnoticed() -> bool:
	return bool(route_flags["stealth_entry"]) and not bool(route_flags["alarm_triggered"])


## Files the report. Reward is granted exactly once, however many routes were completed.
func file_report(choice: String) -> Dictionary:
	if stage == "complete":
		return {"ok": false, "reason": "already_reported", "reward": {}}
	if stage != "relay_restored":
		return {"ok": false, "reason": "relay_not_restored", "reward": {}}
	if not data.get("report_options", {}).has(choice):
		return {"ok": false, "reason": "unknown_choice", "reward": {}}
	report_choice = choice
	var reward: Dictionary = {}
	if not reward_granted:
		reward_granted = true
		reward = data.get("reward", {}).duplicate()
	_set_stage("complete")
	return {"ok": true, "reason": "reported", "reward": reward}


func objective_text() -> String:
	return str(data.get("objectives", {}).get(stage, ""))


func hints() -> Array:
	return data.get("hints", {}).get(stage, [])


func route_summary() -> Array[String]:
	var out: Array[String] = []
	if route_flags["authorized"]:
		out.append("AUTHORISED — entered with a scoped service token")
	if route_flags["stealth_entry"]:
		out.append("UNNOTICED — in without a token (isolated circuit or spoofed session)" if unnoticed() else "QUIET ENTRY — in without a token, but security noticed")
	if route_flags["digital"]:
		out.append("DIVER — relay restored from the Civic Exchange interface")
	if route_flags["physical_restore"]:
		out.append("HANDS-ON — relay reset at the annex cabinet")
	if route_flags["alarm_triggered"]:
		out.append("ALARM — annex security raised an alarm during the job")
	return out


func to_dict() -> Dictionary:
	return {"stage": stage, "report_choice": report_choice, "reward_granted": reward_granted,
		"relay_restored_seen": relay_restored_seen, "route_flags": route_flags.duplicate()}


func apply_dict(d: Dictionary) -> void:
	var s := str(d.get("stage", "not_started"))
	stage = s if STAGES.has(s) else "not_started"
	report_choice = str(d.get("report_choice", ""))
	reward_granted = bool(d.get("reward_granted", false))
	relay_restored_seen = bool(d.get("relay_restored_seen", false))
	var rf: Dictionary = d.get("route_flags", {})
	for k: String in route_flags:
		route_flags[k] = bool(rf.get(k, false))
	stage_changed.emit(stage)
