@tool
class_name PopupTray
extends PanelContainer
## A framed tray with a picture standing on its upper edge.

@export var picture: Texture2D:
	set(value):
		picture = value
		queue_redraw()
@export var picture_height: float = 200.0


func _draw() -> void:
	if picture != null:
		Art.draw_fitted(self, picture, Rect2(0, -picture_height * 0.52, size.x, picture_height))
