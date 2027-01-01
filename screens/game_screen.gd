extends AppScreen
## Holds the table scene of whichever game is being played, and the parts that
## are the same for all of them: the pot, leaving, and the result of a deal.

var _table: GameTable
## True once this screen has shown a running deal: only then is its end new.
var _saw_deal := false
## Runs between the end of a deal and its result.
var _ending: Tween


func _ready() -> void:
	if Table.game_view.is_empty():
		push_error("Game screen opened without a game")
		return
	_table = (load(Table.lobby.game.table_scene_path) as PackedScene).instantiate()
	_table.lobby = Table.lobby
	_table.set_anchors_preset(Control.PRESET_FULL_RECT)
	%Holder.resized.connect(_place)
	resized.connect(_place)
	%Holder.add_child(_table)
	_table.resized.connect(_place)
	_table.action_chosen.connect(Table.act)
	%Menu.setup(Table.lobby.game)
	%MenuButton.pressed.connect(%Menu.open)
	%Menu.leave_pressed.connect(_ask_leave)
	%Result.leave_pressed.connect(_ask_leave)
	%Result.next_pressed.connect(Table.next_deal)
	%Result.end_pressed.connect(Table.end_match)
	%Result.bet_changed.connect(Table.set_bet)
	%Result.refill_pressed.connect(Table.refill)
	Table.game_changed.connect(_refresh)
	Table.changed.connect(_refresh_result)
	Table.game_ended.connect(_on_game_ended)
	Table.closed.connect(_on_table_closed)
	Table.connection_changed.connect(_show_connection)
	%AwayNotice.back_pressed.connect(Table.come_back)
	%ConnectionLost.leave_pressed.connect(_leave_offline)
	_show_connection()
	_refresh()
	_place()
	_report_shown()


## Waits until the table has really been drawn, which takes a while on a slow
## phone, before the host is told.
func _report_shown() -> void:
	for i in 2:
		await get_tree().process_frame
		if not is_inside_tree():
			return
	Table.report_shown()


func handle_back() -> bool:
	if Table.is_reconnecting() or Table.is_offline():
		_leave_offline()
	elif %Confirm.visible:
		%Confirm.hide()
	elif %Menu.visible:
		%Menu.close_top()
	else:
		_ask_leave()
	return true


## The table fills the whole screen, also behind notches, and is told where
## they are.
func _place() -> void:
	_table.safe = Rect2(global_position, size)
	var pot_scale := _table.pot_scale()
	%PotPile.scale = Vector2(pot_scale, pot_scale)
	%PotPile.position = _table.pot_position() - Vector2(%PotPile.size.x * pot_scale / 2.0, 0)
	%MenuButton.position = Vector2(global_position.x - 28.0, 32)


func _ask_leave() -> void:
	if Table.is_host():
		var text := "Everyone goes back to the lobby."
		if Table.has_open_bet():
			text += " This deal does not count and all bets are returned."
		%Confirm.ask("End game?", text, "End", Table.end_match)
	else:
		var text := "A bot plays for you."
		if Table.has_open_bet():
			text += " Your bet stays in. Be back before this deal ends to win chips. Otherwise you can only lose them."
		%Confirm.ask("Leave?", text, "Leave", _leave)


func _leave() -> void:
	Table.leave()
	Nav.back_to(&"join_table")


## A host goes back to the lobby; a player leaves the table.
func _leave_offline() -> void:
	if Table.is_host():
		Table.end_match()
	else:
		_leave()


func _show_connection() -> void:
	%ConnectionLost.visible = Table.is_reconnecting() or Table.is_offline()
	if Table.is_offline():
		%ConnectionLost.show_host(true)


func _refresh() -> void:
	_table.show_view(Table.game_view)
	if Table.game_view.get("countdown_msec", 0) > 0:
		%Countdown.run(Table.game_view["countdown_msec"], Table.game_view.get("waiting", false))
	%AwayNotice.visible = Table.game_view["idle"]
	%PotPile.visible = Table.game_view["chips"]["pot"] > 0
	%Pot.text = ChipFormat.amount(Table.game_view["chips"]["pot"])
	_refresh_result()


func _refresh_result() -> void:
	var view := Table.game_view
	if view.is_empty():
		return
	var was_shown: bool = %Result.visible
	if view["result"].is_empty():
		if _ending != null:
			_ending.kill()
		_saw_deal = true
		%Result.hide()
		return
	if _saw_deal:
		_saw_deal = false
		if DealResult.delay > 0.0:
			_table.celebrate(view)
			_ending = create_tween()
			_ending.tween_interval(DealResult.delay)
			_ending.tween_callback(_refresh_result)
			return
	elif _ending != null and _ending.is_running() and _ending.get_total_elapsed_time() < DealResult.delay:
		return
	var text := _table.describe_result(view)
	var chips: Dictionary = view["chips"]
	if chips.get("missed", 0) > 0:
		text["details"] += "\nYou were away at the end, so you win no chips."
	elif chips.get("partner_share", 0) > 0:
		text["details"] += "\nIncludes %s chips from your partner, who was away." % ChipFormat.amount(chips["partner_share"])
	%Result.show_result(text, chips["payout"] - chips["stake"] if chips["stake"] > 0 else null)
	if not was_shown:
		Sfx.play(&"win" if text.get("outcome", 0) > 0 else &"lose")
	%Result.show_refill(Chips.wallet.can_refill())
	if Table.is_host():
		%Result.show_host_controls(Table.lobby.config.allowed_bets(), Table.lobby.config.bet, Table.lobby.chip_problem)
	else:
		%Result.show_waiting(Table.lobby.chip_problem)


func _on_game_ended() -> void:
	Nav.back_to(&"lobby")


func _on_table_closed(_message: String) -> void:
	Nav.back_to(&"join_table")
