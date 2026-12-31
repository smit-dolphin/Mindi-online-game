extends Node
## Run: godot --headless --path . res://tests/phase4_test.tscn
## Real network connections on this computer. Uses its own save files.
## Pass "-- --shots=/some/dir --width=1200" (without --headless) to save
## screenshots at that window width instead of running the checks.

const PROFILE := "user://test_profile.json"
const WALLET := "user://test_wallet.json"

var _failures := 0
var _clients: Array[ClientSession] = []
var _closing: Array[HostSession] = []
var _end_messages: Dictionary[ClientSession, String] = {}
var _remote_host: HostSession
var _remote_responder: LanResponder
var _remote_listing := {}


func _ready() -> void:
	_clean()
	Player.load_from(PROFILE)
	Player.set_display_name("Asha")
	Chips.load_from(WALLET)
	var shots_dir := ""
	var width := 1200
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--shots="):
			shots_dir = arg.trim_prefix("--shots=")
		elif arg.begins_with("--width="):
			width = int(arg.trim_prefix("--width="))
	if shots_dir.is_empty():
		_test_addresses()
		await _test_hosting()
		await _test_joining()
	else:
		await _save_shots(shots_dir, width)
	_clean()
	print("PASSED" if _failures == 0 else "FAILED: %d" % _failures)
	get_tree().quit(mini(_failures, 1))


func _process(_delta: float) -> void:
	for session in _closing:
		session.poll()
	for client in _clients:
		client.poll()
	if _remote_host != null:
		_remote_host.poll()
	if _remote_responder != null:
		_remote_responder.poll()


func _clean() -> void:
	JsonStore.erase(PROFILE)
	JsonStore.erase(WALLET)


func _check(ok: bool, what: String) -> void:
	print("%s  %s" % ["ok  " if ok else "FAIL", what])
	if not ok:
		_failures += 1


## Waits until the condition holds. Returns false after the time limit.
func _until(condition: Callable, seconds: float = 4.0) -> bool:
	var deadline := Time.get_ticks_msec() + int(seconds * 1000)
	while Time.get_ticks_msec() < deadline:
		if condition.call():
			return true
		await get_tree().process_frame
	return false


func _client(id: String, password: String = "", key: String = "k", chips: int = 10_000) -> ClientSession:
	var info := {"id": id, "name": id.to_upper(), "avatar": 2, "chips": chips}
	var client := ClientSession.new(LanNetwork.open_client("127.0.0.1", Table._port), info, key, password)
	client.ended.connect(_on_client_ended.bind(weakref(client)))
	_clients.append(client)
	return client


func _on_client_ended(message: String, _needs_password: bool, client: WeakRef) -> void:
	_end_messages[client.get_ref()] = message


func _is_in(client: ClientSession) -> Callable:
	return func() -> bool: return client.lobby != null


func _has_ended(client: ClientSession) -> Callable:
	return func() -> bool: return _end_messages.has(client)


func _test_addresses() -> void:
	_check(LanNetwork.parse_address(" 192.168.1.5 ") == {"address": "192.168.1.5", "port": LanNetwork.GAME_PORT}, "a plain address")
	_check(LanNetwork.parse_address("10.0.0.2:45871")["port"] == 45871, "an address with a port")
	for bad: String in ["", "192.168.1.", "hello", "1.2.3.4:x", "1.2.3.4:99999", "1.2.3.4:5:6"]:
		_check(LanNetwork.parse_address(bad).is_empty(), "refused address: '%s'" % bad)


func _test_hosting() -> void:
	var config := TableConfig.create_default(Games.find(&"mindi"), "Asha")
	config.is_private = true
	config.password = "tens"
	_check(Table.host(config).is_empty(), "hosting opens a table")

	var a := _client("a", "tens")
	_check(await _until(_is_in(a)), "a player joins over the network")
	_check(a.lobby.config.table_name == "Asha's table" and a.lobby.seats[0]["name"] == "Asha", "they see the host's table")
	_check(a.lobby.config.password.is_empty(), "they never receive the password")

	var wrong := _client("w", "nope")
	_check(await _until(_has_ended(wrong)) and _end_messages[wrong] == "Wrong password.", "a wrong password is refused with a reason")
	var poor := _client("p", "tens", "k", 10)
	_check(await _until(_has_ended(poor)) and "chips" in _end_messages[poor], "too few chips is refused with a reason")
	var copy := _client("a", "tens", "stolen")
	_check(await _until(_has_ended(copy)) and "already" in _end_messages[copy], "nobody can take over another player's seat")
	var fake_host := _client(Player.id, "tens")
	_check(await _until(_has_ended(fake_host)), "nobody can pose as the host")

	var odd := LanNetwork.open_client("127.0.0.1", Table._port)
	var poll_odd := func() -> bool:
		odd.poll()
		return odd._was_connected
	_check(await _until(poll_odd), "a stranger can connect")
	for junk: Dictionary in [{"type": 1}, {"type": Protocol.ASK_BET, "key": 4}, {"type": Protocol.HELLO, "version": "x"}]:
		odd.send(Transport.SERVER, junk)
	await _until(func() -> bool:
		odd.poll()
		return false, 0.5)
	odd.close()
	_check(Table.lobby.player_count() == 2, "junk from a stranger is ignored")

	var b := _client("b", "tens")
	var c := _client("c", "tens")
	_check(await _until(func() -> bool: return Table.lobby.player_count() == 4), "four players fill the table")
	_check(await _until(func() -> bool: return a.lobby.player_count() == 4), "every phone sees the new players")
	var friend := _client("friend", "tens")
	_check(await _until(_has_ended(friend)) and "full" in _end_messages[friend], "a fifth player is told the table is full")

	for client: ClientSession in [a, b, c]:
		client.request({"type": Protocol.READY, "ready": true})
	_check(await _until(Table.lobby.can_start), "ready reaches the host")
	_check(await _until(func() -> bool: return b.lobby.can_start()), "and every other phone")

	for junk: Dictionary in [{}, {"type": 5}, {"type": [1]}, {"type": Protocol.CHIPS, "chips": "x"}, {"type": Protocol.MOVE}, {"type": Protocol.MOVE, "seat": "x"},
			{"type": Protocol.MOVE, "seat": -1}, {"type": Protocol.MOVE, "seat": 0}, {"type": Protocol.READY, "ready": 1}]:
		a.request(junk)
	await get_tree().create_timer(0.3).timeout
	_check(Table.lobby.can_start() and Table.lobby.seat_of(Player.id) == 0, "bad requests change nothing")

	Table.remove_player("c")
	_check(await _until(_has_ended(c)) and "removed" in _end_messages[c], "a removed player is told so")
	var again := _client("c", "tens")
	_check(await _until(_has_ended(again)) and "removed" in _end_messages[again], "and cannot come back")
	friend = _client("friend", "tens")
	_check(await _until(_is_in(friend)), "the friend gets the seat")

	var a_again := _client("a", "tens")
	_check(await _until(_is_in(a_again)) and Table.lobby.player_count() == 4, "a returning player with the right key gets the same seat")
	_check(await _until(_has_ended(a)), "their old connection is dropped")
	a_again.close()
	_check(await _until(func() -> bool: return Table.lobby.seat_of("a") < 0), "leaving frees the seat")
	a_again = _client("a", "tens")
	await _until(_is_in(a_again))
	var seat := Table.lobby.seats.find_custom(func(s: Dictionary) -> bool: return s.is_empty())
	if seat < 0:
		b.close()
		await _until(func() -> bool: return Table.lobby.seat_of("b") < 0)
		seat = Table.lobby.seats.find_custom(func(s: Dictionary) -> bool: return s.is_empty())
	a_again.request({"type": Protocol.MOVE, "seat": seat})
	_check(await _until(func() -> bool: return Table.lobby.seat_of("a") == seat), "a player can change seat")

	var scanner := LanScanner.new()
	scanner.open()
	var found := func() -> bool:
		scanner.poll()
		return scanner.tables.has(Table._table_id)
	_check(await _until(found), "the table shows up in a search")
	_check(scanner.tables[Table._table_id]["locked"], "it is listed with a lock")
	config.password = ""
	_check(await _until(func() -> bool: return not found.call(), 6.0), "a private table without a password is hidden")
	config.is_private = false
	_check(await _until(found), "a public table is listed")
	Table.leave()
	_check(await _until(func() -> bool: return not found.call(), 6.0), "a closed table disappears")
	scanner.close()
	_check(await _until(_has_ended(friend)) and "closed" in _end_messages[friend], "players are told when the host leaves")
	_clients.clear()
	_end_messages.clear()


## This time the app is the one joining, through the real screens.
func _test_joining() -> void:
	_open_remote_table("tens")
	add_child(load("res://core/main.tscn").instantiate())
	await get_tree().process_frame
	Nav.go(&"join_table", {"game_id": &"mindi"})
	var s := Nav.current_screen
	_check(await _until(func() -> bool: return s.get_node("%Tables").get_child_count() == 1), "the join screen lists the table")
	_check(not s.get_node("%Searching").visible, "the searching text goes away")
	s.get_node("%Tables").get_child(0).pressed.emit()
	var dialog := s.get_node("%PasswordDialog")
	_check(dialog.visible, "a locked table asks for the password")
	dialog.get_node("%Field").text = "bad"
	dialog.get_node("%Join").pressed.emit()
	_check(await _until(func() -> bool: return dialog.visible), "a wrong password asks again")
	dialog.get_node("%Field").text = "tens"
	dialog.get_node("%Join").pressed.emit()
	_check(await _until(func() -> bool: return Nav.current_route() == &"lobby"), "the right password opens the lobby")
	s = Nav.current_screen
	_check(s.get_node("%Ready").visible and not s.get_node("%Start").visible and not s.get_node("%AddTest").visible,
			"a joined player sees Ready, not Start")
	_check(not s._spots[0].get_node("%Remove").visible, "a joined player cannot remove anyone")
	s.get_node("%Ready").button_pressed = true
	var my_seat := _remote_host.lobby.seat_of(Player.id)
	_check(await _until(func() -> bool: return _remote_host.lobby.seats[my_seat]["ready"]), "Ready reaches the host")
	_remote_host.remove_player(Player.id)
	_check(await _until(func() -> bool: return Nav.current_route() == &"join_table"), "being removed returns to the join screen")
	_check("removed" in Nav.current_screen.get_node("%Message").text and Table.lobby == null, "with the reason")
	_close_remote_table()

	_open_remote_table("")
	s = Nav.current_screen
	s.get_node("%Address").text = "127.0.0.1:%d" % _remote_listing["port"]
	s.get_node("%JoinAddress").pressed.emit()
	_check(await _until(func() -> bool: return Nav.current_route() == &"lobby"), "joining by address works")
	_close_remote_table()
	_check(await _until(func() -> bool: return Nav.current_route() == &"join_table", 10.0), "a closed table returns to the join screen")
	s = Nav.current_screen
	s.get_node("%Address").text = "127.0.0.1:9"
	s.get_node("%JoinAddress").pressed.emit()
	_check(await _until(func() -> bool: return "Could not reach" in s.get_node("%Message").text, 10.0), "an unreachable address gives up with a reason")
	_check(not s.get_node("%JoinAddress").disabled, "and lets you try again")
	Nav.back()


func _open_remote_table(password: String) -> void:
	var game := Games.find(&"mindi")
	var config := TableConfig.create_default(game, "Ravi")
	config.is_private = not password.is_empty()
	config.password = password
	var lobby := Lobby.create(config, game, {"id": "ravi", "name": "Ravi", "avatar": 4, "chips": 10_000})
	var network := LanNetwork.open_host()
	_remote_host = HostSession.new(network["transport"], lobby)
	_remote_listing = {
		"table_id": "remote%d" % randi(), "version": Protocol.VERSION, "port": network["port"],
		"table_name": config.table_name, "game_id": "mindi", "summary": config.summary(game),
		"players": 1, "seat_count": 4, "locked": not password.is_empty(),
	}
	_remote_responder = LanResponder.new(func() -> Dictionary: return _remote_listing)
	_remote_responder.open()


func _close_remote_table() -> void:
	_remote_host.close()
	_closing.append(_remote_host)
	_remote_responder.close()
	_remote_host = null
	_remote_responder = null


func _save_shots(dir: String, width: int) -> void:
	add_child(load("res://core/main.tscn").instantiate())
	_open_remote_table("tens")
	for window_size: Vector2i in [Vector2i(width, 540)]:
		get_window().size = window_size
		Nav.go(&"join_table", {"game_id": &"mindi"})
		await get_tree().create_timer(1.0).timeout
		await _shot("%s/p4_%d_join.png" % [dir, window_size.x])
		Nav.current_screen.get_node("%Tables").get_child(0).pressed.emit()
		await _shot("%s/p4_%d_password.png" % [dir, window_size.x])
		Nav.back()
		Nav.current_screen._join("tens")
		await _until(func() -> bool: return Nav.current_route() == &"lobby")
		await _shot("%s/p4_%d_lobby.png" % [dir, window_size.x])
		Nav.back()
		await get_tree().create_timer(0.3).timeout
		Table.host(TableConfig.create_default(Games.find(&"mindi"), "Asha"))
		Nav.go(&"lobby")
		await _shot("%s/p4_%d_host.png" % [dir, window_size.x])
		Table.leave()
	_close_remote_table()


func _shot(path: String) -> void:
	await get_tree().create_timer(0.5).timeout
	get_viewport().get_texture().get_image().save_png(path)
