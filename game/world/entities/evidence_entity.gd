extends Node3D
## Readable evidence (adds a journal note).

var id: String = ""
var note_id: String = ""
var label: String = ""


func setup(d: Dictionary, k: KitBuilder) -> void:
	id = str(d.id)
	note_id = str(d.get("note", ""))
	label = str(d.get("label", "Read"))
	k.box(Vector3(0, 0.006, 0), Vector3(0.23, 0.012, 0.31), "wood_dark", false, self)
	k.box(Vector3(0, 0.014, 0.01), Vector3(0.2, 0.004, 0.27), "plastic_white", false, self)
	k.box(Vector3(0, 0.02, -0.13), Vector3(0.08, 0.012, 0.03), "chrome", false, self)
	var area := Interactable.new()
	add_child(area)
	area.setup(id, label, Vector3(0.5, 0.4, 0.5), Vector3(0, 0.1, 0))
	area.scan_kind = "evidence"
	area.prompt_fn = func() -> String: return "Read " + label
	area.actions_fn = func() -> Array: return [{"id": "read", "label": "Read", "enabled": true}]
	area.perform_fn = func(_a: String, _actor: Node) -> Dictionary:
		var fresh := WorldState.state.add_note(note_id)
		var n := WorldState.note_text(note_id)
		return {"ok": true, "message": ("Journal updated — " if fresh else "") + str(n.get("title", "")) + ": " + str(n.get("text", ""))}
