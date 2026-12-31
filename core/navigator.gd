extends Node
## Autoload "Nav". Keeps the screen history and swaps screens inside the host
## that Main provides. Also handles the Android back button.

signal screen_changed(screen: AppScreen)

const ROUTES: Dictionary[StringName, String] = {
	&"game_select": "res://screens/game_select_screen.tscn",
	&"play_menu": "res://screens/play_menu_screen.tscn",
	&"game_detail": "res://screens/game_detail_screen.tscn",
	&"profile": "res://screens/profile_screen.tscn",
	&"create_table": "res://screens/create_table_screen.tscn",
	&"lobby": "res://screens/lobby_screen.tscn",
	&"join_table": "res://screens/join_table_screen.tscn",
	&"game": "res://screens/game_screen.tscn",
	&"settings": "res://screens/settings_screen.tscn",
}
const FADE_SECONDS := 0.15

var current_screen: AppScreen

var _host: Control
var _history: Array[Dictionary] = []


## Main calls this once with the control that holds the screens.
func start(host: Control, route: StringName) -> void:
	_host = host
	_history.clear()
	go(route)


func go(route: StringName, params: Dictionary = {}) -> void:
	if not ROUTES.has(route):
		push_error("Unknown route: %s" % route)
		return
	_history.append({"route": route, "params": params})
	_show_top()


## Returns false when already on the first screen.
func back() -> bool:
	if is_instance_valid(current_screen) and current_screen.handle_back():
		return true
	if _history.size() <= 1:
		return false
	_history.pop_back()
	_show_top()
	return true


## Returns to an earlier screen without asking the screens in between.
## Does nothing when that screen is already open or not in the history.
func back_to(route: StringName) -> void:
	if current_route() == route:
		return
	for i in range(_history.size() - 1, -1, -1):
		if _history[i]["route"] == route:
			_history.resize(i + 1)
			_show_top()
			return


func current_route() -> StringName:
	return _history.back()["route"] if not _history.is_empty() else &""


func _show_top() -> void:
	if is_instance_valid(current_screen):
		_host.remove_child(current_screen)
		current_screen.queue_free()
	var entry: Dictionary = _history.back()
	current_screen = (load(ROUTES[entry["route"]]) as PackedScene).instantiate()
	current_screen.params = entry["params"]
	_host.add_child(current_screen)
	screen_changed.emit(current_screen)
	current_screen.modulate.a = 0.0
	current_screen.create_tween().tween_property(current_screen, "modulate:a", 1.0, FADE_SECONDS)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and not back():
		get_tree().quit()


func _unhandled_input(event: InputEvent) -> void:
	# Escape stands in for the Android back button on desktop.
	if event.is_action_pressed(&"ui_cancel") and back():
		get_viewport().set_input_as_handled()
