class_name CharacterVisual
extends Node3D
## Segmented-proxy character (see ADR-002: character fidelity is BLOCKED on a licensed base mesh).
## Rigid parts with joint pivots, animated procedurally: idle breathing, walk cycle, sit, talk gestures,
## head look-at. Faces +Z.

enum Pose { STAND, WALK, SIT, TALK }

var pose: int = Pose.STAND
var speed: float = 0.0           # m/s, drives the walk cycle
var look_target: Vector3 = Vector3.INF
var bones: Dictionary = {}
var root_model: Node3D
var _t: float = 0.0
var _phase: float = 0.0
var _seed: float = 0.0
var _head_yaw: float = 0.0
var torch: SpotLight3D = null

const BONES := ["Hips", "Torso", "Neck", "Head", "UpperArm_L", "UpperArm_R", "LowerArm_L", "LowerArm_R",
	"Thigh_L", "Thigh_R", "Shin_L", "Shin_R"]


func setup(look: Dictionary, k: KitBuilder, seed_: int = 0) -> void:
	_seed = float(seed_ % 97) * 0.37
	var ov := {
		"M_skin": str(look.get("skin", "skin_1")),
		"M_top": str(look.get("top", "cloth_navy")),
		"M_bottom": str(look.get("bottom", "cloth_grey")),
		"M_hair": str(look.get("hair", "hair_black")),
		"M_shoes": "shoes",
	}
	root_model = k.place("mannequin", Vector3.ZERO, 0, ov, self)
	var h := float(look.get("height", 1.0))
	root_model.scale = Vector3.ONE * h
	for b: String in BONES:
		var n := root_model.find_child(b, true, false)
		if n != null:
			bones[b] = n
			n.set_meta("rest", (n as Node3D).transform)
	for acc: String in look.get("accessories", []):
		_accessory(acc, k)
	for mi in root_model.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).visibility_range_end = 60.0


func _box(parent: Node3D, size: Vector3, pos: Vector3, mat: String, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.position = pos
	mi.rotation_degrees = rot
	mi.material_override = MaterialLibrary.get_mat(mat)
	parent.add_child(mi)
	return mi


func _cyl(parent: Node3D, r: float, h: float, pos: Vector3, mat: String, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = r
	cm.bottom_radius = r
	cm.height = h
	cm.radial_segments = 16
	mi.mesh = cm
	mi.position = pos
	mi.rotation_degrees = rot
	mi.material_override = MaterialLibrary.get_mat(mat)
	parent.add_child(mi)
	return mi


func _sphere(parent: Node3D, r: float, pos: Vector3, scl: Vector3, mat: String) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = r
	sm.height = r * 2
	sm.radial_segments = 16
	sm.rings = 10
	mi.mesh = sm
	mi.position = pos
	mi.scale = scl
	mi.material_override = MaterialLibrary.get_mat(mat)
	parent.add_child(mi)
	return mi


func _accessory(acc: String, _k: KitBuilder) -> void:
	var head: Node3D = bones.get("Head")
	var torso: Node3D = bones.get("Torso")
	var hips: Node3D = bones.get("Hips")
	match acc:
		"cap":
			_cyl(head, 0.104, 0.07, Vector3(0, 0.185, 0.0), "cloth_black")
			_box(head, Vector3(0.17, 0.012, 0.1), Vector3(0, 0.155, 0.12), "cloth_black", Vector3(-8, 0, 0))
		"headwrap":
			_sphere(head, 0.1, Vector3(0, 0.19, -0.015), Vector3(1.08, 0.85, 1.12), "cloth_teal")
			_box(head, Vector3(0.21, 0.04, 0.2), Vector3(0, 0.13, -0.01), "cloth_teal")
		"earrings":
			for s in [-1.0, 1.0]:
				_sphere(head, 0.012, Vector3(s * 0.095, 0.07, -0.005), Vector3.ONE, "bronze")
		"apron":
			_box(hips, Vector3(0.36, 0.62, 0.015), Vector3(0, 0.05, 0.13), "cloth_apron")
		"hivis":
			_box(torso, Vector3(0.45, 0.44, 0.25), Vector3(0, 0.3, 0.0), "hivis")
			_box(torso, Vector3(0.452, 0.04, 0.252), Vector3(0, 0.22, 0.0), "chrome")
		"tablet":
			var la: Node3D = bones.get("LowerArm_L")
			if la != null:
				_box(la, Vector3(0.2, 0.012, 0.27), Vector3(0.0, -0.3, 0.1), "plastic_black", Vector3(-20, 0, 0))
				_box(la, Vector3(0.18, 0.002, 0.23), Vector3(0.0, -0.293, 0.1), "screen_glow", Vector3(-20, 0, 0))
		"torch":
			var ra: Node3D = bones.get("LowerArm_R")
			if ra != null:
				_cyl(ra, 0.022, 0.2, Vector3(0, -0.33, 0.07), "plastic_black", Vector3(90, 0, 0))
				torch = SpotLight3D.new()
				torch.position = Vector3(0, -0.33, 0.18)
				torch.light_color = Color(0.85, 0.92, 1.0)
				torch.light_energy = 3.0
				torch.spot_range = 14.0
				torch.spot_angle = 22.0
				torch.spot_attenuation = 1.2
				torch.light_volumetric_fog_energy = 0.6
				torch.shadow_enabled = false
				ra.add_child(torch)
				torch.rotation_degrees = Vector3(-5, 180, 0)


func set_rot(b: String, r: Vector3) -> void:
	var n: Node3D = bones.get(b)
	if n == null:
		return
	var rest: Transform3D = n.get_meta("rest")
	n.transform = Transform3D(Basis.from_euler(r) * rest.basis, rest.origin)


func _process(dt: float) -> void:
	if not is_visible_in_tree():
		return
	var cam := get_viewport().get_camera_3d()
	if cam != null and cam.global_position.distance_squared_to(global_position) > 3600.0:
		return
	_t += dt
	var t := _t + _seed
	var hips: Node3D = bones.get("Hips")
	if hips == null:
		return
	var rest_h: Transform3D = hips.get_meta("rest")
	match pose:
		Pose.WALK:
			_phase += dt * clampf(speed, 0.3, 6.0) * 4.2
			var s := sin(_phase)
			var c := cos(_phase)
			var amp := clampf(speed / 1.4, 0.4, 1.3)
			hips.position = rest_h.origin + Vector3(0, absf(c) * 0.035 * amp - 0.015, 0)
			set_rot("Hips", Vector3(0, s * 0.06, 0))
			set_rot("Torso", Vector3(0.05, -s * 0.1, 0))
			set_rot("Thigh_L", Vector3(-s * 0.42 * amp, 0, 0))
			set_rot("Thigh_R", Vector3(s * 0.42 * amp, 0, 0))
			set_rot("Shin_L", Vector3(maxf(0.0, c) * 0.7 * amp, 0, 0))
			set_rot("Shin_R", Vector3(maxf(0.0, -c) * 0.7 * amp, 0, 0))
			set_rot("UpperArm_L", Vector3(s * 0.35 * amp, 0, 0.06))
			set_rot("UpperArm_R", Vector3(-s * 0.35 * amp, 0, -0.06))
			set_rot("LowerArm_L", Vector3(-0.25, 0, 0))
			set_rot("LowerArm_R", Vector3(-0.25 if torch == null else -1.35, 0, 0))
		Pose.SIT:
			hips.position = rest_h.origin + Vector3(0, -0.40, -0.06)
			set_rot("Hips", Vector3.ZERO)
			set_rot("Torso", Vector3(0.08 + sin(t * 1.3) * 0.01, 0, 0))
			set_rot("Thigh_L", Vector3(-1.5, 0, -0.05))
			set_rot("Thigh_R", Vector3(-1.5, 0, 0.05))
			set_rot("Shin_L", Vector3(1.45, 0, 0))
			set_rot("Shin_R", Vector3(1.45, 0, 0))
			set_rot("UpperArm_L", Vector3(-0.55, 0, 0.12))
			set_rot("UpperArm_R", Vector3(-0.5 + sin(t * 0.7) * 0.05, 0, -0.12))
			set_rot("LowerArm_L", Vector3(-0.9, 0, 0))
			set_rot("LowerArm_R", Vector3(-1.0 + sin(t * 0.9) * 0.15, 0, 0))
		_:
			var talk := pose == Pose.TALK
			hips.position = rest_h.origin
			set_rot("Hips", Vector3(0, sin(t * 0.31) * 0.03, 0))
			set_rot("Torso", Vector3(sin(t * 1.7) * 0.012, sin(t * 0.43) * 0.03, 0))
			set_rot("Thigh_L", Vector3(0, 0, 0.03))
			set_rot("Thigh_R", Vector3(0, 0, -0.03))
			set_rot("Shin_L", Vector3.ZERO)
			set_rot("Shin_R", Vector3.ZERO)
			if talk:
				set_rot("UpperArm_R", Vector3(-0.35 + sin(t * 2.3) * 0.18, 0, -0.1))
				set_rot("LowerArm_R", Vector3(-0.9 + sin(t * 3.1) * 0.25, 0, 0))
				set_rot("UpperArm_L", Vector3(-0.15 + sin(t * 1.9 + 1.0) * 0.08, 0, 0.08))
				set_rot("LowerArm_L", Vector3(-0.5, 0, 0))
			else:
				set_rot("UpperArm_L", Vector3(sin(t * 0.8) * 0.02, 0, 0.07))
				set_rot("UpperArm_R", Vector3(sin(t * 0.8 + 1.0) * 0.02, 0, -0.07))
				set_rot("LowerArm_L", Vector3(-0.18, 0, 0))
				set_rot("LowerArm_R", Vector3(-0.18 if torch == null else -1.35, 0, 0))
	# Head: look toward a target if set, else idle drift.
	var yaw := sin(t * 0.37) * 0.15
	var pitch := sin(t * 0.23) * 0.04
	if look_target != Vector3.INF:
		var local := global_transform.affine_inverse() * look_target
		var want := atan2(local.x, local.z)
		if absf(want) < 1.3:
			yaw = want
			pitch = -atan2(local.y - 1.6, Vector2(local.x, local.z).length()) * 0.6
	_head_yaw = lerpf(_head_yaw, yaw, clampf(dt * 4.0, 0.0, 1.0))
	set_rot("Neck", Vector3(0, _head_yaw * 0.4, 0))
	set_rot("Head", Vector3(clampf(pitch, -0.4, 0.4) + (sin(t * 4.0) * 0.04 if pose == Pose.TALK else 0.0), _head_yaw * 0.6, 0))
