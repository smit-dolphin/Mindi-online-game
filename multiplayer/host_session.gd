class_name HostSession
extends RefCounted
## Runs a table for connected players. Knows which connection belongs to which
## player and turns their messages into requests on the lobby.

## What the host's own screen should show. Empty when the game has ended.
signal game_received(view: Dictionary)

const HELLO_WITHIN_MSEC := 5_000
## A refused player gets this long to read why before being disconnected.
const DROP_DELAY_MSEC := 1_000
## A closing table waits at most this long until every player has heard it.
const CLOSE_WITHIN_MSEC := 3_000
## After the phone was asleep, bots wait this long for players to reconnect.
const RESUME_GRACE_MSEC := 4_000

## Time to get ready after the host presses Start. Tests set it to 0.
static var countdown_msec := 3_000
## A phone that has not shown the game by now is not waited for any longer.
const LOAD_WITHIN_MSEC := 6_000

var lobby: Lobby
## Null while in the lobby.
var current_match: MatchSession
var bets := DealBets.new()

var _transport: Transport
## True while the host's own network is gone. The game waits.
var _offline := false
## Players whose phones have not shown the game yet. The countdown waits for them.
var _loading: Dictionary[String, bool] = {}
var _load_by := 0
var _peer_of: Dictionary[String, int] = {}
var _player_of: Dictionary[int, String] = {}
## Player id -> secret key, which proves that a returning player is the same one.
var _keys: Dictionary[String, String] = {}
## Connection -> time it will be dropped.
var _drop_at: Dictionary[int, int] = {}
## Players who left during the match. Bots keep their seats until it ends.
var _away: Dictionary[String, bool] = {}
## Player id -> {bet id: {payout, missed}}, for players who were not there at the end.
var _settled: Dictionary[String, Dictionary] = {}
var _match_id := ""
var _deals := 0
## When a closing table stops waiting for its players. 0 while open.
var _close_at := 0


func _init(transport: Transport, table_lobby: Lobby) -> void:
	_transport = transport
	lobby = table_lobby
	lobby.changed.connect(_send_lobby)
	# Methods, not lambdas: a lambda would keep this session alive forever.
	_transport.peer_joined.connect(_on_peer_joined)
	_transport.peer_left.connect(_on_peer_left)
	_transport.received.connect(_on_received)


func poll() -> void:
	_transport.poll()
	if _close_at > 0:
		if _player_of.is_empty() or Time.get_ticks_msec() >= _close_at:
			_transport.close()
		return
	if current_match != null and not _offline:
		if current_match.is_waiting() and (_loading.is_empty() or Time.get_ticks_msec() >= _load_by):
			current_match.start_countdown()
		current_match.poll()
	var now := Time.get_ticks_msec()
	for peer: int in _drop_at.keys():
		if now >= _drop_at[peer]:
			_drop_at.erase(peer)
			_transport.drop(peer)


## Tells the players first. Keep calling poll() until is_closed(): a message and
## a disconnection that arrive together would lose the message.
func close() -> void:
	if _close_at > 0:
		return
	_close_at = Time.get_ticks_msec() + CLOSE_WITHIN_MSEC
	for peer: int in _player_of:
		_transport.send(peer, {"type": Protocol.CLOSED})


func is_closed() -> bool:
	return _transport.is_closed()


## Nothing moves while offline: nobody else could see it or answer.
func set_offline(offline: bool) -> void:
	if _offline and not offline:
		after_pause()
	_offline = offline


## The host's phone was asleep or in another app.
func after_pause() -> void:
	if current_match != null:
		current_match.give_time(RESUME_GRACE_MSEC)


## Returns a message when the match cannot start, or an empty string.
func start_match() -> String:
	if current_match != null or _offline or not lobby.can_start():
		return "Not everyone is ready."
	var problem := deal_problem()
	if not problem.is_empty():
		return problem
	var rules: GameRules = load(lobby.game.rules_path).new()
	rules.setup(lobby.config.options, lobby.seats.size(), Deck.secure_rng())
	current_match = MatchSession.new(rules, _is_bot_seat)
	current_match.countdown_msec = countdown_msec
	current_match.changed.connect(_send_game)
	if countdown_msec > 0:
		_loading = {lobby.host_id: true}
		for id: String in _peer_of:
			_loading[id] = true
		_load_by = Time.get_ticks_msec() + LOAD_WITHIN_MSEC
		current_match.wait_for_players(LOAD_WITHIN_MSEC)
	_match_id = Crypto.new().generate_random_bytes(8).hex_encode()
	_deals = 0
	_deal()
	return ""


func next_deal() -> void:
	if current_match != null and not _offline and current_match.rules.is_deal_over() and deal_problem().is_empty():
		_deal()


## Why the next deal cannot start, or an empty string.
func deal_problem() -> String:
	var needed := lobby.config.required_chips(lobby.game)
	var betting := _betting_seats()
	for seat in lobby.seats.size():
		if betting[seat] and lobby.seats[seat]["chips"] < needed:
			return "%s doesn't have enough chips." % lobby.seats[seat]["name"]
	return ""


## Only between deals, and only within the limits the players joined with.
func set_bet(bet: int) -> void:
	if not bets.is_open() and bet in lobby.config.allowed_bets():
		lobby.config.bet = bet
		lobby.changed.emit()


## Back to the lobby. Seats of players who left become free.
func end_match() -> void:
	if current_match == null:
		return
	current_match = null
	if bets.is_open():
		for seat in lobby.seats.size():
			lobby.seats[seat]["chips"] += bets.stakes[seat]
	bets = DealBets.new()
	_send_lobby()
	for peer: int in _player_of:
		_transport.send(peer, {"type": Protocol.GAME, "view": {}})
	# The host's screen leaves the table before any seat becomes empty.
	game_received.emit({})
	for id: String in _away.keys():
		lobby.leave(id)
	_away.clear()


## The one place where a player's request is carried out, including the host's own.
func handle_request(player_id: String, message: Dictionary) -> void:
	var type := Protocol.type_of(message)
	if type == Protocol.CHIPS:
		# Trusted, like the balance a player joins with: LAN wallets are local.
		if message.get("chips") is int and not bets.is_open() and lobby.seat_of(player_id) >= 0:
			lobby.seats[lobby.seat_of(player_id)]["chips"] = maxi(0, message["chips"])
			lobby.changed.emit()
		return
	if current_match != null:
		if type == Protocol.ACTION and message.get("action") is Dictionary and not _offline:
			current_match.act(lobby.seat_of(player_id), message["action"])
		elif type == Protocol.SHOWN:
			# The countdown starts on the next poll, not from inside this call.
			_loading.erase(player_id)
		elif type == Protocol.BACK:
			current_match.come_back(lobby.seat_of(player_id))
		return
	match type:
		Protocol.MOVE:
			if message.get("seat") is int:
				lobby.move(player_id, message["seat"])
		Protocol.READY:
			if message.get("ready") is bool:
				lobby.set_ready(player_id, message["ready"])


## Seats are fixed once a match starts.
func swap_seats(first: int, second: int) -> void:
	if current_match == null:
		lobby.swap(lobby.host_id, first, second)


func remove_player(player_id: String) -> void:
	var peer: int = _peer_of.get(player_id, 0)
	_unlink(player_id)
	lobby.remove(lobby.host_id, player_id)
	if peer != 0:
		_transport.send(peer, {"type": Protocol.REMOVED})
		_drop_at[peer] = Time.get_ticks_msec() + DROP_DELAY_MSEC


func _on_peer_joined(peer: int) -> void:
	_drop_at[peer] = Time.get_ticks_msec() + HELLO_WITHIN_MSEC


func _on_received(peer: int, message: Dictionary) -> void:
	if _close_at > 0:
		return
	if _player_of.has(peer):
		handle_request(_player_of[peer], message)
	elif Protocol.type_of(message) == Protocol.HELLO:
		_on_hello(peer, message)
	elif Protocol.type_of(message) == Protocol.ASK_BET:
		_on_ask_bet(peer, message)


func _on_hello(peer: int, message: Dictionary) -> void:
	if not message.get("version") is int or message["version"] != Protocol.VERSION:
		_refuse(peer, "This table uses a different version of the app.")
		return
	var info: Variant = message.get("player")
	var key: Variant = message.get("key")
	if not info is Dictionary or not key is String or not info.get("id") is String \
			or not info.get("name") is String or not info.get("avatar") is int or not info.get("chips") is int:
		_refuse(peer, Lobby.JOIN_MESSAGES[Lobby.JoinResult.INVALID])
		return
	var id: String = info["id"]
	if id == lobby.host_id or (lobby.seat_of(id) >= 0 and _keys.get(id) != key):
		_refuse(peer, "This player is already at the table.")
		return
	var player_name: String = Player.clean_name(info["name"])
	var player := {
		"id": id, "name": player_name if not player_name.is_empty() else "Player",
		"avatar": clampi(info["avatar"], 0, Player.AVATAR_COUNT - 1), "chips": info["chips"],
	}

	# Linked first, because joining announces the new lobby to everyone linked.
	var old_peer: int = _peer_of.get(id, 0)
	var is_returning := lobby.seat_of(id) >= 0
	_link(id, peer)
	var password: Variant = message.get("password")
	var result := lobby.join(player, password if password is String else "")
	if result != Lobby.JoinResult.OK:
		_unlink(id)
		_refuse(peer, Lobby.JOIN_MESSAGES[result], result == Lobby.JoinResult.WRONG_PASSWORD)
		return
	_keys[id] = key
	_drop_at.erase(peer)
	if old_peer != 0:
		_player_of.erase(old_peer)
		_transport.drop(old_peer)
	if is_returning:
		_send_lobby()
		_away.erase(id)
	if current_match != null:
		_send_game()
	else:
		# Someone who lost contact during a game may not know that it ended.
		_transport.send(peer, {"type": Protocol.GAME, "view": {}})


## A player who lost contact wants to know how their bet ended.
func _on_ask_bet(peer: int, message: Dictionary) -> void:
	var id := str(message.get("id"))
	var bet_id := str(message.get("bet_id"))
	var answer := {"type": Protocol.BET_STATE, "bet_id": bet_id, "state": "unknown"}
	if _keys.has(id) and _keys[id] == str(message.get("key")):
		if _settled.get(id, {}).has(bet_id):
			answer["state"] = "settled"
			answer.merge(_settled[id][bet_id])
		elif bets.is_open() and bets.bet_id == bet_id:
			answer["state"] = "running"
	_transport.send(peer, answer)


func _refuse(peer: int, text: String, needs_password: bool = false) -> void:
	_transport.send(peer, {"type": Protocol.REFUSED, "message": text, "needs_password": needs_password})
	_drop_at[peer] = Time.get_ticks_msec() + DROP_DELAY_MSEC


func _on_peer_left(peer: int) -> void:
	_drop_at.erase(peer)
	if _player_of.has(peer):
		var id := _player_of[peer]
		_unlink(id)
		_loading.erase(id)
		if _close_at > 0:
			return
		if current_match == null:
			lobby.leave(id)
		else:
			# The bot takes over and the others carry on.
			_away[id] = true
			_send_game()


func _send_lobby() -> void:
	lobby.chip_problem = deal_problem()
	var snapshot := lobby.to_dict()
	for peer: int in _player_of:
		_transport.send(peer, {"type": Protocol.LOBBY, "lobby": snapshot})


func _deal() -> void:
	_deals += 1
	bets.open("%s/%d" % [_match_id, _deals], lobby.config.bet, lobby.game.max_bet_multiplier, _betting_seats())
	for seat in lobby.seats.size():
		lobby.seats[seat]["chips"] -= bets.stakes[seat]
	_send_lobby()
	current_match.next_deal()


func _settle() -> void:
	var is_away: Array[bool] = []
	for seat in lobby.seats.size():
		is_away.append(_is_away(seat))
	bets.settle(current_match.rules.chip_results(), is_away, lobby.game.team_count)
	for seat in lobby.seats.size():
		if bets.stakes[seat] == 0:
			continue
		var player := lobby.seats[seat]
		player["chips"] += bets.payouts[seat]
		if not _settled.has(player["id"]):
			_settled[player["id"]] = {}
		_settled[player["id"]][bets.bet_id] = {"payout": bets.payouts[seat], "missed": bets.missed[seat]}
	_send_lobby()


## Bots never bet, and a player who is away bets on no further deals. Without a
## real player on both sides nobody bets: there would be no one to win from.
func _betting_seats() -> Array[bool]:
	var betting: Array[bool] = []
	var sides := {}
	for seat in lobby.seats.size():
		betting.append(not _is_away(seat))
		if betting[seat]:
			sides[lobby.side_of(seat)] = true
	if sides.size() < 2:
		betting.fill(false)
	return betting


## Not connected, or connected but not playing.
func _is_away(seat: int) -> bool:
	return _is_bot_seat(seat) or (current_match != null and current_match.is_idle(seat))


func _view_for(seat: int) -> Dictionary:
	var view := current_match.view_for(seat)
	view["chips"] = bets.view_for(seat)
	return view


## Each player gets their own view, so no phone ever holds another hand.
func _send_game() -> void:
	if current_match.rules.is_deal_over() and bets.is_open():
		_settle()
	if current_match.rules.is_deal_over():
		# A player who left or came back changes who has to pay for the next deal.
		_send_lobby()
	for peer: int in _player_of:
		_transport.send(peer, {"type": Protocol.GAME, "view": _view_for(lobby.seat_of(_player_of[peer]))})
	game_received.emit(_view_for(lobby.seat_of(lobby.host_id)))


## Nobody is connected for this seat: the player left, it is a test player, or
## it is empty.
func _is_bot_seat(seat: int) -> bool:
	var id: String = lobby.seats[seat].get("id", "")
	return id != lobby.host_id and not _peer_of.has(id)


func _link(id: String, peer: int) -> void:
	_peer_of[id] = peer
	_player_of[peer] = id


func _unlink(id: String) -> void:
	_player_of.erase(_peer_of.get(id, 0))
	_peer_of.erase(id)
