extends Node
## GameRoot: owns the lighting rig, Vela Street, the Deep Sea domain, the player and the UI. Handles
## physical ↔ digital transitions, checkpoints, the caught → checkpoint reset, and starts dev harnesses
## (--capture-suite, --benchmark, --autoplay=<route>) from user args.

const VelaStreet := preload("res://world/vela_street.gd")
const DeepSea := preload("res://deep_sea/deep_sea_domain.gd")
const UIRootScript := preload("res://ui/ui_root.gd")
const Harness := preload("res://core/dev_harness.gd")

var rig: LightingRig
var street: Node3D
var domain: Node3D
var player: Player
var ui: Node
var harness: Node
var audio: AudioDirector
var transitioning: bool = false
var physical_preset: String = "blue_hour"
var physical_rain: bool = true
var _zone_state: Dictionary = {}
var _caught_busy: bool = false


func _ready() -> void:
	SceneRouter.register_root(self)
	WorldState.new_game()
	physical_preset = str(Settings.arg("light", Settings.light_preset))
	physical_rain = Settings.rain and not Settings.has_arg("no-rain")
	rig = LightingRig.new()
	rig.name = "LightingRig"
	add_child(rig)
	street = VelaStreet.new()
	street.name = "VelaStreet"
	add_child(street)
	rig.street_lamps = street.street_lamps
	rig.apply_preset(physical_preset, physical_rain)
	domain = DeepSea.new()
	domain.name = "DeepSea"
	domain.position = DeepSea.ORIGIN
	add_child(domain)
	_set_world_active(domain, false)
	player = Player.new()
	player.name = "Player"
	add_child(player)
	player.look_from(street.markers["spawn"].global_position, street.markers["spawn"].global_position + -street.markers["spawn"].global_transform.basis.z)
	for zn: String in street.zones:
		var a: Area3D = street.zones[zn]
		a.body_entered.connect(_on_zone.bind(zn, true))
		a.body_exited.connect(_on_zone.bind(zn, false))
	ui = UIRootScript.new()
	ui.name = "UI"
	add_child(ui)
	ui.call("bind", self)
	audio = AudioDirector.new()
	audio.name = "Audio"
	add_child(audio)
	audio.setup(self)
	WorldState.state_changed.connect(_on_state_changed)
	WorldState.world_event.connect(_on_world_event)
	if Settings.has_arg("capture-suite") or Settings.has_arg("benchmark") or Settings.has_arg("autoplay") or Settings.has_arg("stress"):
		harness = Harness.new()
		harness.name = "DevHarness"
		add_child(harness)
	else:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		ui.call("show_intro")
	SaveService.save_game("checkpoint")


# ---------------------------------------------------------------------------------------- zones
func _on_zone(body: Node3D, zone: String, inside: bool) -> void:
	if body != player:
		return
	_zone_state[zone] = inside
	player.set_zone(zone, inside)
	if zone == "annex_interior" and inside and WorldState.state.current_domain == "physical":
		WorldState.state.on_entered_annex(str(WorldState.state.get_flag("last_door") if WorldState.state.get_flag("last_door") != null else "front"))


func player_in_zone(zone: String) -> bool:
	return bool(_zone_state.get(zone, false))


# ------------------------------------------------------------------------------------- UI hooks
func open_dialogue(area: Interactable) -> void:
	if ui != null:
		ui.call("open_dialogue", area)


func open_panel(area: Interactable) -> void:
	if ui != null:
		ui.call("open_panel", area)


## Cyberdeck jack-in at a WaveOS port: the hack view when there is a UI, otherwise a bare session (tests).
func open_hack(term_id: String) -> bool:
	if ui != null:
		return bool(ui.call("open_hack", term_id))
	return WorldState.state.hack_begin(term_id).ok


func close_hack() -> void:
	if ui != null:
		ui.call("close_hack")
	else:
		WorldState.state.hack_end()


## World reactions to local-domain actions: a PA page lures security to investigate; a full trace on a
## secured domain sends them to search the terminal the session came from.
func _on_world_event(kind: String, data: Dictionary) -> void:
	match kind:
		"lure":
			for g in get_tree().get_nodes_in_group("guards"):
				g.call("investigate", data.get("pos", Vector3.ZERO), float(data.get("seconds", 8.0)))
		"trace":
			var pos := player.global_position
			var term := street.entities.get_node_or_null(str(data.get("terminal", "")).replace(".", "_")) as Node3D
			if term != null:
				pos = term.global_position + term.global_transform.basis.z * 1.2
			for g in get_tree().get_nodes_in_group("guards"):
				g.call("search_at", Vector3(pos.x, 0.12, pos.z))


func set_player_input(enabled: bool) -> void:
	player.input_enabled = enabled
	if harness == null:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if enabled else Input.MOUSE_MODE_VISIBLE


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_rain") and WorldState.state.current_domain == "physical":
		physical_rain = not physical_rain
		rig.set_rain(physical_rain)
		Settings.set_option("rain", physical_rain)
	elif event.is_action_pressed("toggle_light") and WorldState.state.current_domain == "physical":
		physical_preset = "daylight" if physical_preset == "blue_hour" else "blue_hour"
		rig.apply_preset(physical_preset, physical_rain)
		Settings.set_option("light_preset", physical_preset)
	elif event.is_action_pressed("dev_screenshot") and Settings.dev_keys():
		var dir := "user://screenshots"
		DirAccess.make_dir_recursive_absolute(dir)
		var img := get_viewport().get_texture().get_image()
		var path := "%s/shot_%s.png" % [dir, Time.get_datetime_string_from_system().replace(":", "-")]
		img.save_png(path)
		WorldState.notify.emit("Screenshot saved: " + ProjectSettings.globalize_path(path), "info")


var _last_stage: String = "not_started"


func _on_state_changed() -> void:
	var m := WorldState.state.mission
	if m.stage != _last_stage:
		var prev := _last_stage
		_last_stage = m.stage
		# Checkpoints: mission accepted, relay restored (any route). Never mid-dive (enter_domain saves before).
		if prev != "" and m.stage in ["accepted", "relay_restored"] and WorldState.state.current_domain == "physical":
			SaveService.save_game.call_deferred("checkpoint")
	if m.stage == "complete" and ui != null and not WorldState.state.get_flag("complete_shown"):
		WorldState.state.set_flag("complete_shown", true)
		ui.call("show_mission_complete")


# ------------------------------------------------------------------------- persistence helpers
func capture_player_pose() -> void:
	var s := WorldState.state
	if s.current_domain == "physical":
		s.player_pose = player.pose_dict()
	else:
		s.player_pose = s.return_pose.duplicate()
	s.flags["_light"] = physical_preset
	s.flags["_rain"] = physical_rain


func restore_from_state() -> void:
	var s := WorldState.state
	# Saves are always physical-world snapshots: a save made mid-dive resumes at the booth (return anchor).
	s.current_domain = "physical"
	_set_world_active(domain, false)
	_set_world_active(street, true)
	if s.flags.has("_light"):
		physical_preset = str(s.flags["_light"])
		physical_rain = bool(s.flags.get("_rain", true))
	rig.apply_preset(physical_preset, physical_rain)
	if not s.player_pose.is_empty():
		player.apply_pose_dict(s.player_pose)
	rig.camera_cut()
	for g in get_tree().get_nodes_in_group("guards"):
		g.call("reset_to_patrol")
	if domain.has_method("sync_from_state"):
		domain.call("sync_from_state")
	WorldState.state_changed.emit()


# ------------------------------------------------------------------------------- domain switch
func _set_world_active(w: Node3D, on: bool) -> void:
	w.visible = on
	w.process_mode = Node.PROCESS_MODE_INHERIT if on else Node.PROCESS_MODE_DISABLED


func enter_domain() -> void:
	var s := WorldState.state
	if transitioning or s.current_domain != "physical":
		return
	transitioning = true
	close_hack()
	player.set_deck_out(false)
	s.return_pose = player.pose_dict()
	SaveService.save_game("checkpoint")
	if ui != null:
		await ui.call("fade_out", 0.6, "Jacking in — Civic Exchange")
	_set_world_active(street, false)
	_set_world_active(domain, true)
	s.current_domain = "civic_exchange"
	s.set_flag("dived", true)
	rig.apply_preset("domain", false)
	domain.call("on_enter", player)
	rig.camera_cut()
	if ui != null:
		await ui.call("fade_in", 0.8)
	transitioning = false
	WorldState.notify.emit("Civic Exchange — public domain. Stability is your budget.", "objective")
	s.state_changed.emit()


func return_to_physical(reason: String = "") -> void:
	var s := WorldState.state
	if transitioning or s.current_domain == "physical":
		return
	transitioning = true
	if ui != null:
		await ui.call("fade_out", 0.5 if reason != "ejected" else 0.25, "Ejected — stability lost" if reason == "ejected" else "Jacking out")
	if reason == "ejected":
		s.domain_eject_reset()
	domain.call("on_exit")
	_set_world_active(domain, false)
	_set_world_active(street, true)
	s.current_domain = "physical"
	rig.apply_preset(physical_preset, physical_rain)
	if not s.return_pose.is_empty():
		player.apply_pose_dict(s.return_pose)
	rig.camera_cut()
	if ui != null:
		await ui.call("fade_in", 0.8)
	transitioning = false
	if reason == "ejected":
		WorldState.notify.emit("Ejected from the Civic Exchange. Lane state reset; stability restored.", "warning")
	s.state_changed.emit()


# --------------------------------------------------------------------------------- caught/reset
func on_player_caught(_guard: Node) -> void:
	if _caught_busy:
		return
	_caught_busy = true
	close_hack()
	player.set_deck_out(false)
	player.input_enabled = false
	if ui != null:
		await ui.call("fade_out", 0.4, "Caught by annex security — escorted out")
	var ok := SaveService.has_slot("checkpoint")
	if ok:
		SaveService.load_game("checkpoint")
	else:
		WorldState.state.network.clear_alarm()
		player.look_from(street.markers["checkpoint"].global_position, street.markers["checkpoint"].global_position - street.markers["checkpoint"].global_transform.basis.z)
	# Being caught is remembered: this run is no longer "unnoticed".
	var s := WorldState.state
	s.mission.set_route_flag("alarm_triggered")
	s.set_flag("caught_count", int(s.get_flag("caught_count") if s.get_flag("caught_count") != null else 0) + 1)
	s.network.clear_alarm()
	for g in get_tree().get_nodes_in_group("guards"):
		g.call("reset_to_patrol")
	if ui != null:
		await ui.call("fade_in", 0.6)
	player.input_enabled = harness == null or bool(harness.get("allow_input"))
	_caught_busy = false
	WorldState.notify.emit("Checkpoint restored. Security will remember you.", "warning")
	s.state_changed.emit()


func restart_game() -> void:
	get_tree().paused = false
	WorldState.new_game()
	get_tree().reload_current_scene()
