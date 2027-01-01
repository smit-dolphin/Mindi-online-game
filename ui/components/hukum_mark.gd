class_name HukumMark
extends Control
## The hukum in the corner: one card under a crown. Face down with a lock while
## hidden, golden once open, faint when there is none yet.

const SIZE := Vector2(156, 206)
const CARD_WIDTH := 100.0
const CARD := Rect2((SIZE.x - CARD_WIDTH) / 2.0, SIZE.y - CARD_WIDTH * CardFace.RATIO, CARD_WIDTH, CARD_WIDTH * CardFace.RATIO)
const GLOW := Color("ffd873")

var _card := -1
var _is_hidden := false
var _face := CardFace.new()


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = SIZE
	size = SIZE
	pivot_offset = CARD.get_center()
	_face.position = CARD.position
	_face.size = CARD.size
	# The crown and the lock are drawn over the card.
	_face.show_behind_parent = true
	add_child(_face)
	_show_face()


## With is_hidden, a card is only given to the player who hid it.
func show_hukum(card: int, is_hidden: bool) -> void:
	if card == _card and is_hidden == _is_hidden:
		return
	_card = card
	_is_hidden = is_hidden
	_show_face()
	queue_redraw()
	if is_inside_tree() and (card >= 0 or is_hidden):
		create_tween().tween_property(self, "scale", Vector2.ONE, 0.6).from(Vector2(1.5, 1.5)) \
				.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _show_face() -> void:
	var is_open := _card >= 0 and not _is_hidden
	_face.card_id = _card
	_face.is_hukum = _card >= 0
	_face.glow = GLOW if is_open else Color.TRANSPARENT
	_face.modulate.a = 1.0 if _card >= 0 or _is_hidden else 0.45


func _draw() -> void:
	var fade := 1.0 if _card >= 0 or _is_hidden else 0.45
	if _is_hidden:
		# A small lock in the corner leaves the hider's own card readable.
		var lock := Rect2(CARD.end.x - 44, CARD.end.y - 50, 50, 56) if _card >= 0 \
				else Rect2(CARD.get_center() - Vector2(35, 38), Vector2(70, 76))
		Art.draw_fitted(self, Art.LOCK, lock)
	Art.draw_fitted(self, Art.CROWN, Rect2(SIZE.x / 2.0 - 42, 4, 84, 60), Color(1, 1, 1, fade))
