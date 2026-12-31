class_name JsonStore
extends RefCounted
## Saves small dictionaries as JSON. The previous version is kept as a backup,
## so an app killed while saving never loses both copies.


## Returns an empty dictionary when nothing readable is stored.
static func read(path: String) -> Dictionary:
	for candidate: String in [path, path + ".bak"]:
		if not FileAccess.file_exists(candidate):
			continue
		var json := JSON.new()
		if json.parse(FileAccess.get_file_as_string(candidate)) == OK and json.data is Dictionary:
			return json.data
		push_warning("Unreadable save file: %s" % candidate)
	return {}


static func write(path: String, data: Dictionary) -> bool:
	var temp_path := path + ".tmp"
	var file := FileAccess.open(temp_path, FileAccess.WRITE)
	if file == null:
		push_error("Cannot save %s: %s" % [path, error_string(FileAccess.get_open_error())])
		return false
	var stored := file.store_string(JSON.stringify(data, "\t"))
	file.close()
	if not stored:
		push_error("Cannot save %s: writing failed" % path)
		return false
	if FileAccess.file_exists(path):
		DirAccess.rename_absolute(path, path + ".bak")
	var error := DirAccess.rename_absolute(temp_path, path)
	if error != OK:
		push_error("Cannot save %s: %s" % [path, error_string(error)])
	return error == OK


static func erase(path: String) -> void:
	for candidate: String in [path, path + ".bak", path + ".tmp"]:
		if FileAccess.file_exists(candidate):
			DirAccess.remove_absolute(candidate)


## Debug builds can run as several players on one computer: starting the game
## with "-- --profile=2" gives that copy its own saves.
static func user_path(path: String) -> String:
	if OS.is_debug_build():
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--profile="):
				return path.replace("user://", "user://%s_" % arg.trim_prefix("--profile=").validate_filename())
	return path
