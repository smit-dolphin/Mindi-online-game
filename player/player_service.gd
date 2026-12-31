extends Node
## Autoload "Player": who is using this phone. The id never changes, so a table
## can recognise a player who reconnects.

signal changed

const SAVE_PATH := "user://profile.json"
const NAME_MAX_LENGTH := 14
const AVATAR_COUNT := 8

var id: String
## Sent only to the host, to prove that a returning player is really this one.
var key: String
var display_name: String
var avatar: int

var _path: String


func _init() -> void:
	load_from(JsonStore.user_path(SAVE_PATH))


func load_from(path: String) -> void:
	_path = path
	var data := JsonStore.read(path)
	id = str(data.get("id", ""))
	key = str(data.get("key", ""))
	display_name = clean_name(str(data.get("name", "")))
	avatar = clampi(int(data.get("avatar", 0)), 0, AVATAR_COUNT - 1)
	if id.is_empty() or key.is_empty() or display_name.is_empty():
		if id.is_empty():
			id = Crypto.new().generate_random_bytes(16).hex_encode()
			avatar = randi() % AVATAR_COUNT
		if key.is_empty():
			key = Crypto.new().generate_random_bytes(16).hex_encode()
		if display_name.is_empty():
			display_name = "Player %d" % randi_range(100, 999)
		_save()
	changed.emit()


## Returns false, and keeps the old name, when nothing usable was typed.
func set_display_name(value: String) -> bool:
	var cleaned := clean_name(value)
	if cleaned.is_empty():
		return false
	if cleaned != display_name:
		display_name = cleaned
		_save()
		changed.emit()
	return true


func set_avatar(value: int) -> void:
	if value == avatar or value < 0 or value >= AVATAR_COUNT:
		return
	avatar = value
	_save()
	changed.emit()


static func clean_name(value: String) -> String:
	return value.strip_escapes().strip_edges().left(NAME_MAX_LENGTH).strip_edges()


func _save() -> void:
	JsonStore.write(_path, {"id": id, "key": key, "name": display_name, "avatar": avatar})
