class_name EntityFactory
extends RefCounted
## Creates interactive entities from level data. New entity *instances* need only data; new entity *types*
## register here. Every entity binds to network/mission state through GameState — never through scenes.

const TYPES := {
	"door": preload("res://world/entities/net_door.gd"),
	"terminal": preload("res://world/entities/wave_terminal.gd"),
	"relay": preload("res://world/entities/relay_entity.gd"),
	"breaker": preload("res://world/entities/breaker_entity.gd"),
	"dive_booth": preload("res://world/entities/dive_booth_entity.gd"),
	"board": preload("res://world/entities/board_entity.gd"),
	"evidence": preload("res://world/entities/evidence_entity.gd"),
	"npc": preload("res://npc/talker_npc.gd"),
	"guard": preload("res://npc/guard.gd"),
	"civilian": preload("res://npc/civilian.gd"),
	"floodlight": preload("res://world/entities/floodlight_entity.gd"),
}


static func v3(a: Variant, d: Vector3 = Vector3.ZERO) -> Vector3:
	if a is Array and (a as Array).size() == 3:
		return Vector3(a[0], a[1], a[2])
	return d


static func spawn(d: Dictionary, k: KitBuilder) -> Node3D:
	var t := str(d.get("type", ""))
	if not TYPES.has(t):
		push_error("EntityFactory: unknown type '%s' for %s" % [t, d.get("id", "?")])
		return null
	var n: Node3D = TYPES[t].new()
	n.name = str(d.get("id", t)).replace(".", "_")
	n.position = v3(d.get("pos"))
	n.rotation_degrees.y = float(d.get("rot", 0.0))
	n.set_meta("entity_id", str(d.get("id", "")))
	n.set_meta("entity_type", t)
	n.call("setup", d, k)
	return n


## Static collider owned by an entity (also feeds the navmesh).
static func solid(parent: Node3D, size: Vector3, center: Vector3, nav: bool = true) -> StaticBody3D:
	var b := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	cs.position = center
	b.add_child(cs)
	if nav:
		b.add_to_group("nav_source")
	parent.add_child(b)
	return b


static func led(parent: Node3D, pos: Vector3, size: Vector3 = Vector3(0.02, 0.02, 0.008)) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi
