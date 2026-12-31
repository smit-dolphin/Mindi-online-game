class_name GameRules
extends RefCounted
## What every card game must provide. Runs only on the host.
## No nodes, timers or networking, so any mode can use the same rules.


## Called once per match, with the options the host chose for the table.
func setup(_options: Dictionary, _seat_count: int, _rng: RandomNumberGenerator) -> void:
	assert(false, "not implemented")


## Shuffles and deals. Also moves the deal on after a finished one.
func start_deal() -> void:
	assert(false, "not implemented")


## The seat that must act, or -1 when nobody can.
func turn_seat() -> int:
	return -1


## Carries out a player's action. Returns false, changing nothing, if illegal.
func apply(_seat: int, _action: Dictionary) -> bool:
	return false


## True while a finished trick lies on the table for everyone to see.
func is_trick_complete() -> bool:
	return false


## Clears the finished trick and continues.
func resolve_trick() -> void:
	pass


func is_deal_over() -> bool:
	return false


## After a deal: how many bets each seat won (+) or lost (-). Must add up to 0,
## and never go beyond the game's max_bet_multiplier.
func chip_results() -> Array[int]:
	return []


## Everything this seat may see, and nothing else. Sent over the network.
func view_for(_seat: int) -> Dictionary:
	return {}


## A sensible legal action, for bots and for players who run out of time.
func bot_action(_seat: int) -> Dictionary:
	return {}
