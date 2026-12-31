class_name Decor
extends Cover
## Golden suits and chips floating in the room.

const PICTURES: Dictionary[String, Texture2D] = {
	"s": preload("res://ui/art/gold_s.webp"), "h": preload("res://ui/art/gold_h.webp"),
	"c": preload("res://ui/art/gold_c.webp"), "d": preload("res://ui/art/gold_d.webp"),
	"1": preload("res://ui/art/chip_spade_black.png"), "2": preload("res://ui/art/chip_diamond_blue.png"),
	"3": preload("res://ui/art/chip_heart_red.png"), "4": preload("res://ui/art/chip_club_gold.png"),
}

## One letter for each piece: s, h, c, d are suits, 1 to 4 are chips.
@export var kinds: String
## For each piece: x as a part of the width, y, size, angle in degrees.
@export var places: PackedVector4Array


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	for i in mini(kinds.length(), places.size()):
		var place := places[i]
		draw_set_transform(Vector2(place.x * size.x, place.y), deg_to_rad(place.w))
		Art.draw_fitted(self, PICTURES[kinds[i]], Rect2(-Vector2(place.z, place.z) / 2.0, Vector2(place.z, place.z)), Color(0.85, 0.85, 0.85, 0.85))
	draw_set_transform(Vector2.ZERO)
