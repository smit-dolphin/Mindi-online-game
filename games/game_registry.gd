extends Node
## Autoload "Games". The only list of games in the project:
## to add one, create its folder and definition, then add the path here.

const DEFINITION_PATHS: Array[String] = [
	"res://games/mindi/definition.tres",
	"res://games/kadi_tiri/definition.tres",
	"res://games/two_three_five/definition.tres",
	"res://games/kachuful/definition.tres",
]

var _games: Dictionary[StringName, GameDefinition] = {}


func _init() -> void:
	for path in DEFINITION_PATHS:
		var definition := load(path) as GameDefinition
		if definition == null or definition.id.is_empty():
			push_error("Invalid game definition: %s" % path)
		elif _games.has(definition.id):
			push_error("Duplicate game id: %s" % definition.id)
		else:
			_games[definition.id] = definition


func all() -> Array[GameDefinition]:
	return _games.values()


## Returns null when the id is unknown.
func find(id: StringName) -> GameDefinition:
	return _games.get(id)
