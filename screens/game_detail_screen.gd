extends AppScreen
## How to play one game. Expects params.game_id.


func _ready() -> void:
	var definition := Games.find(params.get("game_id", &""))
	if definition == null:
		push_error("Game detail opened without a valid game_id")
		return
	%Header.title = definition.title
	%RulesView.show_game(definition, true)
	%RulesView.play_pressed.connect(Nav.go.bind(&"create_table", {"game_id": definition.id}))
