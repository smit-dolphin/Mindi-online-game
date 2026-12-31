@tool
class_name CardFace
extends Control
## Draws one card at any size. A card_id of -1 shows its back.

const RATIO := 1.42
const BLANK := preload("res://ui/art/card_blank.png")
## The picture has room around the card for its shadow, as a part of the width.
const BLANK_EDGE := 32.0 / 208.0

@export var card_id: int = 0:
	set(value):
		card_id = value
		queue_redraw()
## Transparent means no glow.
@export var glow := Color.TRANSPARENT:
	set(value):
		if glow != value:
			glow = value
			queue_redraw()

const PICKED := Color("7fe3d8")
const WINNING := Color("f0c45c")


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _enter_tree() -> void:
	if not Engine.is_editor_hint() and not Settings.changed.is_connected(queue_redraw):
		Settings.changed.connect(queue_redraw)


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		queue_redraw()


func _draw() -> void:
	var w := size.x
	if glow.a > 0.0:
		var halo := StyleBoxFlat.new()
		halo.bg_color = glow
		halo.set_corner_radius_all(int(w * 0.13))
		halo.set_expand_margin_all(w * 0.035)
		halo.shadow_color = Color(glow, 0.55)
		halo.shadow_size = int(w * 0.17)
		draw_style_box(halo, Rect2(Vector2.ZERO, size))
	if card_id < 0:
		draw_texture_rect(Art.CARD_BACK, Rect2(Vector2.ZERO, size), false)
		return
	var edge := w * BLANK_EDGE
	draw_texture_rect(BLANK, Rect2(Vector2.ZERO, size).grow(edge), false)

	var suit := Card.suit(card_id)
	var color := SuitPainter.color_of(suit)
	var font := get_theme_font(&"font", &"GoldText")
	var label := Card.rank_label(card_id)
	var font_size := maxi(1, int(w * (0.46 if label.length() == 1 else 0.4)))
	draw_string(font, Vector2(w * 0.03, w * 0.41), label, HORIZONTAL_ALIGNMENT_CENTER, w * 0.5, font_size, color)
	SuitPainter.draw(self, suit, Vector2(w * 0.28, w * 0.61), w * 0.145, color)
	SuitPainter.draw(self, suit, Vector2(w * 0.65, size.y - w * 0.36), w * 0.28, color)
