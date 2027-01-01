extends Node
## Run: godot --headless --path . res://tests/phase7_test.tscn
## Uses its own save files. Pass "-- --shots=/some/dir --width=1200" (without
## --headless) to save screenshots at that window width instead.

const PROFILE := "user://test_profile.json"
const WALLET := "user://test_wallet.json"
const BETS := "user://test_bets.json"
const DEALS := 200

var _failures := 0
var _client: ClientSession
var _client_view := {}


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
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--shots="):
			shots_dir = arg.trim_prefix("--shots=")
		elif arg.begins_with("--width="):
			width = int(arg.trim_prefix("--width="))
	if shots_dir.is_empty():
		_test_dealing()
		_test_identical_cards()
		_test_scoring()
		_test_many_deals()
		_test_hand_layout()
		_test_config()
	add_child(load("res://core/main.tscn").instantiate())
	await get_tree().process_frame
	if shots_dir.is_empty():
		_test_create_form()
		await _test_whole_game()
	else:
		await _save_shots(shots_dir, width)
	_clean()
	print("PASSED" if _failures == 0 else "FAILED: %d" % _failures)
	get_tree().quit(mini(_failures, 1))


func _process(_delta: float) -> void:
	if _client != null:
		_client.poll()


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


## "10H" -> card id. "10H'" is the same card from the second deck.
func _c(text: String) -> int:
	var deck := 1 if text.ends_with("'") else 0
	text = text.trim_suffix("'")
	var ranks := {"J": 11, "Q": 12, "K": 13, "A": 14}
	var rank := text.left(-1)
	return Card.make("SHCD".find(text.right(1)), ranks[rank] if ranks.has(rank) else int(rank), deck)


func _rules(mode: String, hands: Array = [], random_seed: int = 1) -> MindiRules:
	var rng := RandomNumberGenerator.new()
	rng.seed = random_seed
	var rules := MindiRules.new()
	rules.setup({&"hukum": mode, &"decks": "2"}, 4, rng)
	rules._next_dealer = 3
	rules.start_deal()
	for seat in hands.size():
		rules.hands[seat] = hands[seat].map(_c)
	return rules


## Plays one trick from seat 0 and returns the winning seat.
func _winner(cards: Array, mode: String = "cut", hukum: int = -1) -> int:
	var r := _rules(mode, cards.map(func(card: String) -> Array: return [card, "2S"]))
	r.phase = MindiRules.Phase.PLAY
	r.hukum = hukum
	for seat in 4:
		r.apply(seat, {"kind": "play", "card": _c(cards[seat])})
	return r.last_winner


func _test_dealing() -> void:
	var r := _rules("hide")
	var all := {}
	for hand in r.hands:
		for card: int in hand:
			all[card] = true
	_check(r.hands.all(func(h: Array) -> bool: return h.size() == 26) and all.size() == 104, "everyone gets 26 different cards")
	_check(all.keys().filter(func(card: int) -> bool: return Card.rank(card) == 10).size() == 8, "there are eight tens")
	_check(r.view_for(1)["hand"].size() == 5, "Hide Hukum still starts with five cards")
	var hidden: int = r.hands[0][0]
	r.apply(0, {"kind": "hide", "card": hidden})
	_check(r.hands[0].size() == 25 and r.view_for(1)["hand"].size() == 26, "then the rest are shown")


func _test_identical_cards() -> void:
	_check(_winner(["KH", "AH'", "AH", "3H"]) == 1, "of two identical cards the first played wins")
	_check(_winner(["KH", "AH", "AH'", "3H"]) == 1, "whichever deck it came from")
	_check(_winner(["AH", "7C'", "3H", "7C"], "cut", Card.Suit.CLUB) == 1, "the same is true for hukum cards")
	_check(_winner(["10H", "9H", "10H'", "JH"]) == 3, "a higher card beats both")
	var r := _rules("cut", [["AH", "2S"], ["3H", "2S"], ["10H", "10H'"], ["4H", "2S"]])
	r.apply(0, {"kind": "play", "card": _c("AH")})
	r.apply(1, {"kind": "play", "card": _c("3H")})
	r.apply(2, {"kind": "play", "card": _c("10H'")})
	_check(r.hands[2] == [_c("10H")], "playing one twin leaves the other in the hand")


func _finish(tens_0: int, tens_1: int, tricks_0: int, tricks_1: int) -> Dictionary:
	var r := _rules("cut")
	r.tens = [range(tens_0), range(tens_1)]
	r.tricks_won = [tricks_0, tricks_1, 0, 0]
	r._end_deal()
	return r.result


func _test_scoring() -> void:
	_check(_finish(5, 3, 10, 16)["winner"] == 0, "five tens beat three, whatever the tricks")
	_check(_finish(4, 4, 12, 14)["winner"] == 1, "tricks break a 4-4 tie")
	_check(_finish(4, 4, 13, 13)["winner"] == -1, "4-4 with 13 tricks each is a draw")
	_check(not _finish(7, 1, 20, 6)["kot"], "seven tens is not a Kot")
	_check(_finish(8, 0, 20, 6)["multiplier"] == 2, "all eight tens is a Kot, worth 2")
	_check(_finish(8, 0, 26, 0)["multiplier"] == 3, "all 26 tricks is a Whitewash, worth 3")


func _test_many_deals() -> void:
	var problems := {}
	for mode: String in ["hide", "cut"]:
		var r := _rules(mode, [], 77)
		for deal in DEALS:
			var steps := 0
			while not r.is_deal_over() and steps < 400:
				steps += 1
				if r.is_trick_complete():
					r.resolve_trick()
				elif not r.apply(r.turn_seat(), r.bot_action(r.turn_seat())):
					problems["a bot made an illegal move"] = true
					break
			if not r.is_deal_over():
				problems["a deal did not finish"] = true
				break
			if r.tens[0].size() + r.tens[1].size() != 8 or r.tricks_won.reduce(func(a: int, b: int) -> int: return a + b) != 26:
				problems["cards or tricks were lost"] = true
			r.start_deal()
	_check(problems.is_empty(), "%d full deals per mode are played correctly %s" % [DEALS, problems.keys()])


func _test_hand_layout() -> void:
	var problems := {}
	var smallest := INF
	for width: float in [1220.0, 1392.0, 1700.0]:
		for deal in 40:
			var hand := HandView.new()
			hand.allow_two_rows = true
			hand.size = Vector2(width, 480)
			hand.compact = width > 1300.0 and width < 1500.0
			add_child(hand)
			var cards: Array = _rules("cut", [], deal).view_for(0)["hand"]
			while not cards.is_empty():
				hand.show_cards(cards, cards, true)
				for row in hand._rows.size():
					for index in hand._rows[row].size():
						var rect := hand._rect_of(row, index)
						var at := hand._card_transform(row, index) * Vector2(4, 40)
						if hand._card_at(at) != hand._rows[row][index]:
							problems["a card cannot be tapped"] = true
						hand._select(hand._rows[row][index])
						if hand._card_at(at) != hand._rows[row][index]:
							problems["a second tap misses the raised card"] = true
						hand._select(-1)
						if rect.position.x < -0.5 or rect.end.x > width + 0.5 or rect.position.y < 0.0 or rect.position.y + 100.0 > hand.size.y:
							problems["a card is off the screen"] = true
						if index > 0:
							smallest = minf(smallest, rect.position.x - hand._rect_of(row, index - 1).position.x)
				cards = cards.slice(0, maxi(0, cards.size() - 4))
			hand.free()
	_check(problems.is_empty(), "every card of a big hand is on screen and can be tapped %s" % [problems.keys()])
	_check(smallest >= 56.0, "at least 56 units of each card show (%d)" % smallest)

	var hand := HandView.new()
	hand.size = Vector2(1330, 480)
	hand.allow_two_rows = true
	add_child(hand)
	var big: Array = range(0, 52, 2)
	hand.show_cards(big, big, true)
	_check(hand._rows.size() == 2, "26 cards use two rows")
	var front: int = hand._rows[1][3]
	hand._select(front)
	_check(hand._card_at(hand._card_transform(1, 3) * Vector2(10, 8)) == front, "the raised part of a front card belongs to it")
	hand.show_cards(big.slice(0, 13), [], true)
	_check(hand._rows.size() == 1, "13 cards use one")
	hand.free()


func _two_deck_config() -> TableConfig:
	var config := TableConfig.create_default(Games.find(&"mindi"), "Asha")
	config.options[&"decks"] = "2"
	return config


func _test_config() -> void:
	var game := Games.find(&"mindi")
	_check(TableConfig.create_default(game, "Asha").options[&"decks"] == "1", "a new table has one deck")
	var config := TableConfig.from_dict(_two_deck_config().to_dict())
	_check(config != null and config.options[&"decks"] == "2" and "Decks: Two" in config.summary(game), "players see the two-deck setting before joining")
	var bad := _two_deck_config().to_dict()
	bad["options"][&"decks"] = "3"
	_check(TableConfig.from_dict(bad) == null, "other deck counts are refused")


func _test_create_form() -> void:
	Nav.go(&"create_table", {"game_id": &"mindi"})
	var rows: Array = Nav.current_screen.get_node("%GameRows").get_children()
	_check(rows.size() == 2, "the form asks for the hukum and the decks")
	rows[1].selected.emit(1)
	_check(Nav.current_screen._config.options[&"decks"] == "2", "choosing Two sets two decks")
	Nav.back()


func _open_game() -> void:
	Nav.go(&"join_table")
	Table.host(_two_deck_config())
	Nav.go(&"lobby")


## The host taps cards, one player is on another phone, two seats are bots.
func _test_whole_game() -> void:
	_open_game()
	var info := {"id": "a", "name": "Ravi", "avatar": 2, "chips": 10_000}
	_client = ClientSession.new(LanNetwork.open_client("127.0.0.1", Table._port), info, "k", "")
	_client.game_received.connect(func(view: Dictionary) -> void: _client_view = view)
	await _until(func() -> bool: return Table.lobby.player_count() == 2)
	_client.request({"type": Protocol.READY, "ready": true})
	for i in 2:
		Table.add_test_player()
	await _until(Table.lobby.can_start)
	Nav.current_screen.get_node("%Start").pressed.emit()
	_check(Nav.current_route() == &"game", "a two-deck game starts")
	if Nav.current_route() != &"game":
		return
	var current := Table._host_session.current_match
	current.bot_delay_msec = 0
	current.trick_pause_msec = 0
	var table: Control = Nav.current_screen._table
	var hand: HandView = table.get_node("%Hand")
	var seen := {"client": 0, "host": 0, "rows": 0}
	var acted := {}
	var play_on := func() -> bool:
		var view := Table.game_view
		seen["host"] = maxi(seen["host"], view["hand"].size())
		seen["rows"] = maxi(seen["rows"], hand._rows.size())
		if view["turn"] == view["me"]:
			if view["legal"].is_empty():
				table.get_node("%Open").pressed.emit()
			else:
				_tap(hand, view["legal"][0])
		if not _client_view.is_empty():
			seen["client"] = maxi(seen["client"], _client_view["hand"].size())
			if _client_view["turn"] == _client_view["me"] and acted.get("view") != _client_view:
				acted["view"] = _client_view
				var action := {"kind": "open"}
				if not _client_view["legal"].is_empty():
					action = {"kind": "hide" if _client_view["phase"] == MindiRules.Phase.HIDE else "play", "card": _client_view["legal"][0]}
				_client.request({"type": Protocol.ACTION, "action": action})
		return not Table.game_view["result"].is_empty()
	_check(await _until(play_on, 25.0), "a whole two-deck deal is played by tapping cards")
	_check(seen["host"] >= 25 and seen["client"] >= 25 and seen["rows"] == 2, "both phones get the big hand")
	var result: Dictionary = Table.game_view["result"]
	_check(result["tens"][0] + result["tens"][1] == 8 and result["tricks"][0] + result["tricks"][1] == 26, "all tens and tricks are counted")
	_check(await _until(func() -> bool: return _client_view["result"] == result), "both phones agree on the result")
	var won: int = 100 * (0 if result["winner"] < 0 else (1 if result["winner"] == 0 else -1))
	_check(Chips.wallet.balance == 10_000 + won, "the chips are paid once (%+d)" % won)
	Table.leave()
	_client.close()
	_client = null
	Nav.back_to(&"game_select")


func _tap(hand: HandView, card: int) -> void:
	var row := 0 if card in hand._rows[0] else 1
	for i in 2:
		var tap := InputEventMouseButton.new()
		tap.button_index = MOUSE_BUTTON_LEFT
		tap.pressed = true
		tap.position = hand._card_transform(row, hand._rows[row].find(card)) * Vector2(10, 40)
		hand._gui_input(tap)


func _save_shots(dir: String, width: int) -> void:
	get_window().size = Vector2i(width, 540)
	await get_tree().create_timer(0.3).timeout
	Nav.go(&"create_table", {"game_id": &"mindi"})
	await _shot("%s/p7_%d_create.png" % [dir, width])
	Nav.back()
	_open_game()
	for i in 3:
		Table.add_test_player()
	Nav.current_screen.get_node("%Start").pressed.emit()
	var m := Table._host_session.current_match
	var rules: MindiRules = m.rules
	m.bot_delay_msec = 1_000_000
	m.trick_pause_msec = 1_000_000
	rules._next_dealer = 3
	m.next_deal()
	Table.act({"kind": "hide", "card": Table.game_view["legal"][0]})
	await _shot("%s/p7_%d_full.png" % [dir, width])
	_advance(m, 24)
	# A card from the back row is raised, if one can be played.
	_raise(Table.game_view["legal"][0])
	await _shot("%s/p7_%d_play.png" % [dir, width])
	_advance(m, 13)
	rules.tens = [[_c("10S"), _c("10H"), _c("10C"), _c("10D"), _c("10S'"), _c("10H'")], [_c("10C'"), _c("10D'")]]
	rules.seat_tens = [rules.tens[0].slice(0, 5), rules.tens[1], rules.tens[0].slice(5), []]
	m._continue()
	await _shot("%s/p7_%d_late.png" % [dir, width])
	Table.leave()


## Plays until it is the host's turn, others have played, and few cards are left.
func _advance(m: MatchSession, cards_left: int) -> void:
	var rules: MindiRules = m.rules
	while not (rules.turn_seat() == 0 and rules.trick.size() >= 2 and rules.hands[0].size() <= cards_left and not rules.legal_cards(0).is_empty()):
		if rules.is_deal_over():
			break
		if rules.is_trick_complete():
			rules.resolve_trick()
		else:
			m.act(rules.turn_seat(), rules.bot_action(rules.turn_seat()))
	m._continue()


func _raise(card: int) -> void:
	var hand: HandView = Nav.current_screen._table.get_node("%Hand")
	hand._select(card)
	hand._layout(true)


func _shot(path: String) -> void:
	await get_tree().create_timer(0.7).timeout
	get_viewport().get_texture().get_image().save_png(path)
