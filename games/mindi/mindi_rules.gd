class_name MindiRules
extends GameRules
## Mindi as described in "mindi game engine.md". Actions:
##   {kind: "hide", card}   {kind: "open"}   {kind: "play", card}

enum Phase { HIDE, PLAY, TRICK_DONE, DEAL_OVER }

const FIRST_CARDS := 5

var phase: Phase
var hide_mode := true
var decks := 1
var seat_count := 4
var hands: Array[Array] = []
## Cards on the table in the order played: {seat, card}.
var trick: Array[Dictionary] = []
## -1 until known.
var hukum := -1
## The card that made the suit the hukum, for all to see. -1 until known.
var hukum_card := -1
var hidden_card := -1
var chooser := -1
## The seat that just opened the hukum and must play one if it can.
var must_trump_seat := -1
var turn := -1
var dealer := -1
var tricks_won: Array[int] = []
## Tens captured by each team, as card ids.
var tens: Array[Array] = [[], []]
## The same tens by the seat that took them.
var seat_tens: Array[Array] = []
var scores: Array[int] = [0, 0]
var last_winner := -1
var result := {}
var deal_number := 0

var _rng: RandomNumberGenerator
var _next_dealer := -1
## The latest thing worth announcing: {id, kind, seat, suit}.
var _event := {"id": 0}


func setup(options: Dictionary, seats: int, rng: RandomNumberGenerator) -> void:
	hide_mode = str(options.get(&"hukum", "hide")) == "hide"
	decks = int(options.get(&"decks", "1"))
	seat_count = seats
	_rng = rng
	_next_dealer = rng.randi_range(0, seats - 1)


func start_deal() -> void:
	dealer = _next_dealer
	deal_number += 1
	var cards := _build_deck()
	Deck.shuffle(cards, _rng)
	var per_hand := cards.size() / seat_count
	hands.clear()
	for seat in seat_count:
		hands.append(cards.slice(seat * per_hand, (seat + 1) * per_hand))
	trick.clear()
	hukum = -1
	hukum_card = -1
	hidden_card = -1
	must_trump_seat = -1
	last_winner = -1
	tens = [[], []]
	seat_tens.clear()
	for seat in seat_count:
		seat_tens.append([])
	tricks_won.resize(seat_count)
	tricks_won.fill(0)
	result = {}
	turn = (dealer + 1) % seat_count
	chooser = turn if hide_mode else -1
	phase = Phase.HIDE if hide_mode else Phase.PLAY


func turn_seat() -> int:
	return turn if phase == Phase.HIDE or phase == Phase.PLAY else -1


func is_trick_complete() -> bool:
	return phase == Phase.TRICK_DONE


func is_deal_over() -> bool:
	return phase == Phase.DEAL_OVER


func apply(seat: int, action: Dictionary) -> bool:
	if seat < 0 or seat != turn_seat():
		return false
	var card: int = action["card"] if action.get("card") is int else -1
	match action.get("kind"):
		"hide":
			return _hide(seat, card)
		"open":
			return _open(seat)
		"play":
			return _play(seat, card)
	return false


func legal_cards(seat: int) -> Array:
	if phase != Phase.PLAY or seat != turn:
		return []
	var hand := hands[seat]
	if must_trump_seat == seat:
		var trumps := _of_suit(hand, hukum)
		if not trumps.is_empty():
			return trumps
	if trick.is_empty():
		return hand.duplicate()
	var following := _of_suit(hand, _led_suit())
	return following if not following.is_empty() else hand.duplicate()


func can_open(seat: int) -> bool:
	if hidden_card < 0 or phase != Phase.PLAY or seat != turn:
		return false
	if hands[seat].is_empty():
		return true  # The hidden card is the chooser's last one.
	return not trick.is_empty() and _of_suit(hands[seat], _led_suit()).is_empty()


func resolve_trick() -> void:
	if phase != Phase.TRICK_DONE:
		return
	for play in trick:
		if Card.rank(play["card"]) == 10:
			tens[last_winner % 2].append(play["card"])
			seat_tens[last_winner].append(play["card"])
	tricks_won[last_winner] += 1
	trick.clear()
	if hidden_card < 0 and hands.all(func(hand: Array) -> bool: return hand.is_empty()):
		_end_deal()
	else:
		phase = Phase.PLAY
		turn = last_winner


## One bet won or lost, whatever the win. A Kot or Whitewash only adds to the score.
func chip_results() -> Array[int]:
	var results: Array[int] = []
	for seat in seat_count:
		if result["winner"] < 0:
			results.append(0)
		else:
			results.append(1 if seat % 2 == result["winner"] else -1)
	return results


func view_for(seat: int) -> Dictionary:
	var hand: Array = hands[seat].duplicate()
	var counts := hands.map(func(cards: Array) -> int: return cards.size())
	if phase == Phase.HIDE:
		# The rest is dealt after the hukum is hidden.
		hand = hand.slice(0, FIRST_CARDS)
		counts.fill(FIRST_CARDS)
	hand.sort_custom(_hand_order)
	return {
		"me": seat, "phase": phase, "deal": deal_number, "dealer": dealer, "turn": turn_seat(),
		"hand": hand, "counts": counts, "trick": trick.duplicate(true),
		"legal": hand if phase == Phase.HIDE and seat == turn else legal_cards(seat),
		"can_open": can_open(seat), "must_trump": must_trump_seat == seat and not _of_suit(hands[seat], hukum).is_empty(),
		"hide_mode": hide_mode, "hukum": hukum, "hukum_card": hukum_card, "chooser": chooser, "is_hidden": hidden_card >= 0,
		"hidden_card": hidden_card if seat == chooser else -1,
		"tricks": tricks_won.duplicate(), "tens": tens.duplicate(true),
		"seat_tens": seat_tens.duplicate(true), "scores": scores.duplicate(),
		"last_winner": last_winner, "best": -1 if trick.is_empty() else int(_best_play(hukum)["seat"]),
		"event": _event, "result": result,
	}


func _hide(seat: int, card: int) -> bool:
	if phase != Phase.HIDE or not card in hands[seat].slice(0, FIRST_CARDS):
		return false
	hands[seat].erase(card)
	hidden_card = card
	phase = Phase.PLAY
	_announce("hide", seat)
	return true


func _open(seat: int) -> bool:
	if not can_open(seat):
		return false
	hukum = Card.suit(hidden_card)
	hukum_card = hidden_card
	hands[chooser].append(hidden_card)
	hidden_card = -1
	must_trump_seat = seat
	_announce("open", seat)
	return true


func _play(seat: int, card: int) -> bool:
	if not card in legal_cards(seat):
		return false
	hands[seat].erase(card)
	trick.append({"seat": seat, "card": card})
	must_trump_seat = -1
	if not hide_mode and hukum < 0 and Card.suit(card) != _led_suit():
		hukum = Card.suit(card)
		hukum_card = card
		_announce("cut", seat)
	if trick.size() == seat_count:
		last_winner = _best_play(hukum)["seat"]
		phase = Phase.TRICK_DONE
	else:
		turn = (turn + 1) % seat_count
	return true


func _end_deal() -> void:
	phase = Phase.DEAL_OVER
	var team_tricks := [0, 0]
	for seat in seat_count:
		team_tricks[seat % 2] += tricks_won[seat]
	var team_tens := [tens[0].size(), tens[1].size()]
	var winner := -1
	if team_tens[0] != team_tens[1]:
		winner = 0 if team_tens[0] > team_tens[1] else 1
	elif team_tricks[0] != team_tricks[1]:
		winner = 0 if team_tricks[0] > team_tricks[1] else 1
	var kot: bool = winner >= 0 and team_tens[1 - winner] == 0
	var whitewash: bool = winner >= 0 and team_tricks[1 - winner] == 0
	var multiplier := 3 if whitewash else (2 if kot else 1)
	if winner >= 0:
		scores[winner] += multiplier
	result = {
		"winner": winner, "kot": kot, "whitewash": whitewash, "multiplier": multiplier,
		"tens": team_tens, "tricks": team_tricks,
	}
	# The dealer always comes from the losing side.
	if winner < 0:
		_next_dealer = dealer
	elif winner == dealer % 2:
		_next_dealer = (dealer + 1) % seat_count
	elif whitewash:
		_next_dealer = (dealer + 2) % seat_count
	else:
		_next_dealer = dealer


## Drops twos, clubs first, until everyone gets the same number of cards.
func _build_deck() -> Array[int]:
	var cards := Deck.standard(decks)
	var suits := [Card.Suit.CLUB, Card.Suit.DIAMOND, Card.Suit.HEART, Card.Suit.SPADE]
	var dropped := 0
	while cards.size() % seat_count != 0:
		cards.erase(Card.make(suits[dropped % 4], 2, decks - 1 - dropped / 4))
		dropped += 1
	return cards


func _announce(kind: String, seat: int) -> void:
	_event = {"id": _event["id"] + 1, "kind": kind, "seat": seat, "suit": hukum}


func _led_suit() -> int:
	return Card.suit(trick[0]["card"])


func _of_suit(cards: Array, suit: int) -> Array:
	return cards.filter(func(card: int) -> bool: return Card.suit(card) == suit)


## Between identical cards from two decks, the one played first stays ahead.
func _beats(card: int, best: int, trump: int) -> bool:
	if Card.suit(card) == Card.suit(best):
		return Card.rank(card) > Card.rank(best)
	return Card.suit(card) == trump


func _best_play(trump: int) -> Dictionary:
	var best := trick[0]
	for play in trick:
		if _beats(play["card"], best["card"], trump):
			best = play
	return best


## Suits in alternating colours, high cards first.
func _hand_order(a: int, b: int) -> bool:
	if Card.suit(a) != Card.suit(b):
		return Card.suit(a) < Card.suit(b)
	return Card.rank(a) > Card.rank(b) if Card.rank(a) != Card.rank(b) else a < b


# --- Bots ---------------------------------------------------------------------
# A bot uses only what a player in its seat could know.

func bot_action(seat: int) -> Dictionary:
	if phase == Phase.HIDE:
		return {"kind": "hide", "card": _bot_hidden_card(seat)}
	if can_open(seat) and _bot_wants_open(seat):
		return {"kind": "open"}
	return {"kind": "play", "card": _bot_card(seat)}


## The lowest card of the strongest suit among the first five.
func _bot_hidden_card(seat: int) -> int:
	var cards := hands[seat].slice(0, FIRST_CARDS)
	var strength := [0.0, 0.0, 0.0, 0.0]
	for card: int in cards:
		strength[Card.suit(card)] += 1.5 if Card.rank(card) >= 12 else 1.0
	var pick: int = cards[0]
	for card: int in cards:
		var difference: float = strength[Card.suit(card)] - strength[Card.suit(pick)]
		if difference > 0.0 or (difference == 0.0 and Card.rank(card) < Card.rank(pick)):
			pick = card
	return pick


func _bot_wants_open(seat: int) -> bool:
	if hands[seat].is_empty():
		return true
	if _best_play(-1)["seat"] % 2 == seat % 2:
		return false
	var ten_at_stake := trick.any(func(play: Dictionary) -> bool: return Card.rank(play["card"]) == 10) \
			or hands[seat].any(func(card: int) -> bool: return Card.rank(card) == 10)
	return ten_at_stake and (seat == chooser or _rng.randf() < 0.75)


func _bot_card(seat: int) -> int:
	var cards := legal_cards(seat)
	if trick.is_empty():
		for card: int in cards:
			if Card.rank(card) == 14 and Card.suit(card) != hukum:
				return card
		return _cheapest(cards)

	var best := _best_play(hukum)
	var is_last := trick.size() == seat_count - 1
	var winning := []
	var losing := []
	for card: int in cards:
		# In Cut Hukum the first off-suit card sets the hukum, so it wins.
		var trump := hukum
		if not hide_mode and hukum < 0 and Card.suit(card) != _led_suit():
			trump = Card.suit(card)
		(winning if _beats(card, best["card"], trump) else losing).append(card)

	if best["seat"] % 2 == seat % 2:
		var my_tens := cards.filter(func(card: int) -> bool: return Card.rank(card) == 10)
		var is_strong: bool = Card.rank(best["card"]) >= 13 or Card.suit(best["card"]) == hukum
		if not my_tens.is_empty() and (is_last or is_strong):
			return my_tens[0]
		return _cheapest(losing if not losing.is_empty() else cards)
	if winning.is_empty():
		return _cheapest(cards)
	var winning_tens := winning.filter(func(card: int) -> bool: return Card.rank(card) == 10)
	var other_winners := winning.filter(func(card: int) -> bool: return Card.rank(card) != 10)
	if is_last and not winning_tens.is_empty():
		return winning_tens[0]
	return _cheapest(other_winners if not other_winners.is_empty() else winning)


func _cheapest(cards: Array) -> int:
	var pick: int = cards[0]
	for card: int in cards:
		if _cost(card) < _cost(pick):
			pick = card
	return pick


func _cost(card: int) -> int:
	return Card.rank(card) + (40 if Card.suit(card) == hukum else 0) + (20 if Card.rank(card) == 10 else 0)
