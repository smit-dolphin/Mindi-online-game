@tool
class_name FitBox
extends Container
## Centres its content and makes it smaller when there is not enough room.


func _notification(what: int) -> void:
	if what == NOTIFICATION_SORT_CHILDREN:
		for child in get_children():
			if child is Control and child.visible:
				_fit(child)


func _fit(child: Control) -> void:
	var wanted := child.get_combined_minimum_size()
	child.size = wanted
	if wanted.x <= 0.0 or wanted.y <= 0.0:
		return
	var factor := minf(1.0, minf(size.x / wanted.x, size.y / wanted.y))
	child.scale = Vector2(factor, factor)
	child.position = (size - wanted * factor) / 2.0
