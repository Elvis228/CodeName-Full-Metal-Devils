class_name MobilityModel
extends RefCounted
## Mobility skill tree: which traversal abilities the player owns and the points to buy more. Pure data + rules;
## the tree itself is data (data/mobility_tree.json). Points come from contract stages, each awarded once.

signal changed

const TREE_PATH := "res://data/mobility_tree.json"

var defs: Dictionary = {}          # skill id -> definition
var order: Array[String] = []      # display order
var branches: Array = []
var innate: Array[String] = []
var innate_defs: Array = []
var stage_points: Dictionary = {}
var legacy_refund: Dictionary = {}  # skill id -> points paid back if an old save learned a skill now innate
var start_points: int = 0
var unlocked: Array[String] = []
var points: int = 0
var awarded: Array[String] = []    # award keys already paid out (save-safe, never twice)
var grant_all: bool = false        # dev flag --mobility=all; never saved


func _init(data: Dictionary = {}) -> void:
	var d := data if not data.is_empty() else GameState.load_json(TREE_PATH)
	for s: Dictionary in d.get("skills", []):
		defs[str(s.id)] = s
		order.append(str(s.id))
	for i: Dictionary in d.get("innate", []):
		innate.append(str(i.id))
		innate_defs.append(i)
	branches = d.get("branches", [])
	stage_points = d.get("stage_points", {})
	legacy_refund = d.get("legacy_refund", {})
	start_points = int(d.get("start_points", 0))
	points = start_points


func validate() -> Array[String]:
	var errors: Array[String] = []
	for id: String in defs:
		for r: String in defs[id].get("requires", []):
			if not defs.has(r):
				errors.append("mobility %s requires unknown skill %s" % [id, r])
		if int(defs[id].get("cost", 0)) < 1:
			errors.append("mobility %s has no cost" % id)
	return errors


func has(ability: String) -> bool:
	return grant_all or innate.has(ability) or unlocked.has(ability)


## {"ok", "reason"}: reasons owned | unknown | requires:<id> | points
func can_unlock(id: String) -> Dictionary:
	if not defs.has(id):
		return {"ok": false, "reason": "unknown"}
	if unlocked.has(id):
		return {"ok": false, "reason": "owned"}
	for r: String in defs[id].get("requires", []):
		if not unlocked.has(r):
			return {"ok": false, "reason": "requires:" + r}
	if points < int(defs[id].cost):
		return {"ok": false, "reason": "points"}
	return {"ok": true, "reason": ""}


func unlock(id: String) -> Dictionary:
	var r := can_unlock(id)
	if r.ok:
		points -= int(defs[id].cost)
		unlocked.append(id)
		changed.emit()
	return r


## Pays `n` points for `key` once. Returns true when paid now.
func award(key: String, n: int) -> bool:
	if n <= 0 or awarded.has(key):
		return false
	awarded.append(key)
	points += n
	changed.emit()
	return true


func award_stage(stage: String) -> int:
	var n := int(stage_points.get(stage, 0))
	return n if award("stage:" + stage, n) else 0


func skill_name(id: String) -> String:
	if defs.has(id):
		return str(defs[id].name)
	for i: Dictionary in innate_defs:
		if i.id == id:
			return str(i.name)
	return id


func to_dict() -> Dictionary:
	return {"unlocked": unlocked.duplicate(), "points": points, "awarded": awarded.duplicate()}


func apply_dict(d: Dictionary) -> void:
	unlocked.clear()
	var refund := 0
	for id: Variant in d.get("unlocked", []):
		if defs.has(str(id)) and not unlocked.has(str(id)):
			unlocked.append(str(id))
		elif legacy_refund.has(str(id)):
			refund += int(legacy_refund[str(id)])  # bought in an older build, innate now: points back
	points = maxi(0, int(d.get("points", start_points))) + refund
	awarded.assign((d.get("awarded", []) as Array).map(func(v): return str(v)))
	changed.emit()
