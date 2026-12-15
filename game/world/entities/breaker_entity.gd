extends Node3D
## Walkway utility box: the labelled maglock isolator (legitimate maintenance override — stealth route).

var id: String = ""
var node_id: String = ""
var lever: Node3D
var led: MeshInstance3D
var area: Interactable
var _tween: Tween


func setup(d: Dictionary, k: KitBuilder) -> void:
	id = str(d.id)
	node_id = str(d.get("node", id))
	k.place("utility_box", Vector3.ZERO, 0, {"M_housing": "housing_grey"}, self)
	k.sign("isolator", Vector2(0.5, 0.25), Vector3(0, 0.61, 0.172), 0, 0.0, self)
	EntityFactory.solid(self, Vector3(0.6, 0.8, 0.16), Vector3(0, 0.4, 0.08), false)
	var pivot := Node3D.new()
	pivot.position = Vector3(0.08, 0.38, 0.17)
	add_child(pivot)
	k.place("breaker_lever", Vector3.ZERO, 0, {"M_handle": "plastic_red"}, pivot)
	lever = pivot
	led = EntityFactory.led(self, Vector3(-0.2, 0.34, 0.18), Vector3(0.022, 0.022, 0.008))
	area = Interactable.new()
	add_child(area)
	area.setup(id, "Maglock isolator", Vector3(0.7, 0.9, 0.6), Vector3(0, 0.4, 0.3))
	area.net_node = node_id
	area.prompt_fn = func() -> String:
		return "Isolate annex maglock circuit" if WorldState.state.network.breaker_closed(node_id) else "Restore annex maglock circuit"
	area.actions_fn = func() -> Array: return [{"id": "toggle", "label": area.get_prompt(), "enabled": true}]
	area.perform_fn = _perform
	area.scan_fn = func() -> String:
		return "Maglock isolator · circuit %s" % ("LIVE" if WorldState.state.network.breaker_closed(node_id) else "ISOLATED")
	WorldState.state_changed.connect(_refresh)
	_refresh()


func _perform(_a: String, _actor: Node) -> Dictionary:
	var s := WorldState.state
	var closed := s.network.breaker_closed(node_id)
	s.set_breaker(node_id, not closed)
	s.add_note("note.maintenance_override")
	return {"ok": true, "message": "Maglock circuit isolated — annex maglocks released (fail-safe)." if closed else "Maglock circuit restored."}


func _refresh() -> void:
	var closed := WorldState.state.network.breaker_closed(node_id)
	led.material_override = MaterialLibrary.get_mat("led_green" if closed else "led_amber")
	var target := 0.0 if closed else deg_to_rad(120.0)
	if _tween != null:
		_tween.kill()
	if is_inside_tree():
		_tween = create_tween()
		_tween.tween_property(lever, "rotation:x", target, 0.35)
	else:
		lever.rotation.x = target
