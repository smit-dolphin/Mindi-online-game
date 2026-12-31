@tool
class_name SuitPainter
extends RefCounted
## Draws suits as shapes, not font glyphs, so they look the same on every phone.

const RED := Color("c2241d")
const BLACK := Color("1d2226")
const GREEN := Color("1c7a3c")
const BLUE := Color("1f5fc4")
const SHAPES: Array[Texture2D] = [
	preload("res://ui/art/suit_s.png"), preload("res://ui/art/suit_h.png"),
	preload("res://ui/art/suit_c.png"), preload("res://ui/art/suit_d.png"),
]


static func color_of(suit: int) -> Color:
	var four := not Engine.is_editor_hint() and Settings.is_on("four_colours")
	match suit:
		Card.Suit.HEART: return RED
		Card.Suit.DIAMOND: return BLUE if four else RED
		Card.Suit.CLUB: return GREEN if four else BLACK
	return BLACK


## Centred on c, 2r wide and tall.
static func draw(canvas: CanvasItem, suit: int, c: Vector2, r: float, color: Color) -> void:
	canvas.draw_texture_rect(SHAPES[suit], Rect2(c - Vector2(r, r), Vector2(r, r) * 2.0), false, color)
