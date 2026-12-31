class_name GameMenu
extends Control
## Menu over a running game. Rules and settings open here instead of as screens,
## so the game underneath keeps receiving what happens at the table.

signal leave_pressed


func _ready() -> void:
	hide()
	%Resume.pressed.connect(hide)
	%Leave.pressed.connect(func() -> void:
		hide()
		leave_pressed.emit())
	%Rules.pressed.connect(_open.bind(%RulesView))
	%Settings.pressed.connect(_open.bind(%SettingsView))
	%Close.pressed.connect(close_top)


func setup(game: GameDefinition) -> void:
	%Resume.icon = game.logo
	%RulesView.show_game(game, false)


func open() -> void:
	_open(%Tray)
	show()


## Goes back one step.
func close_top() -> void:
	if %Tray.visible:
		hide()
	else:
		_open(%Tray)


func _open(part: Control) -> void:
	for each: Control in [%Tray, %RulesView, %SettingsView]:
		each.visible = each == part
	%Close.visible = part != %Tray
