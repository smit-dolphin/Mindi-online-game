extends AppScreen
## Expects params.game_id.

var _game: GameDefinition
var _config: TableConfig


func _ready() -> void:
	_game = Games.find(params.get("game_id", &""))
	if _game == null:
		push_error("Create table opened without a valid game_id")
		return
	_config = Table.last_config
	if _config == null or _config.game_id != _game.id:
		_config = TableConfig.create_default(_game, Player.display_name)
	%Header.picture = _game.logo

	%TableName.max_length = TableConfig.NAME_MAX_LENGTH
	%TableName.text = _config.table_name
	%TableName.text_changed.connect(func(text: String) -> void:
		_config.table_name = text.strip_edges()
		_refresh())
	_add_game_rows()

	for row: StepperRow in [%MinBet, %MaxBet, %StartBet]:
		row.steps = TableConfig.BET_STEPS
	%MinBet.value_changed.connect(_on_min_changed)
	%MaxBet.value_changed.connect(_on_max_changed)
	%StartBet.value_changed.connect(func(value: int) -> void:
		_config.bet = value
		_refresh())

	%Privacy.button_pressed = _config.is_private
	%Privacy.toggled.connect(func(on: bool) -> void:
		_config.is_private = on
		# A private table may need a password, which is asked there.
		%MorePanel.visible = on
		_refresh())
	%More.pressed.connect(%MorePanel.show)
	%Done.pressed.connect(%MorePanel.hide)
	%Password.max_length = TableConfig.PASSWORD_MAX_LENGTH
	%Password.text = _config.password
	%Password.text_changed.connect(func(_text: String) -> void: _refresh())
	%Create.pressed.connect(_create)
	_refresh()


func handle_back() -> bool:
	if %MorePanel.visible:
		%MorePanel.hide()
		return true
	return false


func _add_game_rows() -> void:
	if _game.seats_min < _game.seats_max:
		var counts := range(_game.seats_min, _game.seats_max + 1)
		var row := _add_row("Players", [], PackedStringArray(counts.map(str)), counts.find(_config.seat_count))
		row.selected.connect(func(index: int) -> void: _config.seat_count = counts[index])
	for option in _game.options:
		var row := _add_row(option.label, option.pictures, option.value_labels, option.values.find(_config.options[option.id]))
		row.selected.connect(func(index: int) -> void: _config.options[option.id] = option.values[index])


func _add_row(label: String, pictures: PackedStringArray, choices: PackedStringArray, selected_index: int) -> OptionPicker:
	var row := OptionPicker.new()
	%GameRows.add_child(row)
	row.setup(label, pictures, choices, selected_index)
	return row


## The limits push each other, so the form can never show an impossible range.
func _on_min_changed(value: int) -> void:
	_config.min_bet = value
	_config.max_bet = maxi(_config.max_bet, value)
	_config.bet = maxi(_config.bet, value)
	_refresh()


func _on_max_changed(value: int) -> void:
	_config.max_bet = value
	_config.min_bet = mini(_config.min_bet, value)
	_config.bet = mini(_config.bet, value)
	_refresh()


func _refresh() -> void:
	%MinBet.value = _config.min_bet
	%MaxBet.value = _config.max_bet
	%StartBet.steps = _config.allowed_bets()
	%StartBet.value = _config.bet
	%Password.visible = _config.is_private
	%Privacy.text = "Private" if _config.is_private else "Public"
	%Privacy.add_theme_color_override(&"icon_normal_color", Color.WHITE if _config.is_private else Color(0.5, 0.5, 0.5))
	_config.password = %Password.text.strip_edges() if _config.is_private else ""
	if not _config.is_private:
		%PrivacyNote.text = "Public: anyone on your Wi-Fi can join."
	elif _config.password.is_empty():
		%PrivacyNote.text = "No password: friends join with your address."
	else:
		%PrivacyNote.text = "Friends need this password."

	var problem := _config.problem(_game, Chips.wallet.balance)
	%Create.disabled = not problem.is_empty()
	%Message.text = problem if not problem.is_empty() else \
			"Each player needs %s chips" % ChipFormat.amount(_config.required_chips(_game))


func _create() -> void:
	var problem := Table.host(_config)
	if problem.is_empty():
		Nav.go(&"lobby")
	else:
		%Message.text = problem
