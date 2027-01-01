extends GameTable
## Draws a Mindi view: seats, the trick, the hukum, won tricks and the hand.
## Decides nothing: legal moves come from the host.

const BADGE := preload("res://ui/components/player_badge.tscn")
const TRICK_CARD := Vector2(184, 261)
## The trick is drawn flatter than it is, as if lying on the table.
const TILT := 0.8
## By position: me, left, opposite, right.
const TRICK_OFFSETS: Array[Vector2] = [Vector2(0, 150), Vector2(-200, 4), Vector2(0, -112), Vector2(204, 4)]
const TRICK_ANGLES: Array[float] = [-3.0, -7.0, 2.0, 8.0]
const SUIT_NAMES: Array[String] = ["Spades", "Hearts", "Clubs", "Diamonds"]
const BADGE_SIZE := 180.0
## The middle of the green felt, from the top of the screen.
const FELT_MIDDLE := 526.0
## The middle of the pile of chips, from its own top.
const POT_MIDDLE := 160.0
## My team and the other one, as in the lobby.
const TEAM_COLORS: Array[Color] = [Color("8fede0"), Color("f6c9a4")]
## On narrower screens names and buttons go above the hand instead of beside it.
const WIDE_FROM := 1700.0

var _view := {}
var _two_decks := false
var _trick_scale := 1.0
var _badges: Array[PlayerBadge] = []
var _piles: Array[WonPile] = []
## Seat -> card lying on the table.
var _trick_cards: Dictionary[int, CardFace] = {}
var _turn_ends_at := 0
var _last_event := -1


func _ready() -> void:
	_two_decks = lobby.config.options.get(&"decks", "1") == "2"
	%Hand.allow_two_rows = _two_decks
	for seat in lobby.seats.size():
		var badge: PlayerBadge = BADGE.instantiate()
		%Seats.add_child(badge)
		_badges.append(badge)
		var pile := WonPile.new()
		%Won.add_child(pile)
		_piles.append(pile)
	%Hand.card_chosen.connect(_on_card_chosen)
	%Hand.selection_changed.connect(func(card: int) -> void: %Play.disabled = card < 0)
	%Play.pressed.connect(func() -> void: %Hand.choose_selected())
	%Open.pressed.connect(func() -> void: action_chosen.emit({"kind": "open"}))
	resized.connect(_layout)


func _process(_delta: float) -> void:
	if _view.is_empty():
		return
	# More than a whole turn is left during the countdown: the clock stays full.
	var left := clampi(_turn_ends_at - Time.get_ticks_msec(), 0, _view["turn_msec"])
	for seat in _badges.size():
		var ticking: bool = seat == _view["turn"] and not seat in _view["bots"]
		_badges[seat].set_time_left(float(left) / _view["turn_msec"] if ticking else 0.0)
	_badges[_view["me"]].set_seconds(ceili(left / 1000.0) if _view["turn"] == _view["me"] else -1)


func show_view(view: Dictionary) -> void:
	var is_first := _view.is_empty()
	var was_my_turn: bool = not is_first and _view["turn"] == _view["me"]
	_view = view
	# The turn clock starts when the countdown ends.
	_turn_ends_at = Time.get_ticks_msec() + int(view.get("countdown_msec", 0)) + int(view["msec_left"])
	if is_first:
		# Do not announce something that happened before this player arrived.
		_last_event = view["event"]["id"]
		_layout()
	_show_seats()
	_show_trick(not is_first)
	_show_hukum()
	_show_won()
	_show_prompt()
	%Hand.show_cards(view["hand"], view["legal"], view["turn"] == view["me"], view["hukum"])
	if view["event"]["id"] != _last_event:
		_last_event = view["event"]["id"]
		_show_event(view["event"])
	if view["turn"] == view["me"] and not was_my_turn:
		Sfx.play(&"turn")
		Settings.vibrate()


func pot_position() -> Vector2:
	if not _is_wide():
		return Vector2(368, FELT_MIDDLE - POT_MIDDLE * pot_scale())
	# Clear of the card played by the player on the left.
	var x := minf(size.x * 0.292, size.x / 2.0 - 292.0 * _trick_scale - 135.0)
	# My won tricks reach higher with two decks.
	return Vector2(x, FELT_MIDDLE - POT_MIDDLE - (26.0 if _two_decks else 0.0))


func pot_scale() -> float:
	return 1.0 if _is_wide() else 0.72


## The winners and what they took jump for joy.
func celebrate(view: Dictionary) -> void:
	for seat in _badges.size():
		if seat % 2 != view["result"]["winner"]:
			continue
		for node: Control in [_badges[seat], _piles[seat]]:
			node.pivot_offset = node.size / 2.0
			if node is WonPile:
				node.pivot_offset.x = node.size.x if node.from_right else 0.0
			# The last trick lands first.
			var tween := node.create_tween().set_trans(Tween.TRANS_SINE)
			tween.tween_interval(0.35)
			for i in 2:
				tween.tween_property(node, "scale", Vector2(1.16, 1.16), 0.18)
				tween.tween_property(node, "scale", Vector2.ONE, 0.22)


func describe_result(view: Dictionary) -> Dictionary:
	var result: Dictionary = view["result"]
	var mine: int = view["me"] % 2
	var outcome := 0
	var title := "Draw"
	if result["winner"] >= 0:
		outcome = 1 if result["winner"] == mine else -1
		title = "You win" if outcome > 0 else "You lose"
	var lines := PackedStringArray()
	if result["whitewash"]:
		lines.append("Whitewash: every trick, 3 points")
	elif result["kot"]:
		lines.append("Kot: every ten, 2 points")
	lines.append("Match %d – %d" % [view["scores"][mine], view["scores"][1 - mine]])
	return {
		"title": title, "outcome": outcome, "details": "\n".join(lines), "cards": view["tens"][mine],
		"score": "%d – %d" % [result["tens"][mine], result["tens"][1 - mine]],
		"tricks": "%d – %d" % [result["tricks"][mine], result["tricks"][1 - mine]],
	}


## 0 is me, then clockwise: left, opposite, right.
func _position_of(seat: int) -> int:
	return posmod(seat - _view["me"], _badges.size())


func _name_of(seat: int) -> String:
	return "You" if seat == _view["me"] else lobby.seats[seat].get("name", "Player")


func _is_wide() -> bool:
	return size.x >= WIDE_FROM


## Safe distance from the left and right edge of the screen.
func _edges() -> Vector2:
	return Vector2(safe.position.x, size.x - safe.end.x) if safe.has_area() else Vector2(64, 64)


func _layout() -> void:
	if _view.is_empty():
		return
	var wide := _is_wide()
	var edges := _edges()
	_trick_scale = clampf(size.x / 1900.0, 0.84, 1.0) * (0.87 if _two_decks else 1.0)
	%Trick.position = _trick_center()
	%Trick.scale = Vector2(_trick_scale, _trick_scale * TILT)
	%Hukum.position = Vector2(size.x - edges.y - HukumMark.SIZE.x, 14)
	_layout_badges(wide, edges)
	_layout_piles(wide, edges)

	var play_size := Vector2(272, 140)
	var play_left := size.x - maxf(52.0, edges.y - 12.0) - play_size.x
	%Play.size = play_size
	%Play.position = Vector2(play_left, 876 if wide else 672)
	%Open.size = play_size
	%Open.position = Vector2(play_left, 688) if wide else Vector2(play_left - play_size.x - 40.0, 672)

	%Hand.compact = not wide
	var room := size.x / 2.0 - (maxf(size.x - play_left, edges.x + 278.0) + 26.0 if wide else maxf(edges.x, edges.y) - 40.0)
	%Hand.position = Vector2(size.x / 2.0 - room, 600)
	%Hand.size = Vector2(room * 2.0, size.y - 600.0)
	_place_prompt()
	for seat: int in _trick_cards:
		_trick_cards[seat].position = _trick_spot(seat)
	%Spot.position = TRICK_OFFSETS[0] - TRICK_CARD / 2.0


func _layout_badges(wide: bool, edges: Vector2) -> void:
	var side_y := 344.0 if _two_decks and wide else 372.0
	var backs := Vector2(140, -104) if wide else Vector2(100, -124)
	for seat in _badges.size():
		var badge := _badges[seat]
		badge.diameter = BADGE_SIZE
		match _position_of(seat):
			0:
				if wide:
					badge.diameter = 204.0
				badge.position = Vector2(edges.x + (42.0 if wide else 6.0), 752 if wide else 622)
			1:
				badge.position = Vector2(edges.x + 6.0, side_y)
				badge.backs_offset = backs
			2:
				badge.diameter = 168.0
				badge.position = Vector2(size.x / 2.0 - 84.0, 14)
				badge.backs_offset = Vector2(186, 34)
			3:
				badge.position = Vector2(size.x - edges.y - 6.0 - BADGE_SIZE, side_y)
				badge.backs_offset = Vector2(-backs.x, backs.y)


## In front of each player, clear of the pot, the trick and the hand.
func _layout_piles(wide: bool, edges: Vector2) -> void:
	var beside := BADGE_SIZE + 50.0
	# Between the cards the players at the sides hold and the trick.
	var side_edge := 360.0 if wide else 310.0
	var side_y := 214.0
	if wide:
		side_y = 222.0 if _two_decks else 236.0
	for seat in _piles.size():
		var pile := _piles[seat]
		var place := _position_of(seat)
		pile.color = TEAM_COLORS[place % 2]
		pile.from_right = place >= 2
		pile.max_width = 300.0 if not wide else 360.0
		match place:
			0:
				if not wide:
					pile.max_width = 420.0
					pile.position = Vector2(edges.x + beside, 698)
				elif _two_decks:
					# The hand has two rows and needs the room beside me.
					pile.position = Vector2(edges.x + 42.0, 632)
				else:
					pile.position = Vector2(edges.x + 270.0, 676)
			1:
				pile.position = Vector2(edges.x + side_edge, side_y)
			2:
				pile.position = Vector2(size.x / 2.0 - 150.0 - pile.max_width, 78)
			3:
				pile.position = Vector2(size.x - edges.y - side_edge - pile.max_width, side_y)


func _trick_center() -> Vector2:
	return Vector2(size.x / 2.0, 430.0 if _two_decks else 480.0)


func _trick_spot(seat: int) -> Vector2:
	return TRICK_OFFSETS[_position_of(seat)] - TRICK_CARD / 2.0


func _show_seats() -> void:
	for seat in _badges.size():
		var player: Dictionary = lobby.seats[seat]
		_badges[seat].show_player(_name_of(seat), player.get("name", ""), player.get("avatar", 0),
				seat in _view["bots"], seat == _view["dealer"])
		if seat != _view["me"]:
			_badges[seat].show_backs(_view["counts"][seat])


func _show_trick(animated: bool) -> void:
	var on_table := {}
	for play: Dictionary in _view["trick"]:
		on_table[play["seat"]] = play["card"]
	for seat: int in _trick_cards.keys():
		if on_table.get(seat, -1) != _trick_cards[seat].card_id:
			_sweep(_trick_cards[seat])
			_trick_cards.erase(seat)
	for play: Dictionary in _view["trick"]:
		var seat: int = play["seat"]
		if _trick_cards.has(seat):
			continue
		var face := CardFace.new()
		face.card_id = play["card"]
		face.size = TRICK_CARD
		face.pivot_offset = TRICK_CARD / 2.0
		face.rotation_degrees = TRICK_ANGLES[_position_of(seat)]
		%Trick.add_child(face)
		_trick_cards[seat] = face
		face.position = _trick_spot(seat)
		if animated:
			var from := Vector2(size.x / 2.0, size.y) if _position_of(seat) == 0 else _badges[seat].card_anchor()
			face.position = _on_table(from) - TRICK_CARD / 2.0
			face.create_tween().tween_property(face, "position", _trick_spot(seat), 0.24) \
					.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			Sfx.play(&"card")
	%Spot.visible = _view["turn"] == _view["me"] and _view["phase"] == MindiRules.Phase.PLAY
	# Light up the card that is winning.
	var is_done: bool = _view["phase"] == MindiRules.Phase.TRICK_DONE
	var best: int = _view["last_winner"] if is_done else int(_view.get("best", -1))
	for seat: int in _trick_cards:
		_trick_cards[seat].is_hukum = Card.suit(_trick_cards[seat].card_id) == _view["hukum"]
		_trick_cards[seat].glow = CardFace.WINNING if seat == best else Color.TRANSPARENT
	if is_done:
		var winner: CardFace = _trick_cards[best]
		winner.move_to_front()
		winner.create_tween().tween_property(winner, "scale", Vector2(1.15, 1.15), 0.2).set_delay(0.25)


## A collected card flies to the tricks of the player who won it.
func _sweep(face: CardFace) -> void:
	var tween := face.create_tween().set_parallel()
	if _view["last_winner"] >= 0:
		var to := _on_table(_piles[_view["last_winner"]].card_anchor()) - TRICK_CARD / 2.0
		tween.tween_property(face, "position", to, 0.3).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_property(face, "scale", Vector2(0.4, 0.4), 0.3)
	tween.tween_property(face, "modulate:a", 0.0, 0.3)
	tween.chain().tween_callback(face.queue_free)


## A point of the screen, seen from the tilted trick.
func _on_table(point: Vector2) -> Vector2:
	return %Trick.get_global_transform().affine_inverse() * point


func _show_hukum() -> void:
	if _view["hukum"] >= 0:
		%Hukum.show_hukum(_view["hukum_card"], false)
	else:
		# Only the player who hid the card is told which one it is.
		%Hukum.show_hukum(_view["hidden_card"], _view["is_hidden"])


func _show_won() -> void:
	for seat in _piles.size():
		_piles[seat].show_won(_view["tricks"][seat], _view["seat_tens"][seat], _view["hukum"])


func _show_prompt() -> void:
	var is_mine: bool = _view["turn"] == _view["me"]
	%Open.visible = _view["can_open"]
	%Play.visible = is_mine and not _view["legal"].is_empty()
	%Play.text = "Hide" if _view["phase"] == MindiRules.Phase.HIDE else "Play"
	%Play.disabled = true
	%Prompt.text = _prompt_text(is_mine)
	%Prompt.visible = not %Prompt.text.is_empty()
	_place_prompt()


func _place_prompt() -> void:
	var left := 0.0
	var right := size.x
	if not _is_wide():
		var mine := _piles[_view["me"]]
		left = _edges().x + BADGE_SIZE + 10.0
		if mine.used_width() > 0.0:
			left = mine.position.x + mine.used_width() + 20.0
		right = %Open.position.x if _view["can_open"] else %Play.position.x
	%Prompt.show_text(%Prompt.text, Vector2((left + right) / 2.0, 636 if _two_decks and _is_wide() else 700), right - left)


## Only says what the lit cards and the timer cannot show.
func _prompt_text(is_mine: bool) -> String:
	if _view["phase"] == MindiRules.Phase.HIDE:
		return "Hide a card. Its suit is the hukum" if is_mine else "%s hides the hukum" % _name_of(_view["turn"])
	if not is_mine or _view["phase"] != MindiRules.Phase.PLAY:
		return ""
	if _view["must_trump"]:
		return "Play %s" % SUIT_NAMES[_view["hukum"]]
	if _view["can_open"] and not _is_wide():
		# No room beside both buttons, which say the same.
		return ""
	if _view["hand"].is_empty():
		return "Open your last card"
	if _view["trick"].is_empty():
		return ""
	var led := Card.suit(_view["trick"][0]["card"])
	if _view["hand"].any(func(card: int) -> bool: return Card.suit(card) == led):
		return ""
	if _view["can_open"]:
		return "Open, or play any card"
	if not _view["hide_mode"] and _view["hukum"] < 0:
		return "Your card sets the hukum"
	return ""


func _show_event(event: Dictionary) -> void:
	var who := _name_of(event["seat"])
	match event["kind"]:
		"hide":
			%Toast.text = "%s hid the hukum" % who
		"open":
			%Toast.text = "%s opened: %s" % [who, SUIT_NAMES[event["suit"]]]
		"cut":
			%Toast.text = "%s cut: %s" % [who, SUIT_NAMES[event["suit"]]]
	%ToastBox.reset_size()
	# Under the hukum, where no card of the trick lies.
	%ToastBox.position = %Hukum.position + Vector2(%Hukum.size.x - %ToastBox.size.x, %Hukum.size.y + 12.0)
	%ToastBox.modulate.a = 1.0
	%ToastBox.create_tween().tween_property(%ToastBox, "modulate:a", 0.0, 0.4).set_delay(2.4)


func _on_card_chosen(card: int) -> void:
	action_chosen.emit({"kind": "hide" if _view["phase"] == MindiRules.Phase.HIDE else "play", "card": card})
