@tool
class_name ChipStack
extends Control
## A stack of one kind of chip.

@export var chip: Texture2D = Art.CHIPS[2]:
	set(value):
		chip = value
		queue_redraw()
@export var count: int = 4:
	set(value):
		count = value
		queue_redraw()


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		queue_redraw()


## The richest chip and a height that suit this many chips.
func show_amount(amount: int) -> void:
	var level := Art.chip_level(amount)
	chip = Art.CHIPS[level]
	count = level + 2


func _draw() -> void:
	var side := size.x
	draw_texture_rect(preload("res://ui/art/shadow.png"), Rect2(-side * 0.1, size.y - side * 0.24, side * 1.2, side * 0.4), false)
	for i in count:
		var shift: float = [-2.0, 2.0, 0.0, 1.0][i % 4]
		Art.draw_fitted(self, chip, Rect2(shift, size.y - side - i * side * 0.13, side, side))
