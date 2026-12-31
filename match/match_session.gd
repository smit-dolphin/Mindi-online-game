class_name MatchSession
extends RefCounted
## Runs a game on the host: the turn clock, bots, and pauses between tricks.
## Works with any GameRules.

## Everyone needs a fresh view.
signal changed

const TURN_MSEC := 30_000
## A longer gap between two polls means that the phone was asleep.
const PAUSE_MSEC := 1_000
## After missing this many turns in a row, a bot plays until the player is back.
const MISSED_TURNS_ALLOWED := 2

var rules: GameRules
var turn_msec := TURN_MSEC
var bot_delay_msec := 900
var trick_pause_msec := 1_500
## How long everyone waits before the first turn of the match.
var countdown_msec := 0

## Tells whether a bot plays this seat right now.
var _is_bot: Callable
var _turn_ends_at := 0
var _next_step_at := 0
var _last_poll := 0
## When the countdown is over. 0 before the first deal.
var _starts_at := 0
## True until the host starts the countdown.
var _waiting := false
## Seat -> turns missed in a row.
var _missed_turns: Dictionary[int, int] = {}


func _init(game_rules: GameRules, is_bot: Callable) -> void:
	rules = game_rules
	_is_bot = is_bot


## Call before the first deal. Nothing moves until start_countdown(); the limit
## is only there in case that is never called.
func wait_for_players(limit_msec: int) -> void:
	_waiting = true
	_starts_at = Time.get_ticks_msec() + limit_msec + countdown_msec


func is_waiting() -> bool:
	return _waiting


func start_countdown() -> void:
	if not _waiting:
		return
	_waiting = false
	_starts_at = Time.get_ticks_msec() + countdown_msec
	_continue()


func next_deal() -> void:
	if _starts_at == 0:
		_starts_at = Time.get_ticks_msec() + countdown_msec
	rules.start_deal()
	_continue()


func act(seat: int, action: Dictionary) -> bool:
	if _countdown_left() > 0 or not _apply(seat, action):
		return false
	_missed_turns.erase(seat)
	return true


func is_idle(seat: int) -> bool:
	return _missed_turns.get(seat, 0) >= MISSED_TURNS_ALLOWED


## The player takes over from the bot, with a full turn if it is theirs now.
func come_back(seat: int) -> void:
	if not is_idle(seat):
		return
	_missed_turns.erase(seat)
	if rules.turn_seat() == seat:
		_turn_ends_at = Time.get_ticks_msec() + turn_msec
	changed.emit()


## Call every frame.
func poll() -> void:
	var now := Time.get_ticks_msec()
	var gap := now - _last_poll if _last_poll > 0 else 0
	_last_poll = now
	if gap > PAUSE_MSEC:
		give_time(gap)
	if rules.is_trick_complete():
		if now >= _next_step_at:
			rules.resolve_trick()
			_continue()
		return
	var seat := rules.turn_seat()
	if seat < 0:
		return
	# Out of time and played by a bot are the same thing: a valid move is made.
	var is_bot := _is_played_by_bot(seat)
	if now >= (_next_step_at if is_bot else _turn_ends_at):
		# Counted first, because the move sends everyone a new view.
		if not is_bot:
			_missed_turns[seat] = _missed_turns.get(seat, 0) + 1
		if not _apply(seat, rules.bot_action(seat)):
			push_error("The bot chose an illegal move")
			_turn_ends_at = now + turn_msec
			_next_step_at = now + turn_msec


## Moves the clock on, so time nobody could use does not count.
func give_time(msec: int) -> void:
	# A countdown that nobody could watch waits too.
	if _starts_at > Time.get_ticks_msec() - msec:
		_starts_at += msec
	_turn_ends_at += msec
	_next_step_at += msec
	if rules.turn_seat() >= 0:
		changed.emit()


func view_for(seat: int) -> Dictionary:
	var view := rules.view_for(seat)
	var bots: Array[int] = []
	for i in view["counts"].size():
		if _is_played_by_bot(i):
			bots.append(i)
	view["bots"] = bots
	view["idle"] = is_idle(seat)
	view["turn_msec"] = turn_msec
	view["msec_left"] = clampi(_turn_ends_at - Time.get_ticks_msec(), 0, turn_msec) if rules.turn_seat() >= 0 else 0
	view["countdown_msec"] = _countdown_left()
	view["waiting"] = _waiting
	return view


func _countdown_left() -> int:
	return maxi(0, _starts_at - Time.get_ticks_msec())


func _is_played_by_bot(seat: int) -> bool:
	return _is_bot.call(seat) or is_idle(seat)


func _apply(seat: int, action: Dictionary) -> bool:
	if not rules.apply(seat, action):
		return false
	_continue()
	return true


func _continue() -> void:
	# The clocks only start once the countdown is over.
	var now := maxi(Time.get_ticks_msec(), _starts_at)
	_turn_ends_at = now + turn_msec
	_next_step_at = now + (trick_pause_msec if rules.is_trick_complete() else bot_delay_msec)
	changed.emit()
