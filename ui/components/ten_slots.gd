class_name TenSlots
extends Control
## The tens a team has taken, with an empty slot for each one still to come.

const EMPTY := preload("res://ui/art/ten_slot.png")

var slots := 4:
	set(value):
		slots = value
		var one := _slot_size()
		custom_minimum_size = Vector2(slots * one.x + (slots - 1) * 9.0, one.y)
		queue_redraw()

var _cards: Array = []


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	slots = 4


func show_cards(cards: Array) -> void:
	if cards != _cards:
		_cards = cards.duplicate()
		queue_redraw()


func _slot_size() -> Vector2:
	return Vector2(68, 88) if slots <= 4 else Vector2(38, 76)


func _draw() -> void:
	var one := _slot_size()
	var font := get_theme_font(&"font", &"GoldText")
	for i in slots:
		var rect := Rect2(Vector2(i * (one.x + 9.0), 0), one)
		if i >= _cards.size():
			draw_texture_rect(EMPTY, rect.grow(4.0), false)
			continue
		var paper := StyleBoxFlat.new()
		paper.bg_color = Color("fbf6e6")
		paper.set_corner_radius_all(10)
		paper.border_width_bottom = 5
		paper.border_color = Color("a99c7e")
		draw_style_box(paper, rect)
		var suit := Card.suit(_cards[i])
		var color := SuitPainter.color_of(suit)
		var font_size := 40 if slots <= 4 else 30
		draw_string(font, rect.position + Vector2(0, one.y * 0.45), "10", HORIZONTAL_ALIGNMENT_CENTER, one.x, font_size, color)
		SuitPainter.draw(self, suit, rect.position + Vector2(one.x / 2.0, one.y * 0.68), font_size * 0.42, color)
