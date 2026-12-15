class_name AugmentModel
extends RefCounted
## Three prototype abilities with invented values (PROVISIONAL, see lore/decisions.md D-04):
##  1. Kiku-pattern optic scan — highlight interactables/people, cooldown.
##  2. HEAM-limited burst — short speed boost that loads physiological stress; HEAM refuses when it would overload.
##  3. Neural interface — Deep Sea access; domain actions spend construct stability (OT stability).

signal changed

const SCAN_COOLDOWN := 12.0
const SCAN_DURATION := 6.0
const SCAN_RANGE := 28.0
const BURST_COST := 35.0
const BURST_DURATION := 2.5
const BURST_SPEED_MULT := 1.75
const HEAM_MAX := 100.0
const HEAM_DECAY_PER_S := 12.0
const HEAM_DECAY_DELAY := 1.5
const STABILITY_MAX := 100.0
const STABILITY_REGEN := 4.0        # per s, outside any domain, after a pause (local-domain hacks spend it too)
const STABILITY_REGEN_DELAY := 6.0

var scan_cooldown: float = 0.0
var scan_active: float = 0.0
var heam: float = 0.0
var burst_left: float = 0.0
var since_burst: float = 999.0
var stability: float = STABILITY_MAX
var since_stability: float = 0.0


## Cooldown and duration come from the ocular firmware tier (DeckModel.optics); the defaults are the v0.1 values.
func try_scan(cooldown: float = SCAN_COOLDOWN, duration: float = SCAN_DURATION) -> Dictionary:
	if scan_cooldown > 0.0:
		return {"ok": false, "reason": "cooldown", "remaining": scan_cooldown}
	scan_cooldown = cooldown
	scan_active = duration
	changed.emit()
	return {"ok": true, "reason": "scanning"}


func scanning() -> bool:
	return scan_active > 0.0


func try_burst() -> Dictionary:
	if burst_left > 0.0:
		return {"ok": false, "reason": "active"}
	if heam + BURST_COST > HEAM_MAX:
		return {"ok": false, "reason": "heam_limit"}
	heam += BURST_COST
	burst_left = BURST_DURATION
	since_burst = 0.0
	changed.emit()
	return {"ok": true, "reason": "burst"}


func bursting() -> bool:
	return burst_left > 0.0


func speed_multiplier() -> float:
	return BURST_SPEED_MULT if bursting() else 1.0


## Returns false when stability is exhausted (caller ejects the diver).
func spend_stability(amount: float) -> bool:
	stability = maxf(0.0, stability - amount)
	since_stability = 0.0
	changed.emit()
	return stability > 0.0


func can_afford_stability(amount: float) -> bool:
	return stability - amount > 0.0


func reset_stability() -> void:
	stability = STABILITY_MAX
	changed.emit()


## `regen`: the caller allows stability to recover (physical world, no local-domain session open).
func tick(dt: float, regen: bool = false) -> void:
	since_stability += dt
	if regen and stability < STABILITY_MAX and since_stability > STABILITY_REGEN_DELAY:
		stability = minf(STABILITY_MAX, stability + STABILITY_REGEN * dt)
		changed.emit()
	var was := [scan_cooldown > 0.0, scan_active > 0.0, burst_left > 0.0, heam > 0.0]
	scan_cooldown = maxf(0.0, scan_cooldown - dt)
	scan_active = maxf(0.0, scan_active - dt)
	# HEAM recovery starts only after the burst has ended plus a short delay.
	if burst_left > 0.0:
		burst_left -= dt
		if burst_left <= 0.0:
			since_burst = -burst_left
			burst_left = 0.0
	else:
		since_burst += dt
	if burst_left == 0.0 and since_burst > HEAM_DECAY_DELAY:
		heam = maxf(0.0, heam - HEAM_DECAY_PER_S * minf(dt, since_burst - HEAM_DECAY_DELAY))
	var now := [scan_cooldown > 0.0, scan_active > 0.0, burst_left > 0.0, heam > 0.0]
	if was != now or heam > 0.0 or scan_cooldown > 0.0:
		changed.emit()


func to_dict() -> Dictionary:
	return {"heam": heam, "scan_cooldown": scan_cooldown, "stability": stability}


func apply_dict(d: Dictionary) -> void:
	heam = clampf(float(d.get("heam", 0.0)), 0.0, HEAM_MAX)
	scan_cooldown = clampf(float(d.get("scan_cooldown", 0.0)), 0.0, SCAN_COOLDOWN)
	stability = clampf(float(d.get("stability", STABILITY_MAX)), 0.0, STABILITY_MAX)
	scan_active = 0.0
	burst_left = 0.0
	since_stability = 0.0
	changed.emit()
