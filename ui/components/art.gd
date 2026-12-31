@tool
class_name Art
extends RefCounted
## Pictures shared by several components.

const CHIPS: Array[Texture2D] = [
	preload("res://ui/art/chip_spade_black.png"), preload("res://ui/art/chip_diamond_blue.png"),
	preload("res://ui/art/chip_heart_red.png"), preload("res://ui/art/chip_club_gold.png"),
]
## The chip that carries each suit, in the order of Card.Suit.
const SUIT_CHIPS: Array[Texture2D] = [
	preload("res://ui/art/chip_spade_black.png"), preload("res://ui/art/chip_heart_red.png"),
	preload("res://ui/art/chip_club_gold.png"), preload("res://ui/art/chip_diamond_blue.png"),
]
const CARD_BACK := preload("res://ui/art/card_back.png")
const CROWN := preload("res://ui/art/icon_crown.png")
const LOCK := preload("res://ui/art/icon_lock.png")


## 0 to 3: bigger bets use richer chips and taller stacks.
static func chip_level(amount: int) -> int:
	if amount < 100:
		return 0
	if amount < 500:
		return 1
	return 2 if amount < 2_000 else 3


## Draws a picture as large as fits inside rect, centred.
static func draw_fitted(canvas: CanvasItem, picture: Texture2D, rect: Rect2, color := Color.WHITE) -> void:
	var full := picture.get_size()
	var fitted := full * minf(rect.size.x / full.x, rect.size.y / full.y)
	canvas.draw_texture_rect(picture, Rect2(rect.get_center() - fitted / 2.0, fitted), false, color)
