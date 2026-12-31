class_name GameTile
extends Button
## One game on the first screen: its logo standing on the table.

const FULL_HEIGHT := 660.0
const SHADOW := preload("res://ui/art/shadow.png")

var definition: GameDefinition
## x and y of the foot of the logo, and its scale.
var pose: Vector3:
	set(value):
		pose = value
		var height := FULL_HEIGHT * value.z
		size = Vector2(height * definition.logo.get_size().aspect(), height)
		position = Vector2(value.x - size.x / 2.0, value.y - height)
		_name.position = Vector2((size.x - _name.size.x) / 2.0, size.y + 6.0)
		queue_redraw()

var _name := Label.new()


func _init() -> void:
	theme_type_variation = &"IconButton"
	focus_mode = Control.FOCUS_NONE


func _ready() -> void:
	_name.theme_type_variation = &"StrongLabel"
	_name.text = definition.title
	_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_name.size = Vector2(320, 70)
	add_child(_name)
	tooltip_text = definition.title


func set_front(is_front: bool) -> void:
	_name.visible = not is_front
	self_modulate = Color.WHITE if is_front else Color(0.74, 0.74, 0.74)
	z_index = 1 if is_front else 0


func _draw() -> void:
	draw_texture_rect(SHADOW, Rect2(-size.x * 0.1, size.y * 0.89, size.x * 1.2, size.y * 0.2), false, Color(1, 1, 1, 0.9))
	draw_texture_rect(definition.logo, Rect2(Vector2.ZERO, size), false)
	if not definition.playable:
		Art.draw_fitted(self, Art.LOCK, Rect2(size.x * 0.74, size.y * 0.7, size.x * 0.32, size.y * 0.32))
