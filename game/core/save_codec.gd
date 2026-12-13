class_name SaveCodec
extends RefCounted
## Versioned JSON save format with atomic replace and safe rejection of corrupt/foreign files.

const FORMAT := "noen-save"
const VERSION := 1


static func encode(state_dict: Dictionary, meta: Dictionary = {}) -> String:
	var doc := {
		"format": FORMAT, "version": VERSION,
		"saved_unix": Time.get_unix_time_from_system(),
		"meta": meta, "state": state_dict,
	}
	return JSON.stringify(doc, "\t")


## Returns {"ok": bool, "error": String, "state": Dictionary, "meta": Dictionary}
static func decode(text: String) -> Dictionary:
	if text.strip_edges() == "":
		return {"ok": false, "error": "empty", "state": {}, "meta": {}}
	var json := JSON.new()
	if json.parse(text) != OK:
		return {"ok": false, "error": "parse: %s (line %d)" % [json.get_error_message(), json.get_error_line()], "state": {}, "meta": {}}
	var doc: Variant = json.data
	if not doc is Dictionary:
		return {"ok": false, "error": "not_object", "state": {}, "meta": {}}
	if doc.get("format", "") != FORMAT:
		return {"ok": false, "error": "wrong_format", "state": {}, "meta": {}}
	var v := int(doc.get("version", -1))
	if v > VERSION or v < 1:
		return {"ok": false, "error": "unsupported_version %d" % v, "state": {}, "meta": {}}
	var st: Variant = doc.get("state")
	if not st is Dictionary or not (st as Dictionary).has("mission") or not (st as Dictionary).has("network"):
		return {"ok": false, "error": "missing_state", "state": {}, "meta": {}}
	return {"ok": true, "error": "", "state": st, "meta": doc.get("meta", {})}


## Write to <path>.tmp, then swap into place, keeping <path>.bak until the swap succeeds.
static func write_atomic(path: String, text: String) -> Error:
	var dir := path.get_base_dir()
	if not DirAccess.dir_exists_absolute(dir):
		var mk := DirAccess.make_dir_recursive_absolute(dir)
		if mk != OK:
			return mk
	var tmp := path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return FileAccess.get_open_error()
	f.store_string(text)
	f.flush()
	f.close()
	# Verify what we wrote before replacing a good save.
	var check := FileAccess.get_file_as_string(tmp)
	if check != text:
		DirAccess.remove_absolute(tmp)
		return ERR_FILE_CORRUPT
	var bak := path + ".bak"
	if FileAccess.file_exists(path):
		if FileAccess.file_exists(bak):
			DirAccess.remove_absolute(bak)
		var e1 := DirAccess.rename_absolute(path, bak)
		if e1 != OK:
			return e1
	var e2 := DirAccess.rename_absolute(tmp, path)
	if e2 != OK:
		if FileAccess.file_exists(bak):
			DirAccess.rename_absolute(bak, path)
		return e2
	if FileAccess.file_exists(bak):
		DirAccess.remove_absolute(bak)
	return OK


static func read(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {"ok": false, "error": "missing", "state": {}, "meta": {}}
	return decode(FileAccess.get_file_as_string(path))
