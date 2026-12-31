class_name TableTile
extends Button
## One table found on the network, drawn as a small table with its seats.

const TABLE := preload("res://ui/art/mini_table.png")
const OPEN_SEAT := preload("res://ui/art/seat_open.png")
const PERSON := preload("res://ui/art/icon_profile.png")
const TABLE_RECT := Rect2(30, 60, 600, 300)
const SEAT := 124.0

var _players := 0
var _seats := 0


func _init() -> void:
	theme_type_variation = &"IconButton"
	custom_minimum_size = Vector2(660, 590)
	mouse_filter = Control.MOUSE_FILTER_PASS


func show_table(listing: Dictionary, game: GameDefinition) -> void:
	_players = listing["players"]
	_seats = listing["seat_count"]
	var full := _players >= _seats
	var supported: bool = listing["version"] == Protocol.VERSION and game != null
	var bet: Variant = listing.get("bet")
	%Bet.visible = supported and bet is int
	if %Bet.visible:
		%Amount.text = ChipFormat.amount(bet)
		%Stack.show_amount(bet)
	%Lock.visible = listing["locked"]
	%Name.show_text(listing["table_name"], Vector2(330, 440), 460.0)
	%Lock.position.x = %Name.position.x - 80.0
	%Note.visible = full or not supported
	%Note.show_text("Full" if full else "Needs another app version", Vector2(330, 514), 620.0)
	disabled = full or not supported
	modulate = Color(0.55, 0.55, 0.55) if disabled else Color.WHITE
	tooltip_text = "%s, %d of %d players" % [listing["table_name"], _players, _seats]
	queue_redraw()


func _draw() -> void:
	draw_texture_rect(preload("res://ui/art/shadow.png"), Rect2(20, 290, 620, 130), false)
	draw_texture_rect(TABLE, TABLE_RECT, false)
	for seat in _seats:
		# The first seat is at the bottom, then clockwise.
		var direction := Vector2.from_angle(PI / 2.0 + TAU * seat / _seats)
		var c := TABLE_RECT.get_center() + direction * (TABLE_RECT.size / 2.0 - Vector2(20, 4))
		var rect := Rect2(c - Vector2(SEAT, SEAT) / 2.0, Vector2(SEAT, SEAT))
		Art.draw_fitted(self, PERSON if seat < _players else OPEN_SEAT, rect)
