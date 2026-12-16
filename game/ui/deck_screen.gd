extends PanelContainer
## The cyberdeck screen (Tab): the deck is the Diver's backpack. Tabs:
##   JOURNAL  — objective, ways in, route record, notes, credits/tokens (the v0.1 journal)
##   DECK     — DAEMONs, IC (Intrusion Commands, said "ice") slotted per DAEMON, buffer
##   MOBILITY — spend mobility points on the parkour tree (data/mobility_tree.json)
##   OPTICS   — ocular firmware tiers for the optic scan; license the next tier with credits
## Rules live in DeckModel / MobilityModel / GameState; this screen renders and forwards choices.

const TABS := ["JOURNAL", "DECK", "MOBILITY", "OPTICS"]
const C_TEAL := Color(0.42, 0.88, 0.82)
const C_DIM := Color(0.62, 0.68, 0.72)
const C_TEXT := Color(0.9, 0.92, 0.94)

var ui: Node
var tab: int = 0
var tab_buttons: Array[Button] = []
var body: VBoxContainer
var scroll: ScrollContainer
var font_b: Font
var font_m: Font


func build(ui_root: Node, theme_: Theme, fb: Font, fm: Font) -> void:
	ui = ui_root
	theme = theme_
	font_b = fb
	font_m = fm
	# Built while already in the tree: set offsets, not position (position would be read as absolute).
	set_anchors_preset(Control.PRESET_CENTER)
	offset_left = -580
	offset_top = -410
	offset_right = 580
	offset_bottom = 410
	custom_minimum_size = Vector2(1160, 800)
	visible = false
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	add_child(v)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	v.add_child(head)
	for i in TABS.size():
		var b := Button.new()
		b.text = "  %s  " % TABS[i]
		b.toggle_mode = true
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(set_tab.bind(i))
		head.add_child(b)
		tab_buttons.append(b)
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(sp)
	var hint := Label.new()
	hint.text = "A / D switch tab · Tab or Esc close"
	hint.add_theme_font_override("font", fm)
	hint.add_theme_font_size_override("font_size", 14)
	hint.add_theme_color_override("font_color", C_DIM)
	head.add_child(hint)
	scroll = ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(1110, 700)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(scroll)
	body = VBoxContainer.new()
	body.add_theme_constant_override("separation", 8)
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(body)
	WorldState.state_changed.connect(func() -> void:
		if visible:
			render())


func set_tab(i: int) -> void:
	tab = posmod(i, TABS.size())
	render()


func render() -> void:
	for i in tab_buttons.size():
		tab_buttons[i].button_pressed = i == tab
	for c in body.get_children():
		body.remove_child(c)
		c.queue_free()
	match TABS[tab]:
		"JOURNAL":
			_text(ui.call("_journal_bb"))
		"DECK":
			_render_deck()
		"MOBILITY":
			_render_mobility()
		"OPTICS":
			_render_optics()


func _text(bb: String) -> RichTextLabel:
	var r := RichTextLabel.new()
	r.bbcode_enabled = true
	r.fit_content = true
	r.scroll_active = false
	r.custom_minimum_size = Vector2(1080, 0)
	r.text = bb
	body.add_child(r)
	return r


func _row() -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	body.add_child(h)
	return h


func _btn(parent: Control, text: String, enabled: bool, cb: Callable, pressed: bool = false) -> Button:
	var b := Button.new()
	b.text = text
	b.disabled = not enabled
	b.focus_mode = Control.FOCUS_NONE
	if pressed:
		b.toggle_mode = true
		b.button_pressed = true
	b.pressed.connect(cb)
	parent.add_child(b)
	return b


# ------------------------------------------------------------------------------------------------ DECK
func _render_deck() -> void:
	var d := WorldState.state.deck
	_text("[font_size=26][b]%s[/b][/font_size]\n[color=#9ab]%s[/color]\n\nBuffer [b]%.1f / %d[/b] cycles (refills %.2f/s)   ·   IC slots per DAEMON: %d\nWith the deck in hand ([b]X[/b]): aim at a security guard and hold the reticle on them — [b]R[/b] uploads the selected DAEMON; [b]T[/b], the mouse wheel or [b]1–4[/b] choose which. At a WaveOS port, [b]E[/b] jacks into its local domain." % [
		d.deck.get("name", "Cyberdeck"), d.deck.get("desc", ""), d.buffer, int(d.buffer_max()), float(d.deck.get("buffer_regen", 0.0)), d.ic_slots()])
	_text("[b]DAEMONS[/b]  [color=#9ab]non-lethal: they disrupt implants for seconds and never harm the person[/color]")
	for id: String in d.daemons:
		var st := d.stats(id)
		var def: Dictionary = d.daemon_defs.get(id, {})
		var h := _row()
		_btn(h, "▸ SELECTED" if d.selected == id else "Select", d.selected != id, func() -> void:
			d.selected = id
			d.changed.emit()
			render(), d.selected == id)
		var info := RichTextLabel.new()
		info.bbcode_enabled = true
		info.fit_content = true
		info.scroll_active = false
		info.custom_minimum_size = Vector2(900, 0)
		info.text = "[color=#6de0d2][b]%s[/b][/color] · %s implant · %.1fs · upload %.1fs · %d cycles · %.0f m%s\n[color=#9ab]%s[/color]" % [
			st.name, st.target, st.duration, st.upload, st.cost, st.range, " · [color=#f2b04a]GHOST[/color]" if st.quiet else "", def.get("desc", "")]
		h.add_child(info)
		var ic_row := _row()
		var lab := Label.new()
		lab.text = "      IC slot: "
		lab.add_theme_color_override("font_color", C_DIM)
		ic_row.add_child(lab)
		for ic: String in d.ic_owned:
			var holder := d.ic_holder(ic)
			var here := holder == id
			var txt := d.ic_name(ic) + ("  (on %s)" % d.daemon_name(holder) if holder != "" and not here else "")
			_btn(ic_row, txt, true, func() -> void:
				if here:
					d.unslot_ic(id, ic)
				else:
					var r := d.slot_ic(id, ic)
					if not r.ok and r.reason == "full" and (d.loadout[id] as Array).size() == 1:
						d.unslot_ic(id, str(d.loadout[id][0]))  # one-slot deck: swap
						r = d.slot_ic(id, ic)
					if not r.ok:
						WorldState.notify.emit("IC slots full on %s — remove one first" % d.daemon_name(id) if r.reason == "full" else "Can't slot that IC (%s)" % r.reason, "warning")
				render(), here)
	var t := "\n[b]INTRUSION COMMANDS (IC)[/b]  [color=#9ab]modifiers you slot into a DAEMON — one per DAEMON on this deck[/color]\n"
	for ic: String in d.ic_owned:
		t += "  [color=#f2b04a]%s[/color] — %s\n" % [d.ic_name(ic), d.ic_defs.get(ic, {}).get("desc", "")]
	_text(t)


# -------------------------------------------------------------------------------------------- MOBILITY
func _render_mobility() -> void:
	var m := WorldState.state.mobility
	_text("[font_size=26][b]MOBILITY[/b][/font_size]   points: [b][color=#6de0d2]%d[/color][/b]   [color=#9ab]earn points by advancing the contract[/color]%s" % [m.points, "   [color=#f2b04a](dev: all unlocked)[/color]" if m.grant_all else ""])
	var t := "[b]INNATE[/b]\n"
	for s: Dictionary in m.innate_defs:
		t += "  [color=#6de0d2]%s[/color] — %s\n" % [s.get("name", s.id), s.get("desc", "")]
	_text(t)
	for br: Dictionary in m.branches:
		_text("[b]%s[/b]" % br.get("name", br.id))
		for id: String in m.order:
			var s: Dictionary = m.defs[id]
			if str(s.get("branch", "")) != str(br.id):
				continue
			var h := _row()
			var owned := m.unlocked.has(id)
			var cu := m.can_unlock(id)
			var label := "✓ Learned"
			if not owned:
				label = "Unlock · %d pt%s" % [int(s.get("cost", 1)), "" if int(s.get("cost", 1)) == 1 else "s"]
				if not cu.ok:
					var why := str(cu.reason)
					if why.begins_with("requires:"):
						why = "needs " + m.skill_name(why.substr(9))
					elif why == "points":
						why = "%d pt%s needed" % [int(s.get("cost", 1)), "" if int(s.get("cost", 1)) == 1 else "s"]
					label += " — " + why
			var b := _btn(h, label, not owned and cu.ok, func() -> void:
				var r := m.unlock(id)
				if r.ok:
					WorldState.notify.emit("Mobility: %s learned" % m.skill_name(id), "aug")
				render(), owned)
			b.custom_minimum_size = Vector2(270, 0)
			var info := RichTextLabel.new()
			info.bbcode_enabled = true
			info.fit_content = true
			info.scroll_active = false
			info.custom_minimum_size = Vector2(800, 0)
			info.text = "[color=%s][b]%s[/b][/color]   [color=#9ab]%s[/color]" % ["#6de0d2" if owned else "#dde", s.get("name", id), s.get("desc", "")]
			h.add_child(info)


# ---------------------------------------------------------------------------------------------- OPTICS
func _render_optics() -> void:
	var s := WorldState.state
	var d := s.deck
	var o := d.optics()
	_text("[font_size=26][b]OCULAR FIRMWARE[/b][/font_size]   [color=#9ab]the optic scan (F) is your implant: what it shows depends on this firmware[/color]\nInstalled: [b][color=#6de0d2]%s[/color][/b]   ·   credits: [b]%d[/b]" % [o.get("name", "—"), s.credits])
	var t := ""
	for tier: Dictionary in d.optics_tiers:
		var cur := int(tier.tier) == d.optics_tier
		var feats: Array[String] = ["%.0f m" % float(tier.range), "%.0fs" % float(tier.duration), "recharge %.0fs" % float(tier.cooldown)]
		if tier.get("people", false):
			feats.append("people")
		if tier.get("xray", false):
			feats.append("through walls")
		if tier.get("details", false):
			feats.append("details")
		if tier.get("links", false):
			feats.append("network links")
		t += "%s [b]%s[/b] — %s\n    [color=#9ab]%s[/color]%s\n" % ["▸" if cur else "  ", tier.get("name", ""), " · ".join(feats), tier.get("desc", ""),
			("   [color=#f2b04a]%d cr[/color]" % int(tier.get("price", 0))) if int(tier.tier) > d.optics_tier else ""]
	_text(t)
	var nx := d.next_optics()
	if not nx.is_empty():
		var h := _row()
		var price := int(nx.get("price", 0))
		_btn(h, "License %s — %d cr%s" % [nx.get("name", ""), price, "" if s.credits >= price else "  (not enough credits)"], s.credits >= price, func() -> void:
			s.buy_optics()
			render())
	else:
		_text("[color=#9ab]Top firmware installed.[/color]")
