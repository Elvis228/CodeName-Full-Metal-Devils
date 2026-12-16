extends CanvasLayer
## All 2D UI, built in code against one theme: HUD (prompt, objective, route chips, augment/stability bars,
## detection meter, alarm banner, notifications), dialogue, WaveOS action panel, journal, pause/settings/
## controls, fade/load card, intro card and mission-complete summary.

const C_TEAL := Color(0.42, 0.88, 0.82)
const C_AMBER := Color(0.95, 0.68, 0.22)
const C_RED := Color(0.95, 0.32, 0.25)
const C_TEXT := Color(0.9, 0.92, 0.94)
const C_DIM := Color(0.62, 0.68, 0.72)
const C_BG := Color(0.03, 0.05, 0.07, 0.82)
const HackViewScript := preload("res://ui/hack_view.gd")
const DeckScreenScript := preload("res://ui/deck_screen.gd")
const ScanHudScript := preload("res://ui/scan_hud.gd")

var gr: Node
var theme_: Theme
var font_r: Font
var font_b: Font
var font_m: Font
var hud: Control
var prompt: Label
var crosshair: Control
var objective_title: Label
var objective_text: Label
var chips: HBoxContainer
var notes_box: VBoxContainer
var heam_bar: ProgressBar
var scan_label: Label
var stab_box: Control
var stab_bar: ProgressBar
var detect_box: Control
var detect_bar: ProgressBar
var detect_label: Label
var alarm_banner: Label
var dialogue: PanelContainer
var dlg_speaker: Label
var dlg_text: Label
var dlg_choices: VBoxContainer
var runner: DialogueRunner
var dlg_area: Interactable
var panel: PanelContainer
var panel_title: Label
var panel_info: Label
var panel_actions: VBoxContainer
var panel_area: Interactable
var deck_screen: PanelContainer
var hack_view: PanelContainer
var scan_hud: Control
var deck_panel: PanelContainer
var deck_title: Label
var deck_line: Label
var deck_list: RichTextLabel
var deck_bar: ProgressBar
var pause: PanelContainer
var pause_body: VBoxContainer
var fade: ColorRect
var fade_label: Label
var intro: PanelContainer
var complete: PanelContainer
var complete_text: RichTextLabel
var modal: String = ""  # "", dialogue, panel, deck, hack, pause, intro, complete
var perf: Label
var perf_on: bool = false


func _ready() -> void:
	layer = 10
	process_mode = Node.PROCESS_MODE_ALWAYS
	font_r = load("res://assets/runtime/fonts/Inter-Regular.otf")
	font_b = load("res://assets/runtime/fonts/Inter-SemiBold.otf")
	font_m = load("res://assets/runtime/fonts/JetBrainsMono-Regular.ttf")
	_build_theme()
	_build_hud()
	_build_dialogue()
	_build_panel()
	_build_deck_ui()
	_build_pause()
	_build_intro()
	_build_complete()
	_build_fade()
	WorldState.notify.connect(_on_notify)
	WorldState.state_changed.connect(_refresh)


func bind(root: Node) -> void:
	gr = root
	scan_hud.set("gr", root)
	gr.player.deck_toggled.connect(func(_o: bool) -> void: _refresh_prompt())
	gr.player.target_changed.connect(func(_t: Interactable) -> void: _refresh_prompt())
	_refresh()


# ------------------------------------------------------------------------------------- theme
func _sb(bg: Color, border: Color = Color(0, 0, 0, 0), bw: int = 0, radius: int = 3, pad: int = 14) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(bw)
	s.set_corner_radius_all(radius)
	s.content_margin_left = pad
	s.content_margin_right = pad
	s.content_margin_top = pad * 0.7
	s.content_margin_bottom = pad * 0.7
	return s


func _build_theme() -> void:
	theme_ = Theme.new()
	theme_.default_font = font_r
	theme_.default_font_size = 22
	theme_.set_color("font_color", "Label", C_TEXT)
	theme_.set_constant("outline_size", "Label", 0)
	theme_.set_stylebox("panel", "PanelContainer", _sb(C_BG, Color(C_TEAL, 0.35), 1))
	theme_.set_stylebox("normal", "Button", _sb(Color(0.08, 0.12, 0.15, 0.9), Color(C_TEAL, 0.25), 1, 3, 12))
	theme_.set_stylebox("hover", "Button", _sb(Color(0.1, 0.2, 0.22, 0.95), Color(C_TEAL, 0.8), 1, 3, 12))
	theme_.set_stylebox("pressed", "Button", _sb(Color(0.05, 0.25, 0.25, 0.95), C_TEAL, 1, 3, 12))
	theme_.set_stylebox("focus", "Button", _sb(Color(0, 0, 0, 0), Color(C_TEAL, 0.9), 2, 3, 12))
	theme_.set_stylebox("disabled", "Button", _sb(Color(0.06, 0.07, 0.08, 0.8), Color(1, 1, 1, 0.08), 1, 3, 12))
	theme_.set_color("font_color", "Button", C_TEXT)
	theme_.set_color("font_hover_color", "Button", Color.WHITE)
	theme_.set_color("font_disabled_color", "Button", Color(0.5, 0.53, 0.55))
	theme_.set_font_size("font_size", "Button", 21)
	theme_.set_stylebox("background", "ProgressBar", _sb(Color(1, 1, 1, 0.08), Color(0, 0, 0, 0), 0, 2, 0))
	theme_.set_stylebox("fill", "ProgressBar", _sb(C_TEAL, Color(0, 0, 0, 0), 0, 2, 0))
	theme_.set_color("default_color", "RichTextLabel", C_TEXT)
	theme_.set_font("normal_font", "RichTextLabel", font_r)
	theme_.set_font("bold_font", "RichTextLabel", font_b)
	theme_.set_font("mono_font", "RichTextLabel", font_m)
	theme_.set_font_size("normal_font_size", "RichTextLabel", 21)
	theme_.set_font_size("bold_font_size", "RichTextLabel", 21)
	theme_.set_font_size("mono_font_size", "RichTextLabel", 18)


func _label(parent: Control, text: String, size: int = 22, color: Color = C_TEXT, font: Font = null) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	if font != null:
		l.add_theme_font_override("font", font)
	parent.add_child(l)
	return l


func _full(c: Control) -> Control:
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


# --------------------------------------------------------------------------------------- HUD
func _build_hud() -> void:
	hud = _full(Control.new())
	hud.theme = theme_
	add_child(hud)
	crosshair = Control.new()
	crosshair.set_anchors_preset(Control.PRESET_CENTER)
	crosshair.custom_minimum_size = Vector2(6, 6)
	crosshair.position = Vector2(-3, -3)
	crosshair.mouse_filter = Control.MOUSE_FILTER_IGNORE  # a captured cursor sits here; never swallow mouse look
	crosshair.draw.connect(func() -> void:
		crosshair.draw_circle(Vector2(3, 3), 2.6, Color(1, 1, 1, 0.75))
		crosshair.draw_arc(Vector2(3, 3), 3.4, 0, TAU, 16, Color(0, 0, 0, 0.35), 1.0))
	hud.add_child(crosshair)
	prompt = Label.new()
	prompt.set_anchors_preset(Control.PRESET_CENTER)
	prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	prompt.position = Vector2(-400, 44)
	prompt.size = Vector2(800, 40)
	prompt.add_theme_font_size_override("font_size", 23)
	prompt.add_theme_font_override("font", font_b)
	prompt.add_theme_constant_override("outline_size", 6)
	prompt.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	hud.add_child(prompt)
	# Objective (top-left)
	var obj := PanelContainer.new()
	obj.position = Vector2(36, 32)
	obj.custom_minimum_size = Vector2(560, 0)
	obj.add_theme_stylebox_override("panel", _sb(Color(0.02, 0.04, 0.05, 0.62), Color(0, 0, 0, 0), 0, 3, 16))
	obj.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(obj)
	var ov := VBoxContainer.new()
	ov.add_theme_constant_override("separation", 6)
	obj.add_child(ov)
	objective_title = _label(ov, "THE QUIET SIGNAL", 16, C_TEAL, font_b)
	objective_text = _label(ov, "", 22, C_TEXT)
	objective_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	objective_text.custom_minimum_size = Vector2(528, 0)
	chips = HBoxContainer.new()
	chips.add_theme_constant_override("separation", 8)
	ov.add_child(chips)
	# Notifications (top-right)
	notes_box = VBoxContainer.new()
	notes_box.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	notes_box.position = Vector2(-640, 32)
	notes_box.size = Vector2(600, 400)
	notes_box.alignment = BoxContainer.ALIGNMENT_BEGIN
	notes_box.add_theme_constant_override("separation", 8)
	notes_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(notes_box)
	# Augments (bottom-left)
	var aug := PanelContainer.new()
	aug.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	aug.position = Vector2(36, -150)
	aug.custom_minimum_size = Vector2(330, 0)
	aug.add_theme_stylebox_override("panel", _sb(Color(0.02, 0.04, 0.05, 0.55), Color(0, 0, 0, 0), 0, 3, 14))
	aug.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(aug)
	var av := VBoxContainer.new()
	av.add_theme_constant_override("separation", 5)
	aug.add_child(av)
	_label(av, "HEAM LOAD", 14, C_DIM, font_b)
	heam_bar = ProgressBar.new()
	heam_bar.custom_minimum_size = Vector2(300, 8)
	heam_bar.show_percentage = false
	av.add_child(heam_bar)
	scan_label = _label(av, "", 17, C_TEAL, font_m)
	stab_box = VBoxContainer.new()
	av.add_child(stab_box)
	_label(stab_box, "DIVE STABILITY", 14, C_DIM, font_b)
	stab_bar = ProgressBar.new()
	stab_bar.custom_minimum_size = Vector2(300, 10)
	stab_bar.show_percentage = false
	stab_box.add_child(stab_bar)
	# Detection meter (top-centre)
	detect_box = VBoxContainer.new()
	detect_box.set_anchors_preset(Control.PRESET_CENTER_TOP)
	detect_box.position = Vector2(-160, 36)
	detect_box.size = Vector2(320, 50)
	hud.add_child(detect_box)
	detect_label = _label(detect_box, "", 17, C_AMBER, font_b)
	detect_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	detect_bar = ProgressBar.new()
	detect_bar.custom_minimum_size = Vector2(320, 6)
	detect_bar.show_percentage = false
	detect_box.add_child(detect_bar)
	alarm_banner = Label.new()
	alarm_banner.set_anchors_preset(Control.PRESET_CENTER_TOP)
	alarm_banner.position = Vector2(-300, 100)
	alarm_banner.size = Vector2(600, 40)
	alarm_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	alarm_banner.add_theme_font_override("font", font_b)
	alarm_banner.add_theme_font_size_override("font_size", 22)
	alarm_banner.add_theme_color_override("font_color", C_RED)
	hud.add_child(alarm_banner)
	perf = Label.new()
	perf.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	perf.position = Vector2(-560, -330)
	perf.size = Vector2(530, 300)
	perf.add_theme_font_override("font", font_m)
	perf.add_theme_font_size_override("font_size", 16)
	perf.add_theme_color_override("font_color", Color(0.75, 1.0, 0.85))
	perf.add_theme_constant_override("outline_size", 5)
	perf.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	perf.visible = false
	hud.add_child(perf)


func _chip(text: String, color: Color) -> void:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", _sb(Color(color, 0.16), Color(color, 0.7), 1, 2, 7))
	var l := _label(p, text, 14, color, font_b)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	chips.add_child(p)


func _refresh() -> void:
	if objective_text == null:
		return
	var s := WorldState.state
	objective_text.text = s.mission.objective_text()
	for c in chips.get_children():
		c.queue_free()
	var f := s.mission.route_flags
	if f.authorized:
		_chip("AUTHORISED", C_TEAL)
	if f.stealth_entry:
		_chip("UNNOTICED" if s.mission.unnoticed() else "QUIET ENTRY", Color(0.6, 0.75, 1.0))
	if f.digital:
		_chip("DIVER", Color(0.55, 0.95, 0.75))
	if f.physical_restore:
		_chip("HANDS-ON", Color(0.85, 0.85, 0.85))
	if f.alarm_triggered:
		_chip("ALARM RAISED", C_RED)
	_refresh_prompt()


func _refresh_prompt() -> void:
	if prompt == null or gr == null:
		return
	var t: Interactable = gr.player.target
	var jack: String = gr.player.jack_in_prompt()
	prompt.text = ("[E]  " + (jack if jack != "" else t.get_prompt())) if t != null and modal == "" else ""
	prompt.add_theme_color_override("font_color", Color(1.0, 0.55, 0.6) if jack != "" else C_TEXT)


func _process(_dt: float) -> void:
	if gr == null:
		return
	var s := WorldState.state
	var a := s.augments
	heam_bar.value = a.heam
	var hc := C_TEAL.lerp(C_RED, clampf((a.heam - 40.0) / 60.0, 0, 1))
	(heam_bar.get_theme_stylebox("fill") as StyleBoxFlat).bg_color = hc
	var tier := "Mk " + "I".repeat(s.deck.optics_tier)
	if a.scanning():
		scan_label.text = "[F] SCAN %s ACTIVE  %.1fs" % [tier, a.scan_active]
	elif a.scan_cooldown > 0.0:
		scan_label.text = "[F] scan %.0fs   [Q] burst   [X] deck" % a.scan_cooldown
	else:
		scan_label.text = "[F] scan %s ready   [Q] burst   [X] deck" % tier
	_update_deck_panel()
	var diving := s.current_domain != "physical"
	stab_box.visible = diving
	stab_bar.value = a.stability
	# Detection meter: highest guard suspicion.
	var sus := 0.0
	var st := ""
	for g in get_tree().get_nodes_in_group("guards"):
		if float(g.get("suspicion")) >= sus:
			sus = float(g.get("suspicion"))
			st = g.call("state_name")
	detect_box.visible = not diving and (sus > 0.01 or st in ["ALERT", "searching"])
	detect_bar.value = sus * 100.0
	detect_label.text = "SECURITY · %s" % st.to_upper()
	detect_label.add_theme_color_override("font_color", C_RED if st == "ALERT" else C_AMBER)
	var lvl := s.network.alarm_level
	alarm_banner.text = "" if diving else ("⚠ ALARM — ANNEX SECURITY ALERTED" if lvl == 2 else ("SECURITY SEARCHING" if lvl == 1 else ""))
	crosshair.visible = modal == ""
	if perf_on:
		_update_perf()
	if modal == "" and gr.player.target == null and prompt.text != "":
		_refresh_prompt()


func set_perf(on: bool) -> void:
	perf_on = on
	perf.visible = on


func _update_perf() -> void:
	var fps := Performance.get_monitor(Performance.TIME_FPS)
	var ms := Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
	var pms := Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
	var p: Vector3 = gr.player.global_position
	perf.text = "\n".join([
		"FPS %d   frame %.1f ms" % [fps, 1000.0 / maxf(fps, 0.001)],
		"process %.2f ms   physics %.2f ms" % [ms, pms],
		"draw calls %d   objects %d" % [Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)],
		"primitives %.2f M" % (Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1e6),
		"video mem %.0f MiB   static mem %.0f MiB" % [Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0, Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0],
		"nodes %d   physics bodies %d" % [Performance.get_monitor(Performance.OBJECT_NODE_COUNT), Performance.get_monitor(Performance.PHYSICS_3D_ACTIVE_OBJECTS)],
		"%s · %s" % [RenderingServer.get_video_adapter_name(), ProjectSettings.get_setting("rendering/renderer/rendering_method")],
		"pos %.1f %.1f %.1f   domain %s" % [p.x, p.y, p.z, WorldState.state.current_domain],
		"preset %s   rain %s" % [gr.rig.preset, str(gr.rig.rain_on)],
	])


func _on_notify(text: String, kind: String) -> void:
	if notes_box == null:
		return
	var col := C_TEXT
	match kind:
		"objective":
			col = C_TEAL
		"warning":
			col = C_AMBER
		"alarm":
			col = C_RED
		"aug":
			col = Color(0.6, 0.85, 1.0)
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", _sb(Color(0.02, 0.04, 0.05, 0.72), Color(col, 0.6), 0, 3, 12))
	var l := _label(p, text, 19, col)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(560, 0)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	notes_box.add_child(p)
	while notes_box.get_child_count() > 5:
		notes_box.get_child(0).free()
	var tw := p.create_tween()
	tw.tween_interval(4.5 if kind != "objective" else 6.5)
	tw.tween_property(p, "modulate:a", 0.0, 0.8)
	tw.tween_callback(p.queue_free)


# ---------------------------------------------------------------------------------- dialogue
func _build_dialogue() -> void:
	dialogue = PanelContainer.new()
	dialogue.theme = theme_
	dialogue.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	dialogue.position = Vector2(-560, -360)
	dialogue.custom_minimum_size = Vector2(1120, 0)
	dialogue.visible = false
	add_child(dialogue)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	dialogue.add_child(v)
	dlg_speaker = _label(v, "", 18, C_TEAL, font_b)
	dlg_text = _label(v, "", 24, C_TEXT)
	dlg_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	dlg_text.custom_minimum_size = Vector2(1080, 0)
	dlg_choices = VBoxContainer.new()
	dlg_choices.add_theme_constant_override("separation", 6)
	v.add_child(dlg_choices)


func open_dialogue(area: Interactable) -> void:
	if modal != "":
		return
	var d := DialogueRunner.load_file(area.dialogue_path)
	runner = DialogueRunner.new(d, WorldState.state)
	dlg_area = area
	if not runner.start():
		return
	modal = "dialogue"
	if area.speaker_node != null and area.speaker_node.has_method("set_talking"):
		area.speaker_node.set_talking(true)
	dialogue.visible = true
	gr.set_player_input(false)
	_render_dialogue()


func _render_dialogue() -> void:
	dlg_speaker.text = runner.speaker().to_upper()
	dlg_text.text = runner.text()
	for c in dlg_choices.get_children():
		c.queue_free()
	var ch := runner.choices()
	if ch.is_empty():
		var b := Button.new()
		b.text = "[E]  Continue"
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.pressed.connect(_dlg_continue)
		dlg_choices.add_child(b)
		b.grab_focus.call_deferred()
		return
	for i in ch.size():
		var b := Button.new()
		b.text = "%d.  %s" % [i + 1, ch[i].text]
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.pressed.connect(_dlg_choose.bind(i))
		dlg_choices.add_child(b)
		if i == 0:
			b.grab_focus.call_deferred()


func _dlg_choose(i: int) -> void:
	if runner == null:
		return
	var r := runner
	var still := r.choose(i)
	if runner != r:
		return  # an effect closed the dialogue (e.g. mission complete screen)
	if still:
		_render_dialogue()
	else:
		close_dialogue()


func _dlg_continue() -> void:
	if runner == null:
		return
	runner.acknowledge()
	close_dialogue()


func close_dialogue() -> void:
	if dlg_area != null and dlg_area.speaker_node != null and dlg_area.speaker_node.has_method("set_talking"):
		dlg_area.speaker_node.set_talking(false)
	dialogue.visible = false
	runner = null
	dlg_area = null
	modal = ""
	gr.set_player_input(true)
	_refresh()


# --------------------------------------------------------------------------- WaveOS action panel
func _build_panel() -> void:
	panel = PanelContainer.new()
	panel.theme = theme_
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.position = Vector2(-430, -300)
	panel.custom_minimum_size = Vector2(860, 0)
	panel.add_theme_stylebox_override("panel", _sb(Color(0.02, 0.05, 0.06, 0.93), Color(C_TEAL, 0.6), 1, 3, 22))
	panel.visible = false
	add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	panel.add_child(v)
	var head := HBoxContainer.new()
	v.add_child(head)
	panel_title = _label(head, "", 22, C_TEAL, font_b)
	panel_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_label(head, "WaveOS · fictional", 14, C_DIM, font_m)
	panel_info = _label(v, "", 18, C_TEXT, font_m)
	panel_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	panel_info.custom_minimum_size = Vector2(816, 0)
	panel_actions = VBoxContainer.new()
	panel_actions.add_theme_constant_override("separation", 6)
	v.add_child(panel_actions)


func open_panel(area: Interactable) -> void:
	if modal != "":
		return
	panel_area = area
	modal = "panel"
	panel.visible = true
	gr.set_player_input(false)
	_render_panel()


func _render_panel() -> void:
	if panel_area == null:
		return
	panel_title.text = panel_area.display_name.to_upper()
	panel_info.text = "\n".join(panel_area.get_info())
	for c in panel_actions.get_children():
		c.queue_free()
	var acts := panel_area.get_actions()
	for i in acts.size():
		var a: Dictionary = acts[i]
		var b := Button.new()
		var en: bool = a.get("enabled", true)
		b.text = "%d.  %s%s" % [i + 1, a.label, "" if en else "   — " + str(a.get("reason", "unavailable"))]
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.disabled = not en
		b.pressed.connect(_panel_do.bind(str(a.id)))
		panel_actions.add_child(b)
	var close := Button.new()
	close.text = "Esc.  Close"
	close.alignment = HORIZONTAL_ALIGNMENT_LEFT
	close.pressed.connect(close_panel)
	panel_actions.add_child(close)
	for c in panel_actions.get_children():
		if not (c as Button).disabled:
			(c as Button).grab_focus.call_deferred()
			break


func _panel_do(action_id: String) -> void:
	if panel_area == null:
		return
	var area := panel_area
	area.perform(action_id, gr.player)
	if action_id == "dive" or not is_instance_valid(area):
		close_panel()
		return
	_render_panel()


func close_panel() -> void:
	panel.visible = false
	panel_area = null
	modal = ""
	gr.set_player_input(true)
	_refresh()


# ------------------------------------------------------------------- cyberdeck: screen, hack view, HUD
func _build_deck_ui() -> void:
	deck_screen = DeckScreenScript.new()
	add_child(deck_screen)
	deck_screen.call("build", self, theme_, font_b, font_m)
	hack_view = HackViewScript.new()
	add_child(hack_view)
	hack_view.call("build", self, theme_, font_b, font_m)
	scan_hud = ScanHudScript.new()
	hud.add_child(scan_hud)
	hud.move_child(scan_hud, 0)
	scan_hud.call("setup", gr if gr != null else null, font_m)
	# Deck panel (bottom-right) while the cyberdeck is in hand.
	deck_panel = PanelContainer.new()
	deck_panel.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	deck_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	deck_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN  # more DAEMONs: the panel grows up, not off-screen
	deck_panel.offset_right = -40
	deck_panel.offset_bottom = -40
	deck_panel.offset_left = -600
	deck_panel.offset_top = -60
	deck_panel.custom_minimum_size = Vector2(560, 0)
	deck_panel.add_theme_stylebox_override("panel", _sb(Color(0.04, 0.02, 0.04, 0.62), Color(1.0, 0.36, 0.42, 0.5), 1, 3, 14))
	deck_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	deck_panel.visible = false
	hud.add_child(deck_panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 5)
	deck_panel.add_child(v)
	deck_title = _label(v, "", 14, Color(1.0, 0.55, 0.6), font_b)
	# Every loaded DAEMON, numbered, the selected one highlighted: nothing on the deck is hidden behind a key.
	deck_list = RichTextLabel.new()
	deck_list.bbcode_enabled = true
	deck_list.fit_content = true
	deck_list.scroll_active = false
	deck_list.autowrap_mode = TextServer.AUTOWRAP_OFF
	deck_list.custom_minimum_size = Vector2(530, 0)
	deck_list.mouse_filter = Control.MOUSE_FILTER_IGNORE
	deck_list.add_theme_font_override("normal_font", font_m)
	deck_list.add_theme_font_size_override("normal_font_size", 15)
	v.add_child(deck_list)
	deck_line = _label(v, "", 14, C_TEXT, font_m)
	deck_bar = ProgressBar.new()
	deck_bar.custom_minimum_size = Vector2(400, 8)
	deck_bar.show_percentage = false
	v.add_child(deck_bar)
	_label(v, "[R] upload  [T] / wheel / 1-%d choose  [E] jack in  [X] stow" % maxi(1, WorldState.state.deck.daemons.size()), 13, C_DIM, font_m)


func _update_deck_panel() -> void:
	var p: Player = gr.player
	deck_panel.visible = p.deck_out and modal == ""
	if not deck_panel.visible:
		return
	var d := WorldState.state.deck
	deck_title.text = "CYBERDECK · %s · %d DAEMONS LOADED" % [str(d.deck.get("name", "")).to_upper(), d.daemons.size()]
	var rows: Array[String] = []
	for i in d.daemons.size():
		var id: String = d.daemons[i]
		var st := d.stats(id)
		var ics: Array = (st.ic as Array).map(func(x: String) -> String: return d.ic_name(x))
		var row := "%d %s %-10s %-11s %d cyc · %2.0fs%s" % [i + 1, "▸" if id == d.selected else " ", st.name, st.target, st.cost, st.duration,
			("  IC " + ", ".join(ics)) if not ics.is_empty() else ""]
		var col := "#ff8c98" if id == d.selected else ("#7d868c" if d.buffer + 0.0001 < float(st.cost) else "#d8dee2")
		if d.buffer + 0.0001 < float(st.cost):
			row += "  low buffer"
		rows.append("[color=%s]%s[/color]" % [col, row])
	deck_list.text = "\n".join(rows)
	deck_line.text = "buffer %.1f / %d" % [d.buffer, int(d.buffer_max())]
	deck_bar.max_value = d.buffer_max()
	deck_bar.value = d.buffer


func open_hack(term_id: String) -> bool:
	if modal != "":
		return false
	if not hack_view.call("open", term_id):
		return false
	modal = "hack"
	gr.set_player_input(false)
	return true


func close_hack() -> void:
	if modal != "hack":
		if not WorldState.state.hack.is_empty():
			WorldState.state.hack_end()
		return
	hack_view.call("close")
	modal = ""
	gr.set_player_input(true)
	_refresh()


func _journal_bb() -> String:
	var s := WorldState.state
	var t := "[font_size=28][b]JOURNAL[/b][/font_size]   [color=#8aa]Tab to close[/color]\n\n"
	t += "[color=#6de0d2][b]%s[/b][/color]\n%s\n\n" % ["THE QUIET SIGNAL — " + s.mission.stage.replace("_", " ").to_upper(), s.mission.objective_text()]
	var hints := s.mission.hints()
	if not hints.is_empty():
		t += "[b]Ways in[/b]\n"
		for h: String in hints:
			t += "  •  %s\n" % h
		t += "\n"
	var rs := s.mission.route_summary()
	if not rs.is_empty():
		t += "[b]Route record[/b]\n"
		for r: String in rs:
			t += "  •  %s\n" % r
		t += "\n"
	t += "[b]Notes[/b]\n"
	if s.notes.is_empty():
		t += "  [color=#8aa]Nothing yet.[/color]\n"
	for n: String in s.notes:
		var nd := WorldState.note_text(n)
		t += "  [color=#f2b04a]%s[/color]\n  %s\n\n" % [nd.get("title", n), nd.get("text", "")]
	t += "\n[b]Credits[/b] %d   ·   [b]Standing[/b] %d   ·   [b]Tokens[/b] %s" % [s.credits, s.standing, ", ".join(s.tokens) if not s.tokens.is_empty() else "none"]
	return t


## Tab: the cyberdeck screen (journal, deck loadout, mobility tree, optics). `tab` -1 keeps the last tab.
func toggle_journal(tab: int = -1) -> void:
	if modal == "deck":
		deck_screen.visible = false
		modal = ""
		gr.set_player_input(true)
	elif modal == "":
		if tab >= 0:
			deck_screen.set("tab", tab)
		deck_screen.call("render")
		deck_screen.visible = true
		modal = "deck"
		gr.set_player_input(false)


# ------------------------------------------------------------------------------ pause/settings
func _build_pause() -> void:
	pause = PanelContainer.new()
	pause.theme = theme_
	pause.set_anchors_preset(Control.PRESET_CENTER)
	pause.position = Vector2(-380, -420)
	pause.custom_minimum_size = Vector2(760, 0)
	pause.visible = false
	add_child(pause)
	pause_body = VBoxContainer.new()
	pause_body.add_theme_constant_override("separation", 8)
	pause.add_child(pause_body)


func _pause_menu() -> void:
	for c in pause_body.get_children():
		c.queue_free()
	_label(pause_body, "PAUSED", 30, C_TEAL, font_b)
	for item: Array in [["Resume", toggle_pause], ["Save game", func() -> void: _save("quick")],
			["Load game", func() -> void: _load("quick")], ["Settings", _settings_menu], ["Controls", _controls_menu],
			["Restart mission", func() -> void: gr.restart_game()], ["Quit", func() -> void: get_tree().quit()]]:
		var b := Button.new()
		b.text = item[0]
		b.pressed.connect(item[1])
		pause_body.add_child(b)
	(pause_body.get_child(1) as Button).grab_focus.call_deferred()


func _save(slot: String) -> void:
	var err := SaveService.save_game(slot)
	WorldState.notify.emit("Game saved." if err == OK else "Save failed: %s" % error_string(err), "info" if err == OK else "warning")


func _load(slot: String) -> void:
	if not SaveService.has_slot(slot):
		WorldState.notify.emit("No save in slot '%s'." % slot, "warning")
		return
	toggle_pause()
	var r := SaveService.load_game(slot)
	if r.ok:
		WorldState.notify.emit("Game loaded.", "info")


func _settings_menu() -> void:
	for c in pause_body.get_children():
		c.queue_free()
	_label(pause_body, "SETTINGS", 28, C_TEAL, font_b)
	_slider("Mouse sensitivity", 0.05, 0.6, 0.01, Settings.mouse_sensitivity, func(v: float) -> void: Settings.set_option("mouse_sensitivity", v))
	_slider("Field of view (vertical)", 55.0, 85.0, 1.0, Settings.fov, func(v: float) -> void: Settings.set_option("fov", v))
	_slider("Master volume (dB)", -40.0, 6.0, 1.0, Settings.master_volume_db, func(v: float) -> void: Settings.set_option("master_volume_db", v))
	_toggle("Head bob", Settings.head_bob, func(v: bool) -> void: Settings.set_option("head_bob", v))
	_toggle("Speed FOV (wider view at speed)", Settings.speed_fov, func(v: bool) -> void: Settings.set_option("speed_fov", v))
	_toggle("Invert Y", Settings.invert_y, func(v: bool) -> void: Settings.set_option("invert_y", v))
	_toggle("Subtitles / notifications", Settings.subtitles, func(v: bool) -> void: Settings.set_option("subtitles", v))
	_toggle("Performance profile (SSR/SSIL off)", Settings.quality == "performance",
		func(v: bool) -> void: Settings.set_option("quality", "performance" if v else "quality"))
	_toggle("Rain (F6)", gr.physical_rain, func(v: bool) -> void:
		gr.physical_rain = v
		if WorldState.state.current_domain == "physical":
			gr.rig.set_rain(v)
		Settings.set_option("rain", v))
	_toggle("Daylight preset (F7)", gr.physical_preset == "daylight", func(v: bool) -> void:
		gr.physical_preset = "daylight" if v else "blue_hour"
		if WorldState.state.current_domain == "physical":
			gr.rig.apply_preset(gr.physical_preset, gr.physical_rain)
		Settings.set_option("light_preset", gr.physical_preset))
	_label(pause_body, "Motion blur and camera shake are not used.", 16, C_DIM)
	var b := Button.new()
	b.text = "Back"
	b.pressed.connect(_pause_menu)
	pause_body.add_child(b)
	b.grab_focus.call_deferred()


func _slider(label: String, mn: float, mx: float, step: float, val: float, cb: Callable) -> void:
	var h := HBoxContainer.new()
	pause_body.add_child(h)
	var l := _label(h, label, 19)
	l.custom_minimum_size = Vector2(300, 0)
	var s := HSlider.new()
	s.min_value = mn
	s.max_value = mx
	s.step = step
	s.value = val
	s.custom_minimum_size = Vector2(300, 28)
	h.add_child(s)
	var vl := _label(h, str(val), 18, C_DIM, font_m)
	s.value_changed.connect(func(v: float) -> void:
		vl.text = str(snappedf(v, step))
		cb.call(v))


func _toggle(label: String, val: bool, cb: Callable) -> void:
	var c := CheckButton.new()
	c.text = label
	c.button_pressed = val
	c.toggled.connect(cb)
	pause_body.add_child(c)


func _controls_menu() -> void:
	for c in pause_body.get_children():
		c.queue_free()
	_label(pause_body, "CONTROLS", 28, C_TEAL, font_b)
	var t := _label(pause_body, "\n".join([
		"WASD / arrows      move", "Shift              run", "Ctrl / C           crouch (quieter, harder to see)",
		"Space              jump", "Mouse              look", "E                  interact / continue",
		"1–4                dialogue & panel choices", "F                  optic scan (highlights devices, people)",
		"Q                  kinetic burst (HEAM-limited)",
		"Sprint + Ctrl      slide",
		"Space at an edge   mantle, catch and hang, or go over a rail / fence / low wall",
		"Hanging            A/D shimmy · W or Space climb up/over · S or Ctrl drop",
		"X                  cyberdeck in hand (E at a WaveOS port: jack in)",
		"R                  upload the selected DAEMON at the guard you aim at",
		"T / wheel / 1–4    with the deck out: choose a DAEMON (all loaded ones are listed)",
		"Tab                cyberdeck: journal, deck, mobility, optics", "Esc                pause",
		"F6 / F7            rain / daylight preset"] + (["F3 / F12           perf overlay / screenshot (dev)"] if Settings.dev_keys() else [])), 18, C_TEXT, font_m)
	t.custom_minimum_size = Vector2(700, 0)
	var b := Button.new()
	b.text = "Back"
	b.pressed.connect(_pause_menu)
	pause_body.add_child(b)
	b.grab_focus.call_deferred()


func toggle_pause() -> void:
	if modal == "pause":
		pause.visible = false
		modal = ""
		get_tree().paused = false
		gr.set_player_input(true)
	elif modal == "":
		modal = "pause"
		_pause_menu()
		pause.visible = true
		get_tree().paused = true
		gr.set_player_input(false)


# --------------------------------------------------------------------------- intro / complete
func _build_intro() -> void:
	intro = PanelContainer.new()
	intro.theme = theme_
	intro.set_anchors_preset(Control.PRESET_CENTER)
	intro.position = Vector2(-520, -300)
	intro.custom_minimum_size = Vector2(1040, 0)
	intro.visible = false
	add_child(intro)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	intro.add_child(v)
	_label(v, "NOEN · VELA STREET", 16, C_TEAL, font_b)
	_label(v, "The Quiet Signal", 40, C_TEXT, font_b)
	var body := _label(v, "Community relay VELA-07 has dropped Vela Street's public lanes — the clinic queue, the rent ledger, the public board — for two days. Naledi Sithole, the Noen Guild liaison, is waiting at the Bluenight Cafe.\n\nThere is more than one way in: a scoped credential, a quiet maintenance override, or a dive into the Civic Exchange. Nobody dies here; getting caught costs you your cover, not your life.", 21, C_TEXT)
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.custom_minimum_size = Vector2(990, 0)
	_label(v, "WASD move · Shift run · Ctrl crouch/slide · Space jump, grab any edge, go over rails · E interact · F scan · Q burst\nX cyberdeck · R upload DAEMON · T / wheel / 1–4 choose DAEMON · Tab deck & journal · Esc pause", 17, C_DIM, font_m)
	var b := Button.new()
	b.text = "Begin  [E]"
	b.pressed.connect(close_intro)
	v.add_child(b)


func show_intro() -> void:
	modal = "intro"
	intro.visible = true
	gr.set_player_input(false)
	(intro.get_child(0).get_child(4) as Button).grab_focus.call_deferred()


func close_intro() -> void:
	intro.visible = false
	modal = ""
	gr.set_player_input(true)


func _build_complete() -> void:
	complete = PanelContainer.new()
	complete.theme = theme_
	complete.set_anchors_preset(Control.PRESET_CENTER)
	complete.position = Vector2(-560, -360)
	complete.custom_minimum_size = Vector2(1120, 0)
	complete.visible = false
	add_child(complete)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	complete.add_child(v)
	complete_text = RichTextLabel.new()
	complete_text.bbcode_enabled = true
	complete_text.fit_content = true
	complete_text.custom_minimum_size = Vector2(1080, 0)
	v.add_child(complete_text)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	v.add_child(h)
	var b1 := Button.new()
	b1.text = "Keep exploring"
	b1.pressed.connect(func() -> void:
		complete.visible = false
		modal = ""
		gr.set_player_input(true))
	h.add_child(b1)
	var b2 := Button.new()
	b2.text = "Restart mission"
	b2.pressed.connect(func() -> void: gr.restart_game())
	h.add_child(b2)


func mission_summary_bb() -> String:
	var s := WorldState.state
	var m := s.mission
	var opt: Dictionary = m.data.get("report_options", {}).get(m.report_choice, {})
	var t := "[font_size=18][color=#6de0d2][b]CONTRACT CLOSED[/b][/color][/font_size]\n[font_size=40][b]The Quiet Signal[/b][/font_size]\n\n"
	t += "[b]Report filed:[/b] %s\n[i]%s[/i]\n\n" % [opt.get("label", m.report_choice), opt.get("outcome", "")]
	t += "[b]How you did it[/b]\n"
	for r: String in m.route_summary():
		t += "  •  %s\n" % r
	t += "\n[b]Flags[/b]   authorised: %s · unnoticed: %s · digital: %s · alarm triggered: %s\n" % [
		_yn(m.route_flags.authorized), _yn(m.unnoticed()), _yn(m.route_flags.digital), _yn(m.route_flags.alarm_triggered)]
	t += "[b]Reward[/b]   +%d credits · standing %d\n" % [int(m.data.get("reward", {}).get("credits", 0)), s.standing]
	return t


func _yn(b: bool) -> String:
	return "yes" if b else "no"


func show_mission_complete() -> void:
	complete_text.text = mission_summary_bb()
	if modal == "dialogue":
		close_dialogue()
	modal = "complete"
	complete.visible = true
	gr.set_player_input(false)


# ------------------------------------------------------------------------------------- fade
func _build_fade() -> void:
	fade = ColorRect.new()
	fade.color = Color(0.01, 0.02, 0.03, 0.0)
	_full(fade)
	add_child(fade)
	fade_label = Label.new()
	fade_label.set_anchors_preset(Control.PRESET_CENTER)
	fade_label.position = Vector2(-500, -20)
	fade_label.size = Vector2(1000, 40)
	fade_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	fade_label.add_theme_font_override("font", font_b)
	fade_label.add_theme_font_size_override("font_size", 26)
	fade_label.add_theme_color_override("font_color", C_TEAL)
	fade_label.modulate.a = 0.0
	add_child(fade_label)


func fade_out(t: float, caption: String = "") -> void:
	fade_label.text = caption
	var tw := create_tween().set_parallel(true)
	tw.tween_property(fade, "color:a", 1.0, t)
	tw.tween_property(fade_label, "modulate:a", 1.0, t)
	await tw.finished


func fade_in(t: float) -> void:
	var tw := create_tween().set_parallel(true)
	tw.tween_property(fade, "color:a", 0.0, t)
	tw.tween_property(fade_label, "modulate:a", 0.0, t * 0.6)
	await tw.finished


func set_hud_visible(v: bool) -> void:
	hud.visible = v


# -------------------------------------------------------------------------------------- input
func _input(event: InputEvent) -> void:
	if gr == null or not (event is InputEventKey or event is InputEventMouseButton):
		return
	if not event.is_pressed() or event.is_echo():
		return
	match modal:
		"dialogue":
			for i in 4:
				if event.is_action_pressed("dialogue_%d" % (i + 1)):
					if runner != null and not runner.choices().is_empty():
						_dlg_choose(i)
					get_viewport().set_input_as_handled()
					return
			if event.is_action_pressed("interact") and runner != null and runner.choices().is_empty():
				_dlg_continue()
				get_viewport().set_input_as_handled()
			elif event.is_action_pressed("pause"):
				close_dialogue()
				get_viewport().set_input_as_handled()
		"panel":
			for i in 4:
				if event.is_action_pressed("dialogue_%d" % (i + 1)):
					var acts := panel_area.get_actions()
					if i < acts.size() and acts[i].get("enabled", true):
						_panel_do(str(acts[i].id))
					get_viewport().set_input_as_handled()
					return
			if event.is_action_pressed("pause") or event.is_action_pressed("interact"):
				close_panel()
				get_viewport().set_input_as_handled()
		"deck":
			if event.is_action_pressed("journal") or event.is_action_pressed("pause"):
				toggle_journal()
				get_viewport().set_input_as_handled()
			elif event.is_action_pressed("move_left") or event.is_action_pressed("move_right"):
				deck_screen.call("set_tab", int(deck_screen.get("tab")) + (1 if event.is_action_pressed("move_right") else -1))
				get_viewport().set_input_as_handled()
		"hack":
			for i in 4:
				if event.is_action_pressed("dialogue_%d" % (i + 1)):
					var ids: Array = hack_view.call("action_ids")
					if i < ids.size() and ids[i].enabled:
						hack_view.call("do_action", str(ids[i].id))
					get_viewport().set_input_as_handled()
					return
			if event.is_action_pressed("pause") or event.is_action_pressed("interact"):
				close_hack()
				get_viewport().set_input_as_handled()
		"pause":
			if event.is_action_pressed("pause"):
				toggle_pause()
				get_viewport().set_input_as_handled()
		"intro":
			if event.is_action_pressed("interact") or event.is_action_pressed("ui_accept"):
				close_intro()
				get_viewport().set_input_as_handled()
		"":
			if event.is_action_pressed("dev_perf") and Settings.dev_keys():
				set_perf(not perf_on)
				get_viewport().set_input_as_handled()
			elif event.is_action_pressed("journal"):
				toggle_journal()
				get_viewport().set_input_as_handled()
			elif event.is_action_pressed("pause"):
				toggle_pause()
				get_viewport().set_input_as_handled()
