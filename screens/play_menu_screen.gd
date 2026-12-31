extends AppScreen
## The ways to play one game: on the Wi-Fi, or online once that exists.
## Expects params.game_id.


func _ready() -> void:
	var definition := Games.find(params.get("game_id", &""))
	if definition == null:
		push_error("Play menu opened without a valid game_id")
		return
	%Header.title = definition.title
	%Header.picture = definition.logo
	var table := {"game_id": definition.id}
	%Header.info_pressed.connect(Nav.go.bind(&"game_detail", table))
	%Create.pressed.connect(Nav.go.bind(&"create_table", table))
	%Join.pressed.connect(Nav.go.bind(&"join_table", table))
