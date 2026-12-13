extends Node
## Autoload. Versioned JSON saves in user://saves/, atomic replace, corrupt files rejected safely.

signal saved(slot: String)
signal load_failed(slot: String, error: String)

const DIR := "user://saves"
## Effective save directory. Harness runs (any --artifact-dir) save under <artifact-dir>/saves so automated
## tests never overwrite a player's saves and parallel runs cannot collide. --save-dir=<path> overrides.
var save_dir: String = DIR


func _ready() -> void:
	if Settings.has_arg("save-dir"):
		save_dir = str(Settings.arg("save-dir"))
	elif Settings.has_arg("artifact-dir"):
		save_dir = str(Settings.arg("artifact-dir")).path_join("saves")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(save_dir))


func slot_path(slot: String) -> String:
	return "%s/%s.json" % [save_dir, slot]


## Captures the live player pose through SceneRouter (if a world is loaded), then writes the file.
func save_game(slot: String = "quick") -> Error:
	if SceneRouter.has_method("capture_player_pose"):
		SceneRouter.capture_player_pose()
	var meta := {"slot": slot, "build": ProjectSettings.get_setting("application/config/version", "0"),
		"domain": WorldState.state.current_domain, "stage": WorldState.state.mission.stage}
	var text := SaveCodec.encode(WorldState.state.to_dict(), meta)
	var err := SaveCodec.write_atomic(ProjectSettings.globalize_path(slot_path(slot)), text)
	if err == OK:
		saved.emit(slot)
	else:
		push_error("SaveService: write failed (%s)" % error_string(err))
	return err


## Returns {"ok", "error"}. On failure the running game is left untouched.
func read_slot(slot: String) -> Dictionary:
	return SaveCodec.read(ProjectSettings.globalize_path(slot_path(slot)))


func has_slot(slot: String) -> bool:
	return FileAccess.file_exists(slot_path(slot))


func load_game(slot: String = "quick") -> Dictionary:
	var r := read_slot(slot)
	if not r.ok:
		load_failed.emit(slot, r.error)
		WorldState.notify.emit("Save '%s' not loaded: %s" % [slot, r.error], "warning")
		return r
	WorldState.load_state(r.state)
	if SceneRouter.has_method("restore_from_state"):
		SceneRouter.restore_from_state()
	return r
