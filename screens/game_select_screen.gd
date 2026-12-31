extends AppScreen
## The games stand on the table. Tap or swipe to bring one to the front.

## The front game, then the next ones to its right. Earlier games mirror this on
## the left. x as a part of the width, how far the foot is above the front one's,
## and the scale. The last place is outside the screen.
const PLACES: Array[Vector3] = [
	Vector3(0.5, 0, 1), Vector3(0.752, 36, 0.62), Vector3(0.91, 72, 0.42), Vector3(1.2, 72, 0.42),
]
const FOOT := 726.0
const SWIPE := 110.0

var _front := 0

var _tiles: Array[GameTile] = []
var _press_x := 0.0
var _swiped := false
var _slide: Tween


func _ready() -> void:
	# Nav keeps params, so the same game is in front after coming back.
	_front = params.get("front", 0)
	for definition in Games.all():
		var tile := GameTile.new()
		tile.definition = definition
		tile.pressed.connect(_on_tile_pressed.bind(_tiles.size()))
		%Tiles.add_child(tile)
		_tiles.append(tile)
	%Header.info_pressed.connect(_open_rules)
	%Play.pressed.connect(_open_game)
	%Tiles.resized.connect(_show_front.bind(false))
	_show_front(false)


func _input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT):
		return
	if event.pressed:
		_press_x = event.position.x
		_swiped = false
	elif absf(event.position.x - _press_x) > SWIPE:
		_swiped = true
		_bring_to_front(_front + (1 if event.position.x < _press_x else -1))


func _game() -> GameDefinition:
	return _tiles[_front].definition


func _open_rules() -> void:
	Nav.go(&"game_detail", {"game_id": _game().id})


## A game that cannot be played yet has only its rules to show.
func _open_game() -> void:
	if _game().playable:
		Nav.go(&"play_menu", {"game_id": _game().id})
	else:
		_open_rules()


func _on_tile_pressed(index: int) -> void:
	if _swiped:
		return
	if index == _front:
		_open_game()
	else:
		_bring_to_front(index)


func _bring_to_front(index: int) -> void:
	# The row has two ends: it does not start again after the last game.
	_front = clampi(index, 0, _tiles.size() - 1)
	params["front"] = _front
	_show_front(true)


func _show_front(animated: bool) -> void:
	var width: float = %Tiles.size.x
	# An older slide would end where the games no longer belong.
	if _slide != null:
		_slide.kill()
	if animated:
		_slide = create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	var base := clampf(width / 2000.0, 0.76, 1.0)
	for i in _tiles.size():
		var tile := _tiles[i]
		var step := i - _front
		var place := PLACES[mini(absi(step), PLACES.size() - 1)]
		if step < 0:
			place.x = 1.0 - place.x
		var target := Vector3(place.x * width, FOOT - place.y, place.z * base)
		tile.set_front(step == 0)
		if animated:
			_slide.tween_property(tile, "pose", target, 0.35)
		else:
			tile.pose = target
	%Name.text = _game().title
	%PlayButtons.visible = _game().playable
	%ComingSoon.visible = not _game().playable
