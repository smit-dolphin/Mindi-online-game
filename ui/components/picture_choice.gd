class_name PictureChoice
extends Button
## A picture that can be picked. The picked one stands up and glows.

const GLOW := preload("res://ui/art/glow.png")
const LABEL_HEIGHT := 74.0
const LIFT := 20.0

var _box := Control.new()


func setup(picture: String, label: String) -> void:
	theme_type_variation = &"IconButton"
	toggle_mode = true
	tooltip_text = label
	var art := OptionPicture.new()
	art.picture = picture
	var art_size := art.needed_size()
	custom_minimum_size = Vector2(maxf(art_size.x, 170.0), art_size.y + LABEL_HEIGHT + LIFT)
	art.position.x = (custom_minimum_size.x - art_size.x) / 2.0
	var caption := Label.new()
	caption.theme_type_variation = &"StrongLabel"
	caption.text = label
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	caption.position.y = art_size.y + 4.0
	caption.size.x = custom_minimum_size.x
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_box)
	_box.add_child(art)
	_box.add_child(caption)
	toggled.connect(func(_on: bool) -> void: _refresh())
	_refresh()


func _refresh() -> void:
	_box.position.y = 0.0 if button_pressed else LIFT
	_box.modulate = Color.WHITE if button_pressed else Color(0.6, 0.6, 0.6)
	queue_redraw()


func _draw() -> void:
	if button_pressed:
		draw_texture_rect(GLOW, Rect2(Vector2.ZERO, size - Vector2(0, LABEL_HEIGHT)).grow(76.0), false, Color(1, 1, 1, 0.85))
