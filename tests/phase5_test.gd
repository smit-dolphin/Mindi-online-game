extends Node
## Run: godot --headless --path . res://tests/phase5_test.tscn
## Uses its own save files. Pass "-- --shots=/some/dir --width=1200" (without
## --headless) to save screenshots at that window width instead.

const PROFILE := "user://test_profile.json"
const WALLET := "user://test_wallet.json"
const DEALS := 400

var _failures := 0
var _clients: Array[ClientSession] = []
var _views: Dictionary[String, Dictionary] = {}


func _ready() -> void:
	# The checks play at once; the countdown has its own.
	HostSession.countdown_msec = 0
	DealResult.delay = 0.0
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
		_test_hide_rules()
		_test_cut_rules()
		_test_scoring()
		_test_bots()
		_test_many_deals()
		await _test_clock()
		await _test_network_game()
		await _test_countdown_sync()
		await _test_screen()
	else:
		await _save_shots(shots_dir, width)
	_clean()
	print("PASSED" if _failures == 0 else "FAILED: %d" % _failures)
	get_tree().quit(mini(_failures, 1))


func _process(_delta: float) -> void:
	for client in _clients:
		client.poll()


func _clean() -> void:
	JsonStore.erase(PROFILE)
	JsonStore.erase(WALLET)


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


## "10H" -> card id.
func _c(text: String) -> int:
	var ranks := {"J": 11, "Q": 12, "K": 13, "A": 14}
	var rank := text.left(-1)
	return Card.make("SHCD".find(text.right(1)), ranks[rank] if ranks.has(rank) else int(rank))


func _rules(mode: String, hands: Array = [], random_seed: int = 1) -> MindiRules:
	var rng := RandomNumberGenerator.new()
	rng.seed = random_seed
	var rules := MindiRules.new()
	rules.setup({&"hukum": mode}, 4, rng)
	rules._next_dealer = 3
	rules.start_deal()
	if not hands.is_empty():
		for seat in 4:
			rules.hands[seat] = hands[seat].map(_c)
	return rules


func _play(rules: MindiRules, seat: int, card: String) -> bool:
	return rules.apply(seat, {"kind": "play", "card": _c(card)})


func _test_hide_rules() -> void:
	var r := _rules("hide")
	_check(r.hands.all(func(h: Array) -> bool: return h.size() == 13), "everyone gets 13 cards")
	_check(r.phase == MindiRules.Phase.HIDE and r.turn_seat() == 0, "the player after the dealer hides a card")
	_check(r.view_for(0)["hand"].size() == 5 and r.view_for(2)["hand"].size() == 5, "only five cards are shown until then")
	_check(not r.apply(0, {"kind": "hide", "card": r.hands[0][7]}), "a later card cannot be hidden")
	_check(not r.apply(1, {"kind": "hide", "card": r.hands[1][0]}), "nobody else can hide a card")
	var card: int = r.hands[0][2]
	_check(r.apply(0, {"kind": "hide", "card": card}) and r.hands[0].size() == 12, "the card leaves the hand")
	_check(r.view_for(0)["hidden_card"] == card, "the player who hid it can see it")
	_check(range(1, 4).all(func(s: int) -> bool: return r.view_for(s)["hidden_card"] == -1 and r.view_for(s)["hukum"] == -1), "nobody else can")

	r = _rules("hide", [["2S", "3H", "4H", "KS", "9C"], ["5S", "6S", "7C", "8C", "2C"], ["3D", "4D", "9H", "2H", "5C"], ["8S", "AS", "10H", "JD", "QD"]])
	r.apply(0, {"kind": "hide", "card": _c("3H")})
	_check(_play(r, 0, "2S") and not _play(r, 1, "7C") and not _play(r, 1, "AS"), "you must follow suit with a card you hold")
	_check(not r.apply(1, {"kind": "open"}), "you cannot open the hukum while you can follow suit")
	_play(r, 1, "5S")
	_check(r.view_for(2)["can_open"] and r.legal_cards(2).size() == 5, "without the suit you may open or play anything")
	_check(r.apply(2, {"kind": "open"}) and r.hukum == Card.Suit.HEART and _c("3H") in r.hands[0], "opening reveals the hukum and returns the card")
	_check(r.legal_cards(2).size() == 2 and not _play(r, 2, "3D"), "the opener must play hukum")
	_play(r, 2, "2H")
	_check(not _play(r, 3, "10H") and _play(r, 3, "AS"), "others still follow suit")
	_check(r.is_trick_complete() and r.last_winner == 2, "a low hukum beats an ace")
	r.resolve_trick()
	_check(r.turn_seat() == 2 and r.tricks_won[2] == 1, "the winner leads next")

	r = _rules("hide", [["2S"], ["3D"], ["4D"], ["5D"]])
	r.apply(0, {"kind": "hide", "card": _c("2S")})
	_check(r.legal_cards(0).is_empty() and r.can_open(0), "with only the hidden card left, it must be opened")
	_check(r.apply(0, r.bot_action(0)) and _play(r, 0, "2S"), "and can then be played")


func _test_cut_rules() -> void:
	var r := _rules("cut", [["2S", "3H"], ["5S", "6S"], ["3D", "9H"], ["8S", "10H"]])
	_check(r.phase == MindiRules.Phase.PLAY and r.hukum == -1, "a Cut deal starts without a hukum")
	_play(r, 0, "2S")
	_play(r, 1, "6S")
	_check(r.hukum == -1, "following suit does not set it")
	_play(r, 2, "3D")
	_check(r.hukum == Card.Suit.DIAMOND, "the first off-suit card does")
	_play(r, 3, "8S")
	_check(r.last_winner == 2, "and that card wins the trick")
	r.resolve_trick()
	_play(r, 2, "9H")
	_play(r, 3, "10H")
	_play(r, 0, "3H")
	_play(r, 1, "5S")
	_check(r.hukum == Card.Suit.DIAMOND and r.last_winner == 3, "later off-suit cards do not change it")
	r.resolve_trick()
	_check(r.tens[1].size() == 1 and r.is_deal_over(), "a captured ten counts for the winner's team")


func _finish(tens_0: int, tens_1: int, tricks_0: int, tricks_1: int, dealer: int) -> MindiRules:
	var r := _rules("cut")
	r.dealer = dealer
	r.tens = [range(tens_0), range(tens_1)]
	r.tricks_won = [tricks_0, tricks_1, 0, 0]
	r._end_deal()
	return r


func _test_scoring() -> void:
	var r := _finish(3, 1, 5, 8, 0)
	_check(r.result["winner"] == 0 and r.result["multiplier"] == 1 and r._next_dealer == 1, "more tens wins; a winning dealer passes the deal")
	r = _finish(2, 2, 6, 7, 0)
	_check(r.result["winner"] == 1 and r._next_dealer == 0, "tricks break a 2-2 tie; a losing dealer deals again")
	r = _finish(4, 0, 9, 4, 1)
	_check(r.result["kot"] and r.result["multiplier"] == 2 and r.scores == [2, 0], "all tens is a Kot, worth 2")
	r = _finish(0, 4, 0, 13, 0)
	_check(r.result["whitewash"] and r.result["multiplier"] == 3 and r._next_dealer == 2, "all tricks is a Whitewash, worth 3; the partner deals")
	r = _finish(2, 2, 6, 6, 3)
	_check(r.result["winner"] == -1 and r._next_dealer == 3 and r.scores == [0, 0], "a full tie is a draw")


func _test_bots() -> void:
	var r := _rules("cut", [["AS", "2H"], ["3S", "4S"], ["10S", "5S"], ["7S", "6S"]])
	_check(r.bot_action(0)["card"] == _c("AS"), "a bot leads an ace")
	_play(r, 0, "AS")
	_play(r, 1, "3S")
	_check(r.bot_action(2)["card"] == _c("10S"), "it gives a ten to a partner who is winning")
	r = _rules("cut", [["KS", "2H"], ["10S", "4S"], ["QS", "5S"], ["7S", "6S"]])
	_play(r, 0, "KS")
	_check(r.bot_action(1)["card"] == _c("4S"), "it does not give a ten to the other team")


func _test_many_deals() -> void:
	var problems := {}
	for mode: String in ["hide", "cut"]:
		var r := _rules(mode, [], 77)
		for deal in DEALS:
			var steps := 0
			while not r.is_deal_over() and steps < 200:
				steps += 1
				if r.is_trick_complete():
					r.resolve_trick()
					continue
				var seat := r.turn_seat()
				for other in 4:
					if other != seat and (r.view_for(other)["can_open"] or not r.view_for(other)["legal"].is_empty()):
						problems["a player could act out of turn"] = true
				if not r.apply(seat, r.bot_action(seat)):
					problems["a bot made an illegal move"] = true
					break
			if not r.is_deal_over():
				problems["a deal did not finish"] = true
				break
			if r.tens[0].size() + r.tens[1].size() != 4 or r.tricks_won.reduce(func(a: int, b: int) -> int: return a + b) != 13:
				problems["cards or tricks were lost"] = true
			for team in 2:
				if r.seat_tens[team].size() + r.seat_tens[team + 2].size() != r.tens[team].size():
					problems["a ten lies with the wrong player"] = true
			r.start_deal()
	_check(problems.is_empty(), "%d full deals per mode are played correctly %s" % [DEALS, problems.keys()])


func _test_clock() -> void:
	var human := [0]
	var m := MatchSession.new(_rules("cut"), func(seat: int) -> bool: return not seat in human)
	m.turn_msec = 200
	m.bot_delay_msec = 0
	m.trick_pause_msec = 0
	m.next_deal()
	m.rules.turn = 0
	m.poll()
	_check(m.rules.trick.is_empty(), "nobody is rushed before the time is up")
	_check(m.view_for(0)["msec_left"] > 0 and m.view_for(0)["bots"] == [1, 2, 3], "the view has the clock and the bots")
	# Real time: a scene timer runs short after the long test before this one.
	var wait_until := Time.get_ticks_msec() + 250
	await _until(func() -> bool: return Time.get_ticks_msec() >= wait_until)
	m.poll()
	_check(m.rules.trick.size() == 1 and m.rules.trick[0]["seat"] == 0, "when time runs out a valid card is played")
	_check(MatchSession.TURN_MSEC == 30_000, "a turn is 30 seconds")

	m = MatchSession.new(_rules("cut"), func(seat: int) -> bool: return not seat in human)
	m.countdown_msec = 300
	m.bot_delay_msec = 0
	m.next_deal()
	m.rules.turn = 0
	var first: Dictionary = m.rules.bot_action(0)
	_check(m.view_for(0)["countdown_msec"] > 0 and m.view_for(0)["msec_left"] <= m.turn_msec, "a new game counts down first")
	_check(not m.act(0, first) and m.rules.trick.is_empty(), "nobody can play before it ends")
	var ready_at := Time.get_ticks_msec() + 350
	await _until(func() -> bool: return Time.get_ticks_msec() >= ready_at)
	_check(m.view_for(0)["countdown_msec"] == 0 and m.act(0, first), "then play begins")
	m.next_deal()
	_check(m.view_for(0)["countdown_msec"] == 0, "later deals start at once")

	var overlay: Countdown = load("res://ui/components/countdown.tscn").instantiate()
	add_child(overlay)
	overlay.run(300)
	_check(overlay.visible and overlay.get_node("%Number").text == "1", "the countdown covers the table")
	await _until(func() -> bool: return not overlay.visible, 2.0)
	_check(not overlay.visible, "and leaves by itself")
	overlay.queue_free()


func _test_countdown_sync() -> void:
	HostSession.countdown_msec = 3_000
	Table.host(TableConfig.create_default(Games.find(&"mindi"), "Asha"))
	var other := _client("sync")
	await _until(func() -> bool: return Table.lobby.player_count() == 2)
	Table.add_test_player()
	Table.add_test_player()
	other.request({"type": Protocol.READY, "ready": true})
	await _until(Table.lobby.can_start)
	Table.start_match()
	var current := Table._host_session.current_match
	Table.report_shown()
	await _until(func() -> bool: return _views.has("sync") and not _views["sync"].is_empty())
	_check(current.is_waiting() and Table.game_view["waiting"], "the count waits for a phone that is still loading")
	other.request({"type": Protocol.SHOWN})
	_check(await _until(func() -> bool: return not _views["sync"]["waiting"]), "it starts when every phone shows the game")
	_check(_views["sync"]["countdown_msec"] > 2_500 and Table.game_view["countdown_msec"] > 2_500, "with the whole count on both")
	var table: GameTable = load("res://games/mindi/mindi_table.tscn").instantiate()
	table.lobby = Table.lobby
	add_child(table)
	table.show_view(Table.game_view)
	_check(table._turn_ends_at - Time.get_ticks_msec() > MatchSession.TURN_MSEC + 2_000, "the turn clock on screen starts after the count")
	table.queue_free()
	Table.leave()
	other.close()
	_clients.erase(other)
	HostSession.countdown_msec = 0


func _client(id: String, key: String = "k") -> ClientSession:
	var info := {"id": id, "name": id.to_upper(), "avatar": 2, "chips": 10_000}
	var client := ClientSession.new(LanNetwork.open_client("127.0.0.1", Table._port), info, key, "")
	client.game_received.connect(func(view: Dictionary) -> void: _views[id] = view)
	_clients.append(client)
	return client


func _host_table() -> void:
	Table.host(TableConfig.create_default(Games.find(&"mindi"), "Asha"))


func _speed_up() -> void:
	Table._host_session.current_match.bot_delay_msec = 0
	Table._host_session.current_match.trick_pause_msec = 0


## The first thing a player could do with this view.
func _any_action(view: Dictionary) -> Dictionary:
	if view["phase"] == MindiRules.Phase.HIDE:
		return {"kind": "hide", "card": view["legal"][0]}
	if view["legal"].is_empty():
		return {"kind": "open"}
	return {"kind": "play", "card": view["legal"][0]}


func _test_network_game() -> void:
	_host_table()
	var sessions := {}
	for id: String in ["a", "b", "c"]:
		sessions[id] = _client(id)
	await _until(func() -> bool: return Table.lobby.player_count() == 4)
	for id: String in sessions:
		sessions[id].request({"type": Protocol.READY, "ready": true})
	await _until(Table.lobby.can_start)
	Table.start_match()
	_speed_up()
	_check(await _until(func() -> bool: return _views.size() == 3), "every phone gets the game")
	var rules: MindiRules = Table._host_session.current_match.rules
	var leaked := false
	var acted := {}
	var play_on := func() -> bool:
		for id: String in sessions:
			var view: Dictionary = _views[id]
			var seat := Table.lobby.seat_of(id)
			for card: int in view["hand"]:
				leaked = leaked or not (card in rules.hands[seat] or card == view["hidden_card"] or view["counts"][seat] != rules.hands[seat].size())
			# Act once per view: the answer needs a moment to come back.
			if view["turn"] == view["me"] and acted.get(id) != view:
				acted[id] = view
				sessions[id].request({"type": Protocol.ACTION, "action": _any_action(view)})
		if Table.game_view["turn"] == Table.game_view["me"]:
			Table.act(_any_action(Table.game_view))
		return rules.is_deal_over()

	await _until(func() -> bool: return play_on.call() or rules.tricks_won.max() >= 1)
	sessions["a"].request({"type": Protocol.READY, "ready": false})
	sessions["a"].request({"type": Protocol.ACTION, "action": {"kind": "play", "card": "x"}})
	sessions["a"].request({"type": Protocol.ACTION, "action": {"kind": "play", "card": 999}})
	_check(await _until(play_on, 15.0), "four players finish a deal over the network")
	_check(not leaked, "no phone was sent a card from another hand")
	_check(Table.lobby.can_start(), "lobby requests are ignored during a game")
	_check(await _until(func() -> bool: return not _views["b"]["result"].is_empty()), "every phone gets the result")

	Table.next_deal()
	_speed_up()
	_check(await _until(func() -> bool: return _views["c"]["deal"] == 2), "the host starts the next deal")
	sessions["b"].close()
	var seat_b := Table.lobby.seat_of("b")
	_check(await _until(func() -> bool: return seat_b in _views["a"]["bots"]), "a bot takes over when a player leaves")
	_check(Table.lobby.seat_of("b") == seat_b, "and the seat is kept")
	var thief := _client("b", "stolen")
	await get_tree().create_timer(0.4).timeout
	_check(thief.lobby == null and seat_b in _views["a"]["bots"], "nobody else can take that seat")
	_views.erase("b")
	sessions["b"] = _client("b")
	_check(await _until(func() -> bool: return _views.has("b") and not seat_b in _views["a"]["bots"]), "the player can come back to the game")
	_check(await _until(play_on, 15.0), "and the deal is finished")

	sessions["c"].close()
	await _until(func() -> bool: return Table._host_session._away.has("c"), 16.0)
	Table.end_match()
	_check(await _until(func() -> bool: return _views["a"].is_empty()) and Table.game_view.is_empty(), "ending the game returns everyone to the lobby")
	_check(Table.lobby.seat_of("c") < 0 and Table.lobby.seat_of("a") >= 0, "and frees the seat of a player who left")
	Table.leave()
	_clients.clear()


func _open_game_screen() -> void:
	Nav.go(&"join_table")
	_host_table()
	Nav.go(&"lobby")
	for i in 3:
		Table.add_test_player()
	Nav.current_screen.get_node("%Start").pressed.emit()


func _test_screen() -> void:
	add_child(load("res://core/main.tscn").instantiate())
	await get_tree().process_frame
	_open_game_screen()
	_check(Nav.current_route() == &"game", "Start opens the card table")
	_speed_up()
	var table: Control = Nav.current_screen._table
	var partner: Control = table._badges[2]
	_check(not partner.get_global_rect().intersects(table.get_node("%Hukum").get_global_rect()), "the partner is not covered by the hukum")
	for i in 4:
		for j in i:
			_check(not table._piles[i].get_global_rect().intersects(table._piles[j].get_global_rect()), "won tricks of seats %d and %d stay apart" % [j, i])
	var hand: HandView = table.get_node("%Hand")
	var play_mine := func() -> bool:
		var view := Table.game_view
		if view["turn"] == view["me"]:
			if view["legal"].is_empty():
				table.get_node("%Open").pressed.emit()
			else:
				var at: Vector2 = hand._card_transform(0, view["hand"].find(view["legal"][0])) * Vector2(8, 40)
				for i in 2:
					var tap := InputEventMouseButton.new()
					tap.button_index = MOUSE_BUTTON_LEFT
					tap.pressed = true
					tap.position = at
					hand._gui_input(tap)
		return not Table.game_view["result"].is_empty()
	await _until(func() -> bool: return Table.game_view["turn"] == Table.game_view["me"])
	var illegal: Array = Table.game_view["hand"].filter(func(c: int) -> bool: return not c in Table.game_view["legal"])
	_check(illegal.all(func(c: int) -> bool: return hand._faces[c].modulate == HandView.DIMMED), "cards that cannot be played are dimmed")
	_check(await _until(play_mine, 20.0), "a whole deal can be played by tapping cards")
	var result := Nav.current_screen.get_node("%Result")
	_check(result.visible and result.get_node("%Buttons").visible, "the result is shown, with the host's choices")
	# Without the shortcut of the tests, the table stays in view first.
	DealResult.delay = 0.3
	result.hide()
	Nav.current_screen._saw_deal = true
	Nav.current_screen._refresh()
	_check(not result.visible, "the end of a deal is seen before its result")
	_check(await _until(func() -> bool: return result.visible, 2.0), "which follows by itself")
	DealResult.delay = 0.0
	result.get_node("%Next").pressed.emit()
	_check(not result.visible and Table.game_view["deal"] == 2, "Next deal starts another")
	var menu := Nav.current_screen.get_node("%Menu")
	Nav.current_screen.get_node("%MenuButton").pressed.emit()
	menu.get_node("%Rules").pressed.emit()
	_check(menu.visible and menu.get_node("%RulesView").visible and Nav.current_route() == &"game", "the rules open without leaving the table")
	Nav.back()
	_check(menu.get_node("%Tray").visible, "back returns to the menu")
	Nav.back()
	_check(not menu.visible and not Nav.current_screen.get_node("%Confirm").visible, "and then to the game")
	Nav.back()
	_check(Nav.current_screen.get_node("%Confirm").visible, "leaving asks first")
	Nav.current_screen.get_node("%Confirm").get_node("%Confirm").pressed.emit()
	_check(Nav.current_route() == &"lobby" and Table.lobby.player_count() == 4, "ending the game returns to the lobby")
	Table.leave()
	Nav.back_to(&"game_select")


func _save_shots(dir: String, width: int) -> void:
	get_window().size = Vector2i(width, 540)
	add_child(load("res://core/main.tscn").instantiate())
	await get_tree().create_timer(0.3).timeout
	_open_game_screen()
	var m := Table._host_session.current_match
	var rules: MindiRules = m.rules
	m.bot_delay_msec = 1_000_000
	m.trick_pause_msec = 1_000_000
	rules._next_dealer = 3
	Table._host_session.current_match.next_deal()
	await _shot("%s/p5_%d_hide.png" % [dir, width])
	Table.act({"kind": "hide", "card": Table.game_view["legal"][0]})
	await _shot("%s/p5_%d_full.png" % [dir, width])
	for trick in 6:
		while not rules.is_trick_complete():
			m.act(rules.turn_seat(), rules.bot_action(rules.turn_seat()))
		rules.resolve_trick()
	while rules.turn_seat() != 0 or rules.trick.size() < 2:
		if rules.is_trick_complete():
			rules.resolve_trick()
		else:
			m.act(rules.turn_seat(), rules.bot_action(rules.turn_seat()))
		if rules.is_deal_over():
			break
	m._continue()
	if not Table.game_view["legal"].is_empty():
		Nav.current_screen._table.get_node("%Hand")._select(Table.game_view["legal"][0])
		Nav.current_screen._table.get_node("%Hand")._layout(true)
	await _shot("%s/p5_%d_play.png" % [dir, width])
	while not rules.is_deal_over():
		if rules.is_trick_complete():
			rules.resolve_trick()
		else:
			m.act(rules.turn_seat(), rules.bot_action(rules.turn_seat()))
	m._continue()
	await _shot("%s/p5_%d_result.png" % [dir, width])
	Table.leave()


func _shot(path: String) -> void:
	await get_tree().create_timer(0.7).timeout
	get_viewport().get_texture().get_image().save_png(path)
