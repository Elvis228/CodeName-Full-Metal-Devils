extends Node3D
## WaveOS terminal (fictional). Modes: "access" (door panel; token presentation), "relay" (console;
## diagnostics/log) and "control" (yard controller: floodlight, PA horn, CCTV). Shows device identity, permission
## state, linked device state and action feedback. Terminals with a local domain advertise a deck port: with the
## cyberdeck in hand the player jacks in (ui/hack_view.gd, GameState.hack_*).


var id: String = ""
var node_id: String = ""
var mode: String = "access"
var lock_id: String = ""
var screen: ScreenDisplay
var spill: OmniLight3D
var area: Interactable
var last_feedback: String = ""

const TEAL := Color(0.42, 0.88, 0.82)
const AMBER := Color(0.95, 0.68, 0.22)
const RED := Color(0.95, 0.32, 0.25)


func setup(d: Dictionary, k: KitBuilder) -> void:
	id = str(d.id)
	node_id = str(d.get("node", id))
	mode = str(d.get("mode", "access"))
	lock_id = str(d.get("lock", ""))
	k.place("terminal_wall", Vector3.ZERO, 0, {"M_housing": "housing_grey", "M_conduit": "metal_dark"}, self)
	EntityFactory.solid(self, Vector3(0.56, 0.84, 0.14), Vector3(0, 0.42, 0.06), false)
	screen = ScreenDisplay.new()
	add_child(screen)
	screen.setup(Vector2(0.40, 0.30), Vector2i(480, 360), 1.6)
	screen.position = Vector3(0, 0.52, 0.130)
	# Screen spill: a little light the colour of the screen state, so the panel reads in dark corners.
	spill = OmniLight3D.new()
	spill.position = Vector3(0, 0.55, 0.4)
	spill.light_energy = 0.45
	spill.omni_range = 1.8
	spill.light_specular = 0.0  # no glint on the glossy screen it lights
	add_child(spill)
	area = Interactable.new()
	add_child(area)
	area.setup(id, WorldState.state.network.label(node_id), Vector3(0.8, 1.0, 0.9), Vector3(0, 0.45, 0.45))
	area.uses_panel = true
	area.net_node = node_id
	area.prompt_fn = func() -> String: return "Use " + WorldState.state.network.label(node_id)
	area.scan_detail_fn = func() -> String:
		var dom := WorldState.state.network.domain_of(node_id)
		if dom.is_empty():
			return "no domain port"
		return "%s · %s · deck port open" % [dom.get("name", "local domain"), "SECURED" if dom.get("secured", false) else "open"]
	area.actions_fn = _actions
	area.info_fn = info_lines
	area.perform_fn = _perform
	area.scan_fn = func() -> String:
		var n := WorldState.state.network
		if mode == "access":
			return "WaveOS A-01 · scope annex.service · lock %s" % ("ENGAGED" if n.is_locked(lock_id) else "released")
		if mode == "control":
			return "WaveOS Y-03 · yard controller · flood %s" % ("ON" if n.light_on("light.yard_flood") else "OFF")
		return "WaveOS R-07 · relay console"
	WorldState.state_changed.connect(_refresh)
	_refresh()


func _lock_text() -> String:
	var n := WorldState.state.network
	if lock_id == "":
		return "—"
	if not n.is_powered(lock_id):
		return "RELEASED · circuit isolated (fail-safe)"
	if n.is_authorized(lock_id):
		return "RELEASED · authorised service access"
	if n.is_overridden(lock_id):
		return "RELEASED · service session (unlogged)"
	return "ENGAGED"


func _relay_text() -> String:
	var s := WorldState.state
	match s.network.relay_state(GameState.RELAY_ID):
		"online":
			return "ONLINE · public lanes carrying"
		"fault":
			return "FAULT · public traffic dropped"
		_:
			return "NO POWER"


func info_lines() -> Array:
	var s := WorldState.state
	var lines: Array = ["DEVICE   %s" % s.network.label(node_id), "NODE     %s" % node_id]
	if mode == "access":
		lines.append("LOCK     %s" % _lock_text())
		var cred := "none presented"
		if s.network.is_authorized(lock_id):
			cred = "scoped token accepted (annex.service)"
		elif s.network.best_token_for(lock_id, s.tokens) != "":
			cred = "token available — not yet presented"
		lines.append("CREDENTIAL  %s" % cred)
	if mode == "control":
		lines.append("FLOOD    %s" % ("ON · yard lit" if s.network.light_on("light.yard_flood") else "OFF"))
		lines.append("PA HORN  idle")
		lines.append("CCTV     recording · local loop to annex")
	else:
		lines.append("RELAY    VELA-07 %s" % _relay_text())
		var p := s.puzzle
		lines.append("LANES    A %s · B %s · C %s" % [p.lane_name(0), p.lane_name(1), p.lane_name(2)])
	var dom := s.network.domain_of(node_id)
	if not dom.is_empty():
		lines.append("PORT     %s · %s — hold your deck [X] to jack in" % [dom.get("name", "local domain"), "secured" if dom.get("secured", false) else "open"])
	if mode == "relay":
		lines.append("DOMAIN   Civic Exchange %s" % s.network.domain_state(GameState.DOMAIN_ID).to_upper())
		lines.append("LOG      MW-2207-14 lane B isolated for firmware flash")
		lines.append("LOG      %s" % ("lane table restored to charter" if s.network.is_restored(GameState.RELAY_ID) else "no revert recorded"))
	if s.network.alarm_level > 0:
		lines.append("SECURITY  ALARM LEVEL %d" % s.network.alarm_level)
	if last_feedback != "":
		lines.append("> " + last_feedback)
	return lines


func _actions() -> Array:
	var s := WorldState.state
	var out: Array = []
	if mode == "access":
		var tok := s.network.best_token_for(lock_id, s.tokens)
		var authed := s.network.is_authorized(lock_id)
		out.append({"id": "present", "label": "Present service token", "enabled": tok != "" and not authed,
			"reason": "Already authorised" if authed else "No credential with annex.service scope"})
		var can_query := false
		for t in s.tokens:
			if s.network.token_scopes(t).has("relay.inspect"):
				can_query = true
		out.append({"id": "query", "label": "Query relay VELA-07 diagnostics", "enabled": can_query, "reason": "Permission denied — relay.inspect scope required"})
	elif mode == "control":
		out.append({"id": "status", "label": "Read device status", "enabled": true})
		out.append({"id": "maint", "label": "Maintenance login", "enabled": false, "reason": "No yard.maint credential"})
	else:
		out.append({"id": "diagnose", "label": "Run relay diagnostics", "enabled": true})
	return out


func _perform(a: String, _actor: Node) -> Dictionary:
	var s := WorldState.state
	var r := {"ok": false, "message": ""}
	match a:
		"present":
			var res := s.authorize_lock(lock_id)
			if res.ok:
				r = {"ok": true, "message": "Credential accepted — front maglock released for service."}
			else:
				r = {"ok": false, "message": "Credential refused (%s)." % res.reason}
		"status":
			r = {"ok": true, "message": "Y-03: floodlight %s · PA idle · CCTV recording." % ("ON" if s.network.light_on("light.yard_flood") else "OFF")}
		"query", "diagnose":
			var i := s.inspect_relay()
			r = {"ok": true, "message": "VELA-07: " + str(i.summary)}
	last_feedback = r.message
	_refresh()
	return r


func _refresh() -> void:
	var s := WorldState.state
	var accent := TEAL
	if s.network.alarm_level > 0:
		accent = RED
	elif mode == "control":
		accent = TEAL if s.network.light_on("light.yard_flood") else AMBER
	elif s.network.relay_state(GameState.RELAY_ID) != "online" or (mode == "access" and s.network.is_locked(lock_id)):
		accent = AMBER
	var title := "WaveOS · %s" % {"access": "ACCESS A-01", "control": "YARD CONTROL Y-03"}.get(mode, "RELAY CONSOLE R-07")
	var lines := info_lines().slice(2)
	screen.set_content(title, lines, "fictional local network · offline", accent)
	spill.light_color = accent.lerp(Color.WHITE, 0.3)
