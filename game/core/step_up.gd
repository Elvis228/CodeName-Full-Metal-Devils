class_name StepUp
extends RefCounted
## Shared step-up for CharacterBody3D actors (player, guard): climb curbs and sills up to step_max.
## Blocked by a wall-like contact at foot level, clear at step height, and a walkable top below →
## lift the body onto it. Returns the height climbed (0 if none).


static func apply(body: CharacterBody3D, motion: Vector3, step_max: float, probe: float) -> float:
	if not body.is_on_floor() or motion.length() < 0.0005 or body.velocity.y > 0.1:
		return 0.0
	var hit := KinematicCollision3D.new()
	if not body.test_move(body.global_transform, motion, hit) or hit.get_normal().y > 0.7:
		return 0.0
	var t := body.global_transform
	var up := Vector3(0, step_max, 0)
	if body.test_move(t, up):
		return 0.0
	t.origin += up
	var fwd := motion.normalized() * maxf(motion.length(), probe)
	if body.test_move(t, fwd):
		return 0.0
	t.origin += fwd
	var down := KinematicCollision3D.new()
	if not body.test_move(t, -up, down) or down.get_normal().y < 0.7:
		return 0.0
	var h := down.get_position().y - body.global_position.y
	if h > 0.02 and h <= step_max:
		body.global_position.y += h + 0.005
		return h
	return 0.0
