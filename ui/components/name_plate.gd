class_name NamePlate
extends Label
## A small dark plate with one short text, centred on a point.


func _init() -> void:
	theme_type_variation = &"PlateLabel"
	horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## Longer texts are cut to max_width.
func show_text(new_text: String, top_centre: Vector2, max_width: float = 270.0) -> void:
	text = new_text
	var box := get_theme_stylebox(&"normal")
	var font := get_theme_font(&"font")
	var wanted := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, get_theme_font_size(&"font_size")).x
	size = Vector2(minf(wanted + box.get_minimum_size().x + 4.0, max_width), 76.0)
	position = top_centre - Vector2(size.x / 2.0, 0)
