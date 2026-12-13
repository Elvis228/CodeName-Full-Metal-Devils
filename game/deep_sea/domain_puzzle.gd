class_name DomainPuzzle
extends RefCounted
## Access-state puzzle in the Civic Exchange relay hall. Three routing lanes, each PUBLIC / SERVICE / PRIVATE.
## Levers are coupled: a lever advances its own lane and the lane to its right (the last lever only itself).
## The charter plaque in the foyer gives the target. Deterministic, untimed; every lever pull spends stability.

signal changed

const STATE_NAMES: Array[String] = ["PUBLIC", "SERVICE", "PRIVATE"]
const TARGET: Array[int] = [0, 0, 1]
const INITIAL: Array[int] = [1, 2, 0]
const COUPLING: Array = [[0, 1], [1, 2], [2]]
const MOVE_COST := 6.0
const COMMIT_COST := 10.0

var lanes: Array[int] = []
var moves: int = 0
var solved: bool = false


func _init() -> void:
	reset()


func reset() -> void:
	lanes.assign(INITIAL)
	moves = 0
	solved = false
	changed.emit()


func cycle(lever: int) -> bool:
	if solved or lever < 0 or lever >= COUPLING.size():
		return false
	for lane: int in COUPLING[lever]:
		lanes[lane] = (lanes[lane] + 1) % STATE_NAMES.size()
	moves += 1
	changed.emit()
	return true


func matches_target() -> bool:
	return lanes == TARGET


## Marks the puzzle solved if the lanes match the charter. Relay restoration is done by GameState.
func commit() -> bool:
	if solved or not matches_target():
		return false
	solved = true
	changed.emit()
	return true


func lane_name(i: int) -> String:
	return STATE_NAMES[lanes[i]]


## Pull counts per lever (each 0..2) that reach the target from the current state. Used by tests and the
## autoplay harness; the in-game player gets no solver.
func solution() -> Array[int]:
	for a in 3:
		for b in 3:
			for c in 3:
				var t: Array[int] = []
				t.assign(lanes)
				var counts := [a, b, c]
				for lever in 3:
					for _n in counts[lever]:
						for lane: int in COUPLING[lever]:
							t[lane] = (t[lane] + 1) % 3
				if t == TARGET:
					var out: Array[int] = []
					out.assign(counts)
					return out
	return []


func to_dict() -> Dictionary:
	return {"lanes": lanes.duplicate(), "moves": moves, "solved": solved}


func apply_dict(d: Dictionary) -> void:
	var l: Array = d.get("lanes", INITIAL)
	if l.size() == 3:
		lanes.assign(l.map(func(v): return clampi(int(v), 0, 2)))
	moves = int(d.get("moves", 0))
	solved = bool(d.get("solved", false))
	changed.emit()
