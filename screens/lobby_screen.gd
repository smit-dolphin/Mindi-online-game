extends AppScreen
## Shows Table.lobby. Every button sends a request; the screen redraws when the
## lobby reports a change.

const SEAT_SPOT := preload("res://ui/components/seat_spot.tscn")
const TEAM_COLORS: Array[Color] = [Color("8fede0"), Color("f6c9a4")]
## Where the chosen rules lie on the table, as a part of the width.
const OPTION_PLACES: Array[float] = [0.29, 0.71]

var _spots: Array[SeatSpot] = []
var _leaving := false
## The player the host tapped first, to swap. Empty when none.
var _picked_id := ""
## How an earlier bet ended. Stays visible while the lobby changes.
var _news := ""


func _ready() -> void:
	if Table.lobby == null:
		push_error("Lobby opened without a table")
		return
	var lobby := Table.lobby
	_news = Table.take_notice()
	%Header.title = lobby.config.table_name
	_show_options(lobby)
	_build_seats(lobby)
	%Start.visible = Table.is_host()
	%Start.pressed.connect(_start)
	%Ready.visible = not Table.is_host()
	%Ready.toggled.connect(Table.set_ready)
	%Refill.pressed.connect(Table.refill)
	%AddTest.visible = Table.is_host() and OS.is_debug_build()
	%AddTest.pressed.connect(Table.add_test_player)
	Table.changed.connect(_refresh)
	Table.game_started.connect(_on_game_started)
	Table.closed.connect(_on_table_closed)
	Table.bet_news.connect(_on_bet_news)
	Table.connection_changed.connect(_show_connection)
	%ConnectionLost.leave_pressed.connect(_leave)
	_show_connection()
	_refresh()


func handle_back() -> bool:
	if _leaving or Table.lobby == null:
		return false
	if Table.is_reconnecting() or Table.is_offline():
		_leave()
	elif %Confirm.visible:
		%Confirm.hide()
	elif not _picked_id.is_empty():
		_picked_id = ""
		_refresh()
	elif Table.is_host() and Table.lobby.player_count() > 1:
		%Confirm.ask("Close table?", "Everyone leaves the table.", "Close", _leave)
	else:
		_leave()
	return true


func _leave() -> void:
	_leaving = true
	Table.leave()
	Nav.back()


func _start() -> void:
	var problem := Table.start_match()
	if not problem.is_empty():
		%Status.text = problem


func _on_bet_news() -> void:
	_news = Table.take_notice()
	_refresh()


func _on_game_started() -> void:
	Nav.go(&"game")


func _on_table_closed(_message: String) -> void:
	Nav.back_to(&"join_table")


func _build_seats(lobby: Lobby) -> void:
	for seat in lobby.seats.size():
		var spot: SeatSpot = SEAT_SPOT.instantiate()
		%Seats.add_child(spot)
		spot.sit_pressed.connect(Table.move_to.bind(seat))
		spot.remove_pressed.connect(_ask_remove.bind(seat))
		spot.pick_pressed.connect(_pick.bind(seat))
		_spots.append(spot)
	%Table.resized.connect(_place_seats)


## My own seat is always at the bottom, the others follow clockwise, so
## partners sit opposite each other.
func _place_seats() -> void:
	if Table.lobby == null:
		return
	var mine := maxi(Table.lobby.seat_of(Player.id), 0)
	var middle := Vector2(%Table.size.x / 2.0, 422)
	var reach := Vector2(%Table.size.x * 0.395, 374)
	for seat in _spots.size():
		var direction := Vector2.from_angle(PI / 2.0 + TAU * (seat - mine) / _spots.size())
		_spots[seat].position = middle + direction * reach - Vector2(SeatSpot.DIAMETER / 2.0, 0)


func _show_options(lobby: Lobby) -> void:
	for i in mini(lobby.game.options.size(), OPTION_PLACES.size()):
		var option := lobby.game.options[i]
		var index := option.values.find(lobby.config.options[option.id])
		var box := VBoxContainer.new()
		box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var picture := OptionPicture.new()
		picture.card_height = 200.0
		picture.picture = option.pictures[index] if index < option.pictures.size() else option.value_labels[index]
		picture.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		var caption := Label.new()
		caption.text = "%s: %s" % [option.label, option.value_labels[index]]
		box.add_child(picture)
		box.add_child(caption)
		%Options.add_child(box)
		box.anchor_left = OPTION_PLACES[i]
		box.anchor_right = OPTION_PLACES[i]
		box.offset_top = 370.0
		box.grow_horizontal = Control.GROW_DIRECTION_BOTH


func _show_address() -> void:
	%AddressPill.visible = Table.is_host()
	if not Table.is_host():
		return
	var address := Table.host_address()
	%Address.text = address if not address.is_empty() else "No Wi-Fi"


func _ask_remove(seat: int) -> void:
	var player := Table.lobby.seats[seat]
	if player.is_empty():
		return
	%Confirm.ask("Remove %s?" % player["name"], "They cannot come back to this table.", "Remove",
			Table.remove_player.bind(player["id"]), player)


## The first tap chooses a player, the second swaps them with another.
## Tapping the same player again changes nothing.
func _pick(seat: int) -> void:
	var id: String = Table.lobby.seats[seat].get("id", "")
	var first := Table.lobby.seat_of(_picked_id)
	if first < 0:
		_picked_id = id
	else:
		_picked_id = ""
		if first != seat:
			Table.swap_seats(first, seat)
	_refresh()


func _show_connection() -> void:
	%ConnectionLost.visible = Table.is_reconnecting() or Table.is_offline()
	if Table.is_offline():
		%ConnectionLost.show_host(false)


func _refresh() -> void:
	_show_address()
	var lobby := Table.lobby
	_place_seats()
	var teams := lobby.game.team_count
	var my_seat := lobby.seat_of(Player.id)
	# Someone chosen for a swap may have left meanwhile.
	if lobby.seat_of(_picked_id) < 0:
		_picked_id = ""
	for i in _spots.size():
		var id: String = lobby.seats[i].get("id", "")
		var is_table_host := id == lobby.host_id
		var color := Color("f6ead2")
		if teams > 0:
			color = TEAM_COLORS[0 if i % teams == maxi(my_seat, 0) % teams else 1]
		_spots[i].show_seat(lobby.seats[i], id == Player.id, is_table_host, Table.is_host() and not is_table_host, Table.is_host(), color)
		_spots[i].picked = not id.is_empty() and id == _picked_id
	%Pot.text = ChipFormat.amount(lobby.expected_pot())
	# News needs the room in the middle.
	%Pile.visible = _news.is_empty() and lobby.expected_pot() > 0
	# There is room for one line only. A full table is the one that needs to
	# hear about swapping, and its ticks already show who is ready.
	var line := lobby.status_text()
	if not _picked_id.is_empty():
		line = "Now tap the player to swap with."
	elif Table.is_host() and lobby.player_count() == lobby.seats.size():
		line = "Tap two players to swap them."
	if not lobby.chip_problem.is_empty():
		line = lobby.chip_problem
	%Status.text = (_news + "\n" + line).strip_edges()
	%Refill.visible = Chips.wallet.can_refill()
	%Start.disabled = not lobby.can_start() or not lobby.chip_problem.is_empty()
	%AddTest.disabled = lobby.player_count() == lobby.seats.size()
	if my_seat >= 0:
		var ready: bool = lobby.seats[my_seat]["ready"]
		%Ready.set_pressed_no_signal(ready)
		%Ready.theme_type_variation = &"" if ready else &"PrimaryButton"
		%Ready.text = "Not ready" if ready else "Ready"
