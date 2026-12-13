extends Node
## Autoload. Thin façade over the GameRoot node, which owns the active world (Vela Street or the Deep Sea)
## and the UI layers. Keeps transitions (fade/load screen, return anchors) in one place.

var root: Node = null  # GameRoot registers itself here


func register_root(r: Node) -> void:
	root = r


func capture_player_pose() -> void:
	if root != null:
		root.capture_player_pose()


func restore_from_state() -> void:
	if root != null:
		root.restore_from_state()


func enter_domain() -> void:
	if root != null:
		root.enter_domain()


func return_to_physical(reason: String = "") -> void:
	if root != null:
		root.return_to_physical(reason)
