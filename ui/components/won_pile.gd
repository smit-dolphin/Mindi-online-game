class_name WonPile
extends Control
## The tricks one player has won, lying in a line on their side of the table:
## one face-down card per trick with the number on it, then every ten they took,
## face up. Shows nothing until the first trick is won.

const CARD := Vector2(72, 100)
const BACK_STEP := 12.0
const TEN_STEP := 46.0
const GAP := 10.0
## More tricks than this only change the number.
const MOST_BACKS := 5
const DARK := Color("0b1d1f")

## The line grows to the left instead, for players on the right.
var from_right := false
## Tens move closer together rather than pass this.
var max_width := 360.0:
	set(value):
		max_width = value
		size = Vector2(value, CARD.y)
		queue_redraw()
## Tells the two teams apart.
var color := Color.WHITE

var _tricks := 0
var _tens: Array = []
var _hukum := -1


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size = Vector2(max_width, CARD.y)


func _ready() -> void:
	Settings.changed.connect(queue_redraw)


func show_won(tricks: int, tens: Array, hukum: int) -> void:
	if tricks != _tricks or tens != _tens or hukum != _hukum:
		_hukum = hukum
		_tricks = tricks
		_tens = tens.duplicate()
		queue_redraw()


## The part of the line that is in use.
func used_width() -> float:
	if _tricks == 0:
		return 0.0
	return _backs_width() + (0.0 if _tens.is_empty() else GAP + CARD.x + (_tens.size() - 1) * _ten_step())


## Where won cards fly to, in global coordinates.
func card_anchor() -> Vector2:
	return get_global_transform() * Vector2(size.x - CARD.x / 2.0 if from_right else CARD.x / 2.0, CARD.y / 2.0)


func _backs_width() -> float:
	return CARD.x + (mini(_tricks, MOST_BACKS) - 1) * BACK_STEP


func _ten_step() -> float:
	if _tens.size() < 2:
		return 0.0
	return minf(TEN_STEP, (max_width - _backs_width() - GAP - CARD.x) / (_tens.size() - 1))


func _draw() -> void:
	if _tricks == 0:
		return
	var backs_x := size.x - _backs_width() if from_right else 0.0
	for i in mini(_tricks, MOST_BACKS):
		draw_texture_rect(Art.CARD_BACK, Rect2(Vector2(backs_x + i * BACK_STEP, 0), CARD), false)
	var top_card := Vector2(backs_x + _backs_width() - CARD.x / 2.0, CARD.y / 2.0)
	draw_circle(top_card, 29.0, DARK, true, -1.0, true)
	draw_circle(top_card, 29.0, color, false, 4.0, true)
	_draw_text(str(_tricks), top_card, 40, color)
	var tens_x := size.x - used_width() if from_right else _backs_width() + GAP
	for i in _tens.size():
		_draw_ten(Vector2(tens_x + i * _ten_step(), 0), Card.suit(_tens[i]))


## Rank and suit stand at the left edge, which the next ten leaves free.
func _draw_ten(at: Vector2, suit: int) -> void:
	var paper := StyleBoxFlat.new()
	paper.bg_color = CardFace.HUKUM_PAPER if suit == _hukum else Color("fbf6e6")
	paper.set_corner_radius_all(10)
	paper.set_border_width_all(2)
	paper.border_width_bottom = 5
	paper.border_color = Color("a99c7e")
	draw_style_box(paper, Rect2(at, CARD))
	var ink := SuitPainter.color_of(suit)
	_draw_text("10", at + Vector2(25, 28), 38, ink)
	SuitPainter.draw(self, suit, at + Vector2(25, 68), 19.0, ink)


func _draw_text(text: String, middle: Vector2, font_size: int, ink: Color) -> void:
	var font := get_theme_font(&"font", &"GoldText")
	var baseline := middle.y + (font.get_ascent(font_size) - font.get_descent(font_size)) / 2.0
	draw_string(font, Vector2(middle.x - 40.0, baseline), text, HORIZONTAL_ALIGNMENT_CENTER, 80, font_size, ink)
