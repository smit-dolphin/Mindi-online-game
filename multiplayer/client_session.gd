class_name ClientSession
extends RefCounted
## A joined player's side of the table. Shows what the host sends and never
## changes anything by itself.

signal joined
signal lobby_changed
## The view is empty when the game has ended.
signal game_received(view: Dictionary)
## The session is over, before or after joining.
signal ended(message: String, needs_password: bool)
## Contact was lost; the session keeps trying until `reconnected` or `ended`.
signal connection_lost
signal reconnected

const JOIN_WITHIN_MSEC := 8_000
## On bad Wi-Fi a fresh attempt is quicker than waiting for a stuck one.
const JOIN_ATTEMPT_MSEC := 2_500
const RECONNECT_WITHIN_MSEC := 30_000
## Long enough for a host whose phone was asleep to answer this same attempt.
const ATTEMPT_MSEC := 4_000
const RETRY_AFTER_MSEC := 1_000

## A copy of the host's lobby. Null until joined.
var lobby: Lobby
## Returns a new Transport to the same table, or null. Without it, losing
## contact ends the session.
var reopen: Callable
var reconnect_within_msec := RECONNECT_WITHIN_MSEC

var _transport: Transport
var _hello: Dictionary
var _give_up_at: int
var _over := false
var _reconnecting := false
var _in_game := false
var _next_try_at := 0


func _init(transport: Transport, player: Dictionary, key: String, password: String) -> void:
	_transport = transport
	_hello = {"type": Protocol.HELLO, "version": Protocol.VERSION, "player": player, "key": key, "password": password}
	_give_up_at = Time.get_ticks_msec() + JOIN_WITHIN_MSEC
	_next_try_at = Time.get_ticks_msec() + JOIN_ATTEMPT_MSEC
	_listen()


func poll() -> void:
	if _over:
		return
	_transport.poll()
	if _over or (lobby != null and not _reconnecting):
		return
	var now := Time.get_ticks_msec()
	if now >= _give_up_at:
		_end(_connection_message())
	elif reopen.is_valid() and now >= _next_try_at:
		_try_again()


func request(message: Dictionary) -> void:
	if not _reconnecting:
		_transport.send(Transport.SERVER, message)


func is_reconnecting() -> bool:
	return _reconnecting


## Starts a fresh connection. Also used when the phone wakes up, because the old
## connection is probably dead and finding out would take several seconds.
func reconnect() -> void:
	if _over or lobby == null or not reopen.is_valid():
		return
	var now := Time.get_ticks_msec()
	_give_up_at = now + reconnect_within_msec
	_next_try_at = now
	if not _reconnecting:
		_reconnecting = true
		connection_lost.emit()


## What the host is told about this player when connecting again.
func set_player(player: Dictionary) -> void:
	_hello["player"] = player


## Leaves without reporting anything.
func close() -> void:
	_over = true
	_transport.close()


func _say_hello() -> void:
	_transport.send(Transport.SERVER, _hello)


func _listen() -> void:
	# Methods, not lambdas: a lambda would keep this session alive forever.
	_transport.connected.connect(_say_hello)
	_transport.closed.connect(_on_closed)
	_transport.received.connect(_on_received)


func _try_again() -> void:
	_next_try_at = Time.get_ticks_msec() + (JOIN_ATTEMPT_MSEC if lobby == null else ATTEMPT_MSEC)
	_transport.close()
	var transport: Transport = reopen.call()
	if transport != null:
		_transport = transport
		_listen()


func _on_closed() -> void:
	if lobby == null or not reopen.is_valid():
		_end(_connection_message())
	elif _reconnecting:
		_next_try_at = mini(_next_try_at, Time.get_ticks_msec() + RETRY_AFTER_MSEC)
	else:
		reconnect()


func _on_received(_peer: int, message: Dictionary) -> void:
	match Protocol.type_of(message):
		Protocol.LOBBY:
			_on_lobby(message.get("lobby"))
		Protocol.GAME:
			if lobby != null and not _reconnecting and message.get("view") is Dictionary:
				_show_game(message["view"])
		Protocol.REFUSED:
			_end(str(message.get("message", "")), message.get("needs_password") is bool and message["needs_password"])
		Protocol.REMOVED:
			_end(Lobby.JOIN_MESSAGES[Lobby.JoinResult.REMOVED])
		Protocol.CLOSED:
			# A deal that was still running does not count.
			if lobby != null and not _reconnecting:
				_show_game({})
			_end("The host closed the table.")


## The host also says "no game" to players who were not in one.
func _show_game(view: Dictionary) -> void:
	if _in_game or not view.is_empty():
		_in_game = not view.is_empty()
		game_received.emit(view)


func _on_lobby(snapshot: Variant) -> void:
	var fresh: Lobby = Lobby.from_dict(snapshot) if snapshot is Dictionary else null
	if fresh == null:
		_end("This table uses something your app does not support.")
	elif lobby == null:
		lobby = fresh
		joined.emit()
	elif fresh.host_id != lobby.host_id or fresh.game != lobby.game:
		# Someone else opened a table at the same address in the meantime.
		_end(_connection_message())
	else:
		lobby.seats = fresh.seats
		lobby.config = fresh.config
		lobby.chip_problem = fresh.chip_problem
		if _reconnecting:
			_reconnecting = false
			reconnected.emit()
		lobby_changed.emit()


func _connection_message() -> String:
	if lobby != null:
		return "The table was closed, or the connection was lost."
	return "Could not reach the table. Check that both phones are on the same Wi-Fi."


func _end(message: String, needs_password: bool = false) -> void:
	if _over:
		return
	close()
	ended.emit(message, needs_password)
