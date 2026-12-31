class_name ConfirmDialog
extends Control
## Asks before doing something that cannot be undone. Hidden until ask().

var _on_confirm: Callable


func _ready() -> void:
	hide()
	%Cancel.pressed.connect(hide)
	%Confirm.pressed.connect(_confirm)


## player shows that player's avatar instead of the arrow.
func ask(title: String, message: String, confirm_text: String, on_confirm: Callable, player: Dictionary = {}) -> void:
	%Title.text = title
	%Message.text = message
	%Confirm.text = confirm_text
	%Tray.picture = preload("res://ui/art/icon_back.png") if player.is_empty() else null
	%Avatar.visible = not player.is_empty()
	if not player.is_empty():
		%Avatar.player_name = player["name"]
		%Avatar.avatar = player["avatar"]
	_on_confirm = on_confirm
	show()


func _confirm() -> void:
	hide()
	_on_confirm.call()
