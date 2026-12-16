extends Node
## Dev harness (only created when user args ask for it):
##   --capture-suite[=01,02,...]  render the evidence cameras through the real renderer
##   --benchmark                  fixed camera route, raw frame-time CSV + summary JSON
##   --benchmark-segment=street_cafe runs only the street/cafe leg at its usual speed
##   --autoplay=<route>           drive a mission route through the real level (see route_runner.gd)
## Common: --artifact-dir=<dir> --build-id=<id> --seed=<n> --profile=<quality|performance> --frames=<settle>
## Captures read the real viewport after RenderingServer.frame_post_draw and reject black/uniform frames.

const DeepSeaS := preload("res://deep_sea/deep_sea_domain.gd")

var gr: Node
var out_dir: String = ""
var build_id: String = ""
var allow_input: bool = false
var exit_code: int = 0
var lab: Node3D
var _frame_times: PackedFloat64Array = PackedFloat64Array()
var _last_us: int = 0
var _recording: bool = false
var _seg_name: String = ""
var _seg_of_frame: PackedStringArray = PackedStringArray()
var _counters: Array = []
var _render_viewport := RID()
var _render_counters: Array[PackedFloat64Array] = []


func _ready() -> void:
	gr = get_parent()
	Settings.head_bob = false
	build_id = str(Settings.arg("build-id", "dev"))
	out_dir = str(Settings.arg("artifact-dir", ProjectSettings.globalize_path("user://artifacts/" + build_id)))
	DirAccess.make_dir_recursive_absolute(out_dir.path_join("logs"))
	var ud := FileAccess.open(out_dir.path_join("logs/user_data_dir.txt"), FileAccess.WRITE)  # lets benchmark.sh find the shader cache
	ud.store_string(OS.get_user_data_dir())
	ud.close()
	seed(int(Settings.arg("seed", "2207")))
	_run.call_deferred()


func _run() -> void:
	for i in 6:
		await get_tree().physics_frame
	if WorldState.has_meta("restart_probe"):  # second half of the "restart" route, after the scene reload
		var fr: Object = load("res://core/route_runner.gd").new()
		exit_code = await fr.call("finish_restart", self)
	elif Settings.has_arg("capture-suite"):
		await capture_suite()
	elif Settings.has_arg("benchmark"):
		await benchmark()
	elif Settings.has_arg("autoplay"):
		var rr: Object = load("res://core/route_runner.gd").new()
		exit_code = await rr.call("run", self, str(Settings.arg("autoplay")))
		if exit_code < 0:
			return  # Restart was pressed: this scene is being freed and the reloaded one reports
	elif Settings.has_arg("stress"):
		var sr: Object = load("res://core/route_runner.gd").new()
		exit_code = await sr.call("stress", self)
	print("DevHarness done, exit %d" % exit_code)
	DirAccess.make_dir_recursive_absolute(out_dir.path_join("logs"))
	var ef := FileAccess.open(out_dir.path_join("logs/harness_exit.txt"), FileAccess.WRITE)
	ef.store_string(str(exit_code))
	ef.close()
	get_tree().quit(exit_code)


func _process(_dt: float) -> void:
	# Wall-clock interval between frames. Not `delta`: Godot caps the process delta at
	# max_physics_steps_per_frame / physics_ticks (133 ms), which hides slow frames.
	var now := Time.get_ticks_usec()
	if _recording and _last_us > 0:
		_frame_times.append((now - _last_us) / 1e6)
		_seg_of_frame.append(_seg_name)
		_counters.append([int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
			int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)),
			int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME))])
		if _render_viewport.is_valid():
			var sample := PackedFloat64Array()
			for pass_type in [RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE,
					RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_CANVAS]:
				sample.append(RenderingServer.viewport_get_render_info(_render_viewport, pass_type,
					RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME))
				sample.append(RenderingServer.viewport_get_render_info(_render_viewport, pass_type,
					RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME))
			sample.append(RenderingServer.viewport_get_measured_render_time_cpu(_render_viewport))
			sample.append(RenderingServer.viewport_get_measured_render_time_gpu(_render_viewport))
			var camera_position := get_viewport().get_camera_3d().global_position
			sample.append(camera_position.x)
			sample.append(camera_position.z)
			_render_counters.append(sample)
	_last_us = now


# ------------------------------------------------------------------------------------ helpers
func reset_state() -> void:
	var p: Player = gr.player
	if WorldState.state.current_domain != "physical":
		gr._set_world_active(gr.domain, false)
		gr._set_world_active(gr.street, true)
		gr.domain.call("on_exit")
	WorldState.new_game()
	WorldState.state_changed.emit()
	for g in get_tree().get_nodes_in_group("guards"):
		g.call("reset_to_patrol")
	p.input_enabled = false
	p.update_crouch(false, 0.0)
	p.reset_motion()
	p.set_deck_out(false)
	p.scan.stop()
	if gr.ui != null:
		gr.ui.close_hack()
		if gr.ui.modal == "deck":
			gr.ui.toggle_journal()
	Settings.user_args.erase("show-arm")
	if gr.ui != null:
		for c in gr.ui.notes_box.get_children():
			c.queue_free()


func entity(id: String) -> Node:
	for n in get_tree().get_nodes_in_group("interactables"):
		var ia := n as Interactable
		if ia.entity_id == id:
			return ia
	return null


func entity_node(id: String) -> Node:
	var ia := entity(id)
	return ia.get_parent() if ia != null else null


func frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func wait_s(t: float) -> void:
	await get_tree().create_timer(t, true, true).timeout


func renderer_info() -> Dictionary:
	return {
		"rendering_method": str(ProjectSettings.get_setting("rendering/renderer/rendering_method")),
		"driver": RenderingServer.get_current_rendering_driver_name(),
		"adapter": RenderingServer.get_video_adapter_name(),
		"vendor": RenderingServer.get_video_adapter_vendor(),
		"api_version": RenderingServer.get_video_adapter_api_version(),
		"godot": Engine.get_version_info().string,
		"os": OS.get_name(),
		"cpu": OS.get_processor_name(),
		"cpu_threads": OS.get_processor_count(),
		"profile": str(Settings.arg("profile", Settings.quality)),  # effective profile, as LightingRig applies it
		"msaa_3d": get_viewport().msaa_3d,
		"scaling_3d_scale": get_viewport().scaling_3d_scale,
		"window": [DisplayServer.window_get_size().x, DisplayServer.window_get_size().y],
		"display_server": DisplayServer.get_name(),
	}


func write_json(path: String, d: Variant) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(JSON.stringify(d, "  "))
	f.close()


# ------------------------------------------------------------------------------------ captures
func _shots() -> Array:
	var street: Node3D = gr.street
	var M := func(n: String) -> Array:
		var m: Marker3D = street.markers[n]
		return [m.global_position, m.global_position - m.global_transform.basis.z * 10.0]
	return [
		{"id": "01_street_day", "preset": "daylight", "rain": false, "cam": M.call("street_main"), "hud": false},
		{"id": "02_street_wet", "preset": "blue_hour", "rain": true, "cam": M.call("street_main"), "hud": false},
		{"id": "03_market_eye", "preset": "blue_hour", "rain": true, "cam": M.call("market_eye"), "hud": false},
		{"id": "04_skyline", "preset": "blue_hour", "rain": true, "cam": M.call("skyline"), "hud": false},
		{"id": "05_cafe_entry", "preset": "blue_hour", "rain": true, "cam": M.call("cafe_entry"), "hud": false},
		{"id": "06_cafe_interior", "preset": "blue_hour", "rain": true, "cam": M.call("cafe_interior"), "hud": false},
		{"id": "07_character", "preset": "blue_hour", "rain": true, "cam": [Vector3(22.15, 1.62, -10.75), Vector3(22.4, 1.45, -12.5)], "hud": false,
			"note": "Naledi Sithole (segmented proxy character, fidelity BLOCKED per ADR-002)"},
		{"id": "08_augmentation", "preset": "blue_hour", "rain": true, "cam": [Vector3(66.6, 1.74, 0.4), Vector3(70.0, 1.3, 2.4)], "hud": true,
			"setup": "scan", "post": "scan", "note": "optic scan pulse (firmware Mk I: devices in line of sight); forearm shown via show-arm"},
		{"id": "09_annex", "preset": "blue_hour", "rain": true, "cam": M.call("annex_interior"), "hud": false},
		{"id": "10_terminal", "preset": "blue_hour", "rain": true, "cam": M.call("terminal"), "hud": false},
		{"id": "11_deep_sea", "preset": "domain", "rain": false, "cam": [], "hud": false, "setup": "dive"},
		{"id": "12_return", "preset": "blue_hour", "rain": true, "cam": [Vector3(19.6, 1.74, -10.6), Vector3(17.2, 1.5, -12.6)], "hud": false,
			"setup": "dive_solve_return", "note": "after a digital restore: board online, back at the booth"},
		{"id": "13_route_social", "preset": "blue_hour", "rain": true, "cam": [Vector3(66.9, 1.74, 4.1), Vector3(70.0, 1.35, 2.2)], "hud": true,
			"setup": "social", "note": "token accepted at WaveOS A-01, front door open"},
		{"id": "14_route_stealth", "preset": "blue_hour", "rain": true, "cam": [Vector3(58.2, 3.72 + 1.6, 4.95), Vector3(68.0, 2.2, 2.6)], "hud": true,
			"setup": "stealth", "note": "maglock circuit isolated from the walkway; side stair down to the annex side door"},
		{"id": "15_route_digital", "preset": "domain", "rain": false, "cam": [], "hud": true, "setup": "dive_hall",
			"note": "relay hall below the foyer; one lever pulled (stability cost visible)"},
		{"id": "16_debug_perf", "preset": "blue_hour", "rain": true, "cam": M.call("spawn"), "hud": true, "setup": "perf"},
		{"id": "17_material_lab", "preset": "daylight", "rain": false, "cam": [Vector3(-400, 1.55, 4.6), Vector3(-400, 0.95, 0.0)], "hud": false,
			"setup": "lab", "note": "triplanar material calibration row (neutral daylight, dry)"},
		# Gameplay pass (cyberdeck, DAEMONs, optic firmware).
		{"id": "18_scan_mk3", "preset": "blue_hour", "rain": true, "cam": [Vector3(61.0, 1.74, -2.6), Vector3(71.0, 1.3, 1.6)], "hud": true,
			"setup": "optics3", "post": "scan", "note": "optic scan, firmware Mk III: people and devices through walls, guard detail, network links"},
		{"id": "19_yard_lit", "preset": "blue_hour", "rain": true, "cam": [Vector3(61.2, 1.74, -3.8), Vector3(68.5, 0.9, 0.8)], "hud": false,
			"note": "yard with the floodlight on (reference for 20)"},
		{"id": "20_yard_dark", "preset": "blue_hour", "rain": true, "cam": [Vector3(61.2, 1.74, -3.8), Vector3(68.5, 0.9, 0.8)], "hud": false,
			"setup": "flood_off", "note": "Y-03 hacked: yard floodlight off (guard sight x0.6 at blue hour)"},
		{"id": "21_hack_view", "preset": "blue_hour", "rain": true, "cam": [Vector3(62.8, 1.7, -4.75), Vector3(62.8, 1.52, -5.9)], "hud": true,
			"post": "hack", "note": "cyberdeck jacked into WaveOS Y-03: domain graph, trace, stability, actions"},
		{"id": "22_daemon", "preset": "blue_hour", "rain": true, "cam": [], "hud": true,
			"post": "daemon", "note": "deck in hand, BLINDSPOT uploading into the guard's optics (upload progress held at 62% for the still)"},
		{"id": "23_deck_screen", "preset": "blue_hour", "rain": true, "cam": M.call("spawn"), "hud": true,
			"post": "deck_screen", "note": "Tab cyberdeck screen, DECK tab: DAEMONs and IC slots"},
		{"id": "24_mobility", "preset": "blue_hour", "rain": true, "cam": M.call("spawn"), "hud": true,
			"post": "mobility", "note": "Tab cyberdeck screen, MOBILITY tab (one skill learned)"},
		{"id": "25_liaison_costume", "preset": "daylight", "rain": false,
			"cam": [Vector3(21.5, 1.64, -11.56), Vector3(22.4, 1.44, -12.5)], "hud": false,
			"note": "Naledi's headwrap and apron on the existing character proxy"},
		{"id": "26_street_drainage", "preset": "blue_hour", "rain": true,
			"cam": [Vector3(11.1, 0.65, -2.2), Vector3(8.9, 0.12, -3.78)], "hud": false,
			"note": "Wet asphalt and service gutter at curb height"},
		{"id": "27_annex_services", "preset": "blue_hour", "rain": true,
			"cam": [Vector3(72.1, 1.72, -0.90), Vector3(80.0, 2.70, 0.15)], "hud": false,
			"note": "Annex overhead services and relay work area"},
	]


func capture_suite() -> void:
	var only: Array = []
	var sel := str(Settings.arg("capture-suite", "true"))
	if sel != "true":
		only = Array(sel.split(","))
	var settle := int(Settings.arg("frames", "24"))
	var shots_dir := out_dir.path_join("screenshots")
	DirAccess.make_dir_recursive_absolute(shots_dir)
	var manifest := {"build_id": build_id, "created_utc": Time.get_datetime_string_from_system(true), "renderer": renderer_info(),
		"seed": int(Settings.arg("seed", "2207")), "profile": str(Settings.arg("profile", Settings.quality)), "settle_frames": settle,
		"note": "Real Forward+ renders read back from the viewport after frame_post_draw. On a GPU-less host the Vulkan device is Mesa lavapipe (CPU); frame times from such a host are not performance evidence.",
		"captures": []}
	var thumbs: Array[Image] = []
	for shot: Dictionary in _shots():
		var sid: String = shot.id
		if not only.is_empty() and not only.has(sid.substr(0, 2)) and not only.has(sid):
			continue
		reset_state()
		gr.player.harness_unseen = true  # deterministic stills: guard detection would race the slow renderer
		var t0 := Time.get_ticks_msec()
		await _setup_shot(shot)
		gr.rig.apply_preset(shot.preset, shot.rain)
		var cam: Array = shot.cam
		if not cam.is_empty():
			gr.player.look_from(cam[0], cam[1])
		gr.rig.camera_cut()
		gr.ui.set_hud_visible(shot.hud)
		gr.ui.set_perf(shot.get("setup", "") == "perf")
		await frames(settle)
		if shot.has("post"):
			await _post_shot(shot)
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		var settle_ms := Time.get_ticks_msec() - t0
		var path := shots_dir.path_join(sid + ".png")
		img.save_png(path)
		var chk := image_checks(img)
		var c: Camera3D = get_viewport().get_camera_3d()
		var entry := {
			"capture_id": sid, "file": "screenshots/%s.png" % sid, "sha256": FileAccess.get_sha256(path),
			"width": img.get_width(), "height": img.get_height(), "preset": gr.rig.preset, "rain": gr.rig.rain_on,
			"wetness": gr.rig._wet, "rain_amount": gr.rig._rain,
			"camera": {"position": _v(c.global_position), "rotation_deg": _v(c.global_rotation_degrees), "fov_v": c.fov},
			"hud": shot.hud, "setup": shot.get("setup", ""), "note": shot.get("note", ""),
			"domain": WorldState.state.current_domain, "settle_frames": settle, "wall_ms": settle_ms,
			"checks": chk, "utc": Time.get_datetime_string_from_system(true),
		}
		manifest.captures.append(entry)
		print("capture %s: %s luma=%.3f std=%.3f pass=%s (%d ms)" % [sid, path, chk.mean_luma, chk.std_luma, chk.pass, settle_ms])
		if not chk.pass:
			exit_code = 1
		var th := img.duplicate() as Image
		th.resize(480, 270, Image.INTERPOLATE_LANCZOS)
		thumbs.append(th)
	gr.ui.set_hud_visible(true)
	gr.ui.set_perf(false)
	if not thumbs.is_empty():
		var cols := 4
		var rows := int(ceil(thumbs.size() / float(cols)))
		var sheet := Image.create(cols * 480 + (cols + 1) * 8, rows * 270 + (rows + 1) * 8, false, Image.FORMAT_RGB8)
		sheet.fill(Color(0.06, 0.07, 0.08))
		for i in thumbs.size():
			var th := thumbs[i]
			th.convert(Image.FORMAT_RGB8)
			sheet.blit_rect(th, Rect2i(0, 0, 480, 270), Vector2i(8 + (i % cols) * 488, 8 + (i / cols) * 278))
		sheet.save_png(out_dir.path_join("contact_sheet_raw.png"))
	write_json(out_dir.path_join("capture_manifest.json"), manifest)


func _v(v: Vector3) -> Array:
	return [snappedf(v.x, 0.001), snappedf(v.y, 0.001), snappedf(v.z, 0.001)]


static func image_checks(img: Image) -> Dictionary:
	var s := img.duplicate() as Image
	s.convert(Image.FORMAT_RGB8)
	s.resize(160, 90, Image.INTERPOLATE_BILINEAR)
	var n := 0
	var sum := 0.0
	var sum2 := 0.0
	var black := 0
	for y in s.get_height():
		for x in s.get_width():
			var c := s.get_pixel(x, y)
			var l := 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b
			sum += l
			sum2 += l * l
			if l < 0.015:
				black += 1
			n += 1
	var mean := sum / n
	var std := sqrt(maxf(0.0, sum2 / n - mean * mean))
	var bf := float(black) / n
	var nonblack := mean > 0.02 and bf < 0.9
	var nonuniform := std > 0.015
	return {"mean_luma": snappedf(mean, 0.0001), "std_luma": snappedf(std, 0.0001), "black_fraction": snappedf(bf, 0.0001),
		"nonblack": nonblack, "nonuniform": nonuniform, "pass": nonblack and nonuniform}


func _setup_shot(shot: Dictionary) -> void:
	var s := WorldState.state
	match str(shot.get("setup", "")):
		"scan":
			Settings.user_args["show-arm"] = true  # the scan itself runs in _post_shot
		"dive":
			s.mission.accept()
			await gr.enter_domain()
		"dive_hall":
			s.mission.accept()
			await gr.enter_domain()
			var d: Node3D = gr.domain
			gr.player.look_from(d.to_global(DeepSeaS.HALL + Vector3(9, 1.62, -27.5)), d.to_global(DeepSeaS.HALL + Vector3(6.5, 1.1, -38)))
			var lever: Interactable = entity("domain.lever_0")
			lever.perform("pull", gr.player)
			await frames(2)
			gr.player.look_from(d.to_global(DeepSeaS.HALL + Vector3(9, 1.62, -27.5)), d.to_global(DeepSeaS.HALL + Vector3(6.5, 1.1, -38)))
			shot.cam = []
		"dive_solve_return":
			s.mission.accept()
			await gr.enter_domain()
			var sol := s.puzzle.solution()
			for i in 3:
				for k in sol[i]:
					entity("domain.lever_%d" % i).perform("pull", gr.player)
			entity("domain.commit").perform("commit", gr.player)
			await gr.return_to_physical("")
		"social":
			s.mission.accept()
			s.grant_token("tok.contractor_scoped")
			entity("term.annex_front").perform("present", gr.player)
			var door: Node = entity_node("door.annex_front")
			door.call("set_open", true, true)
		"stealth":
			s.mission.accept()
			entity("brk.maglock").perform("toggle", gr.player)
		"optics3":
			s.deck.set_optics_tier(3)
		"flood_off":
			s.network.set_light("light.yard_flood", false)
		"lab":
			_build_lab()
	if shot.cam.is_empty() and WorldState.state.current_domain != "physical":
		return


## Steps that must happen right before the read-back (the scan pulse and an upload run on real time, and a slow
## software renderer would let them finish during the settle frames).
func _post_shot(shot: Dictionary) -> void:
	var p: Player = gr.player
	var s := WorldState.state
	match str(shot.post):
		"scan":
			s.augments.scan_cooldown = 0.0
			p.do_scan()
			await frames(1)
			p.scan.t = maxf(p.scan.t, 0.42)  # wavefront ~13 m out: near contacts lit, the ring still visible
			await frames(1)
		"hack":
			p.set_deck_out(true)
			await frames(2)
			gr.open_hack("term.yard_ctrl")  # the harness keeps player input off, so no reticle target
			gr.ui.hack_view.call("do_action", "y03.flood_off")
			gr.ui.hack_view.call("do_action", "y03.patrol")
			await frames(2)
		"daemon":
			var g: Node3D = get_tree().get_nodes_in_group("guards")[0]
			g.global_position = Vector3(67.6, 0.12, 0.2)
			p.look_from(Vector3(62.2, 1.74, 1.4), g.global_position + Vector3(0, 1.3, 0))
			p.set_deck_out(true)
			await frames(8)
			p.look_from(Vector3(62.2, 1.74, 1.4), g.global_position + Vector3(0, 1.3, 0))
			await frames(1)
			p.deploy_daemon()
			if not p.upload.is_empty():
				p.upload.need = 100.0
				p.upload.t = 62.0
			await frames(2)
		"deck_screen":
			s.deck.slot_ic("blindspot", "ic.persist")
			s.deck.slot_ic("hush", "ic.ghost")
			gr.ui.toggle_journal(1)
			await frames(2)
		"mobility":
			s.mobility.unlock("climb")
			gr.ui.toggle_journal(2)
			await frames(2)


func _build_lab() -> void:
	if lab != null:
		return
	lab = Node3D.new()
	lab.name = "MaterialLab"
	lab.position = Vector3(-400, 0, 0)
	gr.add_child(lab)
	var k := KitBuilder.new(lab, 1)
	k.box(Vector3(0, -0.05, 0), Vector3(16, 0.1, 10), "concrete_raw")
	k.box(Vector3(0, 2.5, -2.2), Vector3(16, 5, 0.2), "plaster_dim", false)
	var mats := ["ground:asphalt", "ground:pavement", "concrete_slate", "concrete_rust", "corrugated_grey", "metal_dark",
		"metal_teal", "rust_steel", "brick_red", "wood_stained", "floor_tiles", "plaster_warm", "canvas_red", "epoxy_floor",
		"civic_stone", "housing_grey", "chrome", "glass_dark", "skin_1", "skin_3"]
	for i in mats.size():
		var row := i / 10
		var col := i % 10
		var mi := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.32
		sm.height = 0.64
		sm.radial_segments = 48
		sm.rings = 24
		mi.mesh = sm
		var m: String = mats[i]
		mi.material_override = MaterialLibrary.ground(m.substr(7)) if m.begins_with("ground:") else MaterialLibrary.get_mat(m)
		mi.position = Vector3(-3.6 + col * 0.8, 0.34 + row * 0.0, -0.4 + row * 1.0)
		lab.add_child(mi)
		var l := Label3D.new()
		l.text = m.replace("ground:", "")
		l.font_size = 20
		l.pixel_size = 0.0022
		l.position = mi.position + Vector3(0, -0.02, 0.42)
		l.rotation_degrees.x = -60
		l.modulate = Color(0.1, 0.1, 0.1)
		l.outline_size = 0
		lab.add_child(l)
	var card := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.5, 0.5, 0.02)
	card.mesh = bm
	var g := StandardMaterial3D.new()
	g.albedo_color = Color(0.18, 0.18, 0.18)
	g.roughness = 1.0
	card.material_override = g
	card.position = Vector3(4.6, 0.6, -0.4)
	lab.add_child(card)
	var key := SpotLight3D.new()
	key.position = Vector3(3, 4, 4)
	lab.add_child(key)
	key.look_at_from_position(key.position + lab.position, lab.position + Vector3(0, 0.4, 0))
	key.light_energy = 4.0
	key.spot_range = 14
	key.spot_angle = 45
	key.shadow_enabled = true


# ----------------------------------------------------------------------------------- benchmark
## Fixed camera route (75 s default) per the brief's protocol: street with moving civilians → cafe → annex
## interior → Deep Sea transition → domain foyer → return. Frame intervals are wall-clock (see _process).
## Transitions (fade + world swap) are timed separately and excluded from traversal frames.
func benchmark() -> void:
	var startup_ms := Time.get_ticks_msec()  # engine start → harness run (level build, nav bake, first frames)
	var dur := float(Settings.arg("benchmark-seconds", "75"))
	var street_only := str(Settings.arg("benchmark-segment", "")) == "street_cafe"
	var preset := str(Settings.arg("light", "blue_hour"))
	var e := 1.74  # 1.62 m eye + 0.12 m pavement/floor
	var segs: Array[Dictionary] = [
		{"name": "street_cafe", "share": 0.56, "space": "street", "pts": [Vector3(3, e, 0.5), Vector3(14, e, 1.5),
			Vector3(22, e, -2.0), Vector3(22, e, -8.5), Vector3(26, e, -9.5), Vector3(22, e, -3.0), Vector3(40, e, -0.5),
			Vector3(52, e, 1.0), Vector3(62, e, 0.0), Vector3(66.5, e, 0.8)]},
		{"name": "annex", "share": 0.16, "space": "street", "pts": [Vector3(71.3, e, 3.6), Vector3(76.5, e, 2.5),
			Vector3(80.0, e, -2.5), Vector3(74.0, e, -3.5), Vector3(72.0, e, 1.0)]},
		{"name": "domain", "share": 0.28, "space": "domain", "pts": [Vector3(0, 1.62, 11.5), Vector3(0, 1.62, 3.0),
			Vector3(-4, 1.62, 0.0), Vector3(4, 1.62, -2.0), Vector3(0, 1.62, 6.0)]},
	]
	if street_only:
		segs.resize(1)
	gr.rig.apply_preset(preset, preset == "blue_hour")
	gr.ui.set_hud_visible(true)
	reset_state()
	if Settings.has_arg("render-counters"):
		_render_viewport = get_viewport().get_viewport_rid()
		RenderingServer.viewport_set_measure_render_time(_render_viewport, true)
	await frames(30)  # warm-up (shader compilation, probes), not recorded
	var transitions: Dictionary = {}
	_frame_times.clear()
	_seg_of_frame.clear()
	_counters.clear()
	for sg: Dictionary in segs:
		if sg.space == "domain" and WorldState.state.current_domain == "physical":
			var t0 := Time.get_ticks_usec()
			await gr.enter_domain()
			transitions["enter_domain_ms"] = snappedf((Time.get_ticks_usec() - t0) / 1000.0, 0.1)
		var pts: Array = sg.pts
		if sg.space == "domain":
			pts = pts.map(func(v: Vector3) -> Vector3: return gr.domain.to_global(v))
		_seg_name = sg.name
		_recording = true
		await _fly(pts, dur * float(sg.share))
		_recording = false
	if not street_only:
		var t1 := Time.get_ticks_usec()
		await gr.return_to_physical()
		transitions["return_physical_ms"] = snappedf((Time.get_ticks_usec() - t1) / 1000.0, 0.1)
		transitions["note"] = "Includes the deliberate UI fades (enter 0.6 s out + 0.8 s in; return 0.5 s + 0.8 s)."
	var dir := out_dir.path_join("benchmarks")
	DirAccess.make_dir_recursive_absolute(dir)
	var tag := str(Settings.arg("bench-tag", "street_route"))
	var csv := FileAccess.open(dir.path_join(tag + "_frames.csv"), FileAccess.WRITE)
	csv.store_line("frame,segment,delta_ms,draw_calls,primitives,objects")
	for i in _frame_times.size():
		var c: Array = _counters[i]
		csv.store_line("%d,%s,%.4f,%d,%d,%d" % [i, _seg_of_frame[i], _frame_times[i] * 1000.0, c[0], c[1], c[2]])
	csv.close()
	if _render_viewport.is_valid():
		RenderingServer.viewport_set_measure_render_time(_render_viewport, false)
		var render_csv := FileAccess.open(dir.path_join(tag + "_render_passes.csv"), FileAccess.WRITE)
		render_csv.store_line("frame,segment,visible_draws,visible_primitives,shadow_draws,shadow_primitives,canvas_draws,canvas_primitives,viewport_cpu_ms,viewport_gpu_ms,camera_x,camera_z")
		for i in _render_counters.size():
			var values := _render_counters[i]
			render_csv.store_line("%d,%s,%d,%d,%d,%d,%d,%d,%.4f,%.4f,%.3f,%.3f" % [i, _seg_of_frame[i], values[0], values[1],
				values[2], values[3], values[4], values[5], values[6], values[7], values[8], values[9]])
		render_csv.close()
	var summary := summarize(_frame_times)
	summary["segments"] = {}
	for sg: Dictionary in segs:
		var ft := PackedFloat64Array()
		for i in _frame_times.size():
			if _seg_of_frame[i] == sg.name:
				ft.append(_frame_times[i])
		summary.segments[sg.name] = summarize(ft)
	var dc := 0
	var pr := 0
	for c: Array in _counters:
		dc = maxi(dc, c[0])
		pr = maxi(pr, c[1])
	summary["tag"] = tag
	summary["run_kind"] = str(Settings.arg("bench-run-kind", "unspecified"))
	summary["duration_s"] = dur * float(segs[0].share) if street_only else dur
	summary["startup_to_route_ms"] = startup_ms
	summary["transitions"] = transitions
	summary["peak_draw_calls"] = dc
	summary["peak_primitives"] = pr
	summary["memory"] = {"static_peak_mb": snappedf(Performance.get_monitor(Performance.MEMORY_STATIC_MAX) / 1048576.0, 0.1),
		"video_mem_mb": snappedf(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0, 0.1)}
	summary["crowd"] = {"civilians": get_tree().get_nodes_in_group("civilians").size(),
		"guards": get_tree().get_nodes_in_group("guards").size(), "talkers": get_tree().get_nodes_in_group("npcs").size()}
	summary["route"] = segs.map(func(sg: Dictionary) -> Dictionary: return {"name": sg.name, "space": sg.space,
		"seconds": dur * float(sg.share), "points": (sg.pts as Array).map(func(v: Vector3) -> Array: return _v(v))})
	summary["preset"] = preset
	summary["renderer"] = renderer_info()
	summary["vsync"] = DisplayServer.window_get_vsync_mode()
	summary["max_fps"] = Engine.max_fps
	summary["user_data_dir"] = OS.get_user_data_dir()
	summary["one_percent_low_definition"] = "1000 / mean of the slowest 1% of frame intervals"
	summary["note"] = "Timed with a real window (no --fixed-fps, no --write-movie, not headless). Values from a CPU Vulkan device (lavapipe) are not representative of target hardware."
	write_json(dir.path_join(tag + "_summary.json"), summary)
	print("benchmark: %s" % JSON.stringify({"tag": tag, "frames": summary.get("frames"), "mean_fps": summary.get("mean_fps"),
		"p95_ms": summary.get("p95_ms"), "p99_ms": summary.get("p99_ms"), "transitions": transitions}))


## Moves the camera along pts at constant speed over `seconds` of wall-clock time.
func _fly(pts: Array, seconds: float) -> void:
	var seg: Array[float] = []
	var total := 0.0
	for i in pts.size() - 1:
		seg.append((pts[i] as Vector3).distance_to(pts[i + 1]))
		total += seg[-1]
	var start := Time.get_ticks_usec()
	var t := 0.0
	while t < seconds:
		var d := clampf(t / seconds, 0.0, 1.0) * total
		var i := 0
		while i < seg.size() - 1 and d > seg[i]:
			d -= seg[i]
			i += 1
		var a: Vector3 = pts[i]
		var b: Vector3 = pts[i + 1]
		var p := a.lerp(b, clampf(d / maxf(seg[i], 0.001), 0, 1))
		var ahead := b + Vector3(0, -0.15, 0)
		gr.player.look_from(p, ahead if p.distance_to(ahead) > 0.5 else p + (b - a).normalized())
		await get_tree().process_frame
		t = (Time.get_ticks_usec() - start) / 1e6


static func summarize(ft: PackedFloat64Array) -> Dictionary:
	var ms: Array[float] = []
	for v in ft:
		ms.append(v * 1000.0)
	if ms.is_empty():
		return {"frames": 0}
	var sorted := ms.duplicate()
	sorted.sort()
	var n := sorted.size()
	var sum := 0.0
	for v in ms:
		sum += v
	var pct := func(p: float) -> float: return sorted[clampi(int(ceil(p * n)) - 1, 0, n - 1)]
	var worst := sorted.slice(int(floor(n * 0.99)), n)
	var wsum := 0.0
	for v in worst:
		wsum += v
	var mean := sum / n
	var median: float = sorted[n / 2] if n % 2 == 1 else (sorted[n / 2 - 1] + sorted[n / 2]) * 0.5
	return {"frames": n, "mean_ms": snappedf(mean, 0.001), "median_ms": snappedf(median, 0.001),
		"p95_ms": snappedf(pct.call(0.95), 0.001), "p99_ms": snappedf(pct.call(0.99), 0.001),
		"one_percent_low_fps": snappedf(1000.0 / (wsum / maxf(1.0, worst.size())), 0.01),
		"mean_fps": snappedf(1000.0 / mean, 0.01), "max_hitch_ms": snappedf(sorted[n - 1], 0.001)}
