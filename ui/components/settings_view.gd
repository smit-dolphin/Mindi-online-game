class_name SettingsView
extends FitBox
## Switches for sound, vibration and how cards look.


func _ready() -> void:
	var switches: Dictionary[String, BaseButton] = {
		"sound": %Sound, "vibration": %Vibration, "four_colours": %FourColours, "big_cards": %BigCards,
	}
	for key in switches:
		switches[key].button_pressed = Settings.is_on(key)
		switches[key].toggled.connect(func(on: bool) -> void: Settings.turn(key, on))
	%Vibration.toggled.connect(func(_on: bool) -> void: Settings.vibrate())
	Settings.changed.connect(_refresh)
	_refresh()


func _refresh() -> void:
	%BigCard.scale = Vector2.ONE * (1.22 if Settings.is_on("big_cards") else 1.0)
