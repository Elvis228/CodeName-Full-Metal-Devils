extends Node3D
## Community relay VELA-07 cabinet. Its lane LEDs show the shared lane table (the same data the Deep Sea
## levers edit). Physical route: inspect, then restore the lane table to charter by hand.

var id: String = ""
var node_id: String = ""
var area: Interactable
var lane_leds: Array = []       # 3 rows x 6 LEDs
var beacon: OmniLight3D
var beacon_mesh: MeshInstance3D
var _blink: float = 0.0


func setup(d: Dictionary, k: KitBuilder) -> void:
	id = str(d.id)
	node_id = str(d.get("node", id))
	k.place("relay_cabinet", Vector3.ZERO, 0, {"M_housing": "housing_grey", "M_door": "metal_dark", "M_led_red": "led_off", "M_led_amber": "led_off", "M_led_green": "led_off"}, self)
	EntityFactory.solid(self, Vector3(0.95, 2.1, 0.85), Vector3(0, 1.05, 0.0))
	for row in 3:
		var leds: Array = []
		for i in 6:
			leds.append(EntityFactory.led(self, Vector3(-0.32 + i * 0.045, 1.05 + row * 0.22 + 0.08, 0.437), Vector3(0.026, 0.05, 0.008)))
		lane_leds.append(leds)
	beacon_mesh = EntityFactory.led(self, Vector3(0.32, 2.24, 0.25), Vector3(0.1, 0.06, 0.1))
	beacon = OmniLight3D.new()
	beacon.position = Vector3(0.0, 1.5, 0.8)
	beacon.omni_range = 3.0
	beacon.light_energy = 0.6
	add_child(beacon)
	var label := Label3D.new()
	label.text = "VELA-07"
	label.font_size = 28
	label.pixel_size = 0.0018
	label.position = Vector3(0, 1.865, 0.44)
	label.modulate = Color(0.1, 0.1, 0.1)
	label.outline_size = 0
	add_child(label)
	area = Interactable.new()
	add_child(area)
	area.setup(id, "Relay VELA-07", Vector3(1.0, 2.1, 1.2), Vector3(0, 1.05, 0.5))
	area.net_node = node_id
	area.uses_panel = true
	area.prompt_fn = func() -> String: return "Open relay VELA-07 cabinet"
	area.actions_fn = _actions
	area.info_fn = _info
	area.perform_fn = _perform
	area.scan_fn = func() -> String:
		var s := WorldState.state
		if s.network.is_restored(node_id):
			return "Relay VELA-07 · ONLINE"
		return "Relay VELA-07 · FAULT · lane B → %s" % s.puzzle.lane_name(1)
	area.anchor = Vector3(0, 2.5, 0.5)
	WorldState.state_changed.connect(_refresh)
	_refresh()


func _info() -> Array:
	var s := WorldState.state
	var p := s.puzzle
	var lines: Array = ["COMMUNITY RELAY VELA-07 · Vela Street", "POWER   %s" % ("ON" if s.network.is_powered(node_id) else "OFF")]
	for i in 3:
		var ok := p.lanes[i] == DomainPuzzle.TARGET[i]
		lines.append("LANE %s  %-8s %s" % [["A", "B", "C"][i], p.lane_name(i), "" if ok else "← out of charter"])
	lines.append("CHARTER  A PUBLIC · B PUBLIC · C SERVICE")
	lines.append("STATE   %s" % s.network.relay_state(node_id).to_upper())
	return lines


func _actions() -> Array:
	var s := WorldState.state
	var restored := s.network.is_restored(node_id)
	return [
		{"id": "inspect", "label": "Inspect routing cards", "enabled": true},
		{"id": "restore", "label": "Reseat cards and restore lane table to charter", "enabled": not restored and bool(s.get_flag("relay_diagnosed")),
			"reason": "Already restored" if restored else "Inspect the cards first"},
	]


func _perform(a: String, _actor: Node) -> Dictionary:
	var s := WorldState.state
	if a == "inspect":
		var i := s.inspect_relay()
		return {"ok": true, "message": str(i.summary) if str(i.fault) != "" else "All lanes match the charter."}
	if a == "restore":
		var r := s.restore_relay("physical")
		return {"ok": r.ok, "message": "Lane table restored by hand. Public traffic flowing." if r.ok else "Restore refused (%s)." % r.reason}
	return {"ok": false, "message": ""}


func _refresh() -> void:
	var s := WorldState.state
	var p := s.puzzle
	for row in 3:
		var ok: bool = p.lanes[row] == DomainPuzzle.TARGET[row]
		for led: MeshInstance3D in lane_leds[row]:
			led.material_override = MaterialLibrary.get_mat("led_green" if ok else "led_red")
	var online := s.network.is_restored(node_id)
	beacon.light_color = Color(0.3, 1.0, 0.45) if online else Color(1.0, 0.45, 0.1)
	beacon_mesh.material_override = MaterialLibrary.get_mat("led_green" if online else "led_amber")


func _process(dt: float) -> void:
	_blink += dt
	if WorldState.state.network.is_restored(node_id):
		return
	var on := fmod(_blink, 1.0) < 0.6
	# Faulted rows pulse between lit and dim red; they never disappear, so the cabinet keeps its read.
	var red := MaterialLibrary.get_mat("led_red" if on else "led_red_dim")
	for row in 3:
		if WorldState.state.puzzle.lanes[row] != DomainPuzzle.TARGET[row]:
			for led: MeshInstance3D in lane_leds[row]:
				led.material_override = red
	beacon.light_energy = 0.6 if on else 0.15
