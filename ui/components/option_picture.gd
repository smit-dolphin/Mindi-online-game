@tool
class_name OptionPicture
extends Control
## Draws one value of a game option: "back", "card:<id>", "deck:<count>",
## or any other text as a big golden word.

@export var picture: String = "back":
	set(value):
		picture = value
		_update()
@export var card_height: float = 280.0:
	set(value):
		card_height = value
		_update()


var _face: CardFace


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _ready() -> void:
	_update()


func _update() -> void:
	custom_minimum_size = needed_size()
	var is_card := picture.begins_with("card:")
	if is_card and _face == null:
		_face = CardFace.new()
		add_child(_face, false, Node.INTERNAL_MODE_FRONT)
	if _face != null:
		_face.visible = is_card
		_face.card_id = int(picture.get_slice(":", 1)) if is_card else 0
		_face.size = Vector2(card_height / CardFace.RATIO, card_height)
	queue_redraw()


func needed_size() -> Vector2:
	var width := card_height / CardFace.RATIO
	if picture.begins_with("deck:"):
		var decks := int(picture.get_slice(":", 1))
		width = width * 0.86 * decks + 16.0 * (decks - 1)
	return Vector2(width, card_height + 10.0)


func _draw() -> void:
	var kind := picture.get_slice(":", 0)
	match kind:
		"back":
			_back(Vector2.ZERO, card_height)
		"card":
			pass
		"deck":
			var height := card_height * 0.86
			for deck in int(picture.get_slice(":", 1)):
				for i in 5:
					_back(Vector2(deck * (height / CardFace.RATIO + 16.0) + i % 2, card_height - height - i * 7.0 + 8.0), height)
		_:
			draw_string(get_theme_font(&"font", &"GoldText"), Vector2(0, size.y * 0.65), picture,
					HORIZONTAL_ALIGNMENT_CENTER, size.x, 110, Color("f6d06b"))


func _back(at: Vector2, height: float) -> void:
	var rect := Rect2(at, Vector2(height / CardFace.RATIO, height))
	var under := StyleBoxFlat.new()
	under.bg_color = Color("a99c7e")
	under.set_corner_radius_all(int(height * 0.06))
	under.shadow_color = Color(0, 0, 0, 0.3)
	under.shadow_size = 8
	under.shadow_offset = Vector2(0, 6)
	draw_style_box(under, Rect2(rect.position + Vector2(0, 5), rect.size))
	draw_texture_rect(Art.CARD_BACK, rect, false)
