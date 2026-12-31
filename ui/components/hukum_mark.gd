class_name HukumMark
extends Control
## The hukum lying on the table under a crown: the chip of its suit when open,
## a face-down card while hidden, an empty spot when there is none yet.

const EMPTY := preload("res://ui/art/card_spot.png")
const CARD := Vector2(132, 200)

var _suit := -1
var _is_hidden := false


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(180, 280)


## With is_hidden, a suit is only given to the player who hid it.
func show_hukum(suit: int, is_hidden: bool) -> void:
	if suit != _suit or is_hidden != _is_hidden:
		_suit = suit
		_is_hidden = is_hidden
		queue_redraw()


func _draw() -> void:
	var middle := size.x / 2.0
	var top := 62.0
	if _is_hidden:
		draw_set_transform(Vector2(middle, top + CARD.y / 2.0), deg_to_rad(6.0))
		draw_texture_rect(Art.CARD_BACK, Rect2(-CARD / 2.0, CARD), false)
		if _suit >= 0:
			Art.draw_fitted(self, Art.SUIT_CHIPS[_suit], Rect2(-46, -30, 92, 92))
		draw_set_transform(Vector2.ZERO)
	elif _suit >= 0:
		for i in 3:
			Art.draw_fitted(self, Art.SUIT_CHIPS[_suit], Rect2(middle - 86, top + 28 - i * 16, 172, 172))
	else:
		draw_texture_rect(EMPTY, Rect2(middle - CARD.x / 2.0, top, CARD.x, CARD.y * 0.8), false, Color(1, 1, 1, 0.7))
	var crown_color := Color.WHITE if _suit >= 0 or _is_hidden else Color(1, 1, 1, 0.45)
	Art.draw_fitted(self, Art.CROWN, Rect2(middle - 58, 0, 116, 96), crown_color)
