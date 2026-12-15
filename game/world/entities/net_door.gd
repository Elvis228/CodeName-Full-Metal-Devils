extends Node3D
## Door bound to a network maglock. Locked doors block; fail-safe maglocks release when unpowered.

var id: String = ""
var lock_id: String = ""
var via: String = ""
var open_deg: float = 95.0
var pivot: Node3D
var is_open: bool = false
var area: Interactable
var led: MeshInstance3D
var _tween: Tween


func setup(d: Dictionary, k: KitBuilder) -> void:
	id = str(d.id)
	lock_id = str(d.get("lock", ""))
	via = str(d.get("via", ""))
	open_deg = float(d.get("open_deg", 95.0))
	pivot = Node3D.new()
	pivot.name = "Hinge"
	add_child(pivot)
	k.place("door_leaf_steel", Vector3.ZERO, 0, {"M_door": "metal_teal"}, pivot)
	var body := AnimatableBody3D.new()
	# The hinge (parent) is what rotates. With sync_to_physics the body only tracks its *local* transform,
	# so the collider would stay shut while the leaf swings; plain transform propagation follows the parent.
	body.sync_to_physics = false
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(1.18, 2.18, 0.07)
	cs.shape = bs
	cs.position = Vector3(0.59, 1.09, -0.025)
	body.add_child(cs)
	pivot.add_child(body)
	led = EntityFactory.led(self, Vector3(1.33, 1.25, 0.1), Vector3(0.04, 0.08, 0.02))
	area = Interactable.new()
	add_child(area)
	area.setup(id, "Service door", Vector3(1.3, 2.2, 0.7), Vector3(0.6, 1.1, 0.0))
	area.net_node = lock_id
	area.prompt_fn = _prompt
	area.actions_fn = _actions
	area.perform_fn = _perform
	area.scan_fn = func() -> String:
		if lock_id == "":
			return "Door"
		var n := WorldState.state.network
		var st := "ENGAGED"
		if not n.is_powered(lock_id):
			st = "RELEASED (no power)"
		elif n.is_authorized(lock_id):
			st = "RELEASED (authorised)"
		elif n.is_overridden(lock_id):
			st = "RELEASED (spoofed session)"
		return "%s · maglock %s" % [n.label(lock_id), st]
	WorldState.state_changed.connect(_refresh)
	_refresh()


func locked() -> bool:
	return lock_id != "" and WorldState.state.network.is_locked(lock_id)


func _prompt() -> String:
	if locked():
		return "Door — maglock engaged"
	return "Close door" if is_open else "Open door"


func _actions() -> Array:
	return [{"id": "toggle", "label": _prompt(), "enabled": true}]


func _perform(_a: String, _actor: Node) -> Dictionary:
	if locked():
		return {"ok": false, "message": "Maglock engaged. Present credentials at the WaveOS panel."}
	set_open(not is_open)
	if is_open and via != "":
		WorldState.state.set_flag("last_door", via)
	return {"ok": true, "message": ""}


func set_open(v: bool, instant: bool = false) -> void:
	is_open = v
	var target := deg_to_rad(open_deg if v else 0.0)
	if _tween != null:
		_tween.kill()
	if instant or not is_inside_tree():
		pivot.rotation.y = target
		return
	_tween = create_tween()
	_tween.set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	_tween.tween_property(pivot, "rotation:y", target, 0.6).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


func _refresh() -> void:
	if lock_id == "":
		return
	var n := WorldState.state.network
	var m := "led_red"
	if not n.is_powered(lock_id):
		m = "led_amber"
	elif n.is_authorized(lock_id) or n.is_overridden(lock_id):
		m = "led_green"
	led.material_override = MaterialLibrary.get_mat(m)
	if locked() and is_open:
		set_open(false)
