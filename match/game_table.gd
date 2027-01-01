class_name GameTable
extends Control
## Base class for a game's table scene. The game screen feeds it views from the
## host and passes its requests on.

signal action_chosen(action: Dictionary)

## Set before the first view.
var lobby: Lobby
## The part of the table that no notch or rounded corner covers.
var safe := Rect2()


func show_view(_view: Dictionary) -> void:
	pass


## The middle of the upper edge of the pile of chips.
func pot_position() -> Vector2:
	return Vector2(size.x * 0.292, 300)


## Smaller where the table has little room.
func pot_scale() -> float:
	return 1.0


## The deal is over and the result follows in a moment.
func celebrate(_view: Dictionary) -> void:
	pass


## Short outcome of a finished deal for this player: title, details, outcome
## (1 won, 0 draw, -1 lost), and optionally cards, score and tricks.
func describe_result(_view: Dictionary) -> Dictionary:
	return {}
