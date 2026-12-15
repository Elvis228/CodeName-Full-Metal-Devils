extends Node3D
## Networked yard floodlight (fictional WaveOS device). Reflects the network light state: Y-03's local domain can
## switch it off, and a dark yard at blue hour shortens what annex security can see (npc/guard.gd _yard_dark).
## Light fixtures spawn with the annex shell (vela_street.gd) so they keep their place in the shadow budget.

var id: String = ""
var node_id: String = ""
var light: SpotLight3D
var lens: MeshInstance3D
var energy: float = 7.0


func setup(d: Dictionary, k: KitBuilder) -> void:
	id = str(d.id)
	node_id = str(d.get("node", id))
	energy = float(d.get("energy", 7.0))
	k.box(Vector3.ZERO, Vector3(0.3, 0.2, 0.5), "metal_dark", false, self)
	lens = k.box(Vector3(-0.155, -0.02, 0.0), Vector3(0.02, 0.14, 0.4), "window_lit", false, self)
	lens.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var aim := EntityFactory.v3(d.get("aim"), position + Vector3(-4.0, -3.9, 0.0))
	light = k.spot(transform * Vector3(-0.15, -0.05, 0.0), aim, Color(0.85, 0.92, 1.0), energy,
		float(d.get("range", 14.0)), float(d.get("angle", 55.0)), bool(d.get("shadow", true)))
	add_to_group("scannable")
	set_meta("net_node", node_id)
	set_meta("scan_kind", "device")
	set_meta("scan_label", func() -> String:
		return "Yard floodlight · %s" % ("ON" if WorldState.state.network.light_on(node_id) else "OFF"))
	set_meta("scan_detail", func() -> String: return "controller WaveOS Y-03 · fed by annex supply")
	WorldState.state_changed.connect(_refresh)
	_refresh()


func is_on() -> bool:
	return WorldState.state.network.light_on(node_id)


func _refresh() -> void:
	var on := is_on()
	light.visible = on
	lens.material_override = MaterialLibrary.get_mat("window_lit" if on else "glass_dark")
