class_name TableConfig
extends RefCounted
## Everything the host chooses before the table opens.

const BET_STEPS: Array[int] = [10, 20, 50, 100, 200, 500, 1_000, 2_000, 5_000]
const NAME_MAX_LENGTH := 20
const PASSWORD_MAX_LENGTH := 12

var game_id: StringName
var table_name: String
var seat_count: int
## Game option id -> chosen value.
var options: Dictionary[StringName, String] = {}
var min_bet: int = 50
var max_bet: int = 500
## The bet for the first deal.
var bet: int = 100
var is_private: bool = false
## Never included in to_dict, so it cannot reach other players.
var password: String = ""


static func create_default(game: GameDefinition, host_name: String) -> TableConfig:
	var config := TableConfig.new()
	config.game_id = game.id
	config.table_name = ("%s's table" % host_name).left(NAME_MAX_LENGTH)
	config.seat_count = game.seats_min
	for option in game.options:
		config.options[option.id] = option.default_value()
	return config


## Chips a player needs before being dealt in.
func required_chips(game: GameDefinition) -> int:
	return bet * game.max_bet_multiplier


## The bets the host may choose between deals.
func allowed_bets() -> Array[int]:
	var bets: Array[int] = BET_STEPS.filter(func(step: int) -> bool: return step >= min_bet and step <= max_bet)
	return bets


## Returns a message for the host, or an empty string when the table is valid.
func problem(game: GameDefinition, host_chips: int) -> String:
	var found := _shared_problem(game, host_chips)
	if found.is_empty() and is_private and password.is_empty():
		return "Set a password for a private table."
	return found


## What every phone can check. Only the host knows the password.
func _shared_problem(game: GameDefinition, host_chips: int) -> String:
	if game == null or not game.playable or game.id != game_id:
		return "This game is not available."
	if table_name.strip_edges().is_empty():
		return "Enter a table name."
	if seat_count < game.seats_min or seat_count > game.seats_max:
		return "This game does not support that many players."
	for option in game.options:
		if not options.get(option.id, "") in option.values:
			return "Choose a setting for %s." % option.label
	if min_bet <= 0 or min_bet > max_bet:
		return "The minimum bet cannot be above the maximum."
	if bet < min_bet or bet > max_bet:
		return "The starting bet must be within the limits."
	if host_chips < required_chips(game):
		return "You need %s chips for this bet." % ChipFormat.amount(required_chips(game))
	return ""


## Short description of the rules and bets, for the lobby and table list.
func summary(game: GameDefinition) -> String:
	var parts := PackedStringArray()
	for option in game.options:
		parts.append("%s: %s" % [option.label, option.label_for(options.get(option.id, ""))])
	parts.append("Bet: %s" % ChipFormat.amount(bet))
	parts.append("Limits: %s to %s" % [ChipFormat.amount(min_bet), ChipFormat.amount(max_bet)])
	parts.append("Private" if is_private else "Public")
	return ", ".join(parts)


func to_dict() -> Dictionary:
	return {
		"game_id": String(game_id), "table_name": table_name, "seat_count": seat_count,
		"options": options.duplicate(), "min_bet": min_bet, "max_bet": max_bet, "bet": bet,
		"is_private": is_private, "has_password": not password.is_empty(),
	}


## Rebuilds a table sent by a host. Returns null when this app cannot play it.
static func from_dict(data: Dictionary) -> TableConfig:
	for field: String in ["game_id", "table_name"]:
		if not data.get(field) is String:
			return null
	for field: String in ["seat_count", "min_bet", "max_bet", "bet"]:
		if not data.get(field) is int:
			return null
	if not data.get("options") is Dictionary or not data.get("is_private") is bool:
		return null
	var config := TableConfig.new()
	config.game_id = data["game_id"]
	config.table_name = data["table_name"].left(NAME_MAX_LENGTH)
	config.seat_count = data["seat_count"]
	config.min_bet = data["min_bet"]
	config.max_bet = data["max_bet"]
	config.bet = data["bet"]
	config.is_private = data["is_private"]
	var game := Games.find(config.game_id)
	if game == null:
		return null
	for option in game.options:
		config.options[option.id] = str(data["options"].get(option.id, data["options"].get(String(option.id), "")))
	# The host's chips are the host's business, so only the rules are checked.
	return config if config._shared_problem(game, config.required_chips(game)).is_empty() else null
