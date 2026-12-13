extends Node
## Autoload. Owns the single GameState instance used by both the physical street and the Deep Sea.
## Scenes read and mutate state only through this; nothing here touches rendering.

signal notify(text: String, kind: String)
signal state_changed

var state: GameState
var notes_db: Dictionary = {}
var paused_logic: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	notes_db = GameState.load_json("res://data/notes.json")
	new_game()
	var errors := state.validate()
	for e in errors:
		push_error("WorldState validation: " + e)


func new_game() -> void:
	if state != null:
		_disconnect()
	state = GameState.new()
	state.notify.connect(_on_notify)
	state.state_changed.connect(_on_changed)
	state_changed.emit()


## Replace state from a save dictionary (SaveService validates before calling).
func load_state(d: Dictionary) -> void:
	state.apply_dict(d)
	state_changed.emit()


func _disconnect() -> void:
	if state.notify.is_connected(_on_notify):
		state.notify.disconnect(_on_notify)
	if state.state_changed.is_connected(_on_changed):
		state.state_changed.disconnect(_on_changed)


func _on_notify(text: String, kind: String) -> void:
	notify.emit(text, kind)


func _on_changed() -> void:
	state_changed.emit()


func _process(delta: float) -> void:
	if state != null and not paused_logic:
		state.augments.tick(delta)


func note_text(id: String) -> Dictionary:
	return notes_db.get(id, {"title": id, "text": ""})
