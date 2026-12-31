extends AppScreen
## Lists tables on the Wi-Fi and joins one by tapping it or by address.
## Expects params.game_id: only that game's tables are listed.

const TABLE_TILE := preload("res://ui/components/table_tile.tscn")

var _scanner := LanScanner.new()
## The table being joined, kept so it can be retried with a password.
var _target := {}
var _tried_password := false


func _ready() -> void:
	%JoinAddress.pressed.connect(_join_address)
	%Address.text_submitted.connect(func(_text: String) -> void: _join_address())
	%PasswordDialog.submitted.connect(_join)
	%Return.pressed.connect(_return_to_game)
	Table.bet_news.connect(_on_bet_news)
	Table.joined.connect(_on_joined)
	Table.join_failed.connect(_on_join_failed)
	_scanner.changed.connect(_refresh_tables)
	var can_search := _scanner.open()
	var addresses := LanNetwork.local_addresses()
	# Why the last table ended matters more than hints about the network.
	_say(Table.take_notice())
	if %Message.text.is_empty():
		if addresses.is_empty():
			_say("Connect to Wi-Fi to find tables")
		elif not can_search:
			_say("Cannot search here. Use the address")
	if not addresses.is_empty():
		# Friends on the same Wi-Fi nearly always share the first three numbers.
		%Address.text = addresses[0].left(addresses[0].rfind(".") + 1)
	%Return.visible = not Table.bet_collector.running_table.is_empty()
	_refresh_tables()


func _process(_delta: float) -> void:
	_scanner.poll()


func _exit_tree() -> void:
	_scanner.close()


func handle_back() -> bool:
	if %PasswordDialog.visible:
		%PasswordDialog.hide()
		return true
	if Table.is_joining():
		Table.leave()
	return false


func _say(message: String) -> void:
	%Message.text = message
	%Message.visible = not message.is_empty()


func _refresh_tables() -> void:
	for row in %Tables.get_children():
		%Tables.remove_child(row)
		row.queue_free()
	for listing: Dictionary in _scanner.tables.values():
		if params.has("game_id") and listing["game_id"] != String(params["game_id"]):
			continue
		var row: TableTile = TABLE_TILE.instantiate()
		%Tables.add_child(row)
		row.show_table(listing, Games.find(listing["game_id"]))
		row.pressed.connect(_pick.bind(listing))
	%Searching.visible = %Tables.get_child_count() == 0


func _pick(listing: Dictionary) -> void:
	_target = {"address": listing["address"], "port": listing["port"]}
	if listing["locked"]:
		%PasswordDialog.ask(listing["table_name"])
	else:
		_join("")


func _on_bet_news() -> void:
	_say(Table.take_notice())
	%Return.visible = not Table.bet_collector.running_table.is_empty()


## The host remembers this player, so no password is needed.
func _return_to_game() -> void:
	_target = Table.bet_collector.running_table
	_join("")


func _join_address() -> void:
	_target = LanNetwork.parse_address(%Address.text)
	if _target.is_empty():
		_say("Enter the full address from the host's phone")
		return
	_join("")


func _join(password: String) -> void:
	if Table.is_joining():
		return
	_tried_password = not password.is_empty()
	_say("Joining...")
	%JoinAddress.disabled = true
	Table.join(_target["address"], _target["port"], password)


func _on_joined() -> void:
	Nav.go(&"lobby")


func _on_join_failed(message: String, needs_password: bool) -> void:
	%JoinAddress.disabled = false
	_say("" if needs_password else message)
	if needs_password:
		%PasswordDialog.ask("Wrong password" if _tried_password else "Password")
