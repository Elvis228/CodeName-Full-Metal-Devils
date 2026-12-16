class_name DeckModel
extends RefCounted
## The cyberdeck: the Diver's inventory of DAEMONs and Intrusion Commands (IC, said "ice"), the buffer that pays for
## deploying them, and the ocular firmware tier that shapes the optic scan. Pure data + rules (data/deck.json).
## A DAEMON attacks another person's cyberware for a few seconds; IC modules slotted into it change how it behaves.

signal changed

const DATA_PATH := "res://data/deck.json"

var deck: Dictionary = {}
var daemon_defs: Dictionary = {}
var ic_defs: Dictionary = {}
var optics_tiers: Array = []
var daemons: Array[String] = []
var ic_owned: Array[String] = []
var loadout: Dictionary = {}       # daemon id -> Array of slotted IC ids
var selected: String = ""
var buffer: float = 0.0
var optics_tier: int = 1
var held: bool = false             # deck out in the player's hands (presentation, not saved)


func _init(data: Dictionary = {}) -> void:
	var d := data if not data.is_empty() else GameState.load_json(DATA_PATH)
	deck = d.get("deck", {})
	daemon_defs = d.get("daemons", {})
	ic_defs = d.get("ic", {})
	optics_tiers = d.get("optics", [])
	var st: Dictionary = d.get("start", {})
	daemons.assign((st.get("daemons", []) as Array).map(func(v): return str(v)))
	ic_owned.assign((st.get("ic", []) as Array).map(func(v): return str(v)))
	for id: String in daemons:
		loadout[id] = []
	selected = daemons[0] if not daemons.is_empty() else ""
	optics_tier = clampi(int(st.get("optics_tier", 1)), 1, maxi(1, optics_tiers.size()))
	buffer = buffer_max()


func validate() -> Array[String]:
	var errors: Array[String] = []
	for id: String in daemons:
		if not daemon_defs.has(id):
			errors.append("deck: unknown DAEMON %s" % id)
	for id: String in ic_owned:
		if not ic_defs.has(id):
			errors.append("deck: unknown IC %s" % id)
	for i in optics_tiers.size():
		if int(optics_tiers[i].get("tier", 0)) != i + 1:
			errors.append("deck: optics tiers out of order at %d" % i)
	return errors


func buffer_max() -> float:
	return float(deck.get("buffer_max", 8))


func ic_slots() -> int:
	return int(deck.get("ic_slots", 1))


func tick(dt: float) -> void:
	if buffer < buffer_max():
		buffer = minf(buffer_max(), buffer + float(deck.get("buffer_regen", 0.25)) * dt)
		changed.emit()


# --- DAEMONs and IC -----------------------------------------------------------------------------

func daemon_name(id: String) -> String:
	return str(daemon_defs.get(id, {}).get("name", id))


func ic_name(id: String) -> String:
	return str(ic_defs.get(id, {}).get("name", id))


## Which DAEMON holds this IC, or "".
func ic_holder(ic: String) -> String:
	for d: String in loadout:
		if (loadout[d] as Array).has(ic):
			return d
	return ""


## Slots `ic` into `daemon`, moving it from another DAEMON if needed. {"ok", "reason"}: unknown | not_owned | full
func slot_ic(daemon: String, ic: String) -> Dictionary:
	if not daemons.has(daemon) or not ic_defs.has(ic):
		return {"ok": false, "reason": "unknown"}
	if not ic_owned.has(ic):
		return {"ok": false, "reason": "not_owned"}
	var slots: Array = loadout[daemon]
	if slots.has(ic):
		return {"ok": true, "reason": "already"}
	if slots.size() >= ic_slots():
		return {"ok": false, "reason": "full"}
	var prev := ic_holder(ic)
	if prev != "":
		(loadout[prev] as Array).erase(ic)
	slots.append(ic)
	changed.emit()
	return {"ok": true, "reason": "moved" if prev != "" else "slotted"}


func unslot_ic(daemon: String, ic: String) -> bool:
	if not loadout.has(daemon) or not (loadout[daemon] as Array).has(ic):
		return false
	(loadout[daemon] as Array).erase(ic)
	changed.emit()
	return true


## Effective numbers for a DAEMON with its slotted IC.
func stats(daemon: String) -> Dictionary:
	var d: Dictionary = daemon_defs.get(daemon, {})
	var s := {"id": daemon, "name": str(d.get("name", daemon)), "target": str(d.get("target", "")), "effect": str(d.get("effect", "")),
		"duration": float(d.get("duration", 0.0)), "upload": float(d.get("upload", 1.0)), "cost": int(d.get("cost", 1)),
		"range": float(d.get("range", 15.0)), "quiet": false, "ic": (loadout.get(daemon, []) as Array).duplicate()}
	for ic: String in s.ic:
		var m: Dictionary = ic_defs.get(ic, {})
		s.duration *= float(m.get("duration_mult", 1.0))
		s.upload *= float(m.get("upload_mult", 1.0))
		s.range *= float(m.get("range_mult", 1.0))
		s.cost += int(m.get("cost_add", 0))
		s.quiet = s.quiet or bool(m.get("quiet", false))
	return s


func can_deploy(daemon: String) -> Dictionary:
	if not daemons.has(daemon):
		return {"ok": false, "reason": "no_daemon"}
	var c: int = stats(daemon).cost
	if buffer + 0.0001 < float(c):
		return {"ok": false, "reason": "buffer", "need": c}
	return {"ok": true, "reason": ""}


## Pays for a deployment. Returns false (and spends nothing) when the buffer is short.
func spend(daemon: String) -> bool:
	if not can_deploy(daemon).ok:
		return false
	buffer -= float(stats(daemon).cost)
	changed.emit()
	return true


## Selects a loaded DAEMON by id. False if it is not on the deck.
func select(daemon: String) -> bool:
	if not daemons.has(daemon):
		return false
	if selected != daemon:
		selected = daemon
		changed.emit()
	return true


func select_next(step: int = 1) -> String:
	if daemons.is_empty():
		return ""
	var i := daemons.find(selected)
	selected = daemons[posmod(i + step, daemons.size())]
	changed.emit()
	return selected


# --- Ocular firmware ----------------------------------------------------------------------------

func optics() -> Dictionary:
	return optics_tiers[optics_tier - 1] if optics_tier >= 1 and optics_tier <= optics_tiers.size() else {}


func next_optics() -> Dictionary:
	return optics_tiers[optics_tier] if optics_tier < optics_tiers.size() else {}


func set_optics_tier(t: int) -> void:
	optics_tier = clampi(t, 1, maxi(1, optics_tiers.size()))
	changed.emit()


# --- Persistence --------------------------------------------------------------------------------

func to_dict() -> Dictionary:
	return {"daemons": daemons.duplicate(), "ic": ic_owned.duplicate(), "loadout": loadout.duplicate(true),
		"selected": selected, "buffer": buffer, "optics_tier": optics_tier}


func apply_dict(d: Dictionary) -> void:
	daemons.assign((d.get("daemons", daemons) as Array).map(func(v): return str(v)).filter(func(v): return daemon_defs.has(v)))
	ic_owned.assign((d.get("ic", ic_owned) as Array).map(func(v): return str(v)).filter(func(v): return ic_defs.has(v)))
	loadout.clear()
	var lo: Dictionary = d.get("loadout", {})
	for id: String in daemons:
		var slots: Array = []
		for ic: Variant in lo.get(id, []):
			if ic_owned.has(str(ic)) and not slots.has(str(ic)) and slots.size() < ic_slots() and ic_holder(str(ic)) == "":
				slots.append(str(ic))
		loadout[id] = slots
	selected = str(d.get("selected", selected))
	if not daemons.has(selected):
		selected = daemons[0] if not daemons.is_empty() else ""
	buffer = clampf(float(d.get("buffer", buffer_max())), 0.0, buffer_max())
	optics_tier = clampi(int(d.get("optics_tier", 1)), 1, maxi(1, optics_tiers.size()))
	held = false
	changed.emit()
