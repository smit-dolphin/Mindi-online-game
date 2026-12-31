class_name Cover
extends Control
## Fills the whole screen, also where the parent keeps clear of the edges.

@export var color := Color.TRANSPARENT


func _ready() -> void:
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	get_viewport().size_changed.connect(_fit.call_deferred)
	visibility_changed.connect(_fit)
	(get_parent() as Control).resized.connect(_fit)
	_fit()


func _fit() -> void:
	if is_inside_tree():
		size = get_viewport_rect().size
		global_position = Vector2.ZERO
		queue_redraw()


func _draw() -> void:
	if color.a > 0.0:
		draw_rect(Rect2(Vector2.ZERO, size), color)
