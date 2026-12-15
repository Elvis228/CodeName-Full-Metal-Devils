extends Node3D
## Stationary NPC with native-JSON dialogue (liaison, contractor). Turns toward the player while talking.

var id: String = ""
var display_name: String = ""
var visual: CharacterVisual
var area: Interactable
var talking: bool = false
var _base_yaw: float = 0.0


func setup(d: Dictionary, k: KitBuilder) -> void:
	id = str(d.id)
	display_name = str(d.get("name", id))
	add_to_group("npcs")
	visual = CharacterVisual.new()
	add_child(visual)
	visual.setup(d.get("look", {}), k, hash(id))
	var body := StaticBody3D.new()
	body.collision_layer = 4
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.3
	cap.height = 1.75
	cs.shape = cap
	cs.position = Vector3(0, 0.88, 0)
	body.add_child(cs)
	add_child(body)
	area = Interactable.new()
	add_child(area)
	area.setup(id, display_name, Vector3(0.9, 1.9, 0.9), Vector3(0, 0.95, 0))
	area.scan_kind = "person"
	area.dialogue_path = str(d.get("dialogue", ""))
	area.speaker_node = self
	area.prompt_fn = func() -> String: return "Talk to " + display_name
	area.scan_fn = func() -> String: return "%s · %s" % [display_name, str(d.get("role", "civilian"))]
	area.anchor = Vector3(0, 2.05, 0)


func _ready() -> void:
	_base_yaw = rotation.y


func set_talking(v: bool) -> void:
	talking = v
	visual.pose = CharacterVisual.Pose.TALK if v else CharacterVisual.Pose.STAND


func _process(dt: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var d2 := cam.global_position.distance_squared_to(global_position)
	visual.look_target = cam.global_position if d2 < 25.0 else Vector3.INF
	if talking:
		var to := cam.global_position - global_position
		var want := atan2(to.x, to.z)
		rotation.y = lerp_angle(rotation.y, want, clampf(dt * 3.0, 0, 1))
	else:
		rotation.y = lerp_angle(rotation.y, _base_yaw, clampf(dt * 1.5, 0, 1))
