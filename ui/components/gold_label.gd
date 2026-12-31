@tool
class_name GoldLabel
extends Label
## One line of thick golden text.

const SHADER := preload("res://ui/theme/gold_text.gdshader")


func _init() -> void:
	theme_type_variation = &"GoldText"
	material = ShaderMaterial.new()
	material.shader = SHADER


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		material.set_shader_parameter(&"height", maxf(size.y, 1.0))
