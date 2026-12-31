class_name Deck
extends RefCounted


static func standard(decks: int = 1) -> Array[int]:
	var cards: Array[int] = []
	for id in 52 * decks:
		cards.append(id)
	return cards


static func shuffle(cards: Array[int], rng: RandomNumberGenerator) -> void:
	for i in range(cards.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var card := cards[i]
		cards[i] = cards[j]
		cards[j] = card


## A generator whose shuffles cannot be guessed from the time of day.
static func secure_rng() -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = Crypto.new().generate_random_bytes(8).decode_s64(0)
	return rng
