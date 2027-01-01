extends Node
## Run: godot --headless --path . res://tests/phase6_test.tscn
## Uses its own save files. "-- --part=1" to 3 runs one part, so the slow parts
## can run side by side. Pass "-- --shots=/some/dir --width=1200" (without
## --headless) to save screenshots at that window width instead.

const PROFILE := "user://test_profile.json"
const WALLET := "user://test_wallet.json"
const BETS := "user://test_bets.json"

var _failures := 0
var _remote: HostSession
var _remote_port := 0
var _clients: Array[ClientSession] = []
var _closing: Array[HostSession] = []
var _views: Dictionary[String, Dictionary] = {}


func _ready() -> void:
	# The checks play at once; the countdown has its own.
	HostSession.countdown_msec = 0
	DealResult.delay = 0.0
	_clean()
	Player.load_from(PROFILE)
	Player.set_display_name("Asha")
	Chips.load_from(WALLET)
	Table.bet_collector.load_from(BETS)
	var shots_dir := ""
	var width := 1200
	var part := 0
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--shots="):
			shots_dir = arg.trim_prefix("--shots=")
		elif arg.begins_with("--width="):
			width = int(arg.trim_prefix("--width="))
		elif arg.begins_with("--part="):
			part = int(arg.trim_prefix("--part="))
	add_child(load("res://core/main.tscn").instantiate())
	await get_tree().process_frame
	if shots_dir.is_empty():
		if part in [0, 1]:
			_test_deal_bets()
			_test_away_bets()
			_test_mindi_results()
			await _test_hosting()
			_test_no_bets_with_bots()
			await _test_shortage()
			await _test_end_after_player_left()
			await _test_joined_player()
		if part in [0, 2]:
			await _test_leaving()
		if part in [0, 3]:
			await _test_lost_host()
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
	if _remote != null:
		_remote.poll()


func _clean() -> void:
	for path: String in [PROFILE, WALLET, BETS]:
		JsonStore.erase(path)


func _check(ok: bool, what: String) -> void:
	print("%s  %s" % ["ok  " if ok else "FAIL", what])
	if not ok:
		_failures += 1


func _until(condition: Callable, seconds: float = 5.0) -> bool:
	var deadline := Time.get_ticks_msec() + int(seconds * 1000)
	while Time.get_ticks_msec() < deadline:
		if condition.call():
			return true
		await get_tree().process_frame
	return false


func _reset_wallet(chips: int = 10_000) -> void:
	JsonStore.erase(WALLET)
	Chips.load_from(WALLET)
	Chips.wallet.balance = chips


func _test_deal_bets() -> void:
	var b := DealBets.new()
	b.open("m/1", 100, 3, [true, true, false, true])
	_check(b.stakes == [300, 300, 0, 300] and b.pot() == 300, "three bets are held, the pot shows one each and none for a bot")
	_check(b.view_for(0)["payout"] == -1, "nothing is paid while the deal runs")
	b.settle([2, -2, 2, -2])
	_check(b.payouts == [700, 100, 0, 100], "with a bot as partner the winner gets what both losers paid")
	b.settle([-2, 2, -2, 2])
	_check(b.payouts == [700, 100, 0, 100], "a deal settles only once")
	for betting: Array in [[true, true, true, false], [true, true, false, true], [true, true, false, false], [true, true, true, true]]:
		for bets: int in [1, -1, 2, -3]:
			var seats: Array[bool] = []
			seats.assign(betting)
			var d := _settled([bets, -bets, bets, -bets], [false, false, false, false], seats)
			_check(d.payouts.reduce(func(a: int, c: int) -> int: return a + c) == d.stakes.reduce(func(a: int, c: int) -> int: return a + c),
					"no chips appear or vanish with bots: %s, %d" % [betting, bets])
	_check(_settled([1, -1, 1, -1], [false, false, false, false], [true, true, true, false]).payouts == [350, 200, 350, 0], "two winners share the one loser's bet")
	b.open("m/2", 100, 3, [true, true, true, true])
	b.settle([0, 0, 0, 0])
	_check(b.payouts == [300, 300, 300, 300], "a draw returns everything")
	for bad: Array in [[1, 1, -1, 1], [4, -4, 4, -4], [1, -1]]:
		b.open("m/3", 100, 3, [true, true, true, true])
		var results: Array[int] = []
		results.assign(bad)
		b.settle(results)
		_check(b.payouts == [300, 300, 300, 300], "wrong results are refunded: %s" % [bad])


func _settled(results: Array[int], is_away: Array[bool], betting: Array[bool] = [true, true, true, true], teams: int = 2) -> DealBets:
	var b := DealBets.new()
	b.open("m/9", 100, 3, betting)
	b.settle(results, is_away, teams)
	return b


## Leaving a game must never pay.
func _test_away_bets() -> void:
	var b := _settled([1, -1, 1, -1], [true, false, false, false])
	_check(b.payouts == [300, 200, 500, 200], "away and won: the bet comes back and the partner gets both winnings")
	_check(b.missed[0] == 100 and b.partner_shares[2] == 100, "and both can be told why")
	b = _settled([-1, 1, -1, 1], [true, false, false, false])
	_check(b.payouts == [200, 400, 200, 400], "away and lost: each partner pays their own loss")
	b = _settled([3, -3, 3, -3], [true, false, false, false])
	_check(b.payouts == [300, 0, 900, 0], "a Whitewash gives the partner six bets")
	b = _settled([1, -1, 1, -1], [true, false, true, false])
	_check(b.payouts == [300, 200, 300, 200], "with both partners away nobody gets the winnings")
	b = _settled([1, -1, 1, -1], [true, false, true, false], [true, true, false, true])
	_check(b.payouts == [300, 200, 0, 200], "a bot partner gets none")
	b = _settled([0, 0, 0, 0], [true, true, false, false])
	_check(b.payouts == [300, 300, 300, 300], "a draw returns everything")
	b = _settled([1, -1, 1, -1], [true, false, false, false], [true, true, true, true], 0)
	_check(b.payouts == [300, 200, 400, 200], "without teams nobody else gets them")


func _test_mindi_results() -> void:
	var r := MindiRules.new()
	for case: Array in [[1, 1, [-1, 1, -1, 1]], [0, 3, [1, -1, 1, -1]], [-1, 1, [0, 0, 0, 0]]]:
		r.result = {"winner": case[0], "multiplier": case[1]}
		_check(r.chip_results() == case[2], "Mindi results for winner %d, x%d" % [case[0], case[1]])


func _finish_deal(session: HostSession, winner: int, multiplier: int) -> void:
	var rules: MindiRules = session.current_match.rules
	rules.phase = MindiRules.Phase.DEAL_OVER
	rules.trick.clear()
	rules.result = {"winner": winner, "multiplier": multiplier, "kot": multiplier == 2,
		"whitewash": multiplier == 3, "tens": [3, 1], "tricks": [8, 5]}
	session.current_match._continue()


func _client(id: String, port: int, chips: int = 10_000) -> ClientSession:
	var info := {"id": id, "name": id.to_upper(), "avatar": 2, "chips": chips}
	var client := ClientSession.new(LanNetwork.open_client("127.0.0.1", port), info, "k", "")
	client.game_received.connect(func(view: Dictionary) -> void: _views[id] = view)
	_clients.append(client)
	return client


func _open_table(chips: int = 10_000) -> void:
	Table.host(TableConfig.create_default(Games.find(&"mindi"), "Asha"))
	for id: String in ["a", "b", "c"]:
		_client(id, Table._port, chips if id == "a" else 10_000)
	await _until(func() -> bool: return Table.lobby.player_count() == 4)
	for client in _clients:
		client.request({"type": Protocol.READY, "ready": true})
	await _until(Table.lobby.can_start)


func _close_table() -> void:
	Table.leave()
	for client in _clients:
		client.close()
	_clients.clear()
	_views.clear()


func _test_hosting() -> void:
	await _open_table()
	_check(Table.start_match().is_empty(), "the game starts when everyone can pay")
	var session := Table._host_session
	var bet_id := session.bets.bet_id
	_check(Chips.wallet.balance == 9_900 and Chips.wallet.held.has(bet_id), "the host's chips are held too")
	_check(await _until(func() -> bool: return _views.size() == 3), "everyone gets the deal")
	_check(_views["a"]["chips"]["stake"] == 100 and _views["a"]["chips"]["pot"] == 400, "with their stake and the pot")
	Table.set_bet(200)
	_check(Table.lobby.config.bet == 100, "the bet cannot change during a deal")
	Table._host_session.handle_request("a", {"type": Protocol.CHIPS, "chips": 999_999})
	_check(Table.lobby.seats[Table.lobby.seat_of("a")]["chips"] == 9_900, "nor can anyone's chips")
	_finish_deal(session, 0, 2)
	_check(Chips.wallet.balance == 10_100 and Chips.wallet.held.is_empty(), "a Kot wins one bet, no more")
	_check(await _until(func() -> bool: return _views["a"]["chips"]["payout"] >= 0), "everyone gets the settlement")
	var total := 0
	for seat in Table.lobby.seats:
		total += seat["chips"]
	_check(total == 40_000, "no chips appear or vanish")
	session._send_game()
	_check(Chips.wallet.balance == 10_100, "hearing the result twice pays once")

	Table.set_bet(5_000)
	_check(Table.lobby.config.bet == 100, "a bet above the limit is refused")
	Table.set_bet(200)
	Table.next_deal()
	_check(session.bets.bet_id != bet_id and Chips.wallet.held_total() == 200, "the next deal uses the new bet")
	Table.end_match()
	_check(Chips.wallet.balance == 10_100 and Chips.wallet.held.is_empty(), "ending a deal early returns the bets")
	_check(Table.lobby.seats.all(func(s: Dictionary) -> bool: return s["chips"] in [10_100, 9_900]), "for every player")

	Table.start_match()
	_clients[2].close()
	await _until(func() -> bool: return session._away.has("c"), 16.0)
	_finish_deal(session, 1, 1)
	_check(session._settled["c"].has(session.bets.bet_id), "the bet of a player who left still counts")
	Table.next_deal()
	_check(session.bets.stakes[Table.lobby.seat_of("c")] == 0, "but they bet on no further deals")
	Table.leave()
	_check(Chips.wallet.held.is_empty(), "a host who leaves gets their open bet back")
	_close_table()


## Bots only, or bots on one whole side: nothing is bet.
func _test_no_bets_with_bots() -> void:
	_reset_wallet()
	Nav.go(&"join_table")
	Table.host(TableConfig.create_default(Games.find(&"mindi"), "Asha"))
	Nav.go(&"lobby")
	for i in 3:
		Table.add_test_player()
	_check(not Nav.current_screen.get_node("%Pile").visible, "the lobby shows no chips when all others are bots")
	Nav.current_screen.get_node("%Start").pressed.emit()
	_check(Chips.wallet.balance == 10_000 and Chips.wallet.held.is_empty(), "nothing is held")
	_check(not Nav.current_screen.get_node("%PotPile").visible, "and there is no pot")
	_finish_deal(Table._host_session, 0, 3)
	_check(Chips.wallet.balance == 10_000 and Nav.current_screen.get_node("%Result").get_node("%Chips").text == "No bet", "winning pays nothing")
	Table.leave()
	Nav.back_to(&"game_select")


func _test_shortage() -> void:
	_reset_wallet()
	await _open_table(150)
	Table.start_match()
	var session := Table._host_session
	_finish_deal(session, 1 - Table.lobby.seat_of("a") % 2, 1)
	_check("A doesn't have enough chips" in Table.deal_problem(), "a player who ran short is named")
	_check(await _until(func() -> bool: return _clients[0].lobby.chip_problem == Table.deal_problem()), "and everyone is told")
	var before := session.bets.bet_id
	Table.next_deal()
	_check(session.bets.bet_id == before, "and the next deal waits")
	Table.set_bet(50)
	_check(Table.deal_problem().is_empty(), "a lower bet solves it")
	Table.set_bet(100)
	_clients[0].request({"type": Protocol.CHIPS, "chips": 10_000})
	_check(await _until(func() -> bool: return Table.deal_problem().is_empty()), "so does a refill")
	_close_table()


## Reported bug: a player leaves, a bot finishes the deal, the host ends the game.
func _test_end_after_player_left() -> void:
	_reset_wallet()
	Nav.go(&"join_table")
	await _open_table()
	Nav.go(&"lobby")
	Nav.current_screen.get_node("%Start").pressed.emit()
	var session := Table._host_session
	_clients[1].close()
	await _until(func() -> bool: return session._away.has("b"), 16.0)
	_finish_deal(session, 0, 1)
	var result := Nav.current_screen.get_node("%Result")
	_check(result.visible, "the deal finishes with a bot in the seat")
	var errors := ErrorCounter.new()
	OS.add_logger(errors)
	result.get_node("%End").pressed.emit()
	OS.remove_logger(errors)
	_check(errors.count == 0, "the host can end the game after a player left")
	_check(Nav.current_route() == &"lobby" and Table.lobby.player_count() == 3, "back in the lobby, that seat is free")
	_check(await _until(func() -> bool: return _views.get("a", {}).is_empty() and _clients[0].lobby.player_count() == 3), "and the other phones agree")
	_close_table()
	Nav.back_to(&"game_select")


class ErrorCounter extends Logger:
	var count := 0

	func _log_error(_function: String, _file: String, _line: int, _code: String, _rationale: String,
			_editor_notify: bool, _error_type: int, _script_backtraces: Array[ScriptBacktrace]) -> void:
		count += 1


## A table on "another phone", with this app as one of the players.
func _open_remote() -> void:
	var game := Games.find(&"mindi")
	var lobby := Lobby.create(TableConfig.create_default(game, "Ravi"), game, {"id": "ravi", "name": "Ravi", "avatar": 4, "chips": 10_000})
	var network := LanNetwork.open_host()
	_remote_port = network["port"]
	_remote = HostSession.new(network["transport"], lobby)


func _join_remote() -> void:
	Nav.go(&"join_table")
	Nav.current_screen.get_node("%Address").text = "127.0.0.1:%d" % _remote_port
	Nav.current_screen.get_node("%JoinAddress").pressed.emit()
	await _until(func() -> bool: return Nav.current_route() == &"lobby")
	for i in 2:
		var id := "test-%d" % i
		_remote.lobby.join({"id": id, "name": "Bot", "avatar": 1, "chips": 10_000}, "")
		_remote.lobby.set_ready(id, true)
	Table.set_ready(true)
	await _until(_remote.lobby.can_start)
	_remote.start_match()
	_remote.current_match.bot_delay_msec = 1_000_000
	await _until(func() -> bool: return Nav.current_route() == &"game")


func _close_remote() -> void:
	if _remote != null:
		_remote.close()
		_closing.append(_remote)
	_remote = null


func _my_remote_team() -> int:
	return _remote.lobby.seat_of(Player.id) % 2


func _test_joined_player() -> void:
	_reset_wallet()
	_open_remote()
	await _join_remote()
	_check(Chips.wallet.balance == 9_900, "a joined player's chips are held")
	_check(Nav.current_screen.get_node("%Pot").text == "200", "the pot shows the bets of the two real players")
	_finish_deal(_remote, _my_remote_team(), 3)
	_check(await _until(func() -> bool: return Chips.wallet.balance == 10_100), "a Whitewash wins one bet, no more")
	var result := Nav.current_screen.get_node("%Result")
	_check(result.visible and result.get_node("%Chips").text == "+100", "the result shows the chips won")
	_check(not result.get_node("%Buttons").visible and result.get_node("%Waiting").visible, "only the host gets the choices")
	_remote.next_deal()
	await _until(func() -> bool: return Chips.wallet.balance == 10_000)
	_remote.end_match()
	_check(await _until(func() -> bool: return Chips.wallet.balance == 10_100 and Nav.current_route() == &"lobby"),
			"when the host ends the game the bet comes back")

	# A host asking for more than the table's limits.
	_remote.start_match()
	await _until(func() -> bool: return Nav.current_route() == &"game")
	Table.game_view = {}
	_check(not Table._update_bet({"chips": {"bet_id": "x", "bet": 5_000, "stake": 5_000, "payout": -1}}), "a bet above the limits is refused by the player's phone")
	_check(not Table._update_bet({"chips": {"bet_id": "x", "bet": 100, "stake": 300, "payout": -1}}), "and so is a wrong stake")
	Table.leave()
	_close_remote()
	Nav.back_to(&"game_select")


## Leaving on purpose: the bet stays in and the outcome is fetched.
func _test_leaving() -> void:
	_reset_wallet()
	Table.bet_collector.load_from(BETS)
	_open_remote()
	await _join_remote()
	Nav.back()
	_check("stays in" in Nav.current_screen.get_node("%Confirm").get_node("%Message").text, "leaving warns that the bet stays in")
	Nav.current_screen.get_node("%Confirm").get_node("%Confirm").pressed.emit()
	_check(Nav.current_route() == &"join_table" and Chips.wallet.held_total() == 100, "the bet stays held after leaving")
	var s := Nav.current_screen
	_check(await _until(func() -> bool: return s.get_node("%Return").visible, 8.0), "the player is offered to return")
	s.get_node("%Return").pressed.emit()
	await _until(func() -> bool: return not Table.game_view.is_empty())
	_check(Table.lobby != null and Chips.wallet.held_total() == 100, "returning continues with the same bet")
	Table.leave()
	Nav.back_to(&"join_table")
	_finish_deal(_remote, 1 - _my_remote_team(), 1)
	_check(await _until(func() -> bool: return Chips.wallet.held.is_empty(), 8.0) and Chips.wallet.balance == 9_900,
			"a deal lost while away costs the bet")
	_check("-100" in Nav.current_screen.get_node("%Message").text, "and the player is told")
	_close_remote()


func _test_lost_host() -> void:
	_reset_wallet()
	Table.bet_collector.load_from(BETS)
	_open_remote()
	await _join_remote()
	# The host's app crashes: it says nothing. Phase 8 tests the full wait.
	Table._client_session.reconnect_within_msec = 1_000
	_remote = null
	_check(await _until(func() -> bool: return Nav.current_route() == &"join_table", 12.0), "when the host disappears, players leave the table")
	_check(Chips.wallet.held_total() == 100, "the bet is held while the table is checked")
	_check(await _until(func() -> bool: return Chips.wallet.balance == 10_000, 20.0), "and returned when the table is gone")
	_check("returned" in Nav.current_screen.get_node("%Message").text, "with a message")

	# The app itself is closed and opened again.
	Chips.wallet.hold("old/1", 300)
	Table.bet_collector.remember("old/1", "127.0.0.1", 9)
	Chips.wallet.hold("mine/1", 300)
	Chips.load_from(WALLET)
	Table.bet_collector.load_from(BETS)
	Table.bet_collector.refund_untracked()
	_check(Chips.wallet.held.keys() == ["old/1"], "after a restart a host's own bet is returned, a player's bet is checked first")
	_check(await _until(func() -> bool: return Chips.wallet.balance == 10_000, 20.0), "and returned if the table is gone")


func _save_shots(dir: String, width: int) -> void:
	get_window().size = Vector2i(width, 540)
	await get_tree().create_timer(0.3).timeout
	Table.host(TableConfig.create_default(Games.find(&"mindi"), "Asha"))
	Nav.go(&"lobby")
	_client("ravi", Table._port, 350)
	await _until(func() -> bool: return Table.lobby.player_count() == 2)
	_clients[0].request({"type": Protocol.READY, "ready": true})
	Table.add_test_player()
	Table.add_test_player()
	await _until(Table.lobby.can_start)
	Nav.current_screen.get_node("%Start").pressed.emit()
	var session := Table._host_session
	session.current_match.bot_delay_msec = 1_000_000
	session.current_match.trick_pause_msec = 1_000_000
	var rules: MindiRules = session.current_match.rules
	while rules.trick.size() < 3:
		session.current_match.act(rules.turn_seat(), rules.bot_action(rules.turn_seat()))
	await _shot("%s/p6_%d_play.png" % [dir, width])
	_finish_deal(session, 0, 2)
	await _shot("%s/p6_%d_result.png" % [dir, width])
	Table.leave()
	_open_remote()
	await _join_remote()
	_finish_deal(_remote, 1 - _my_remote_team(), 1)
	Chips.wallet.balance = 400
	Nav.current_screen._refresh_result()
	await _shot("%s/p6_%d_lost.png" % [dir, width])
	_remote.next_deal()
	await get_tree().create_timer(0.3).timeout
	Table.leave()
	Nav.back_to(&"join_table")
	await _until(func() -> bool: return Nav.current_screen.get_node("%Return").visible, 8.0)
	await _shot("%s/p6_%d_return.png" % [dir, width])
	_close_remote()


func _shot(path: String) -> void:
	await get_tree().create_timer(0.7).timeout
	get_viewport().get_texture().get_image().save_png(path)
