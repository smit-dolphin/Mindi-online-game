class_name DealBets
extends RefCounted
## The bets on one deal, kept by the host. Works for any game: the rules say how
## many bets each seat won or lost, and this turns that into chips.

## A phone refuses a payout above this many stakes: at a table of four, nobody can
## get more than everything that was held.
const MAX_PAYOUT_STAKES := 4

var bet_id := ""
var bet := 0
## Most bets a player can lose. That many are held from each player up front.
var max_multiplier := 1
## Chips held per seat. 0 for a seat that is not betting, such as a bot.
var stakes: Array[int] = []
## Chips given back per seat. Empty until the deal is settled.
var payouts: Array[int] = []
## Winnings a seat missed because the player was away when the deal ended.
var missed: Array[int] = []
## Winnings a seat got from partners who were away.
var partner_shares: Array[int] = []


func open(id: String, amount: int, multiplier: int, is_betting: Array[bool]) -> void:
	bet_id = id
	bet = amount
	max_multiplier = multiplier
	payouts = []
	missed = []
	partner_shares = []
	stakes = []
	for betting in is_betting:
		stakes.append(amount * multiplier if betting else 0)


func is_open() -> bool:
	return not bet_id.is_empty() and payouts.is_empty()


## results: bets won (+) or lost (-) per seat. Everyone is refunded if the
## numbers do not add up, so a rules mistake can never create chips.
## A player who is away loses as usual but wins nothing: the winnings go to the
## partners who stayed, so leaving a game never pays. With team_count 0, or when
## no partner with a bet stayed, nobody gets them.
func settle(results: Array[int], is_away: Array[bool] = [], team_count: int = 0) -> void:
	if not is_open():
		return
	var total := 0
	var is_valid := results.size() == stakes.size()
	for result in results:
		total += result
		is_valid = is_valid and absi(result) <= max_multiplier
	if not is_valid or total != 0:
		push_error("Invalid deal results, bets are refunded: %s" % [results])
	for seat in stakes.size():
		var won := results[seat] * bet if is_valid and total == 0 else 0
		payouts.append(stakes[seat] + won if stakes[seat] > 0 else 0)
		missed.append(0)
		partner_shares.append(0)
	for seat in is_away.size():
		if is_away[seat] and payouts[seat] > stakes[seat]:
			_pass_on_winnings(seat, is_away, team_count)


func _pass_on_winnings(seat: int, is_away: Array[bool], team_count: int) -> void:
	missed[seat] = payouts[seat] - stakes[seat]
	payouts[seat] = stakes[seat]
	if team_count == 0:
		return
	var partners := range(seat % team_count, stakes.size(), team_count).filter(
			func(other: int) -> bool: return not is_away[other] and stakes[other] > 0)
	for partner: int in partners:
		var share: int = missed[seat] / partners.size()
		partner_shares[partner] += share
		payouts[partner] += share


func pot() -> int:
	return bet * stakes.size()


func view_for(seat: int) -> Dictionary:
	return {
		"bet_id": bet_id, "bet": bet, "pot": pot(), "stake": stakes[seat],
		"payout": payouts[seat] if not payouts.is_empty() else -1,
		"missed": missed[seat] if not payouts.is_empty() else 0,
		"partner_share": partner_shares[seat] if not payouts.is_empty() else 0,
	}
