class_name BetCollector
extends RefCounted
## Finishes bets of games this phone lost contact with. The bet stays held while
## the host is asked what happened:
##   finished      -> paid out like everyone else
##   still running -> keep waiting; the player may return
##   unknown table, or nobody answers -> refunded
## With no network the phone cannot know, so the bet simply stays held.
## Otherwise switching off Wi-Fi would be a way out of a losing deal.

signal news(message: String)

const SAVE_PATH := "user://open_bets.json"
const ANSWER_WITHIN_MSEC := 2_500
const ASK_AGAIN_MSEC := 2_000
const TRIES_BEFORE_REFUND := 3

## Where a running game can be rejoined: {address, port}, or empty.
var running_table := {}

## Bet id -> {address, port}.
var _bets := {}
var _path: String
var _transport: Transport
var _asking := ""
var _give_up_at := 0
var _next_try_at := 0
var _failures := 0


func load_from(path: String) -> void:
	_path = path
	_bets = {}
	running_table = {}
	var saved := JsonStore.read(path)
	for bet_id: String in saved:
		var place: Variant = saved[bet_id]
		if place is Dictionary and place.get("address") is String and place.get("port") is float:
			_bets[bet_id] = {"address": place["address"], "port": int(place["port"])}


## Bets held when the app was closed, with no table to ask, are refunded.
## This is how a host gets their own bet back.
func refund_untracked() -> void:
	for bet_id: String in Chips.wallet.held.keys():
		if not _bets.has(bet_id):
			Chips.wallet.refund(bet_id)


func remember(bet_id: String, address: String, port: int) -> void:
	if not _bets.has(bet_id):
		_bets[bet_id] = {"address": address, "port": port}
		JsonStore.write(_path, _bets)


func forget(bet_id: String) -> void:
	if _bets.erase(bet_id):
		JsonStore.write(_path, _bets)


## Call every frame. The bet of the table we are sitting at needs no asking.
func poll(current_bet_id: String) -> void:
	var now := Time.get_ticks_msec()
	if _transport != null:
		if _asking == current_bet_id:
			_stop()
			return
		_transport.poll()
		if _transport != null and now >= _give_up_at:
			_on_no_answer()
		return
	if now < _next_try_at:
		return
	for bet_id: String in _bets.keys():
		if not Chips.wallet.held.has(bet_id):
			forget(bet_id)
		elif bet_id != current_bet_id:
			_ask(bet_id)
			return


func _ask(bet_id: String) -> void:
	if bet_id != _asking:
		_failures = 0
	_asking = bet_id
	_give_up_at = Time.get_ticks_msec() + ANSWER_WITHIN_MSEC
	_transport = LanNetwork.open_client(_bets[bet_id]["address"], _bets[bet_id]["port"])
	if _transport == null:
		_on_no_answer()
		return
	_transport.connected.connect(_on_connected)
	_transport.received.connect(_on_received)


func _on_connected() -> void:
	_transport.send(Transport.SERVER, {
		"type": Protocol.ASK_BET, "id": Player.id, "key": Player.key, "bet_id": _asking})


func _on_received(_peer: int, message: Dictionary) -> void:
	if Protocol.type_of(message) != Protocol.BET_STATE or str(message.get("bet_id")) != _asking:
		return
	var bet_id := _asking
	_failures = 0
	_stop()
	match message.get("state"):
		"running":
			if running_table.is_empty():
				running_table = _bets[bet_id].duplicate()
				news.emit("Your game is still running. A bot is playing for you.")
		"settled":
			var stake: int = Chips.wallet.held.get(bet_id, 0)
			var payout: int = message["payout"] if message.get("payout") is int else stake
			running_table = {}
			if payout >= 0 and payout <= stake * DealBets.MAX_PAYOUT_STAKES and Chips.wallet.settle(bet_id, payout):
				if message.get("missed") is int and message["missed"] > 0:
					news.emit("Your team won while you were away. Your bet was returned, without winnings.")
				else:
					news.emit("Your last deal has finished: %s chips." % ChipFormat.signed(payout - stake))
			forget(bet_id)
		_:
			_refund(bet_id)


func _on_no_answer() -> void:
	_stop()
	var address: String = _bets[_asking]["address"]
	if LanNetwork.local_addresses().is_empty() and not address.begins_with("127."):
		_failures = 0
		return
	_failures += 1
	if _failures >= TRIES_BEFORE_REFUND:
		_failures = 0
		_refund(_asking)


func _refund(bet_id: String) -> void:
	running_table = {}
	if Chips.wallet.refund(bet_id):
		news.emit("That table has closed. Your bet was returned.")
	forget(bet_id)


func _stop() -> void:
	if _transport != null:
		_transport.close()
	_transport = null
	_next_try_at = Time.get_ticks_msec() + ASK_AGAIN_MSEC
