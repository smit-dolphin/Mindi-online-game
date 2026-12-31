class_name ConnectionLost
extends Control
## Covers a table while the app tries to reach the host again.

signal leave_pressed


func _ready() -> void:
	%Leave.pressed.connect(leave_pressed.emit)


## The host has nobody to reach: it waits for its own Wi-Fi.
func show_host(in_game: bool) -> void:
	%Title.text = "No Wi-Fi"
	%Message.text = "The game is paused. Reconnect within %d seconds, or this deal is cancelled." % (Table.HOST_OUTAGE_MSEC / 1000) \
			if in_game else "Connect again so friends can reach your table."
	%Leave.text = "End game" if in_game else "Leave"
