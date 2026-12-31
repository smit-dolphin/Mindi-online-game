extends MarginContainer
## Keeps content clear of notches and rounded corners on phones, and moves it up
## when the keyboard would cover the field being typed in.

const BASE_MARGIN_X := 64
const BASE_MARGIN_Y := 40
const KEYBOARD_GAP := 24.0


func _ready() -> void:
	get_viewport().size_changed.connect(_apply)
	set_process(OS.has_feature("mobile"))
	_apply()


func _process(_delta: float) -> void:
	var shift := 0.0
	var keyboard := DisplayServer.virtual_keyboard_get_height()
	var field := get_viewport().gui_get_focus_owner() as LineEdit
	if keyboard > 0 and field != null:
		var view_height := get_viewport_rect().size.y
		var covered := keyboard * view_height / maxf(DisplayServer.window_get_size().y, 1.0)
		var field_end := field.get_global_rect().end.y - position.y
		shift = minf(0.0, view_height - covered - KEYBOARD_GAP - field_end)
	if position.y != shift:
		position.y = shift


func _apply() -> void:
	var left := 0.0
	var top := 0.0
	var right := 0.0
	var bottom := 0.0
	if OS.has_feature("mobile"):
		var window_size := Vector2(DisplayServer.window_get_size())
		var safe := Rect2(DisplayServer.get_display_safe_area())
		if window_size.x > 0.0 and window_size.y > 0.0 and safe.has_area():
			var to_canvas := get_viewport_rect().size / window_size
			left = maxf(safe.position.x, 0.0) * to_canvas.x
			top = maxf(safe.position.y, 0.0) * to_canvas.y
			right = maxf(window_size.x - safe.end.x, 0.0) * to_canvas.x
			bottom = maxf(window_size.y - safe.end.y, 0.0) * to_canvas.y
	add_theme_constant_override(&"margin_left", maxi(BASE_MARGIN_X, ceili(left)))
	add_theme_constant_override(&"margin_top", maxi(BASE_MARGIN_Y, ceili(top)))
	add_theme_constant_override(&"margin_right", maxi(BASE_MARGIN_X, ceili(right)))
	add_theme_constant_override(&"margin_bottom", maxi(BASE_MARGIN_Y, ceili(bottom)))
