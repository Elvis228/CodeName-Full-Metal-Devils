extends PanelContainer
## Local-domain hack view (cyberdeck jacked into a WaveOS port). Shows the terminal's small domain as a node graph
## (the port and the devices it links), the session trace and the Diver's stability, and the actions the domain
## offers: read information, or take control of nearby systems. All state and rules live in GameState.hack_*;
## this view only renders and forwards choices. Keys 1–4 run actions, Esc / E jacks out.

const C_TEAL := Color(0.42, 0.88, 0.82)
const C_AMBER := Color(0.95, 0.68, 0.22)
const C_RED := Color(0.95, 0.32, 0.25)
const C_TEXT := Color(0.9, 0.92, 0.94)
const C_DIM := Color(0.62, 0.68, 0.72)

var ui: Node
var title: Label
var sub: Label
var graph: Control
var trace_bar: ProgressBar
var trace_label: Label
var stab_bar: ProgressBar
var stab_label: Label
var actions_box: VBoxContainer
var log_label: Label
var term_id: String = ""


func build(ui_root: Node, theme_: Theme, font_b: Font, font_m: Font) -> void:
	ui = ui_root
	theme = theme_
	# Built while already in the tree: set offsets, not position (position would be read as absolute).
	set_anchors_preset(Control.PRESET_CENTER)
	offset_left = -560
	offset_top = -340
	offset_right = 560
	offset_bottom = 0
	custom_minimum_size = Vector2(1120, 0)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.01, 0.03, 0.05, 0.95)
	sb.border_color = Color(C_TEAL, 0.7)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(3)
	sb.set_content_margin_all(22)
	add_theme_stylebox_override("panel", sb)
	visible = false
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	add_child(v)
	var head := HBoxContainer.new()
	v.add_child(head)
	title = _lbl(head, "", 24, C_TEAL, font_b)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lbl(head, "CYBERDECK · fictional network", 14, C_DIM, font_m)
	sub = _lbl(v, "", 16, C_DIM, font_m)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 22)
	v.add_child(row)
	graph = Control.new()
	graph.custom_minimum_size = Vector2(470, 300)
	graph.draw.connect(_draw_graph.bind(font_m))
	row.add_child(graph)
	var right := VBoxContainer.new()
	right.add_theme_constant_override("separation", 8)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(right)
	trace_label = _lbl(right, "TRACE", 14, C_DIM, font_b)
	trace_bar = ProgressBar.new()
	trace_bar.custom_minimum_size = Vector2(560, 10)
	trace_bar.show_percentage = false
	trace_bar.max_value = GameState.TRACE_MAX
	right.add_child(trace_bar)
	stab_label = _lbl(right, "STABILITY", 14, C_DIM, font_b)
	stab_bar = ProgressBar.new()
	stab_bar.custom_minimum_size = Vector2(560, 10)
	stab_bar.show_percentage = false
	right.add_child(stab_bar)
	actions_box = VBoxContainer.new()
	actions_box.add_theme_constant_override("separation", 6)
	right.add_child(actions_box)
	log_label = _lbl(v, "", 17, C_TEXT, font_m)
	log_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	log_label.custom_minimum_size = Vector2(1070, 0)


func _lbl(parent: Control, text: String, size: int, color: Color, font: Font) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	if font != null:
		l.add_theme_font_override("font", font)
	parent.add_child(l)
	return l


func open(id: String) -> bool:
	var r := WorldState.state.hack_begin(id)
	if not r.ok:
		return false
	term_id = id
	log_label.text = "> handshake ok · session open"
	visible = true
	render()
	return true


func close() -> void:
	visible = false
	term_id = ""
	WorldState.state.hack_end()


func render() -> void:
	var s := WorldState.state
	if s.hack.is_empty():
		return
	var dom := s.hack_domain()
	title.text = "JACKED IN · %s" % str(dom.get("name", "local domain")).to_upper()
	sub.text = "%s · %s · port via %s" % [s.network.label(term_id), "SECURED — actions add trace; at 100 WaveOS drops you and flags security" if dom.get("secured", false) else "OPEN — no one is watching this domain", term_id]
	var tr := float(s.hack.get("trace", 0.0))
	trace_bar.value = tr
	trace_label.text = "TRACE  %d / %d" % [int(tr), int(GameState.TRACE_MAX)]
	trace_label.add_theme_color_override("font_color", C_RED if tr >= 70.0 else (C_AMBER if tr >= 35.0 else C_DIM))
	stab_bar.value = s.augments.stability
	stab_label.text = "STABILITY  %d" % int(s.augments.stability)
	for c in actions_box.get_children():
		c.queue_free()
	var acts := s.hack_actions()
	for i in acts.size():
		var a: Dictionary = acts[i]
		var b := Button.new()
		var en: bool = a.get("enabled", true)
		var cost := "  · trace +%d · stability %d" % [int(a.get("trace", 0)), int(a.get("stability", 0))]
		b.text = "%d.  [%s] %s%s%s" % [i + 1, str(a.get("kind", "info")).to_upper(), a.label, cost, "" if en else "   — " + str(a.get("reason", ""))]
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.disabled = not en
		b.pressed.connect(do_action.bind(str(a.id)))
		actions_box.add_child(b)
	var out := Button.new()
	out.text = "Esc.  Jack out"
	out.alignment = HORIZONTAL_ALIGNMENT_LEFT
	out.pressed.connect(func() -> void: ui.call("close_hack"))
	actions_box.add_child(out)
	for c in actions_box.get_children():
		if not (c as Button).disabled:
			(c as Button).grab_focus.call_deferred()
			break
	graph.queue_redraw()


func action_ids() -> Array:
	var ids: Array = []
	for a: Dictionary in WorldState.state.hack_actions():
		ids.append({"id": a.id, "enabled": a.get("enabled", true)})
	return ids


func do_action(id: String) -> Dictionary:
	var r := WorldState.state.hack_do(id)
	if r.ok:
		log_label.text = "> " + str(r.message)
	else:
		log_label.text = "> refused: " + str(r.reason)
	if WorldState.state.hack.is_empty():
		ui.call("close_hack")
	else:
		render()
	return r


## The domain as a graph: the port in the middle-left, each linked device on an arc, edges lit by state.
func _draw_graph(font: Font) -> void:
	var s := WorldState.state
	var net := s.network
	var sz := graph.size
	graph.draw_rect(Rect2(Vector2.ZERO, sz), Color(0.02, 0.06, 0.08, 0.8))
	for gx in range(0, int(sz.x), 24):
		graph.draw_line(Vector2(gx, 0), Vector2(gx, sz.y), Color(C_TEAL, 0.05), 1.0)
	for gy in range(0, int(sz.y), 24):
		graph.draw_line(Vector2(0, gy), Vector2(sz.x, gy), Color(C_TEAL, 0.05), 1.0)
	if term_id == "" or not net.nodes.has(term_id):
		return
	var hub := Vector2(90, sz.y * 0.5)
	var links: Array = net.nodes[term_id].get("links", [])
	var touched := {}
	for a: Dictionary in s.hack_domain().get("actions", []):
		if (s.hack.get("done", []) as Array).has(a.id):
			touched[str(a.get("node", ""))] = true
	for i in links.size():
		var id: String = links[i]
		var ang := lerpf(-0.9, 0.9, 0.5 if links.size() == 1 else float(i) / float(links.size() - 1))
		var p := hub + Vector2(cos(ang), sin(ang)) * Vector2(290, 120)
		var col := C_AMBER if touched.has(id) else C_TEAL
		graph.draw_line(hub, p, Color(col, 0.7), 2.0, true)
		graph.draw_rect(Rect2(p - Vector2(9, 9), Vector2(18, 18)), col, false, 2.0)
		graph.draw_string(font, p + Vector2(16, 5), net.label(id), HORIZONTAL_ALIGNMENT_LEFT, 170, 13, C_TEXT)
		graph.draw_string(font, p + Vector2(16, 21), _node_state(id), HORIZONTAL_ALIGNMENT_LEFT, 170, 12, Color(col, 0.9))
	graph.draw_circle(hub, 13.0, Color(C_TEAL, 0.25))
	graph.draw_arc(hub, 13.0, 0, TAU, 24, C_TEAL, 2.0, true)
	graph.draw_string(font, hub + Vector2(-60, 34), "PORT · YOU", HORIZONTAL_ALIGNMENT_CENTER, 120, 13, C_TEAL)


func _node_state(id: String) -> String:
	var net := WorldState.state.network
	match net.node_type(id):
		"lock":
			if net.is_overridden(id):
				return "released (spoofed)"
			return "engaged" if net.is_locked(id) else "released"
		"light":
			return "on" if net.light_on(id) else "off"
		"relay":
			return net.relay_state(id)
		"camera":
			return "recording"
		"speaker":
			return "idle"
	return net.node_type(id)
