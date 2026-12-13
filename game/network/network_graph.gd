class_name NetworkGraph
extends RefCounted
## Deterministic, fictional network/power/access simulation shared by the physical street and the Deep Sea.
## No host networking of any kind. All state is plain data so it serialises and tests without a GPU.

signal node_changed(id: String)
signal alarm_changed(level: int)

const ALARM_NONE := 0
const ALARM_SEARCH := 1
const ALARM_ALERT := 2

var nodes: Dictionary = {}
var token_defs: Dictionary = {}
var faults: Dictionary = {}
var alarm_level: int = ALARM_NONE
var _authorized_locks: Dictionary = {}  # lock id -> token id used


func _init(data: Dictionary = {}) -> void:
	if not data.is_empty():
		load_data(data)


func load_data(data: Dictionary) -> void:
	nodes = (data.get("nodes", {}) as Dictionary).duplicate(true)
	token_defs = (data.get("tokens", {}) as Dictionary).duplicate(true)
	faults = (data.get("faults", {}) as Dictionary).duplicate(true)
	_authorized_locks.clear()
	alarm_level = ALARM_NONE


## Returns a list of human-readable reference errors (empty = valid).
func validate() -> Array[String]:
	var errors: Array[String] = []
	for id: String in nodes:
		var n: Dictionary = nodes[id]
		if not n.has("type"):
			errors.append("%s: missing type" % id)
		for key: String in ["fed_by", "depends_on"]:
			if n.has(key) and not nodes.has(n[key]):
				errors.append("%s: %s references unknown node %s" % [id, key, n[key]])
		for link: String in n.get("links", []):
			if not nodes.has(link):
				errors.append("%s: link to unknown node %s" % [id, link])
		if n.get("type") == "relay" and n.has("fault") and not faults.has(n["fault"]):
			errors.append("%s: unknown fault %s" % [id, n["fault"]])
	return errors


func has_node_id(id: String) -> bool:
	return nodes.has(id)


func node_type(id: String) -> String:
	return str(nodes.get(id, {}).get("type", ""))


func label(id: String) -> String:
	return str(nodes.get(id, {}).get("label", id))


# --- Power -------------------------------------------------------------------------------------

func is_powered(id: String, _depth: int = 0) -> bool:
	if _depth > 32 or not nodes.has(id):
		return false
	var n: Dictionary = nodes[id]
	match n.get("type", ""):
		"power_source":
			return bool(n.get("on", false))
		"breaker":
			return bool(n.get("closed", false)) and is_powered(str(n.get("fed_by", "")), _depth + 1)
		_:
			if n.has("fed_by"):
				return is_powered(str(n["fed_by"]), _depth + 1)
			return true


## Physical breaker / maintenance switch. Returns true if the state changed.
func set_breaker(id: String, closed: bool) -> bool:
	if node_type(id) != "breaker":
		return false
	if bool(nodes[id].get("closed", false)) == closed:
		return false
	nodes[id]["closed"] = closed
	_emit_downstream(id)
	return true


func breaker_closed(id: String) -> bool:
	return bool(nodes.get(id, {}).get("closed", false))


func _emit_downstream(id: String) -> void:
	node_changed.emit(id)
	for other: String in nodes:
		if nodes[other].get("fed_by", "") == id:
			_emit_downstream(other)


# --- Access ------------------------------------------------------------------------------------

## Maglocks are fail-safe: an unpowered lock is released.
func is_locked(lock_id: String) -> bool:
	if node_type(lock_id) != "lock":
		return false
	if not is_powered(lock_id):
		return false
	return not _authorized_locks.has(lock_id)


func is_authorized(lock_id: String) -> bool:
	return _authorized_locks.has(lock_id)


func token_scopes(token_id: String) -> Array:
	return token_defs.get(token_id, {}).get("scopes", [])


## Present a held token to a lock. `held_tokens` is the player's inventory of token ids.
func authorize(lock_id: String, token_id: String, held_tokens: Array) -> Dictionary:
	if node_type(lock_id) != "lock":
		return {"ok": false, "reason": "unknown_lock"}
	if not held_tokens.has(token_id):
		return {"ok": false, "reason": "token_not_held"}
	if not token_defs.has(token_id):
		return {"ok": false, "reason": "unknown_token"}
	var scope := str(nodes[lock_id].get("requires_scope", ""))
	if scope != "" and not token_scopes(token_id).has(scope):
		return {"ok": false, "reason": "scope_denied"}
	if _authorized_locks.has(lock_id):
		return {"ok": true, "reason": "already_authorized"}
	_authorized_locks[lock_id] = token_id
	node_changed.emit(lock_id)
	return {"ok": true, "reason": "authorized"}


## Find the first held token that satisfies a lock's scope, or "".
func best_token_for(lock_id: String, held_tokens: Array) -> String:
	var scope := str(nodes.get(lock_id, {}).get("requires_scope", ""))
	for t: String in held_tokens:
		if token_defs.has(t) and (scope == "" or token_scopes(t).has(scope)):
			return t
	return ""


# --- Relay -------------------------------------------------------------------------------------

func is_restored(relay_id: String) -> bool:
	return bool(nodes.get(relay_id, {}).get("restored", false))


## "unpowered" | "fault" | "online"
func relay_state(relay_id: String) -> String:
	if node_type(relay_id) != "relay":
		return "unknown"
	if not is_powered(relay_id):
		return "unpowered"
	return "online" if is_restored(relay_id) else "fault"


func inspect_relay(relay_id: String) -> Dictionary:
	if node_type(relay_id) != "relay":
		return {"ok": false, "reason": "unknown_relay"}
	var fault_id := str(nodes[relay_id].get("fault", ""))
	if is_restored(relay_id) or fault_id == "":
		return {"ok": true, "fault": "", "summary": "No faults. Public lanes carrying traffic.", "detail": ""}
	var f: Dictionary = faults.get(fault_id, {})
	return {"ok": true, "fault": fault_id, "summary": f.get("summary", fault_id), "detail": f.get("detail", "")}


## method: "physical" (hands-on reset at the cabinet) or "digital" (linked domain interface).
## Callers check route-specific preconditions (presence in annex / puzzle solved) before calling.
func restore_relay(relay_id: String, method: String) -> Dictionary:
	if node_type(relay_id) != "relay":
		return {"ok": false, "reason": "unknown_relay"}
	if is_restored(relay_id):
		return {"ok": false, "reason": "already_restored"}
	if not is_powered(relay_id):
		return {"ok": false, "reason": "unpowered"}
	if not ["physical", "digital"].has(method):
		return {"ok": false, "reason": "bad_method"}
	nodes[relay_id]["restored"] = true
	nodes[relay_id]["restored_by"] = method
	node_changed.emit(relay_id)
	for other: String in nodes:
		if nodes[other].get("depends_on", "") == relay_id:
			node_changed.emit(other)
	return {"ok": true, "reason": "restored"}


func domain_state(domain_id: String) -> String:
	var dep := str(nodes.get(domain_id, {}).get("depends_on", ""))
	if dep == "":
		return "online"
	return "online" if is_restored(dep) else "degraded"


# --- Alarm -------------------------------------------------------------------------------------

func raise_alarm(level: int) -> void:
	level = clampi(level, ALARM_NONE, ALARM_ALERT)
	if level > alarm_level:
		alarm_level = level
		alarm_changed.emit(alarm_level)


func clear_alarm() -> void:
	if alarm_level != ALARM_NONE:
		alarm_level = ALARM_NONE
		alarm_changed.emit(alarm_level)


# --- Persistence -------------------------------------------------------------------------------

func to_dict() -> Dictionary:
	var states := {}
	for id: String in nodes:
		var n: Dictionary = nodes[id]
		var s := {}
		for key: String in ["on", "closed", "restored", "restored_by"]:
			if n.has(key):
				s[key] = n[key]
		if not s.is_empty():
			states[id] = s
	return {"states": states, "authorized": _authorized_locks.duplicate(), "alarm": alarm_level}


## Applies saved runtime state on top of the static definition. Unknown ids are ignored (forward-compatible).
func apply_dict(d: Dictionary) -> void:
	var states: Dictionary = d.get("states", {})
	for id: String in states:
		if nodes.has(id):
			for key: String in states[id]:
				nodes[id][key] = states[id][key]
	_authorized_locks.clear()
	var auth: Dictionary = d.get("authorized", {})
	for lock_id: String in auth:
		if nodes.has(lock_id):
			_authorized_locks[lock_id] = auth[lock_id]
	alarm_level = int(d.get("alarm", 0))
	for id: String in nodes:
		node_changed.emit(id)
	alarm_changed.emit(alarm_level)
