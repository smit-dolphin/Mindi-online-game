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

## A card of the hukum suit is golden, with a light that runs over it when the
## suit becomes the hukum.
var is_hukum := false:
	set(value):
		if is_hukum == value:
			return
		is_hukum = value
		queue_redraw()
		if value and is_inside_tree():
			create_tween().tween_property(self, "shine", 0.56, 0.9).from(-0.3).set_trans(Tween.TRANS_SINE)
## Where the light is, as a part of the width.
var shine := 0.56:
	set(value):
		shine = value
		queue_redraw()

const HUKUM_PAPER := Color("ffd166")
const HUKUM_EDGE := Color("b9780f")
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
	draw_texture_rect(BLANK, Rect2(Vector2.ZERO, size).grow(edge), false, HUKUM_PAPER if is_hukum else Color.WHITE)
	if is_hukum:
		_draw_shine()

	var suit := Card.suit(card_id)
	var color := SuitPainter.color_of(suit)
	var font := get_theme_font(&"font", &"GoldText")
	var label := Card.rank_label(card_id)
	var font_size := maxi(1, int(w * (0.46 if label.length() == 1 else 0.4)))
	draw_string(font, Vector2(w * 0.03, w * 0.41), label, HORIZONTAL_ALIGNMENT_CENTER, w * 0.5, font_size, color)
	SuitPainter.draw(self, suit, Vector2(w * 0.28, w * 0.61), w * 0.145, color)
	SuitPainter.draw(self, suit, Vector2(w * 0.65, size.y - w * 0.36), w * 0.28, color)


func _draw_shine() -> void:
	var w := size.x
	for band: Vector2 in [Vector2(0.0, 0.26), Vector2(0.34, 0.07)]:
		var points := PackedVector2Array()
		# Slanted, and cut off at the sides of the card.
		for corner: Vector2 in [Vector2(band.x + 0.2, 0), Vector2(band.x + band.y + 0.2, 0),
				Vector2(band.x + band.y - 0.2, 1), Vector2(band.x - 0.2, 1)]:
			points.append(Vector2(clampf(shine + corner.x, 0.03, 0.97) * w, lerpf(w * 0.03, size.y - w * 0.03, corner.y)))
		if points[1].x - points[0].x > 1.0 and points[2].x - points[3].x > 1.0:
			draw_colored_polygon(points, Color(1, 1, 1, 0.42))
	var frame := StyleBoxFlat.new()
	frame.draw_center = false
	frame.border_color = HUKUM_EDGE
	frame.set_border_width_all(maxi(2, int(w * 0.025)))
	frame.set_corner_radius_all(int(w * 0.09))
	draw_style_box(frame, Rect2(Vector2.ZERO, size).grow(-w * 0.03))
