extends Node
## Autoload "Settings": what the player chose on the settings screen.

signal changed

const SAVE_PATH := "user://settings.json"
const DEFAULTS: Dictionary[String, bool] = {
	"sound": true, "vibration": true, "four_colours": false, "big_cards": false,
}

var _values: Dictionary[String, bool] = DEFAULTS.duplicate()
var _path: String


func _init() -> void:
	load_from(JsonStore.user_path(SAVE_PATH))


func load_from(path: String) -> void:
	_path = path
	var data := JsonStore.read(path)
	for key in DEFAULTS:
		_values[key] = data[key] if data.get(key) is bool else DEFAULTS[key]
	changed.emit()


func is_on(key: String) -> bool:
	return _values[key]


func turn(key: String, on: bool) -> void:
	if _values[key] == on:
		return
	_values[key] = on
	JsonStore.write(_path, _values)
	changed.emit()


func vibrate() -> void:
	if is_on("vibration") and OS.has_feature("mobile"):
		Input.vibrate_handheld(70)
