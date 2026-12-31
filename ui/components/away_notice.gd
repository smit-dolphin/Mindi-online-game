class_name AwayNotice
extends Control
## Shown to a player who stopped playing while a bot plays for them.

signal back_pressed


func _ready() -> void:
	%Back.pressed.connect(back_pressed.emit)
