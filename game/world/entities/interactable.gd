class_name Interactable
extends Area3D
## Generic interaction component. The owning entity supplies prompt/actions/perform via callables so every
## interactive thing (doors, terminals, NPCs, switches) shares one contract with the player and the UI.
##
## Layers: world=1, player=2, npc=4, interact=8.

signal performed(action_id: String, result: Dictionary)

const LAYER_INTERACT := 8

var entity_id: String = ""
var display_name: String = ""
var uses_panel: bool = false              # true → opens the WaveOS action panel; false → runs first action
var prompt_fn: Callable                   # () -> String
var actions_fn: Callable                  # () -> Array[Dictionary] {id,label,enabled,reason}
var info_fn: Callable                     # () -> Array (panel info lines)
var perform_fn: Callable                  # (action_id, actor) -> Dictionary {ok, message}
var dialogue_path: String = ""            # NPCs: opens the dialogue UI instead
var speaker_node: Node3D = null
var scan_fn: Callable                     # () -> String (optic scan overlay); defaults to display_name
var scan_detail_fn: Callable              # () -> String (tier-3 optics detail line); optional
var scan_kind: String = "device"          # optic overlay class: device | person | evidence
var net_node: String = ""                 # network node behind this interactable (terminals: deck jack-in)
var anchor: Vector3 = Vector3(0, 0.6, 0)  # where the scan label floats (local)


func setup(id: String, name_: String, size: Vector3, offset: Vector3 = Vector3.ZERO) -> void:
	entity_id = id
	display_name = name_
	collision_layer = LAYER_INTERACT
	collision_mask = 0
	monitoring = false
	monitorable = true
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	cs.position = offset
	add_child(cs)
	anchor = offset + Vector3(0, size.y * 0.5 + 0.12, 0)
	add_to_group("interactables")


func scan_text() -> String:
	return scan_fn.call() if scan_fn.is_valid() else display_name


func scan_detail() -> String:
	return scan_detail_fn.call() if scan_detail_fn.is_valid() else ""


func scan_anchor() -> Vector3:
	return anchor


func get_prompt() -> String:
	return prompt_fn.call() if prompt_fn.is_valid() else display_name


func get_actions() -> Array:
	return actions_fn.call() if actions_fn.is_valid() else []


func get_info() -> Array:
	return info_fn.call() if info_fn.is_valid() else []


func perform(action_id: String, actor: Node = null) -> Dictionary:
	var r: Dictionary = perform_fn.call(action_id, actor) if perform_fn.is_valid() else {"ok": false, "message": ""}
	performed.emit(action_id, r)
	if r.get("message", "") != "":
		WorldState.notify.emit(r.message, "info" if r.get("ok", false) else "warning")
	return r


## Entry point from the player. UI-backed when a GameRoot exists; otherwise runs the first enabled action.
func interact(actor: Node = null) -> void:
	var gr := SceneRouter.root
	if dialogue_path != "" and gr != null and gr.has_method("open_dialogue"):
		gr.open_dialogue(self)
		return
	if uses_panel and gr != null and gr.has_method("open_panel"):
		gr.open_panel(self)
		return
	for a: Dictionary in get_actions():
		if a.get("enabled", true):
			perform(a.id, actor)
			return
