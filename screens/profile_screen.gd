extends AppScreen

const HISTORY_ROWS := 20
const KIND_LABELS: Dictionary[int, String] = {
	Wallet.Kind.START: "Start",
	Wallet.Kind.HOLD: "Bet",
	Wallet.Kind.SETTLE: "Returned",
	Wallet.Kind.REFUND: "Refund",
	Wallet.Kind.REFILL: "Refill",
}

const KIND_CHIPS: Dictionary[int, Texture2D] = {
	Wallet.Kind.HOLD: Art.CHIPS[0], Wallet.Kind.SETTLE: Art.CHIPS[2], Wallet.Kind.REFUND: Art.CHIPS[1],
}
const GAIN := Color("a6f0cf")
const LOSS := Color("ffc2a6")


func _ready() -> void:
	%NameField.max_length = Player.NAME_MAX_LENGTH
	%NameField.text = Player.display_name
	%NameField.text_changed.connect(_on_name_changed)
	%NameField.text_submitted.connect(func(_text: String) -> void: %NameField.release_focus())
	var group := ButtonGroup.new()
	for i in Player.AVATAR_COUNT:
		var choice: AvatarChoice = AvatarChoice.new()
		choice.avatar = i
		choice.button_group = group
		choice.button_pressed = i == Player.avatar
		choice.pressed.connect(Player.set_avatar.bind(i))
		%Choices.add_child(choice)
	%Refill.pressed.connect(func() -> void: Chips.wallet.refill())
	Player.changed.connect(_refresh_player)
	Chips.changed.connect(_refresh_chips)
	_refresh_player()
	_refresh_chips()


func _on_name_changed(text: String) -> void:
	%NameError.text = "" if Player.set_display_name(text) else "Enter a name."


func _refresh_player() -> void:
	%Preview.avatar = Player.avatar
	%Preview.player_name = Player.display_name


func _refresh_chips() -> void:
	var wallet := Chips.wallet
	%Held.visible = not wallet.held.is_empty()
	%Held.text = "%s in open bets" % ChipFormat.amount(wallet.held_total())
	%Refill.disabled = not wallet.can_refill()
	%Refill.text = "Refill to %s" % ChipFormat.amount(Wallet.STARTING_CHIPS) if wallet.can_refill() \
			else "Refill below %s" % ChipFormat.amount(Wallet.REFILL_BELOW)
	%Refill.icon = null if wallet.can_refill() else Art.LOCK
	for row in %History.get_children():
		%History.remove_child(row)
		row.queue_free()
	var newest := wallet.history.slice(-HISTORY_ROWS)
	newest.reverse()
	for entry in newest:
		%History.add_child(_history_row(entry))


func _history_row(entry: Dictionary) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 24)
	var chip := TextureRect.new()
	chip.texture = KIND_CHIPS.get(entry["kind"], Art.CHIPS[3])
	chip.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	chip.custom_minimum_size = Vector2(84, 84)
	row.add_child(chip)
	var what := Label.new()
	what.text = KIND_LABELS.get(entry["kind"], "")
	what.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var amount := Label.new()
	amount.theme_type_variation = &"StrongLabel"
	if entry["amount"] != 0:
		amount.add_theme_color_override(&"font_color", GAIN if entry["amount"] > 0 else LOSS)
	amount.text = ChipFormat.signed(entry["amount"])
	row.add_child(what)
	row.add_child(amount)
	return row
