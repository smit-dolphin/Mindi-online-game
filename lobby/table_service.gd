extends Node
## Autoload "Table": the table this phone is at, as host or as a joined player.
## Screens read `lobby` and send requests here. They never touch the network.

## The lobby has new content.
signal changed
signal joined
signal join_failed(message: String, needs_password: bool)
## A joined table ended without this player asking for it.
signal closed(message: String)

signal game_started
signal game_changed
## Everyone returns to the lobby.
signal game_ended

## Contact with the host was lost or found again. See is_reconnecting().
signal connection_changed

## News about a bet from an earlier table is in `notice`.
signal bet_news

## Null when not at a table.
var lobby: Lobby
## What this player sees of the running game. Empty when there is none.
var game_view := {}
## A phone that was away longer than this has probably lost its connections.
const AWAY_MSEC := 3_000
## A host that was cut off this long has lost its players: they stop trying and
## take their bets back, so the host must not finish the deal without them.
const HOST_OUTAGE_MSEC := ClientSession.RECONNECT_WITHIN_MSEC
const NETWORK_CHECK_MSEC := 1_000

## The last settings used, so the form is not lost after closing a table.
var last_config: TableConfig
## Why the last table ended. The next screen shows it once.
var notice: String = ""
var bet_collector := BetCollector.new()
## Returns whether this phone is on a local network. Replaced in tests.
var has_network: Callable = func() -> bool: return not LanNetwork.local_addresses().is_empty()

var _host_session: HostSession
var _client_session: ClientSession
var _responder: LanResponder
## Closed tables that are still telling their players.
var _closing: Array[HostSession] = []
var _paused_at := 0.0
var _port: int
var _table_id: String
## The bet of the deal being played here, or empty.
var _bet_id := ""
var _address: String
## Losing the network only counts for a table that was opened with one.
var _had_network := false
## When the host lost the network, or 0.
var _offline_since := 0
var _next_network_check := 0


func _ready() -> void:
	bet_collector.load_from(JsonStore.user_path(BetCollector.SAVE_PATH))
	bet_collector.refund_untracked()
	bet_collector.news.connect(_on_bet_news)


func _process(_delta: float) -> void:
	if _responder != null:
		_responder.poll()
	if _host_session != null:
		_watch_network()
	# Watching may have changed the match, so the session is polled afterwards.
	if _host_session != null:
		_host_session.poll()
	if _client_session != null:
		_client_session.poll()
	for session: HostSession in _closing.duplicate():
		session.poll()
		if session.is_closed():
			_closing.erase(session)
	# While reconnecting, the bet still belongs to this table.
	if not is_reconnecting():
		bet_collector.poll(_bet_id)


func _notification(what: int) -> void:
	# Sent by Android and iOS around a phone call, a locked screen or another app.
	# The system clock is used because the app's own may stop during sleep.
	if what == NOTIFICATION_APPLICATION_PAUSED:
		_paused_at = Time.get_unix_time_from_system()
	elif what == NOTIFICATION_APPLICATION_RESUMED and _paused_at > 0.0:
		var away := (Time.get_unix_time_from_system() - _paused_at) * 1000.0
		_paused_at = 0.0
		if away > AWAY_MSEC:
			_after_pause(away)


func _after_pause(away_msec: float) -> void:
	if _host_session != null:
		if away_msec >= HOST_OUTAGE_MSEC:
			_cancel_match("The phone was away too long.")
		_host_session.after_pause()
	elif _client_session != null:
		_client_session.reconnect()


func _watch_network() -> void:
	var now := Time.get_ticks_msec()
	if now < _next_network_check:
		return
	_next_network_check = now + NETWORK_CHECK_MSEC
	if has_network.call():
		_had_network = true
		if _offline_since > 0:
			_offline_since = 0
			_host_session.set_offline(false)
			connection_changed.emit()
	elif _had_network:
		if _offline_since == 0:
			_offline_since = now
			_host_session.set_offline(true)
			connection_changed.emit()
		elif now - _offline_since >= HOST_OUTAGE_MSEC:
			_cancel_match("Wi-Fi was lost.")


## Ends the host's match with every running bet returned. Does nothing in the lobby.
func _cancel_match(reason: String) -> void:
	if _host_session.current_match == null:
		return
	# Set first: the lobby reads it as soon as the match ends.
	notice = reason + (" The deal was cancelled and bets returned." if has_open_bet() else " The game was ended.")
	_host_session.end_match()


## The app is closing: tell the others now, so nobody has to wait for a timeout.
func _exit_tree() -> void:
	if _client_session != null:
		_client_session.close()
	if _host_session != null:
		_host_session.close()
		_closing.append(_host_session)
	var give_up_at := Time.get_ticks_msec() + 300
	while not _closing.is_empty() and Time.get_ticks_msec() < give_up_at:
		for session: HostSession in _closing.duplicate():
			session.poll()
			if session.is_closed():
				_closing.erase(session)
		OS.delay_msec(5)
	_closing.clear()


## Returns a message when the table cannot be opened, or an empty string.
func host(config: TableConfig) -> String:
	var game := Games.find(config.game_id)
	var problem := config.problem(game, Chips.wallet.balance)
	if not problem.is_empty():
		return problem
	leave()
	var network := LanNetwork.open_host()
	if network.is_empty():
		return "Could not open a table on this network."
	last_config = config
	_port = network["port"]
	_table_id = Crypto.new().generate_random_bytes(8).hex_encode()
	lobby = Lobby.create(config, game, my_info())
	_host_session = HostSession.new(network["transport"], lobby)
	_host_session.game_received.connect(_on_game_received)
	_had_network = has_network.call()
	_offline_since = 0
	_next_network_check = 0
	lobby.changed.connect(changed.emit)
	_responder = LanResponder.new(_listing)
	if not _responder.open():
		push_warning("Discovery is unavailable. Players can still join by address.")
	return ""


## The answer arrives as `joined` or `join_failed`.
func join(address: String, port: int, password: String) -> void:
	leave()
	_address = address
	_port = port
	var transport := LanNetwork.open_client(address, port)
	if transport == null:
		join_failed.emit("This address cannot be used.", false)
		return
	_client_session = ClientSession.new(transport, my_info(), Player.key, password)
	_client_session.joined.connect(_on_joined)
	_client_session.lobby_changed.connect(changed.emit)
	_client_session.game_received.connect(_on_game_received)
	_client_session.ended.connect(_on_ended)
	_client_session.reopen = LanNetwork.open_client.bind(address, port)
	_client_session.connection_lost.connect(_on_connection_lost)
	_client_session.reconnected.connect(_on_reconnected)


func leave() -> void:
	# A host who leaves ends the deal, so every bet is returned. The bet of a
	# player who leaves stays in, and the collector fetches the outcome.
	if _host_session != null:
		_host_session.end_match()
	if _responder != null:
		_responder.close()
	if _host_session != null:
		_host_session.close()
		_closing.append(_host_session)
	if _client_session != null:
		_client_session.close()
	_responder = null
	_host_session = null
	_client_session = null
	lobby = null
	game_view = {}
	_bet_id = ""
	_offline_since = 0


## The host's phone has lost the network.
func is_offline() -> bool:
	return _host_session != null and _offline_since > 0


func is_reconnecting() -> bool:
	return _client_session != null and _client_session.is_reconnecting()


func is_host() -> bool:
	return _host_session != null


func is_joining() -> bool:
	return _client_session != null and lobby == null


func my_info() -> Dictionary:
	return {"id": Player.id, "name": Player.display_name, "avatar": Player.avatar, "chips": Chips.wallet.balance}


## What friends type to join this table. Empty when there is no local network.
func host_address() -> String:
	var addresses := LanNetwork.local_addresses()
	if not is_host() or addresses.is_empty():
		return ""
	return addresses[0] if _port == LanNetwork.GAME_PORT else "%s:%d" % [addresses[0], _port]


func take_notice() -> String:
	var text := notice
	notice = ""
	return text


func move_to(seat: int) -> void:
	_request({"type": Protocol.MOVE, "seat": seat})


func set_ready(ready: bool) -> void:
	_request({"type": Protocol.READY, "ready": ready})


## A move in the running game. The host decides whether it is allowed.
func act(action: Dictionary) -> void:
	_request({"type": Protocol.ACTION, "action": action})


## Tells the host that this phone is showing the game.
func report_shown() -> void:
	_request({"type": Protocol.SHOWN})


## A player who missed too many turns takes over from the bot again.
func come_back() -> void:
	_request({"type": Protocol.BACK})


## Returns a message when the match cannot start, or an empty string.
func start_match() -> String:
	return _host_session.start_match() if is_host() else "Only the host can start."


func deal_problem() -> String:
	return _host_session.deal_problem() if is_host() else ""


func set_bet(bet: int) -> void:
	if is_host():
		_host_session.set_bet(bet)


func has_open_bet() -> bool:
	return Chips.wallet.held.has(_bet_id)


func refill() -> void:
	if Chips.wallet.refill():
		_request({"type": Protocol.CHIPS, "chips": Chips.wallet.balance})


func next_deal() -> void:
	if is_host():
		_host_session.next_deal()


func end_match() -> void:
	if is_host():
		_host_session.end_match()


func swap_seats(first: int, second: int) -> void:
	if is_host():
		_host_session.swap_seats(first, second)


func remove_player(id: String) -> void:
	if is_host():
		_host_session.remove_player(id)


## Debug builds only: fills a seat so the lobby can be tried on one phone.
func add_test_player() -> void:
	if not OS.is_debug_build() or not is_host():
		return
	var number := randi_range(100, 999)
	var id := "test-%d" % randi()
	lobby.add_bot({"id": id, "name": "Test %d" % number, "avatar": number % Player.AVATAR_COUNT, "chips": 10_000})


func _request(message: Dictionary) -> void:
	if _host_session != null:
		_host_session.handle_request(Player.id, message)
	elif _client_session != null:
		_client_session.request(message)


func _on_joined() -> void:
	lobby = _client_session.lobby
	joined.emit()


func _on_connection_lost() -> void:
	_client_session.set_player(my_info())
	connection_changed.emit()


func _on_reconnected() -> void:
	# The deal may have ended meanwhile. If it is still running, the next view
	# says so. If not, the collector asks the host how it ended.
	_bet_id = ""
	connection_changed.emit()


func _on_game_received(view: Dictionary) -> void:
	var was_playing := not game_view.is_empty()
	if not _update_bet(view):
		leave()
		notice = "This table asked for a bet you did not agree to."
		closed.emit(notice)
		return
	game_view = view
	if view.is_empty():
		if was_playing:
			game_ended.emit()
	elif was_playing:
		game_changed.emit()
	else:
		game_started.emit()


## Moves chips as the host reports them. Safe to repeat: the wallet ignores a
## bet it already holds or has settled. False when the host breaks the agreement.
func _update_bet(view: Dictionary) -> bool:
	if view.is_empty():
		# The game was ended in the middle of a deal.
		Chips.wallet.refund(_bet_id)
		bet_collector.forget(_bet_id)
		_bet_id = ""
		return true
	var chips: Variant = view.get("chips")
	if not chips is Dictionary or not chips.get("bet_id") is String or not chips.get("bet") is int \
			or not chips.get("stake") is int or not chips.get("payout") is int:
		return false
	var stake: int = chips["stake"]
	if stake == 0:
		return true
	var bet: int = chips["bet"]
	if stake != bet * lobby.game.max_bet_multiplier or bet < lobby.config.min_bet or bet > lobby.config.max_bet:
		return false
	var id: String = chips["bet_id"]
	if chips["payout"] < 0:
		if not is_host():
			bet_collector.remember(id, _address, _port)
		_bet_id = id
		return Chips.wallet.hold(id, stake)
	if chips["payout"] <= stake * DealBets.MAX_PAYOUT_STAKES:
		Chips.wallet.settle(id, chips["payout"])
	bet_collector.forget(id)
	_bet_id = ""
	return true


func _on_bet_news(message: String) -> void:
	notice = message
	bet_news.emit()


func _on_ended(message: String, needs_password: bool) -> void:
	var was_at_table := lobby != null
	if has_open_bet():
		message += " Checking your bet..."
	_bet_id = ""
	_client_session = null
	lobby = null
	game_view = {}
	if was_at_table:
		notice = message
		closed.emit(message)
	else:
		join_failed.emit(message, needs_password)


## What phones looking for tables are told.
func _listing() -> Dictionary:
	var config := lobby.config
	return {
		"table_id": _table_id, "version": Protocol.VERSION, "port": _port,
		"table_name": config.table_name, "game_id": String(config.game_id),
		"summary": config.summary(lobby.game), "players": lobby.player_count(),
		"seat_count": config.seat_count, "locked": not config.password.is_empty(),
		"bet": config.bet,
	}
