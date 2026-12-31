@tool
class_name CardFan
extends Control
## Decorative fan of cards that fits itself to the control's size.

@export var card_ids: PackedInt32Array:
	set(value):
		card_ids = value
		_rebuild()
@export_range(0.0, 30.0) var degrees_per_card: float = 12.0:
	set(value):
		degrees_per_card = value
		_layout()

var _faces: Array[CardFace] = []


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_layout()


func _rebuild() -> void:
	for face in _faces:
		face.queue_free()
	_faces.clear()
	for id in card_ids:
		var face := CardFace.new()
		face.card_id = id
		add_child(face, false, Node.INTERNAL_MODE_FRONT)
		_faces.append(face)
	_layout()


func _layout() -> void:
	var card_height := minf(size.y * 0.82, size.x * 0.72)
	var card_size := Vector2(card_height / CardFace.RATIO, card_height)
	for i in _faces.size():
		var step := i - (_faces.size() - 1) / 2.0
		var face := _faces[i]
		face.size = card_size
		face.pivot_offset = Vector2(card_size.x / 2.0, card_size.y * 2.2)
		face.position = Vector2((size.x - card_size.x) / 2.0, size.y * 0.07)
		face.rotation_degrees = step * degrees_per_card
