class_name Protocol
extends RefCounted
## Message types. Raise VERSION whenever a message changes, so phones with
## different app versions refuse each other instead of misbehaving.

const VERSION := 10


## The message type as text. A message can hold anything, and comparing values
## of different types is an error in GDScript.
static func type_of(message: Dictionary) -> String:
	return message["type"] if message.get("type") is String else ""

## Player to host.
const HELLO := "hello"    # version, player, key, password
const MOVE := "move"      # seat
const READY := "ready"    # ready
const ACTION := "action"  # action, defined by the game
const BACK := "back"      # playing again after missing turns
const SHOWN := "shown"    # the game screen is up, so the countdown may start
const CHIPS := "chips"    # chips, after a refill between deals
const ASK_BET := "ask_bet"  # id, key, bet_id. Needs no seat

## Host to player.
const REFUSED := "refused"    # message, needs_password
const LOBBY := "lobby"        # lobby
const REMOVED := "removed"
const CLOSED := "closed"      # the host closed the table on purpose
const BET_STATE := "bet_state"  # bet_id, state (running, settled, unknown), payout, missed
const GAME := "game"          # view for this player, empty when the game ends
