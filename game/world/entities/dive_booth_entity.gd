extends Node3D
## Bluenight public dive booth: cyberdeck access to the Civic Exchange (digital route entry).

var id: String = ""
var node_id: String = ""
var area: Interactable


func setup(d: Dictionary, k: KitBuilder) -> void:
	id = str(d.id)
	node_id = str(d.get("node", id))
	k.place("dive_booth", Vector3.ZERO, 0, {"M_panel": "wood_dark", "M_housing": "housing_grey"}, self)
	EntityFactory.solid(self, Vector3(1.46, 2.05, 1.21), Vector3(0, 1.02, -0.6))
	area = Interactable.new()
	add_child(area)
	area.setup(id, "Public dive booth", Vector3(1.3, 1.6, 1.0), Vector3(0, 0.9, -0.3))
	area.uses_panel = true
	area.prompt_fn = func() -> String: return "Use public dive booth"
	area.info_fn = _info
	area.actions_fn = func() -> Array:
		return [{"id": "dive", "label": "Jack in — dive to the Civic Exchange", "enabled": WorldState.state.current_domain == "physical"}]
	area.perform_fn = _perform
	area.scan_fn = func() -> String:
		return "Dive booth · Civic Exchange %s" % WorldState.state.network.domain_state(GameState.DOMAIN_ID).to_upper()


func _info() -> Array:
	var s := WorldState.state
	return ["PUBLIC DIVE BOOTH · Bluenight Cafe",
		"DOMAIN    Civic Exchange — %s" % s.network.domain_state(GameState.DOMAIN_ID).to_upper(),
		"CONSTRUCT CANDIDATE-0412 (provisional licence)",
		"SESSION   15 min public · HEAM monitored",
		"STABILITY %d%%" % int(s.augments.stability)]


func _perform(a: String, _actor: Node) -> Dictionary:
	if a != "dive":
		return {"ok": false, "message": ""}
	SceneRouter.enter_domain()
	return {"ok": true, "message": ""}
