class_name SeatSpot
extends Control
## One seat around the table in the lobby.

signal sit_pressed
signal remove_pressed
signal pick_pressed

const DIAMETER := 204.0
const PICKED_COLOR := Color("f0c45c")

## Chosen as the first of two players to swap.
var picked := false:
	set(value):
		picked = value
		queue_redraw()


func _ready() -> void:
	%Sit.pressed.connect(sit_pressed.emit)
	%Remove.pressed.connect(remove_pressed.emit)
	%Pick.pressed.connect(pick_pressed.emit)


func _draw() -> void:
	if picked:
		draw_arc(Vector2(DIAMETER, DIAMETER) / 2.0, DIAMETER / 2.0 + 14.0, 0.0, TAU, 64, PICKED_COLOR, 14.0, true)


## plate_color tells the two teams apart.
func show_seat(seat: Dictionary, is_me: bool, is_table_host: bool, can_remove: bool, can_pick: bool, plate_color: Color) -> void:
	var taken := not seat.is_empty()
	%Person.visible = taken
	%Sit.visible = not taken
	%Remove.visible = taken and can_remove
	%Pick.visible = taken and can_pick
	if not taken:
		%Name.show_text("Sit here", Vector2(DIAMETER / 2.0, DIAMETER - 40.0))
	else:
		%Avatar.avatar = seat["avatar"]
		%Avatar.player_name = seat["name"]
		%Check.visible = seat["ready"]
		%Crown.visible = is_table_host
		%Avatar.modulate = Color.WHITE if seat["ready"] else Color(0.7, 0.7, 0.7)
		%Name.show_text("You" if is_me else seat["name"], Vector2(DIAMETER / 2.0, DIAMETER - 40.0))
	%Name.self_modulate = Color.WHITE
	%Name.add_theme_color_override(&"font_color", plate_color)
