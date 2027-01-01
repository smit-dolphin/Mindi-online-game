extends Node
## Run: godot --headless --path . res://tests/phase8_test.tscn
## Uses its own save files. "-- --part=1" to 4 runs one part, so the slow parts
## can run side by side. Pass "-- --shots=/some/dir --width=1200" (without
## --headless) to save screenshots at that window width instead.
##
## This app is a player here; the host is a session on "another phone", which
## falls asleep when it is no longer polled.

const PROFILE := "user://test_profile.json"
const WALLET := "user://test_wallet.json"
const BETS := "user://test_bets.json"

var _failures := 0
var _remote: HostSession
var _remote_port := 0
var _remote_sleeps := false
var _closing: Array[HostSession] = []
var _clients: Array[ClientSession] = []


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
			await _test_clock_pause()
			await _test_short_loss()
			await _test_loss_in_lobby()
			await _test_wake_up()
			await _test_host_closes()
			await _test_removed_while_away()
			await _test_host_wakes_up()
			await _test_host_loses_wifi()
			await _test_drawing()
		if part in [0, 2]:
			await _test_deal_ends_while_away()
			await _test_next_deal_while_away()
			await _test_partner_away()
			_test_idle_clock()
			await _test_idle_player()
		if part in [0, 3]:
			await _test_sleeping_host()
		if part in [0, 4]:
			await _test_host_gone()
	else:
		await _save_shots(shots_dir, width)
	_clean()
	print("PASSED" if _failures == 0 else "FAILED: %d" % _failures)
	get_tree().quit(mini(_failures, 1))


func _process(_delta: float) -> void:
	for client in _clients:
		client.poll()
	for session in _closing:
		session.poll()
	if _remote != null and not _remote_sleeps:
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


func _wait(seconds: float) -> void:
	await _until(func() -> bool: return false, seconds)


## A table on "another phone" with two bots, and this app in a running deal.
func _play_remote(start: bool = true) -> void:
	JsonStore.erase(WALLET)
	Chips.load_from(WALLET)
	Table.bet_collector.load_from(BETS)
	var game := Games.find(&"mindi")
	var lobby := Lobby.create(TableConfig.create_default(game, "Ravi"), game, {"id": "ravi", "name": "Ravi", "avatar": 4, "chips": 10_000})
	var network := LanNetwork.open_host()
	_remote_port = network["port"]
	_remote_sleeps = false
	_remote = HostSession.new(network["transport"], lobby)
	Nav.go(&"join_table")
	var began := Time.get_ticks_msec()
	Table.join("127.0.0.1", _remote_port, "")
	if not await _until(func() -> bool: return Nav.current_route() == &"lobby", 9.0):
		_check(false, "joining took over 8 s: %s" % Nav.current_screen.get_node("%Message").text)
	elif Time.get_ticks_msec() - began > 3_000:
		print("      slow join: %d ms" % (Time.get_ticks_msec() - began))
	if not start:
		return
	for i in 2:
		lobby.join({"id": "test-%d" % i, "name": "Bot", "avatar": 1, "chips": 10_000}, "")
		lobby.set_ready("test-%d" % i, true)
	Table.set_ready(true)
	await _until(lobby.can_start)
	_remote.start_match()
	_remote.current_match.bot_delay_msec = 1_000_000
	# The first bot was already about to move.
	_remote.current_match._continue()
	await _until(func() -> bool: return Nav.current_route() == &"game")


func _close_remote() -> void:
	Table.leave()
	if _remote != null:
		_remote.close()
		_closing.append(_remote)
	_remote = null
	Nav.back_to(&"game_select")


func _finish_remote_deal(winner: int) -> void:
	var rules: MindiRules = _remote.current_match.rules
	rules.phase = MindiRules.Phase.DEAL_OVER
	rules.trick.clear()
	rules.result = {"winner": winner, "multiplier": 1, "kot": false, "whitewash": false, "tens": [3, 1], "tricks": [8, 5]}
	_remote.current_match._continue()


func _my_seat() -> int:
	return _remote.lobby.seat_of(Player.id)


## The connection breaks without either side asking for it.
func _cut() -> void:
	_remote._transport.drop(_remote._peer_of[Player.id])


func _overlay() -> bool:
	return Nav.current_screen.get_node("%ConnectionLost").visible


## Wi-Fi is off until the returned Callable is put back.
func _wifi_off() -> Callable:
	var real := Table._client_session.reopen
	Table._client_session.reopen = func() -> Transport: return null
	return real


func _test_clock_pause() -> void:
	var rng := RandomNumberGenerator.new()
	var rules := MindiRules.new()
	rules.setup({&"hukum": "cut"}, 4, rng)
	var m := MatchSession.new(rules, func(_seat: int) -> bool: return false)
	m.turn_msec = 600
	m.next_deal()
	m.poll()
	await _wait(1.2)
	m.poll()
	_check(rules.trick.is_empty(), "time while the phone is asleep does not count")
	_check(m.view_for(0)["msec_left"] > 300, "the player still has their time")
	for i in 80:
		await _wait(0.01)
		m.poll()
	_check(not rules.trick.is_empty(), "and the clock runs on afterwards")


func _run_out_of_time(session: HostSession, seat: int) -> void:
	var m := session.current_match
	m.rules.trick.clear()
	m.rules.phase = MindiRules.Phase.PLAY
	m.rules.turn = seat
	m._turn_ends_at = 0
	m.poll()


func _test_idle_clock() -> void:
	var m := MatchSession.new(MindiRules.new(), func(_seat: int) -> bool: return false)
	m.rules.setup({&"hukum": "cut"}, 4, RandomNumberGenerator.new())
	m.next_deal()
	for i in 4:
		m._turn_ends_at = 0
		m.poll()
	_check(range(4).all(func(s: int) -> bool: return not m.is_idle(s)), "one missed turn is forgiven")
	m.rules.resolve_trick()
	m._continue()
	var seat := m.rules.turn_seat()
	_check(m.act(seat, m.rules.bot_action(seat)) and m._missed_turns.get(seat, 0) == 0, "playing a card starts the count again")
	var next := m.rules.turn_seat()
	m._turn_ends_at = 0
	m.poll()
	_check(m.is_idle(next) and m.view_for(next)["idle"] and next in m.view_for(seat)["bots"], "after two in a row a bot takes over")
	m.come_back(next)
	_check(not m.is_idle(next) and not next in m.view_for(seat)["bots"], "until the player is back")


## This app stays connected to a remote table but does not play.
func _test_idle_player() -> void:
	await _play_remote()
	var seat := _my_seat()
	var notice := func() -> bool: return Nav.current_screen.get_node("%AwayNotice").visible
	_run_out_of_time(_remote, seat)
	await _wait(0.3)
	_check(not notice.call(), "nothing happens after one missed turn")
	_run_out_of_time(_remote, seat)
	_check(await _until(notice), "after the second the player is told that a bot plays")
	Nav.current_screen.get_node("%AwayNotice").get_node("%Back").pressed.emit()
	_check(await _until(func() -> bool: return not notice.call()) and not _remote._is_away(seat), "I'm back gives the seat back")
	_run_out_of_time(_remote, seat)
	_run_out_of_time(_remote, seat)
	_finish_remote_deal(seat % 2)
	_check(await _until(func() -> bool: return Chips.wallet.held.is_empty()) and Chips.wallet.balance == 10_000, "an idle player wins no chips")
	_check("You were away" in Nav.current_screen.get_node("%Result").get_node("%Details").text, "and is told why")
	_remote.next_deal()
	await _until(func() -> bool: return Table.game_view["deal"] == 2)
	_check(_remote.bets.stakes[seat] == 0 and Chips.wallet.held.is_empty(), "and has no bet on the next deal")
	Table.come_back()
	await _until(func() -> bool: return not _remote._is_away(seat))
	_finish_remote_deal(seat % 2)
	_remote.next_deal()
	_check(await _until(func() -> bool: return Chips.wallet.held_total() == 100), "after coming back they bet again")
	_run_out_of_time(_remote, seat)
	_run_out_of_time(_remote, seat)
	_finish_remote_deal(1 - seat % 2)
	_check(await _until(func() -> bool: return Chips.wallet.held.is_empty()) and Chips.wallet.balance == 9_900, "an idle player still pays for a loss")
	_close_remote()


func _test_short_loss() -> void:
	await _play_remote()
	_check(ClientSession.RECONNECT_WITHIN_MSEC == 30_000, "the app tries for 30 seconds")
	var seat := _my_seat()
	var hand: Array = Table.game_view["hand"]
	var bet := Table._bet_id
	var wifi := _wifi_off()
	_cut()
	_check(await _until(_overlay), "losing contact shows it on the table")
	_check(Nav.current_route() == &"game", "and the player stays there")
	_check(await _until(func() -> bool: return _remote._is_bot_seat(seat), 16.0), "a bot sits in")
	Table.act({"kind": "play", "card": 0})
	await _wait(2.5)
	_check(Chips.wallet.held_total() == 100, "the bet stays in")
	Table._client_session.reopen = wifi
	_check(await _until(func() -> bool: return not _overlay(), 16.0), "contact comes back by itself")
	await _until(func() -> bool: return Table._bet_id == bet)
	_check(Nav.current_route() == &"game" and _my_seat() == seat and not _remote._is_bot_seat(seat), "in the same seat, without the bot")
	_check(Table.game_view["hand"] == hand and Table._bet_id == bet and Chips.wallet.held_total() == 100, "with the same cards and bet")
	_finish_remote_deal(seat % 2)
	_check(await _until(func() -> bool: return Chips.wallet.balance == 10_100), "and the deal is paid once")
	for i in 5:
		_cut()
		await _until(_overlay)
		await _until(func() -> bool: return not _overlay(), 16.0)
	_check(await _until(func() -> bool: return _my_seat() == seat and Chips.wallet.balance == 10_100), "losing contact five times changes nothing")
	_cut()
	await _until(_overlay)
	Nav.back()
	_check(Nav.current_route() == &"join_table" and Table.lobby == null, "the player can leave instead of waiting")
	_close_remote()


func _test_loss_in_lobby() -> void:
	await _play_remote(false)
	_cut()
	_check(await _until(_overlay), "the lobby shows a lost connection too")
	_check(await _until(func() -> bool: return not _overlay() and _my_seat() >= 0, 16.0), "and the player gets a seat again")
	_check(Nav.current_route() == &"lobby", "without leaving the lobby")
	_close_remote()


func _test_wake_up() -> void:
	await _play_remote()
	var peer: int = _remote._peer_of[Player.id]
	Table.notification(NOTIFICATION_APPLICATION_PAUSED)
	Table.notification(NOTIFICATION_APPLICATION_RESUMED)
	_check(not Table.is_reconnecting(), "a quick look at another app changes nothing")
	Table.notification(NOTIFICATION_APPLICATION_PAUSED)
	Table._paused_at -= 20.0
	Table.notification(NOTIFICATION_APPLICATION_RESUMED)
	_check(Table.is_reconnecting(), "after a long one the phone connects again at once")
	_check(await _until(func() -> bool: return not Table.is_reconnecting() and _remote._peer_of.get(Player.id, peer) != peer, 12.0), "and is soon back")
	_check(_remote._away.is_empty() and Nav.current_route() == &"game", "and the game goes on")
	_close_remote()


func _test_host_closes() -> void:
	await _play_remote()
	_remote.close()
	_check(await _until(func() -> bool: return Nav.current_route() == &"join_table", 3.0), "when the host closes the table, players leave without a long wait")
	_check(Chips.wallet.balance == 10_000 and Chips.wallet.held.is_empty(), "with their bet returned")
	_check("host closed" in Nav.current_screen.get_node("%Message").text, "and are told why")
	_check(await _until(_remote.is_closed, 4.0), "then the table is really closed")
	_remote = null
	Nav.back_to(&"game_select")


func _test_removed_while_away() -> void:
	await _play_remote(false)
	var wifi := _wifi_off()
	_cut()
	await _until(_overlay)
	await _until(func() -> bool: return _my_seat() < 0, 16.0)
	for id: String in ["x", "y", "z"]:
		_remote.lobby.join({"id": id, "name": id, "avatar": 1, "chips": 10_000}, "")
	Table._client_session.reopen = wifi
	_check(await _until(func() -> bool: return Nav.current_route() == &"join_table", 16.0), "if someone took the seat meanwhile, the player leaves")
	_check("full" in Nav.current_screen.get_node("%Message").text, "and is told the table is full")
	_close_remote()


## This time the app is the host, and its phone wakes up.
func _test_host_wakes_up() -> void:
	Table.host(TableConfig.create_default(Games.find(&"mindi"), "Asha"))
	Nav.go(&"join_table")
	Nav.go(&"lobby")
	for i in 3:
		Table.add_test_player()
	Nav.current_screen.get_node("%Start").pressed.emit()
	var m := Table._host_session.current_match
	var before := m._next_step_at
	Table.notification(NOTIFICATION_APPLICATION_PAUSED)
	Table._paused_at -= 20.0
	Table.notification(NOTIFICATION_APPLICATION_RESUMED)
	_check(m._next_step_at - before == HostSession.RESUME_GRACE_MSEC, "after waking up, the host waits for players before bots move")
	var table: Control = Nav.current_screen._table
	table._show_event({"kind": "open", "seat": 2, "suit": 0})
	await get_tree().process_frame
	var toast: Control = table.get_node("%ToastBox")
	_check(not toast.get_global_rect().intersects(table.get_node("%Hukum").get_global_rect()), "messages do not cover the hukum")
	Table.leave()
	Nav.back_to(&"game_select")


func _test_host_loses_wifi() -> void:
	var real: Callable = Table.has_network
	var up := [true]
	Table.has_network = func() -> bool: return up[0]
	Table.host(TableConfig.create_default(Games.find(&"mindi"), "Asha"))
	Nav.go(&"join_table")
	Nav.go(&"lobby")
	await _add_player("opponent")
	for i in 2:
		Table.add_test_player()
	await _until(Table.lobby.can_start)
	Nav.current_screen.get_node("%Start").pressed.emit()
	var balance := Chips.wallet.balance + Chips.wallet.held_total()

	up[0] = false
	Table._next_network_check = 0
	await _wait(0.2)
	var m := Table._host_session.current_match
	var turn := m.rules.turn_seat()
	await _wait(2.0)
	_check(_overlay() and m.rules.turn_seat() == turn, "a host without Wi-Fi sees it and the game waits")

	up[0] = true
	Table._next_network_check = 0
	await _wait(0.2)
	_check(not _overlay() and Table._host_session.current_match == m and Chips.wallet.held_total() == 100, "back soon, the same deal goes on")

	up[0] = false
	Table._next_network_check = 0
	await _wait(0.2)
	Table._offline_since -= Table.HOST_OUTAGE_MSEC
	Table._next_network_check = 0
	await _wait(0.2)
	_check(Table._host_session.current_match == null and Nav.current_route() == &"lobby", "gone too long, the deal is cancelled")
	_check(Chips.wallet.held.is_empty() and Chips.wallet.balance == balance, "and the host's bet is returned")
	_check("cancelled" in Nav.current_screen.get_node("%Status").text, "and the host is told why")
	_clients.clear()
	Table.leave()
	Table.has_network = real
	Nav.back_to(&"game_select")


## A long sleep cuts the players off just like lost Wi-Fi.
## Only means something in a window: a headless run draws nothing.
func _test_drawing() -> void:
	_check(ProjectSettings.get_setting("application/run/low_processor_mode"), "the screen is only drawn when something changes")
	if DisplayServer.get_name() == "headless":
		return
	Nav.back_to(&"game_select")
	await _wait(1.0)
	var before := Engine.get_frames_drawn()
	await _wait(2.0)
	var idle := Engine.get_frames_drawn() - before
	await _play_remote()
	await _wait(3.5)
	before = Engine.get_frames_drawn()
	await _wait(2.0)
	var waiting := Engine.get_frames_drawn() - before
	print("      drawn in 2 s: %d on the first screen, %d while a player thinks (every frame would be 120)" % [idle, waiting])
	_check(idle < 10 and waiting < 40, "a still screen costs almost nothing")
	_close_remote()


func _test_deal_ends_while_away() -> void:
	await _play_remote()
	var wifi := _wifi_off()
	_cut()
	await _until(_overlay)
	await _until(func() -> bool: return not _remote._away.is_empty(), 16.0)
	_finish_remote_deal(1 - _my_seat() % 2)
	_remote.end_match()
	_check(Chips.wallet.held_total() == 100, "a deal ends and the game is closed while a player is away")
	Table._client_session.reopen = wifi
	_check(await _until(func() -> bool: return Nav.current_route() == &"lobby", 16.0), "coming back leads to the lobby")
	_check(await _until(func() -> bool: return Chips.wallet.held.is_empty(), 8.0) and Chips.wallet.balance == 9_900, "and the lost bet is paid, not refunded")
	_remote.lobby.changed.emit()
	await _wait(0.3)
	_check("-100" in Nav.current_screen.get_node("%Status").text, "with a message that stays")
	_close_remote()


## A real player on "another phone" joins this app's table and is ready.
func _add_player(id: String) -> void:
	var info := {"id": id, "name": id, "avatar": 2, "chips": 10_000}
	var client := ClientSession.new(LanNetwork.open_client("127.0.0.1", Table._port), info, "k", "")
	_clients.append(client)
	await _until(func() -> bool: return Table.lobby.seat_of(id) >= 0)
	client.request({"type": Protocol.READY, "ready": true})


## The app hosts, so it sees what the partner of an away player gets.
func _test_partner_away() -> void:
	JsonStore.erase(WALLET)
	Chips.load_from(WALLET)
	Table.host(TableConfig.create_default(Games.find(&"mindi"), "Asha"))
	Nav.go(&"join_table")
	Nav.go(&"lobby")
	var info := {"id": "ravi", "name": "Ravi", "avatar": 2, "chips": 10_000}
	var ravi := ClientSession.new(LanNetwork.open_client("127.0.0.1", Table._port), info, "k", "")
	_clients.append(ravi)
	await _until(func() -> bool: return Table.lobby.seat_of("ravi") >= 0)
	if Table.lobby.seat_of("ravi") != 2:
		ravi.request({"type": Protocol.MOVE, "seat": 2})
	await _until(func() -> bool: return Table.lobby.seat_of("ravi") == 2)
	ravi.request({"type": Protocol.READY, "ready": true})
	for id: String in ["o1", "o2"]:
		await _add_player(id)
	await _until(Table.lobby.can_start)
	Nav.current_screen.get_node("%Start").pressed.emit()
	var session := Table._host_session
	session.current_match.bot_delay_msec = 1_000_000
	session.current_match._continue()
	ravi.close()
	await _until(func() -> bool: return session._away.has("ravi"), 16.0)
	var rules: MindiRules = session.current_match.rules
	rules.phase = MindiRules.Phase.DEAL_OVER
	rules.result = {"winner": 0, "multiplier": 3, "kot": false, "whitewash": true, "tens": [4, 0], "tricks": [13, 0]}
	session.current_match._continue()
	_check(Chips.wallet.balance == 10_200, "the partner who stayed gets both winnings, even for a Whitewash")
	_check(Table.lobby.seats[2]["chips"] == 10_000, "the player who left only gets the bet back")
	var result := Nav.current_screen.get_node("%Result")
	_check(result.get_node("%Chips").text == "+200" and "100 chips from your partner" in result.get_node("%Details").text, "and the result explains it")
	_clients.clear()
	Table.leave()
	Nav.back_to(&"game_select")


func _test_next_deal_while_away() -> void:
	await _play_remote()
	var wifi := _wifi_off()
	_cut()
	await _until(_overlay)
	await _until(func() -> bool: return not _remote._away.is_empty(), 16.0)
	_finish_remote_deal(_my_seat() % 2)
	_remote.next_deal()
	Table._client_session.reopen = wifi
	_check(await _until(func() -> bool: return Table.game_view.get("deal") == 2, 16.0), "a player can come back during a later deal")
	_check(await _until(func() -> bool: return Chips.wallet.held.is_empty(), 8.0) and Chips.wallet.balance == 10_000, "the deal they missed brings no winnings, and the new one has no bet")
	_check("without winnings" in Table.notice, "the reason is given")
	_check(Nav.current_route() == &"game", "and they play on")
	_finish_remote_deal(0)
	_remote.next_deal()
	_check(await _until(func() -> bool: return Chips.wallet.held_total() == 100), "they bet again on the next deal")
	_close_remote()


## The host takes a phone call for 14 seconds.
func _test_sleeping_host() -> void:
	await _play_remote()
	var seat := _my_seat()
	var turn := _remote.current_match.rules.turn_seat()
	_remote_sleeps = true
	_check(await _until(_overlay, 12.0), "a sleeping host is noticed")
	await _wait(6.0)
	_check(Nav.current_route() == &"game" and Chips.wallet.held_total() == 100, "players wait at the table")
	_remote_sleeps = false
	_remote.after_pause()
	_check(await _until(func() -> bool: return not _overlay(), 16.0), "when the host is back, so is the game")
	await _until(func() -> bool: return not _remote._is_bot_seat(seat))
	_check(_my_seat() == seat and not _remote._is_bot_seat(seat) and _remote.current_match.rules.turn_seat() == turn, "in the same seat, and nobody lost their turn")
	_check(Chips.wallet.held_total() == 100, "with the same bet")
	_close_remote()


func _test_host_gone() -> void:
	await _play_remote()
	var began := Time.get_ticks_msec()
	_remote = null
	_check(await _until(_overlay, 12.0), "a host that crashed is noticed")
	_check(await _until(func() -> bool: return Nav.current_route() == &"join_table", 34.0), "after trying, players leave the table")
	_check(Time.get_ticks_msec() - began > 29_000, "but not before 30 seconds")
	_check(await _until(func() -> bool: return Chips.wallet.balance == 10_000 and Chips.wallet.held.is_empty(), 20.0), "and the bet is returned")
	Nav.back_to(&"game_select")


func _save_shots(dir: String, width: int) -> void:
	get_window().size = Vector2i(width, 540)
	await _wait(0.3)
	await _play_remote()
	Nav.current_screen._table._show_event({"kind": "open", "seat": 2, "suit": 0})
	await _shot("%s/p8_%d_toast.png" % [dir, width])
	var seat := _my_seat()
	Nav.current_screen.get_node("%AwayNotice").show()
	await _shot("%s/p8_%d_away.png" % [dir, width])
	Nav.current_screen.get_node("%AwayNotice").hide()
	var results: Array[int] = []
	var is_away: Array[bool] = []
	for i in 4:
		results.append(1 if i % 2 == seat % 2 else -1)
		is_away.append(i == (seat + 2) % 4)
	_remote.bets.open(_remote.bets.bet_id, 100, 3, [true, true, true, true])
	_remote.bets.settle(results, is_away, 2)
	_finish_remote_deal(seat % 2)
	await _shot("%s/p8_%d_share.png" % [dir, width])
	_wifi_off()
	_cut()
	await _until(_overlay)
	await _shot("%s/p8_%d_lost.png" % [dir, width])
	_close_remote()
	Table.notice = "Your team won while you were away. Your bet was returned, without winnings."
	Table.host(TableConfig.create_default(Games.find(&"mindi"), "Asha"))
	Nav.go(&"lobby")
	await _shot("%s/p8_%d_news.png" % [dir, width])
	Table.leave()


func _shot(path: String) -> void:
	await _wait(0.7)
	get_viewport().get_texture().get_image().save_png(path)
