class_name AvatarChoice
extends Button
## One colour for the player's avatar.

const SIDE := 116.0

var avatar: int


func _init() -> void:
	theme_type_variation = &"IconButton"
	toggle_mode = true
	custom_minimum_size = Vector2(SIDE, SIDE)
	toggled.connect(func(_on: bool) -> void: queue_redraw())


func _ready() -> void:
	tooltip_text = "Colour %d" % (avatar + 1)
	var ball := Avatar.new()
	ball.has_ring = false
	ball.avatar = avatar
	ball.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(ball)


func _draw() -> void:
	if button_pressed:
		var halo := StyleBoxFlat.new()
		halo.bg_color = CardFace.WINNING
		halo.set_corner_radius_all(int(SIDE))
		halo.set_expand_margin_all(8)
		halo.shadow_color = Color(CardFace.WINNING, 0.6)
		halo.shadow_size = 22
		draw_style_box(halo, Rect2(Vector2.ZERO, size))
