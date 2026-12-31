class_name HukumMark
extends Control
## The hukum lying on the table under a crown, always named "HUKUM": its suit
## large on a card when open, a face-down card while hidden, an empty spot when
## there is none yet. No chips, which would read as a bet.

const EMPTY := preload("res://ui/art/card_spot.png")
const CARD := Vector2(132, 188)
const CREAM := Color("f6ead2")
const GOLD := Color("f0c45c")
const DARK := Color("12292b")
const TITLE := "HUKUM"
const TITLE_SIZE := 40

var _suit := -1
var _is_hidden := false


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(180, 280)


func _ready() -> void:
	# The four colour setting changes the suit on the card.
	Settings.changed.connect(queue_redraw)


## With is_hidden, a suit is only given to the player who hid it.
func show_hukum(suit: int, is_hidden: bool) -> void:
	if suit != _suit or is_hidden != _is_hidden:
		_suit = suit
		_is_hidden = is_hidden
		queue_redraw()


func _draw() -> void:
	var middle := size.x / 2.0
	var card := Rect2(Vector2(middle - CARD.x / 2.0, 62.0), CARD)
	var is_set := _suit >= 0 or _is_hidden
	if _is_hidden:
		draw_texture_rect(Art.CARD_BACK, card, false)
		# Only the player who hid it sees which suit it is.
		if _suit >= 0:
			draw_circle(card.get_center(), 50.0, CREAM, true, -1.0, true)
			draw_circle(card.get_center(), 50.0, GOLD, false, 6.0, true)
			SuitPainter.draw(self, _suit, card.get_center(), 32.0, SuitPainter.color_of(_suit))
	elif _suit >= 0:
		_draw_box(card, CREAM, 18)
		SuitPainter.draw(self, _suit, card.get_center() - Vector2(0, 6), 52.0, SuitPainter.color_of(_suit))
	else:
		draw_texture_rect(EMPTY, card, false, Color(1, 1, 1, 0.7))
	Art.draw_fitted(self, Art.CROWN, Rect2(middle - 58, 0, 116, 96), Color.WHITE if is_set else Color(1, 1, 1, 0.45))
	var plate := Rect2(middle - 82, 228, 164, 52)
	_draw_box(plate, DARK, 26)
	var font := get_theme_font(&"font", &"StrongLabel")
	var baseline := plate.get_center().y + (font.get_ascent(TITLE_SIZE) - font.get_descent(TITLE_SIZE)) / 2.0
	draw_string(font, Vector2(plate.position.x, baseline), TITLE, HORIZONTAL_ALIGNMENT_CENTER,
			plate.size.x, TITLE_SIZE, GOLD)


func _draw_box(rect: Rect2, color: Color, corner: int) -> void:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.border_color = GOLD
	box.set_border_width_all(5)
	box.set_corner_radius_all(corner)
	draw_style_box(box, rect)
