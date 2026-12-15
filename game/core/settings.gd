extends Node
## Autoload. Input map + user options (persisted to user://settings.cfg). Also parses dev arguments
## given after `--` on the command line (see core/dev_harness.gd).

signal changed

const PATH := "user://settings.cfg"

var mouse_sensitivity: float = 0.22   # degrees per pixel
var fov: float = 65.0                 # vertical FOV in degrees (Godot Camera3D keep_height)
var master_volume_db: float = 0.0
var subtitles: bool = true
var head_bob: bool = true
var head_bob_amount: float = 0.35     # restrained by default
var motion_blur: bool = false         # not implemented as an effect; kept off (no forced blur)
var camera_shake: bool = false
var speed_fov: bool = true            # subtle FOV widening with speed (slides, run-jumps, burst)
var invert_y: bool = false
var rain: bool = true
var light_preset: String = "blue_hour" # "blue_hour" | "daylight"
var quality: String = "quality"        # "quality" | "performance"

var user_args: Dictionary = {}

const ACTIONS := {
	"move_forward": [KEY_W, KEY_UP], "move_back": [KEY_S, KEY_DOWN],
	"move_left": [KEY_A, KEY_LEFT], "move_right": [KEY_D, KEY_RIGHT],
	"run": [KEY_SHIFT], "crouch": [KEY_CTRL, KEY_C], "jump": [KEY_SPACE],
	"interact": [KEY_E], "scan": [KEY_F], "burst": [KEY_Q],
	"deck": [KEY_X], "daemon": [KEY_R], "daemon_next": [KEY_T],
	"journal": [KEY_TAB], "pause": [KEY_ESCAPE],
	"toggle_rain": [KEY_F6], "toggle_light": [KEY_F7],
	"dev_screenshot": [KEY_F12], "dev_perf": [KEY_F3],
	"dialogue_1": [KEY_1], "dialogue_2": [KEY_2], "dialogue_3": [KEY_3], "dialogue_4": [KEY_4],
}


func _enter_tree() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_register_actions()
	_parse_user_args()
	load_settings()


func _register_actions() -> void:
	for action: String in ACTIONS:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		for key: int in ACTIONS[action]:
			var ev := InputEventKey.new()
			ev.physical_keycode = key
			InputMap.action_add_event(action, ev)
	if not InputMap.has_action("ui_click"):
		InputMap.add_action("ui_click")
		var mb := InputEventMouseButton.new()
		mb.button_index = MOUSE_BUTTON_LEFT
		InputMap.action_add_event("ui_click", mb)


## Supports `--flag` and `--key=value` after `--`.
func _parse_user_args() -> void:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--"):
			var body := a.substr(2)
			var eq := body.find("=")
			if eq >= 0:
				user_args[body.substr(0, eq)] = body.substr(eq + 1)
			else:
				user_args[body] = true


func arg(name: String, default: Variant = null) -> Variant:
	return user_args.get(name, default)


## Dev-only keys (F3 perf overlay, F12 screenshot): debug builds / editor runs, or a release run with --dev.
func dev_keys() -> bool:
	return OS.is_debug_build() or has_arg("dev")


func has_arg(name: String) -> bool:
	return user_args.has(name)


## Evidence runs (capture/benchmark/routes/stress) use defaults only and never touch the player's settings file.
func harness_run() -> bool:
	return has_arg("capture-suite") or has_arg("benchmark") or has_arg("autoplay") or has_arg("stress")


func load_settings() -> void:
	if harness_run():
		return
	var cfg := ConfigFile.new()
	if cfg.load(PATH) != OK:
		return
	mouse_sensitivity = clampf(float(cfg.get_value("input", "mouse_sensitivity", mouse_sensitivity)), 0.02, 1.0)
	invert_y = bool(cfg.get_value("input", "invert_y", invert_y))
	fov = clampf(float(cfg.get_value("video", "fov", fov)), 50.0, 90.0)
	head_bob = bool(cfg.get_value("video", "head_bob", head_bob))
	motion_blur = bool(cfg.get_value("video", "motion_blur", motion_blur))
	camera_shake = bool(cfg.get_value("video", "camera_shake", camera_shake))
	speed_fov = bool(cfg.get_value("video", "speed_fov", speed_fov))
	master_volume_db = clampf(float(cfg.get_value("audio", "master_volume_db", master_volume_db)), -60.0, 6.0)
	subtitles = bool(cfg.get_value("ui", "subtitles", subtitles))
	rain = bool(cfg.get_value("video", "rain", rain))
	var lp := str(cfg.get_value("video", "light_preset", light_preset))
	light_preset = lp if lp in ["blue_hour", "daylight"] else "blue_hour"
	var q := str(cfg.get_value("video", "quality", quality))
	quality = q if q in ["quality", "performance"] else "quality"
	apply_audio()


func save_settings() -> void:
	if harness_run():
		return
	var cfg := ConfigFile.new()
	cfg.set_value("input", "mouse_sensitivity", mouse_sensitivity)
	cfg.set_value("input", "invert_y", invert_y)
	cfg.set_value("video", "fov", fov)
	cfg.set_value("video", "head_bob", head_bob)
	cfg.set_value("video", "motion_blur", motion_blur)
	cfg.set_value("video", "camera_shake", camera_shake)
	cfg.set_value("video", "speed_fov", speed_fov)
	cfg.set_value("audio", "master_volume_db", master_volume_db)
	cfg.set_value("ui", "subtitles", subtitles)
	cfg.set_value("video", "rain", rain)
	cfg.set_value("video", "light_preset", light_preset)
	cfg.set_value("video", "quality", quality)
	cfg.save(PATH)


func apply_audio() -> void:
	var idx := AudioServer.get_bus_index("Master")
	if idx >= 0:
		AudioServer.set_bus_volume_db(idx, master_volume_db)


func set_option(key: String, value: Variant) -> void:
	set(key, value)
	apply_audio()
	save_settings()
	changed.emit()
