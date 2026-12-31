extends HBoxContainer
## Top row of a screen: Back on the left, chips on the right. The first screen
## has nothing to go back to, so it shows Settings, Rules and Profile instead.

signal info_pressed

@export var title: String:
	set(value):
		title = value
		if is_node_ready():
			%Title.text = value
## Shown next to Back, often instead of a title.
@export var picture: Texture2D:
	set(value):
		picture = value
		if is_node_ready():
			%Picture.texture = value
			%Picture.visible = value != null
@export var is_first_screen: bool = false
## Shows the Rules button on a screen other than the first.
@export var has_info: bool = false


func _ready() -> void:
	%Title.text = title
	picture = picture
	%Back.visible = not is_first_screen
	%Back.pressed.connect(Nav.back)
	%Settings.visible = is_first_screen
	%Settings.pressed.connect(Nav.go.bind(&"settings"))
	%Info.visible = is_first_screen or has_info
	%Info.pressed.connect(info_pressed.emit)
	%Profile.visible = is_first_screen
	%Profile.pressed.connect(Nav.go.bind(&"profile"))
	%Avatar.avatar = Player.avatar
	%Avatar.player_name = Player.display_name
