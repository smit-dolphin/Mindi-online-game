class_name HandView
extends Control
## The player's own cards, held as a fan that runs off the bottom of the screen.
## Tap a card to raise it, tap it again to play it.
## A big hand can use two rows: spades and hearts behind, clubs and diamonds in
## front. The suits keep their rows, so cards do not jump about as others leave.

signal selection_changed(card: int)
signal card_chosen(card: int)

## The most cards shown in one row when two rows are allowed.
const ONE_ROW_CARDS := 13
const DIMMED := Color(0.58, 0.58, 0.58)
## How far cards that can be played stand above the others.
const LEGAL_LIFT := 26.0

## The raised card, or -1.
var selected := -1
var allow_two_rows := false
## Smaller cards, for screens where buttons and names sit above the hand.
var compact := false:
	set(value):
		if compact != value:
			compact = value
			_layout(false)

var _legal: Array = []
## The same cards, back row first.
var _rows: Array[Array] = []
var _faces: Dictionary[int, CardFace] = {}


func _ready() -> void:
	Settings.changed.connect(_layout.bind(false))


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_layout(false)


## When it is not the player's turn, no card is dimmed but none can be tapped.
## Cards of the hukum suit stand out, once it is known.
func show_cards(cards: Array, legal: Array, is_my_turn: bool, hukum: int = -1) -> void:
	_rows = _split(cards)
	_legal = legal if is_my_turn else []
	for id: int in _faces.keys():
		if not id in cards:
			_faces[id].queue_free()
			_faces.erase(id)
	for id: int in cards:
		if not _faces.has(id):
			var face := CardFace.new()
			face.card_id = id
			face.position = Vector2(size.x / 2.0, size.y)
			_faces[id] = face
			add_child(face)
		_faces[id].is_hukum = Card.suit(id) == hukum
		_faces[id].modulate = DIMMED if is_my_turn and not id in legal else Color.WHITE
	var order := 0
	for row in _rows:
		for id: int in row:
			move_child(_faces[id], order)
			order += 1
	if not selected in _legal:
		_select(-1)
	_layout(true)


func choose_selected() -> void:
	if selected >= 0:
		var card := selected
		_select(-1)
		card_chosen.emit(card)


func _gui_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT):
		return
	accept_event()
	var card := _card_at(event.position)
	if card >= 0 and card in _legal:
		if card == selected:
			choose_selected()
		else:
			_select(card)
			_layout(true)


func _select(card: int) -> void:
	if selected != card:
		selected = card
		selection_changed.emit(card)


func _split(cards: Array) -> Array[Array]:
	if allow_two_rows and cards.size() > ONE_ROW_CARDS:
		var is_back := func(card: int) -> bool: return Card.suit(card) in [Card.Suit.SPADE, Card.Suit.HEART]
		var back := cards.filter(is_back)
		var front := cards.filter(func(card: int) -> bool: return not is_back.call(card))
		if not back.is_empty() and not front.is_empty():
			return [back, front]
	return [cards]


## By layout: card height, how much of it is below the screen, the distance
## between two rows, how far a tapped card rises, and the most degrees per card.
func _measures() -> Dictionary:
	var two := _rows.size() > 1
	var m: Dictionary
	if compact:
		m = {"height": 210.0, "sunk": 60.0, "row": 108.0, "raise": 44.0, "angle": 1.0} if two \
				else {"height": 256.0, "sunk": 26.0, "row": 0.0, "raise": 60.0, "angle": 2.0}
	else:
		m = {"height": 244.0, "sunk": 22.0, "row": 160.0, "raise": 60.0, "angle": 1.5} if two \
				else {"height": 290.0, "sunk": 34.0, "row": 0.0, "raise": 90.0, "angle": 2.5}
	if Settings.is_on("big_cards"):
		var factor := 1.07 if two else 1.14
		m["height"] *= factor
		m["row"] *= factor
	return m


## Where a card lies when nothing lifts it, before it is turned.
func _rect_of(row: int, index: int) -> Rect2:
	var m := _measures()
	var card := Vector2(m["height"] / CardFace.RATIO, m["height"])
	var count := _rows[row].size()
	var step := 0.0 if count < 2 else minf(card.x * 0.76, (size.x - card.x) / (count - 1))
	var t := index - (count - 1) / 2.0
	var drop := t * t * step * deg_to_rad(_degrees_per_card(row)) / 2.0
	var rows_in_front := _rows.size() - 1 - row
	return Rect2(Vector2(size.x / 2.0 + t * step - card.x / 2.0,
			size.y + m["sunk"] - card.y - rows_in_front * m["row"] + drop), card)


func _degrees_per_card(row: int) -> float:
	return minf(_measures()["angle"], 24.0 / maxi(_rows[row].size(), 1))


func _angle_of(row: int, index: int) -> float:
	return deg_to_rad((index - (_rows[row].size() - 1) / 2.0) * _degrees_per_card(row))


## Cards rise along their own tilt, so a second tap on the same spot hits the
## same card.
func _lift_of(row: int, index: int) -> Vector2:
	var card: int = _rows[row][index]
	var lift := LEGAL_LIFT if card in _legal else 0.0
	if card == selected:
		lift = _measures()["raise"]
	return Vector2(0, -lift).rotated(_angle_of(row, index))


## From a point on the card, counted from its corner, to a point on this control.
func _card_transform(row: int, index: int) -> Transform2D:
	var rect := _rect_of(row, index)
	var middle := rect.get_center() + _lift_of(row, index)
	return Transform2D(_angle_of(row, index), middle).translated_local(-rect.size / 2.0)


## The topmost card at this point, or -1.
func _card_at(point: Vector2) -> int:
	for row in range(_rows.size() - 1, -1, -1):
		for index in range(_rows[row].size() - 1, -1, -1):
			var area := Rect2(Vector2.ZERO, _rect_of(row, index).size)
			# A tap just above the hand still counts, and so does one below a
			# card that was raised.
			if row == 0:
				area = area.grow_side(SIDE_TOP, 40.0)
			area = area.grow_side(SIDE_BOTTOM, 120.0)
			if area.has_point(_card_transform(row, index).affine_inverse() * point):
				return _rows[row][index]
	return -1


func _layout(animated: bool) -> void:
	for row in _rows.size():
		for index in _rows[row].size():
			var card: int = _rows[row][index]
			var face := _faces[card]
			var rect := _rect_of(row, index)
			face.size = rect.size
			face.pivot_offset = rect.size / 2.0
			face.glow = CardFace.PICKED if card == selected else Color.TRANSPARENT
			var target := rect.position + _lift_of(row, index)
			if animated:
				var tween := face.create_tween().set_parallel().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
				tween.tween_property(face, "position", target, 0.16)
				tween.tween_property(face, "rotation", _angle_of(row, index), 0.16)
			else:
				face.position = target
				face.rotation = _angle_of(row, index)
