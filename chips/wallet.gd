class_name Wallet
extends RefCounted
## Chip accounting for one player. Knows nothing about games, files or screens.
##
## A bet is held before the cards are dealt, then closed exactly once with the
## amount to give back: 0 when all of it is lost, more than the stake on a win.
## Repeating a call with the same bet id never moves chips twice.

signal changed

const STARTING_CHIPS := 10_000
## The free refill opens below this, so nobody is stuck with too few to bet.
const REFILL_BELOW := 1_000
const HISTORY_LIMIT := 200

enum Kind { START, HOLD, SETTLE, REFUND, REFILL }

## Chips free to bet. Held chips are not included.
var balance: int = 0
## Open bets: bet id -> amount.
var held: Dictionary[String, int] = {}
## Oldest first: {id, kind, amount, balance}.
var history: Array[Dictionary] = []


static func create_new() -> Wallet:
	var wallet := Wallet.new()
	wallet._move("start", Kind.START, STARTING_CHIPS)
	return wallet


func held_total() -> int:
	var total := 0
	for amount: int in held.values():
		total += amount
	return total


## True when the bet is held, including when this id was already held.
func hold(bet_id: String, amount: int) -> bool:
	if held.has(bet_id):
		return held[bet_id] == amount
	if bet_id.is_empty() or amount <= 0 or amount > balance or _was_closed(bet_id):
		return false
	held[bet_id] = amount
	_move(bet_id, Kind.HOLD, -amount)
	return true


## Closes a held bet and gives back payout. False if it is not open.
func settle(bet_id: String, payout: int) -> bool:
	if payout < 0 or not held.has(bet_id):
		return false
	held.erase(bet_id)
	_move(bet_id, Kind.SETTLE, payout)
	return true


## Closes a held bet and gives all of it back. False if it is not open.
func refund(bet_id: String) -> bool:
	if not held.has(bet_id):
		return false
	var amount := held[bet_id]
	held.erase(bet_id)
	_move(bet_id, Kind.REFUND, amount)
	return true


func can_refill() -> bool:
	return balance < REFILL_BELOW and held.is_empty()


func refill() -> bool:
	if not can_refill():
		return false
	_move("refill", Kind.REFILL, STARTING_CHIPS - balance)
	return true


func to_dict() -> Dictionary:
	return {"balance": balance, "held": held, "history": history}


## Returns null when the data is not a valid wallet.
static func from_dict(data: Dictionary) -> Wallet:
	if not _is_amount(data.get("balance")) or not data.get("held") is Dictionary \
			or not data.get("history") is Array:
		return null
	var wallet := Wallet.new()
	wallet.balance = int(data["balance"])
	for bet_id: String in data["held"]:
		if not _is_amount(data["held"][bet_id]):
			return null
		wallet.held[bet_id] = int(data["held"][bet_id])
	for entry: Variant in data["history"]:
		if not entry is Dictionary or not entry.has_all(["id", "kind", "amount", "balance"]):
			return null
		# JSON turns every number into a float.
		wallet.history.append({
			"id": str(entry["id"]), "kind": int(entry["kind"]),
			"amount": int(entry["amount"]), "balance": int(entry["balance"]),
		})
	return wallet


static func _is_amount(value: Variant) -> bool:
	return (value is int or value is float) and value >= 0


func _was_closed(bet_id: String) -> bool:
	return history.any(func(entry: Dictionary) -> bool:
		return entry["id"] == bet_id and entry["kind"] in [Kind.SETTLE, Kind.REFUND])


func _move(id: String, kind: Kind, amount: int) -> void:
	balance += amount
	history.append({"id": id, "kind": kind, "amount": amount, "balance": balance})
	if history.size() > HISTORY_LIMIT:
		history = history.slice(-HISTORY_LIMIT)
	changed.emit()
