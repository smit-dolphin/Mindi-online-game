class_name Card
extends RefCounted
## Card ids shared by every game: deck * 52 + suit * 13 + (rank - 2).
## Ranks run 2..14 with the ace high.

enum Suit { SPADE, HEART, CLUB, DIAMOND }

const RANK_LABELS := {11: "J", 12: "Q", 13: "K", 14: "A"}


static func make(suit_id: int, rank_value: int, deck: int = 0) -> int:
	return deck * 52 + suit_id * 13 + rank_value - 2


static func suit(id: int) -> int:
	return (id % 52) / 13


static func rank(id: int) -> int:
	return (id % 52) % 13 + 2


static func rank_label(id: int) -> String:
	return RANK_LABELS.get(rank(id), str(rank(id)))


static func is_red(id: int) -> bool:
	return suit(id) == Suit.HEART or suit(id) == Suit.DIAMOND
