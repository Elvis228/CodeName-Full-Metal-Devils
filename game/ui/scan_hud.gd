extends Control
## World-space HUD overlays drawn in screen space: optic scan contacts (brackets, labels, tier-3 details and network
## link lines, from player/optic_scan.gd) and the cyberdeck's DAEMON reticle (target bracket + upload ring).
## Never takes mouse input (a captured cursor sits at the screen centre).

const C_DEVICE := Color(0.35, 1.0, 0.9)
const C_PERSON := Color(1.0, 0.72, 0.3)
const C_EVIDENCE := Color(1.0, 0.86, 0.35)
const C_DAEMON := Color(1.0, 0.36, 0.42)

var gr: Node
var font: Font


func setup(root: Node, f: Font) -> void:
	gr = root
	font = f
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(_dt: float) -> void:
	queue_redraw()


func _draw() -> void:
	if gr == null or gr.get("player") == null:
		return
	var p: Player = gr.player
	var cam := p.cam
	if cam == null or not cam.current:
		return
	_draw_scan(p, cam)
	if p.deck_out:
		_draw_daemon(p, cam)


func _kind_color(kind: String) -> Color:
	match kind:
		"person":
			return C_PERSON
		"evidence":
			return C_EVIDENCE
	return C_DEVICE


func _draw_scan(p: Player, cam: Camera3D) -> void:
	var sc := p.scan
	if sc == null or not sc.active:
		return
	var pts := {}
	var used: Array[Rect2] = []
	var view := Rect2(Vector2.ZERO, get_viewport_rect().size)
	for i in sc.contacts.size():
		var c: Dictionary = sc.contacts[i]
		if not c.revealed or not is_instance_valid(c.node):
			continue
		var w := sc.anchor_of(c)
		if cam.is_position_behind(w):
			continue
		var sp := cam.unproject_position(w)
		pts[i] = sp
		var col := _kind_color(c.kind)
		if c.occluded:
			col.a = 0.6
		var pop := clampf((sc.t - float(c.appear)) / 0.22, 0.0, 1.0)
		var sz := clampf(300.0 / maxf(float(c.dist), 1.0), 12.0, 44.0) * lerpf(1.8, 1.0, pop)
		_brackets(sp, sz, col, 2.0 if not c.occluded else 1.4)
		var txt: String = c.label
		if c.occluded:
			txt += "  ◌"
		# Labels never sit on top of each other: step down until the line is free.
		var lp := sp + Vector2(sz + 6, -3)
		var lines := 2 if str(c.detail) != "" else 1
		var lw := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
		var r := Rect2(lp - Vector2(0, 14), Vector2(lw, 18 * lines))
		for k in 6:
			var hit := false
			for u in used:
				if u.intersects(r):
					hit = true
					break
			if not hit:
				break
			r.position.y += 19
		used.append(r)
		lp.y = r.position.y + 14
		_text(lp, txt, 15, Color(col, col.a * pop))
		if str(c.detail) != "":
			_text(lp + Vector2(0, 18), str(c.detail), 13, Color(0.8, 0.9, 0.95, 0.85 * pop))
	for l: Array in sc.links:
		if pts.has(l[0]) and pts.has(l[1]) and view.has_point(pts[l[0]]) and view.has_point(pts[l[1]]):
			_dashed(pts[l[0]], pts[l[1]], Color(C_DEVICE, 0.45))


## HUD text with a dark outline so it reads over bright signs and lit walls.
func _text(pos: Vector2, txt: String, size: int, col: Color) -> void:
	draw_string_outline(font, pos, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 5, Color(0.0, 0.03, 0.04, 0.8 * col.a))
	draw_string(font, pos, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)


func _brackets(c: Vector2, s: float, col: Color, w: float) -> void:
	var L := s * 0.45
	for sx in [-1.0, 1.0]:
		for sy in [-1.0, 1.0]:
			var corner := c + Vector2(sx * s, sy * s)
			draw_line(corner, corner - Vector2(sx * L, 0), col, w, true)
			draw_line(corner, corner - Vector2(0, sy * L), col, w, true)


func _dashed(a: Vector2, b: Vector2, col: Color) -> void:
	var len := a.distance_to(b)
	var n := int(len / 12.0)
	for i in n:
		if i % 2 == 0:
			draw_line(a.lerp(b, float(i) / n), a.lerp(b, float(i + 1) / n), col, 1.5, true)


func _draw_daemon(p: Player, cam: Camera3D) -> void:
	var centre := get_viewport_rect().size * 0.5
	var d := WorldState.state.deck
	var tgt: Node3D = p.upload.get("target", p.daemon_target) if not p.upload.is_empty() else p.daemon_target
	if tgt != null and is_instance_valid(tgt):
		var w := tgt.global_position + Vector3(0, 1.35, 0)
		if not cam.is_position_behind(w):
			var sp := cam.unproject_position(w)
			var dist := w.distance_to(cam.global_position)
			var s := clampf(520.0 / maxf(dist, 1.0), 22.0, 70.0)
			_brackets(sp, s, C_DAEMON, 2.2)
			var name := d.daemon_name(str(p.upload.get("daemon", d.selected)))
			# The label sits under the upload ring (radius s * 1.25), so the ring never crosses it.
			var lp := sp + Vector2(-s, s * 1.25 + 22.0)
			if p.upload.is_empty():
				var nxt := d.daemons[posmod(d.daemons.find(d.selected) + 1, d.daemons.size())] if d.daemons.size() > 1 else ""
				_text(lp, "%s · [R] upload%s" % [name, ("   [T] → " + d.daemon_name(nxt)) if nxt != "" else ""], 15, C_DAEMON)
			else:
				var f := clampf(float(p.upload.t) / maxf(float(p.upload.need), 0.01), 0.0, 1.0)
				draw_arc(sp, s * 1.25, -PI * 0.5, -PI * 0.5 + TAU * f, 48, C_DAEMON, 3.0, true)
				_text(lp, "UPLOADING %s  %d%%" % [name, int(f * 100.0)], 15, C_DAEMON)
	elif p.daemon_refusal != "":
		_text(centre + Vector2(-140, 34), p.daemon_refusal, 14, Color(0.95, 0.68, 0.22, 0.9))
	# Reticle ring while the deck is out: the DAEMON aim cone.
	draw_arc(centre, 26.0, 0, TAU, 40, Color(C_DAEMON, 0.35), 1.2, true)
