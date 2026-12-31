class_name ConnectionLost
extends Control
## Covers a table while the app tries to reach the host again.

signal leave_pressed


func _ready() -> void:
	%Leave.pressed.connect(leave_pressed.emit)
