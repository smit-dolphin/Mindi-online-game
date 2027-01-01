class_name Lobby
extends RefCounted
## Who sits where before a match. The host's copy is the real one: every request
## is checked here. No networking and no UI.

signal changed

enum JoinResult { OK, FULL, WRONG_PASSWORD, REMOVED, NOT_ENOUGH_CHIPS, INVALID }

const JOIN_MESSAGES: Dictionary[JoinResult, String] = {
	JoinResult.OK: "",
	JoinResult.FULL: "This table is full.",
	JoinResult.WRONG_PASSWORD: "Wrong password.",
	JoinResult.REMOVED: "The host removed you from this table.",
	JoinResult.NOT_ENOUGH_CHIPS: "You do not have enough chips for this table.",
	JoinResult.INVALID: "Could not join this table.",
}

var config: TableConfig
var game: GameDefinition
var host_id: String
## One entry per seat: {id, name, avatar, chips, ready}. Empty when free.
var seats: Array[Dictionary] = []
## Set by the host: why no deal can start for lack of chips, or empty.
var chip_problem := ""

var _removed_ids: Dictionary[String, bool] = {}


static func create(table_config: TableConfig, definition: GameDefinition, host: Dictionary) -> Lobby:
	var lobby := Lobby.new()
	lobby.config = table_config
	lobby.game = definition
	lobby.host_id = host["id"]
	for i in table_config.seat_count:
		lobby.seats.append({})
	lobby._sit(0, host, true)
	return lobby


func join(player: Dictionary, password: String) -> JoinResult:
	var id := str(player.get("id", ""))
	if id.is_empty():
		return JoinResult.INVALID
	if _removed_ids.has(id):
		return JoinResult.REMOVED
	if seat_of(id) >= 0:
		return JoinResult.OK
	if not config.password.is_empty() and password != config.password:
		return JoinResult.WRONG_PASSWORD
	if int(player.get("chips", 0)) < config.required_chips(game):
		return JoinResult.NOT_ENOUGH_CHIPS
	var seat := _first_free_seat()
	if seat < 0:
		return JoinResult.FULL
	_sit(seat, player, false)
	changed.emit()
	return JoinResult.OK


## Fills a free seat with a player that has no phone and is always ready.
func add_bot(player: Dictionary) -> bool:
	if join(player, config.password) != JoinResult.OK:
		return false
	seats[seat_of(str(player["id"]))]["bot"] = true
	return set_ready(str(player["id"]), true)


func leave(id: String) -> bool:
	var seat := seat_of(id)
	if seat < 0 or id == host_id:
		return false
	seats[seat] = {}
	changed.emit()
	return true


## Only the host may remove someone. They cannot rejoin this table, otherwise
## they could take the seat again before the friend it was freed for.
func remove(by_id: String, id: String) -> bool:
	if by_id != host_id or not leave(id):
		return false
	_removed_ids[id] = true
	return true


## The host is always ready: starting the match is their confirmation.
func set_ready(id: String, ready: bool) -> bool:
	var seat := seat_of(id)
	if seat < 0 or id == host_id:
		return false
	seats[seat]["ready"] = ready
	changed.emit()
	return true


## Moves to a free seat, which is how players choose their partner.
func move(id: String, to_seat: int) -> bool:
	var from_seat := seat_of(id)
	if from_seat < 0 or to_seat < 0 or to_seat >= seats.size() or not seats[to_seat].is_empty():
		return false
	seats[to_seat] = seats[from_seat]
	seats[from_seat] = {}
	changed.emit()
	return true


## Only the host may exchange two players. Both have to say they are ready
## again, so nobody starts with a partner they did not notice. A bot cannot say
## it, so it stays ready.
func swap(by_id: String, first: int, second: int) -> bool:
	if by_id != host_id or first == second or mini(first, second) < 0 or maxi(first, second) >= seats.size() \
			or seats[first].is_empty() or seats[second].is_empty():
		return false
	var moved := seats[first]
	seats[first] = seats[second]
	seats[second] = moved
	for seat in [first, second]:
		seats[seat]["ready"] = seats[seat]["id"] == host_id or seats[seat].get("bot", false)
	changed.emit()
	return true


func seat_of(id: String) -> int:
	for i in seats.size():
		if seats[i].get("id", "") == id and not id.is_empty():
			return i
	return -1


## The team of a seat, or the seat itself in a game without teams.
func side_of(seat: int) -> int:
	return seat % game.team_count if game.team_count > 0 else seat


## The chips on the table once every free seat has a player. Bots do not bet, and
## without a real player on both sides nobody does.
func expected_pot() -> int:
	var sides := {}
	var betting := 0
	for seat in seats.size():
		if not seats[seat].get("bot", false):
			sides[side_of(seat)] = true
			betting += 1
	return config.bet * betting if sides.size() >= 2 else 0


func player_count() -> int:
	return seats.filter(func(seat: Dictionary) -> bool: return not seat.is_empty()).size()


func can_start() -> bool:
	return seats.all(func(seat: Dictionary) -> bool: return seat.get("ready", false))


func status_text() -> String:
	var missing := seats.size() - player_count()
	if missing > 0:
		return "Waiting for %d more %s." % [missing, "player" if missing == 1 else "players"]
	return "Everyone is ready." if can_start() else "Waiting for players to be ready."


## Everything other players may know. Contains no password.
func to_dict() -> Dictionary:
	return {"config": config.to_dict(), "host_id": host_id, "seats": seats.duplicate(true),
			"chip_problem": chip_problem}


## Rebuilds a lobby sent by a host. Returns null when anything in it is wrong.
static func from_dict(data: Dictionary) -> Lobby:
	if not data.get("config") is Dictionary or not data.get("host_id") is String or not data.get("seats") is Array:
		return null
	var lobby := Lobby.new()
	lobby.config = TableConfig.from_dict(data["config"])
	if lobby.config == null:
		return null
	lobby.game = Games.find(lobby.config.game_id)
	lobby.host_id = data["host_id"]
	lobby.chip_problem = str(data.get("chip_problem", ""))
	if data["seats"].size() != lobby.config.seat_count:
		return null
	for seat: Variant in data["seats"]:
		if not seat is Dictionary:
			return null
		if not seat.is_empty() and not (seat.get("id") is String and seat.get("name") is String \
				and seat.get("avatar") is int and seat.get("chips") is int and seat.get("ready") is bool):
			return null
		lobby.seats.append(seat)
	return lobby


func _first_free_seat() -> int:
	return seats.find_custom(func(seat: Dictionary) -> bool: return seat.is_empty())


func _sit(seat: int, player: Dictionary, ready: bool) -> void:
	seats[seat] = {
		"id": str(player["id"]), "name": str(player.get("name", "")),
		"avatar": int(player.get("avatar", 0)), "chips": int(player.get("chips", 0)), "ready": ready,
	}
