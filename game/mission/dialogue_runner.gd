class_name DialogueRunner
extends RefCounted
## Minimal native branching dialogue over JSON. Conditions/effects are evaluated by GameState so dialogue
## shares the exact rules used by interactables and the mission.
##
## JSON shape: {"id", "speaker", "entries": [{"if": cond, "node": id}], "nodes": {id: {"text", "speaker"?,
##   "effects"?: [...], "choices": [{"text", "next"?, "if"?, "effects"?}]}}}
## A choice without "next" ends the conversation.

signal line_shown(speaker: String, text: String, choices: Array)
signal ended

var data: Dictionary = {}
var state: GameState
var node_id: String = ""
var active: bool = false


static func load_file(path: String) -> Dictionary:
	return GameState.load_json(path)


func _init(dialogue: Dictionary, game_state: GameState) -> void:
	data = dialogue
	state = game_state


func start() -> bool:
	for entry: Dictionary in data.get("entries", []):
		if state.eval_cond(entry.get("if", null)):
			active = true
			_goto(str(entry["node"]))
			return true
	return false


func current() -> Dictionary:
	return data.get("nodes", {}).get(node_id, {})


func speaker() -> String:
	return str(current().get("speaker", data.get("speaker", "")))


func text() -> String:
	return str(current().get("text", ""))


## Choices visible right now (conditions applied). Each item: {"index": original index, "text": ...}
func choices() -> Array:
	var out: Array = []
	var all: Array = current().get("choices", [])
	for i in all.size():
		var ch: Dictionary = all[i]
		if state.eval_cond(ch.get("if", null)):
			out.append({"index": i, "text": str(ch.get("text", "…"))})
	return out


## Choose by position in the *visible* list. Returns false if the conversation ended.
func choose(visible_index: int) -> bool:
	var vis := choices()
	if visible_index < 0 or visible_index >= vis.size():
		return active
	var ch: Dictionary = current().get("choices", [])[vis[visible_index]["index"]]
	state.apply_effects(ch.get("effects", []))
	if ch.has("next"):
		_goto(str(ch["next"]))
	else:
		_end()
	return active


## Called by the UI when the player continues past a line that has no choices.
func acknowledge() -> void:
	if active and current().get("choices", []).is_empty():
		_end()


func _goto(id: String) -> void:
	if not data.get("nodes", {}).has(id):
		push_warning("Dialogue %s: missing node %s" % [data.get("id", "?"), id])
		_end()
		return
	node_id = id
	state.apply_effects(current().get("effects", []))
	if current().get("choices", []).is_empty():
		# Terminal line: show it with a single implicit "continue" handled by UI, then end.
		line_shown.emit(speaker(), text(), [])
		return
	line_shown.emit(speaker(), text(), choices())


func _end() -> void:
	if active:
		active = false
		ended.emit()


## Validates node references; returns errors.
static func validate(d: Dictionary) -> Array[String]:
	var errors: Array[String] = []
	var nodes: Dictionary = d.get("nodes", {})
	for entry: Dictionary in d.get("entries", []):
		if not nodes.has(str(entry.get("node", ""))):
			errors.append("%s: entry to missing node %s" % [d.get("id", "?"), entry.get("node", "")])
	for id: String in nodes:
		for ch: Dictionary in nodes[id].get("choices", []):
			if ch.has("next") and not nodes.has(str(ch["next"])):
				errors.append("%s/%s: choice to missing node %s" % [d.get("id", "?"), id, ch["next"]])
	return errors
