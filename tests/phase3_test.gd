extends Node
## Run: godot --headless --path . res://tests/phase3_test.tscn
## Uses its own save files, so your real profile and chips are not touched.
## Pass "-- --shots=/some/dir" (without --headless) to also save screenshots.

const PROFILE := "user://test_profile.json"
const WALLET := "user://test_wallet.json"

var _failures := 0
var _mindi: GameDefinition


func _ready() -> void:
	_clean()
	Player.load_from(PROFILE)
	Player.set_display_name("Asha")
	Chips.load_from(WALLET)
	_mindi = Games.find(&"mindi")
	_test_config()
	_test_lobby()
	await _test_screens()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--shots="):
			await _save_shots(arg.trim_prefix("--shots="))
	_clean()
	print("PASSED" if _failures == 0 else "FAILED: %d" % _failures)
	get_tree().quit(mini(_failures, 1))


func _clean() -> void:
	JsonStore.erase(PROFILE)
	JsonStore.erase(WALLET)


func _check(ok: bool, what: String) -> void:
	print("%s  %s" % ["ok  " if ok else "FAIL", what])
	if not ok:
		_failures += 1


func _person(id: String, chips: int = 10_000) -> Dictionary:
	return {"id": id, "name": id.to_upper(), "avatar": 1, "chips": chips}


func _test_config() -> void:
	var c := TableConfig.create_default(_mindi, "Asha")
	_check(c.problem(_mindi, 10_000).is_empty(), "the default table is valid")
	_check(c.seat_count == 4 and c.options == {&"hukum": "hide", &"decks": "1"}, "Mindi defaults: 4 players, Hide, one deck")
	_check(c.required_chips(_mindi) == 300, "a 100 bet needs 300 chips")
	_check(not c.problem(_mindi, 299).is_empty(), "the host needs enough chips too")
	c.bet = 1_000
	_check(not c.problem(_mindi, 10_000).is_empty(), "a bet above the limit is refused")
	c.bet = 100
	c.options[&"hukum"] = "nonsense"
	_check(not c.problem(_mindi, 10_000).is_empty(), "an unknown rule value is refused")
	c.options[&"hukum"] = "cut"
	c.password = "secret"
	_check(not str(c.to_dict()).contains("secret") and c.to_dict()["has_password"], "the password is never shared")
	c.is_private = true
	_check(TableConfig.from_dict(c.to_dict()) != null, "joining phones accept a private table")
	c.password = ""
	_check(not c.problem(_mindi, 10_000).is_empty(), "a private table without a password is refused")
	_check(not TableConfig.create_default(Games.find(&"kachuful"), "A").problem(Games.find(&"kachuful"), 10_000).is_empty(),
			"no tables for coming-soon games")


func _test_lobby() -> void:
	var config := TableConfig.create_default(_mindi, "Host")
	config.is_private = true
	config.password = "tens"
	var l := Lobby.create(config, _mindi, _person("host"))
	_check(l.player_count() == 1 and l.seat_of("host") == 0 and not l.can_start(), "the host sits down first")
	_check(l.join(_person("a"), "wrong") == Lobby.JoinResult.WRONG_PASSWORD, "wrong password is refused")
	_check(l.join(_person("a", 299), "tens") == Lobby.JoinResult.NOT_ENOUGH_CHIPS, "too few chips is refused")
	_check(l.join({}, "tens") == Lobby.JoinResult.INVALID, "a player without an id is refused")
	for id: String in ["a", "b", "stranger"]:
		l.join(_person(id), "tens")
	_check(l.player_count() == 4, "four players fill the table")
	_check(l.join(_person("a"), "tens") == Lobby.JoinResult.OK and l.player_count() == 4, "joining twice takes one seat")
	_check(l.join(_person("friend"), "tens") == Lobby.JoinResult.FULL, "a fifth player finds it full")
	_check(not l.remove("a", "stranger"), "only the host can remove players")
	_check(l.remove("host", "stranger") and l.player_count() == 3, "the host removes the stranger")
	_check(l.join(_person("stranger"), "tens") == Lobby.JoinResult.REMOVED, "a removed player cannot come back")
	_check(l.join(_person("friend"), "tens") == Lobby.JoinResult.OK, "the friend gets the freed seat")
	_check(not l.remove("host", "host") and not l.leave("host"), "the host cannot be removed")
	_check(not l.can_start(), "cannot start until everyone is ready")
	for id: String in ["a", "b", "friend"]:
		l.set_ready(id, true)
	_check(l.can_start(), "can start when full and ready")
	_check(not l.move("a", 0), "cannot take an occupied seat")
	l.leave("b")
	_check(not l.can_start() and l.move("a", 2) and l.seat_of("a") == 2, "can move to a free seat")
	_check(not l.move("a", 9) and not l.move("nobody", 1), "bad moves are refused")
	l.set_ready("friend", true)
	var friend := l.seat_of("friend")
	_check(not l.swap("a", 2, friend), "only the host can swap players")
	_check(not l.swap("host", 0, 0) and not l.swap("host", 0, 1) and not l.swap("host", 0, 9), "a swap needs two seated players")
	_check(l.swap("host", 0, friend) and l.seat_of("friend") == 0 and l.seat_of("host") == friend, "the host swaps two players")
	_check(l.seats[friend]["ready"] and not l.seats[0]["ready"], "the swapped player confirms again, the host stays ready")


func _test_screens() -> void:
	add_child(load("res://core/main.tscn").instantiate())
	await get_tree().process_frame
	Nav.go(&"create_table", {"game_id": &"mindi"})
	var s := Nav.current_screen
	_check(s.get_node("%GameRows").get_child_count() == 2, "the form shows Mindi's rules")
	_check(s.get_combined_minimum_size().x <= 1312.0 and s.get_node("Buttons").get_combined_minimum_size().x <= 1312.0, "the form fits a 4:3 screen")
	for i in 3:
		s.get_node("%MinBet").get_node("%Plus").pressed.emit()
	_check(s._config.min_bet == 500 and s._config.bet == 500 and s._config.max_bet == 500, "raising the minimum pushes the bet up")
	s.get_node("%MaxBet").get_node("%Minus").pressed.emit()
	_check(s._config.min_bet == 200 and s._config.bet == 200, "lowering the maximum pushes the bet down")
	_check(s.get_node("%StartBet").get_node("%Plus").disabled, "the starting bet stays within the limits")
	_check(not s.get_node("%Password").visible, "public tables have no password field")
	s.get_node("%Privacy").button_pressed = true
	_check(s.get_node("%Password").visible, "private tables do")
	s.get_node("%TableName").text_changed.emit(" ")
	_check(s.get_node("%Create").disabled, "a table needs a name")
	s.get_node("%TableName").text_changed.emit("Friday")
	_check(s.get_node("%Create").disabled, "a private table needs a password")
	s.get_node("%Password").text = "tens"
	s.get_node("%Password").text_changed.emit("tens")
	s.get_node("%Create").pressed.emit()
	_check(Nav.current_route() == &"lobby" and Table.is_host(), "Open table leads to the lobby")

	s = Nav.current_screen
	_check(s._spots.size() == 4, "the lobby has four seats")
	_check(s.get_node("%Start").disabled, "Start is locked while seats are empty")
	for i in 5:
		Table.add_test_player()
	_check(Table.lobby.player_count() == 4 and not s.get_node("%Start").disabled, "Start unlocks when full")
	s._spots[1].remove_pressed.emit()
	_check(s.get_node("%Confirm").visible and Table.lobby.player_count() == 4, "removing asks first")
	s.get_node("%Confirm").get_node("%Confirm").pressed.emit()
	_check(Table.lobby.player_count() == 3 and s.get_node("%Start").disabled, "confirming removes the player")
	s._spots[1].sit_pressed.emit()
	_check(Table.lobby.seat_of(Player.id) == 1, "Sit here moves you")
	Table.add_test_player()
	var ids: Array = Table.lobby.seats.map(func(seat: Dictionary) -> String: return seat["id"])
	s._spots[0].pick_pressed.emit()
	_check(s._spots[0].picked, "tapping a player marks them")
	s._spots[0].pick_pressed.emit()
	_check(not s._spots[0].picked and Table.lobby.seat_of(ids[0]) == 0, "tapping them again cancels")
	s._spots[0].pick_pressed.emit()
	s._spots[2].pick_pressed.emit()
	_check(Table.lobby.seat_of(ids[0]) == 2 and Table.lobby.seat_of(ids[2]) == 0, "tapping two players swaps them")
	_check(Table.lobby.can_start() and not s.get_node("%Start").disabled, "bots stay ready, so Start stays open")
	s._spots[3].pick_pressed.emit()
	Nav.back()
	_check(not s._spots[3].picked and not s.get_node("%Confirm").visible, "back cancels a chosen player first")
	Nav.back()
	_check(Nav.current_route() == &"lobby" and s.get_node("%Confirm").visible, "back asks before closing the table")
	Nav.back()
	_check(Nav.current_route() == &"lobby" and not s.get_node("%Confirm").visible, "back again closes the question")
	Nav.back()
	s.get_node("%Confirm").get_node("%Confirm").pressed.emit()
	_check(Nav.current_route() == &"create_table" and Table.lobby == null, "closing the table returns to the form")
	_check(Nav.current_screen.get_node("%TableName").text == "Friday", "the form remembers the settings")
	_check(Chips.wallet.balance == 10_000, "no chips move in the lobby")


func _save_shots(dir: String) -> void:
	for window_size: Vector2i in [Vector2i(1200, 540), Vector2i(960, 540), Vector2i(720, 540)]:
		get_window().size = window_size
		Table.leave()
		Nav.go(&"create_table", {"game_id": &"mindi"})
		await _shot("%s/p3_%d_create.png" % [dir, window_size.x])
		Nav.current_screen.get_node("%Create").pressed.emit()
		Table.add_test_player()
		Table.add_test_player()
		Table.lobby.set_ready(Table.lobby.seats[1]["id"], false)
		await _shot("%s/p3_%d_lobby.png" % [dir, window_size.x])
		Nav.back()
		await _shot("%s/p3_%d_confirm.png" % [dir, window_size.x])


func _shot(path: String) -> void:
	await get_tree().create_timer(0.5).timeout
	get_viewport().get_texture().get_image().save_png(path)
