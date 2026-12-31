extends Node
## Run: godot --headless --path . res://tests/phase1_test.tscn
## Exit code 0 means every check passed.
## Pass "-- --shots=/some/dir" (without --headless) to also save screenshots.

const SIZES: Array[Vector2i] = [Vector2i(1200, 540), Vector2i(960, 540), Vector2i(720, 540)]

var _failures := 0
var _shots_dir := ""


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--shots="):
			_shots_dir = arg.trim_prefix("--shots=")
	_test_cards()
	_test_registry()
	await _test_navigation()
	_test_settings()
	if not _shots_dir.is_empty():
		await _save_shots()
	print("PASSED" if _failures == 0 else "FAILED: %d" % _failures)
	get_tree().quit(mini(_failures, 1))


func _check(ok: bool, what: String) -> void:
	print("%s  %s" % ["ok  " if ok else "FAIL", what])
	if not ok:
		_failures += 1


func _test_cards() -> void:
	var round_trip := true
	for id in 104:
		round_trip = round_trip and Card.make(Card.suit(id), Card.rank(id), id / 52) == id
	_check(round_trip, "card ids survive a round trip over two decks")
	_check(Card.rank_label(Card.make(Card.Suit.HEART, 14)) == "A", "rank 14 is the ace")


func _test_registry() -> void:
	_check(Games.all().size() == Games.DEFINITION_PATHS.size(), "every game definition loads")
	var playable := Games.all().filter(func(g: GameDefinition) -> bool: return g.playable)
	_check(playable.size() == 1 and playable[0].id == &"mindi", "only Mindi is playable")
	_check(Games.find(&"nope") == null, "unknown game id gives null")


func _test_navigation() -> void:
	add_child(load("res://core/main.tscn").instantiate())
	await get_tree().process_frame
	_check(Nav.current_route() == &"game_select", "app starts on the game list")
	_check(not Nav.back(), "which has nothing to go back to")
	_check(not Nav.current_screen.get_node("%Header").get_node("%Back").visible, "so it shows no Back button")
	_press("Settings")
	_check(Nav.current_screen.get_node("%Header").title == "Settings", "Settings opens from there")
	_press("Back")
	_press("Profile")
	_check(Nav.current_route() == &"profile", "and so does the profile")
	_press("Back")
	var tiles := Nav.current_screen.get_node("%Tiles")
	_check(tiles.get_child_count() == Games.all().size(), "one tile per game")
	_check(Nav.current_screen.get_node("%Name").text == "Mindi", "Mindi stands in front")
	_check(Nav.current_screen.get_node("%PlayButtons").visible, "Mindi can be played")
	_press("Info")
	_check(Nav.current_screen.get_node("%Header").title == "Mindi" and Nav.current_screen.get_node("%RulesView").get_node("%Guide").visible, "its rules open as pictures")
	_press("Back")
	_press("Play")
	_check(Nav.current_route() == &"play_menu", "Play opens the ways to play")
	_check((Nav.current_screen.get_node("%PlayOnline") as Button).disabled, "online is not offered yet")
	_press("Info")
	_check(Nav.current_route() == &"game_detail", "the rules open from there too")
	_press("Back")
	_press("Join")
	_check(Nav.current_route() == &"join_table", "Join table opens")
	_press("Back")
	_press("Create")
	_check(Nav.current_route() == &"create_table", "Create table opens")
	get_tree().root.propagate_notification(NOTIFICATION_WM_GO_BACK_REQUEST)
	_check(Nav.current_route() == &"play_menu", "Android back goes back exactly one screen")
	Nav.back()
	Nav.current_screen.get_node("%Tiles").get_child(0).pressed.emit()
	_check(Nav.current_route() == &"play_menu", "tapping the front game opens it")
	Nav.back()
	Nav.current_screen.get_node("%Tiles").get_child(1).pressed.emit()
	_check(not Nav.current_screen.get_node("%PlayButtons").visible, "coming-soon game has no Play button")
	_press("Info")
	_check(Nav.current_screen.get_node("%RulesView").get_node("%ComingSoon").visible, "and its rules say it is coming soon")
	Nav.back()
	_swipe(300.0)
	_check(Nav.current_screen.get_node("%Name").text == "Mindi", "swiping brings the previous game back")
	_swipe(300.0)
	_check(Nav.current_screen.get_node("%Name").text == "Mindi", "nothing comes before the first game")
	for i in Games.all().size() + 1:
		_swipe(-300.0)
	_check(Nav.current_screen.get_node("%Name").text == Games.all().back().title, "and nothing after the last")
	for i in Games.all().size():
		_swipe(300.0)
	_check(Nav.current_route() == &"game_select", "back returns to the game list")


func _swipe(distance: float) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		event.position = Vector2(700.0 + (0.0 if pressed else distance), 500)
		Nav.current_screen._input(event)


func _test_settings() -> void:
	const FILE := "user://test_settings.json"
	JsonStore.erase(FILE)
	Settings.load_from(FILE)
	_check(Settings.is_on("sound") and not Settings.is_on("four_colours"), "sound starts on and four colours off")
	Nav.go(&"settings")
	Nav.current_screen.get_node("SettingsView").get_node("%FourColours").button_pressed = true
	_check(SuitPainter.color_of(Card.Suit.DIAMOND) != SuitPainter.color_of(Card.Suit.HEART), "the switch changes the card colours")
	Settings.load_from(FILE)
	_check(Settings.is_on("four_colours"), "settings survive a restart")
	Nav.back()
	JsonStore.erase(FILE)
	Settings.load_from(FILE)


func _press(unique_name: String) -> void:
	var node := Nav.current_screen.get_node_or_null("%" + unique_name)
	if node == null:
		node = Nav.current_screen.get_node("%Header").get_node("%" + unique_name)
	(node as Button).pressed.emit()


func _save_shots() -> void:
	for window_size in SIZES:
		get_window().size = window_size
		for step: Array in [[&"game_select", {}], [&"play_menu", {"game_id": &"mindi"}], [&"game_detail", {"game_id": &"mindi"}],
				[&"game_detail", {"game_id": &"kadi_tiri"}], [&"settings", {}]]:
			Nav.go(step[0], step[1])
			await get_tree().create_timer(0.5).timeout
			var file := "%s/%d_%s%s.png" % [_shots_dir, window_size.x, step[0], step[1].get("game_id", "")]
			get_viewport().get_texture().get_image().save_png(file)
