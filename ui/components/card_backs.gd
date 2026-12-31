class_name CardBacks
extends Control
## The cards another player holds, as a small fan. Centred on its position.

const CARD := Vector2(80, 121)

var count := 0:
	set(value):
		if count != value:
			count = value
			queue_redraw()


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	var shown := mini(count, 6)
	for i in shown:
		var t := i - (shown - 1) / 2.0
		draw_set_transform(Vector2(t * 26.0, absf(t) * 4.0), deg_to_rad(t * 7.0))
		draw_texture_rect(Art.CARD_BACK, Rect2(-CARD / 2.0, CARD), false)
	draw_set_transform(Vector2.ZERO)
