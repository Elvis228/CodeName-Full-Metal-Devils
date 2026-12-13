class_name AudioDirector
extends Node
## Sound for the whole prototype, driven by world state and signals (no per-object polling):
##  - ambience beds crossfaded by place: street rain ↔ muffled interior rain, spatial cafe room tone and
##    annex ventilation, Deep Sea drone; distant rail pass-bys at random intervals in the physical world;
##  - footsteps from Player.footstep (surface-aware), device sounds from Interactable.performed,
##    UI tones from WorldState.notify, alarm tone while security is on ALERT, jack-in/out stingers.
## Buses: Ambience, SFX, UI (→ Master). All sounds are synthesised offline by assets/source/audio/gen_audio.py.

const DIR := "res://assets/runtime/audio/"
const FADE_PER_S := 0.9

var root: Node
var beds: Dictionary = {}       # name -> player (2D or 3D)
var bed_level: Dictionary = {}  # name -> current linear level
var bed_gain: Dictionary = {}   # name -> max linear level
var steps: Dictionary = {}      # surface -> Array[AudioStream]
var step_player: AudioStreamPlayer
var ui_player: AudioStreamPlayer
var alarm_player: AudioStreamPlayer
var rail_player: AudioStreamPlayer3D
var _rng := RandomNumberGenerator.new()
var _rail_in: float = 25.0
var _last_domain: String = "physical"
var _last_ui_ms: int = 0
var _streams: Dictionary = {}


func setup(game_root: Node) -> void:
	root = game_root
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rng.seed = 7
	_bed2d("rain_street", "amb_rain_street", 1.0)
	_bed2d("rain_interior", "amb_rain_interior", 0.8)
	_bed2d("domain", "amb_domain", 1.0)
	_bed3d("cafe", "amb_cafe", Vector3(22.0, 1.6, -10.6), 7.0, 32.0, 1.0)
	_bed3d("annex", "amb_annex", Vector3(76.0, 2.4, 0.0), 5.0, 22.0, 0.9)
	for surf: String in ["concrete", "wet", "metal", "tile"]:
		var arr: Array[AudioStream] = []
		for i in 4:
			arr.append(_load("step_%s_%d" % [surf, i]))
		steps[surf] = arr
	step_player = _player2d("SFX", -6.0)
	step_player.max_polyphony = 3
	ui_player = _player2d("UI", -4.0)
	ui_player.max_polyphony = 4
	alarm_player = _player2d("SFX", -14.0)
	alarm_player.stream = _loop(_load("sfx_alarm"))
	rail_player = AudioStreamPlayer3D.new()
	rail_player.bus = &"Ambience"
	rail_player.stream = _load("sfx_rail_distant")
	rail_player.unit_size = 60.0
	rail_player.max_distance = 260.0
	rail_player.volume_db = -6.0
	add_child(rail_player)
	var p: Player = root.get("player")
	if p != null:
		p.footstep.connect(_on_footstep)
	WorldState.notify.connect(_on_notify)
	WorldState.state_changed.connect(_on_state_changed)
	get_tree().node_added.connect(_on_node_added)
	for n in get_tree().get_nodes_in_group("interactables"):
		_hook(n)


# ------------------------------------------------------------------------------------- helpers
func _load(name_: String) -> AudioStream:
	if not _streams.has(name_):
		_streams[name_] = load(DIR + name_ + ".wav")
	return _streams[name_]


func _loop(s: AudioStream) -> AudioStream:
	var w := s as AudioStreamWAV
	if w != null and w.loop_mode == AudioStreamWAV.LOOP_DISABLED:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = int(w.get_length() * w.mix_rate)
	return s


func _player2d(bus: String, db: float) -> AudioStreamPlayer:
	var a := AudioStreamPlayer.new()
	a.bus = StringName(bus)
	a.volume_db = db
	add_child(a)
	return a


func _bed2d(key: String, file: String, gain: float) -> void:
	var a := _player2d("Ambience", -80.0)
	a.stream = _loop(_load(file))
	a.play(_rng.randf() * 4.0)
	beds[key] = a
	bed_level[key] = 0.0
	bed_gain[key] = gain


func _bed3d(key: String, file: String, pos: Vector3, unit: float, max_d: float, gain: float) -> void:
	var a := AudioStreamPlayer3D.new()
	a.bus = &"Ambience"
	a.stream = _loop(_load(file))
	a.position = pos
	a.unit_size = unit
	a.max_distance = max_d
	a.attenuation_filter_cutoff_hz = 3500.0
	a.volume_db = -80.0
	add_child(a)
	a.play(_rng.randf() * 4.0)
	beds[key] = a
	bed_level[key] = 0.0
	bed_gain[key] = gain


func _set_bed_db(key: String, lin: float) -> void:
	var a: Node = beds[key]
	a.set("volume_db", linear_to_db(maxf(lin * float(bed_gain[key]), 0.0001)))


func play_ui(name_: String) -> void:
	var now := Time.get_ticks_msec()
	if now - _last_ui_ms < 90:
		return
	_last_ui_ms = now
	ui_player.stream = _load(name_)
	ui_player.play()


func play_at(name_: String, pos: Vector3, db: float = 0.0) -> void:
	var a := AudioStreamPlayer3D.new()
	a.bus = &"SFX"
	a.stream = _load(name_)
	a.volume_db = db
	a.unit_size = 4.0
	a.max_distance = 40.0
	add_child(a)
	a.global_position = pos
	a.finished.connect(a.queue_free)
	a.play()


# ------------------------------------------------------------------------------------- signals
func _on_footstep(surface: String, loud: bool) -> void:
	var arr: Array = steps.get(surface, steps["concrete"])
	step_player.stream = arr[_rng.randi() % arr.size()]
	step_player.pitch_scale = _rng.randf_range(0.92, 1.08)
	step_player.volume_db = -3.0 if loud else -8.0
	var p: Player = root.get("player")
	if p != null and p.crouching:
		step_player.volume_db = -15.0
	step_player.play()


func _on_notify(text: String, kind: String) -> void:
	match kind:
		"objective":
			play_ui("ui_objective")
		"warning":
			play_ui("ui_warning")
		"aug":
			if text.begins_with("Optic scan —"):
				var p: Player = root.get("player")
				play_at("sfx_scan", p.global_position + Vector3(0, 1.4, 0) if p else Vector3.ZERO, -4.0)
			else:
				play_ui("ui_notify")
		_:
			play_ui("ui_notify")


func _on_node_added(n: Node) -> void:
	if n is Interactable:
		_hook.call_deferred(n)


func _hook(n: Node) -> void:
	var ia := n as Interactable
	if ia == null or not is_instance_valid(ia) or ia.performed.is_connected(_on_performed):
		return
	ia.performed.connect(_on_performed.bind(ia))


func _on_performed(action_id: String, result: Dictionary, ia: Interactable) -> void:
	var ok := bool(result.get("ok", false))
	var pos := ia.global_position
	var etype := str(ia.get_parent().get_meta("entity_type", "")) if ia.get_parent() != null else ""
	var eid := ia.entity_id
	if eid.begins_with("domain.lever"):
		play_at("sfx_lever", pos, -2.0)
	elif eid == "domain.commit":
		play_ui("ui_confirm" if ok else "ui_deny")
	elif etype == "door":
		play_at("sfx_door_open" if ok else "sfx_door_locked", pos, -2.0)
	elif etype == "breaker":
		play_at("sfx_breaker", pos)
	elif etype == "relay" and action_id == "restore":
		play_at("sfx_relay_restored" if ok else "sfx_door_locked", pos)
	elif etype == "terminal" or etype == "dive_booth" or etype == "relay":
		play_ui("ui_confirm" if ok else "ui_deny")
	else:
		play_ui("ui_tick")


func _on_state_changed() -> void:
	var s := WorldState.state
	if s.current_domain != _last_domain:
		play_ui("sfx_jack_in" if s.current_domain != "physical" else "sfx_jack_out")
		_last_domain = s.current_domain
	var alert := s.network.alarm_level >= NetworkGraph.ALARM_ALERT
	if alert and not alarm_player.playing:
		alarm_player.play()
	elif not alert and alarm_player.playing:
		alarm_player.stop()


# ------------------------------------------------------------------------------------- mixing
func _process(dt: float) -> void:
	if root == null:
		return
	var s := WorldState.state
	var in_domain := s.current_domain != "physical"
	var p: Player = root.get("player")
	var indoors := false
	if p != null:
		indoors = bool(p.zones.get("cafe_interior", false)) or bool(p.zones.get("annex_interior", false))
	var rig: LightingRig = root.get("rig")
	var rain := 0.0
	if rig != null and not in_domain:
		rain = clampf(float(rig.get("_rain")), 0.0, 1.0)
	var targets := {
		"rain_street": 0.0 if in_domain or indoors else rain,
		"rain_interior": rain * 0.9 if indoors and not in_domain else 0.0,
		"domain": 1.0 if in_domain else 0.0,
		"cafe": 0.0 if in_domain else 1.0,
		"annex": 0.0 if in_domain else 1.0,
	}
	for k: String in targets:
		var cur: float = bed_level[k]
		var tgt: float = targets[k]
		if absf(cur - tgt) > 0.0005:
			bed_level[k] = move_toward(cur, tgt, dt * FADE_PER_S)
			_set_bed_db(k, bed_level[k])
	if not in_domain and not get_tree().paused:
		_rail_in -= dt
		if _rail_in <= 0.0:
			_rail_in = _rng.randf_range(40.0, 85.0)
			rail_player.global_position = Vector3(-35.0, 8.0, -30.0) if _rng.randf() < 0.5 else Vector3(115.0, 8.0, 30.0)
			rail_player.play()
