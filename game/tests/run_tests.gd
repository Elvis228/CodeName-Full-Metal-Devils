extends SceneTree
## Native test runner. Usage:
##   godot --headless --path game --script res://tests/run_tests.gd -- [--artifact-dir=/abs/dir] [--filter=name]
## Exit code = number of failed tests (0 = all passed). Writes results JSON + JUnit XML when --artifact-dir given.

var results: Array = []


func _initialize() -> void:
	_run.call_deferred()


func _args() -> Dictionary:
	var out := {}
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--"):
			var b := a.substr(2)
			var i := b.find("=")
			if i >= 0:
				out[b.substr(0, i)] = b.substr(i + 1)
			else:
				out[b] = true
	return out


func _run() -> void:
	var args := _args()
	var filter := str(args.get("filter", ""))
	var files: Array[String] = []
	var dir := DirAccess.open("res://tests")
	for f in dir.get_files():
		if f.begins_with("test_") and f.ends_with(".gd") and f != "test_case.gd":
			if filter == "" or f.contains(filter):
				files.append("res://tests/" + f)
	files.sort()
	var t0 := Time.get_ticks_msec()
	for path in files:
		var script: GDScript = load(path)
		if script == null:
			results.append({"suite": path, "name": "<load>", "status": "failed", "failures": ["script failed to load/parse"], "checks": 0, "ms": 0})
			continue
		var inst: Object = script.new()
		inst.set("tree", self)
		var methods: Array[String] = []
		for m in script.get_script_method_list():
			var n: String = m["name"]
			if n.begins_with("test_") and not methods.has(n):
				methods.append(n)
		methods.sort()
		for m in methods:
			inst.call("begin")
			var s := Time.get_ticks_msec()
			await inst.call(m)
			var fails: Array[String] = inst.get("failures")
			var status := "passed"
			if not inst.call("completed"):
				fails.append("test did not reach done() — runtime error or early return")
			if not fails.is_empty():
				status = "failed"
			results.append({"suite": path.get_file().get_basename(), "name": m, "status": status,
				"failures": fails.duplicate(), "checks": inst.get("checks"), "ms": Time.get_ticks_msec() - s})
			print("%s  %s.%s  (%d checks)" % ["PASS" if status == "passed" else "FAIL", path.get_file().get_basename(), m, inst.get("checks")])
			for f in fails:
				print("      - " + f)
	var failed := results.filter(func(r): return r.status != "passed").size()
	var summary := {"total": results.size(), "passed": results.size() - failed, "failed": failed,
		"ms": Time.get_ticks_msec() - t0, "engine": Engine.get_version_info().string,
		"headless": DisplayServer.get_name() == "headless", "results": results}
	print("\nTESTS: %d total, %d passed, %d failed" % [summary.total, summary.passed, summary.failed])
	if args.has("artifact-dir"):
		var d := str(args["artifact-dir"])
		DirAccess.make_dir_recursive_absolute(d)
		var f := FileAccess.open(d.path_join("test_results.json"), FileAccess.WRITE)
		f.store_string(JSON.stringify(summary, "\t"))
		f.close()
		_write_junit(d.path_join("test_results.junit.xml"), summary)
	quit(failed)


func _write_junit(path: String, s: Dictionary) -> void:
	var x := '<?xml version="1.0" encoding="UTF-8"?>\n<testsuite name="noen" tests="%d" failures="%d" time="%.3f">\n' % [s.total, s.failed, s.ms / 1000.0]
	for r: Dictionary in s.results:
		x += '  <testcase classname="%s" name="%s" time="%.3f">' % [r.suite, r.name, r.ms / 1000.0]
		if r.status != "passed":
			x += '<failure message="%s"/>' % "; ".join(r.failures).xml_escape(true)
		x += "</testcase>\n"
	x += "</testsuite>\n"
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(x)
	f.close()
