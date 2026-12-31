class_name PasswordDialog
extends Control
## Asks for a table password.

signal submitted(password: String)


func _ready() -> void:
	hide()
	%Field.max_length = TableConfig.PASSWORD_MAX_LENGTH
	%Field.text_submitted.connect(func(_text: String) -> void: _submit())
	%Cancel.pressed.connect(hide)
	%Join.pressed.connect(_submit)


func ask(title: String) -> void:
	%Title.text = title
	%Field.text = ""
	show()
	%Field.grab_focus()


func _submit() -> void:
	hide()
	submitted.emit(%Field.text.strip_edges())
