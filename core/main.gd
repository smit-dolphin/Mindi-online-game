extends Control

@onready var _host: Control = %ScreenHost


func _ready() -> void:
	Nav.screen_changed.connect(func(screen: AppScreen) -> void: %Backdrop.show_room(screen.backdrop))
	Nav.start(_host, &"game_select")
