extends RefCounted
## Base class for native tests. Every test method must end with `done()` so a runtime error that aborts the
## method is reported as a failure rather than silently passing.

var tree: SceneTree
var failures: Array[String] = []
var checks: int = 0
var _completed: bool = false


func begin() -> void:
	failures.clear()
	checks = 0
	_completed = false


func done() -> void:
	_completed = true


func completed() -> bool:
	return _completed


func check(cond: bool, msg: String) -> void:
	checks += 1
	if not cond:
		failures.append(msg)


func eq(actual: Variant, expected: Variant, msg: String) -> void:
	checks += 1
	if typeof(actual) != typeof(expected) and not (_num(actual) and _num(expected)):
		failures.append("%s: expected %s (%s), got %s (%s)" % [msg, expected, type_string(typeof(expected)), actual, type_string(typeof(actual))])
	elif actual != expected:
		failures.append("%s: expected %s, got %s" % [msg, expected, actual])


func _num(v: Variant) -> bool:
	return typeof(v) == TYPE_INT or typeof(v) == TYPE_FLOAT


func fresh_state() -> GameState:
	return GameState.new()


## Optional: wait N frames (integration tests).
func frames(n: int) -> void:
	for i in n:
		await tree.process_frame
