# Mindi Rules

Source: `engine.js` from the "Tash Adda" artifact (prototype). This file records the rules exactly as that engine implements them, so we can port to GDScript and keep behaviour identical. Items marked **[Variant]** are regional choices worth making configurable.

Scope: Mindi Kot (Mendikot / Dehla Pakad) first. Other games in the engine (2-3-5, Kachuful) are summarised in the last section.

---

## 1. Cards

- Card id = `deck*52 + suit*13 + (rank-2)`.
- Suits: `0 Spade (Kali)`, `1 Heart (Lal)`, `2 Club (Fulli)`, `3 Diamond (Chokat)`.
- Rank 2..14, Ace high (`11 J, 12 Q, 13 K, 14 A`).
- Helpers: `suit(c) = floor((c % 52) / 13)`, `rank(c) = (c % 52) % 13 + 2`.
- A "mindi" is any card with rank 10.

## 2. Setup

Play goes **clockwise**: seat `(i + 1) % n` sits to the left of seat `i`, so on screen the next player is on your left.

| Item | Rule |
|---|---|
| Players `n` | 4 or more (partners sit alternately: even seats = team 0, odd seats = team 1) |
| Decks `d` | 1 or 2 |
| Deck | `52 * d` cards |
| Even split | While `deck size % n != 0`, drop twos until it divides evenly |
| Drop order | 2♣, 2♦, 2♥, 2♠ (taken from the last deck first, 4 twos per deck) |
| Deal | Whole deck split evenly: `per = deckSize / n` cards each, dealt in one go |
| Dealer | Random at game start |
| First leader / first turn | Player after the dealer: `(dealer + 1) % n` |
| Tens in deck | `tensIn = count of rank-10 cards` (4 with one deck, 8 with two) |

## 3. Game state phases

`lobby → hide → trump → bid → play → trickEnd → roundEnd → over`

Mindi Kot uses: `hide` (band only), `trump` (pick only), `play`, `trickEnd`, `roundEnd`. Mindi has no fixed number of rounds, so it never reaches `over` on its own.

## 4. Hukum (trump) modes

`S.hm` selects the mode. Default is `cut`.

| Mode | Name | How hukum is set |
|---|---|---|
| `cut` | Cut hukum (Katte) | No trump at the start. The first player who cannot follow suit plays any card, and that card's suit becomes hukum. |
| `band` | Band hukum (Hide) | The player after the dealer puts one of their **first five cards** face down. Its suit is hukum, opened when a player who cannot follow suit asks. |
| `pick` | Pick hukum | The player after the dealer names a suit from their **first five cards** (must hold at least one card of that suit among them), then leads. |
| `open` | Open hukum | One card is drawn at random from the deck before play. Its suit is hukum, visible to all. |

### Band hukum details
- During the hide phase only the first five cards of each hand are shown. The rest appear once the hukum is hidden. Bots also look at only those five.
- Hide phase: the chooser removes the card from their hand; it is stored as `S.hid`, chooser seat as `S.hc`.
- Only a card from the chooser's first five may be hidden.
- Open phase: a player may **ask to open** (`open` action) only when:
  - mode is band, a hidden card exists, it is their turn in `play`, **and**
  - they have **no card of the led suit** and a trick is in progress; **or** they hold no cards (the chooser's last trick).
- On opening: `hukum = suit(hidden card)`, the card returns to the chooser's hand, `S.hid = -1`.
- **Must-trump rule after opening:** if the opener holds any hukum card, they must play one (`S.mt = seat`). Otherwise unrestricted.
- The round cannot end while the hidden card is unopened (`S.hid >= 0` keeps the round alive).

## 5. Playing a trick

- Leader plays any card. Others play in order `(turn + 1) % n`.
- **Follow suit:** if you hold the led suit you must play it. If not, you may play anything.
- **Must-trump (band):** see above, overrides the normal rule for the opener.
- **Cut hukum:** in `cut` mode, when hukum is unset, a trick has more than one card, and a player plays a different suit from the led suit, that card's suit becomes hukum immediately (a note is shown).
- **Winner of the trick:**
  - A card beats another if it is the same suit and a higher rank, or it is hukum and the other is not.
  - Equal cards (second deck): **the first played wins**.
  - If no hukum yet, only the led suit can win.
- When `n` cards are on the table, phase becomes `trickEnd`. The system then sends `resolve`:
  - Winner captures all the cards in the trick.
  - Each captured 10 adds 1 to `tens[winnerSeat % 2]` (team tens).
  - Winner's trick count `tw[winner]` goes up by 1.
  - Winner leads the next trick.
- Round ends when all hands are empty and no hidden card remains.

## 6. Round scoring (Mindi Kot)

Let `t = [tens team0, tens team1]` and `k = [tricks team0, tricks team1]`.

1. **Winner `w`:** the team with more tens. If tens are tied (e.g. 2-2), the team with more tricks. If both tied, no winner (`w = -1`, a draw).
2. **Kot (Mendikot):** winner took **all** the tens (`t[w] == t[0] + t[1]`). Multiplier **×2**.
3. **Whitewash:** winner took **all** the tricks (`k[w] == total tricks`). Multiplier **×3**. This takes priority over Kot.
4. Otherwise multiplier **×1**.
5. Team score: `sc[w] += mult`. A draw scores nothing.
6. Coins per seat: `(seat on winning team ? +1 : -1) * boot`. A draw gives 0.

The multiplier applies to the score only. Each player must hold **the bet** to be dealt in, and never loses more than that.

Result object `res = { w, kot, white, k, mult, coin[] }`.

## 7. Dealer rotation (next round)

**[Variant]** The dealer is always from the losing side.

Let `dt = dealer % 2` (dealer's team).

| Situation | Next dealer |
|---|---|
| Draw (`w = -1`) | Same dealer |
| Dealer's team **won** (`w == dt`) | Next player `(dealer + 1) % n` (passes to the opponents) |
| Dealer's team **lost** and it was a whitewash | Dealer's partner `(dealer + 2) % n` |
| Dealer's team **lost** (no whitewash) | Same dealer deals again |

## 8. Actions (what a player can send)

All state changes go through `act(S, seat, action)` which returns `true`/`false` (invalid moves are rejected).

| Action | Fields | Allowed when |
|---|---|---|
| `trump` | `s` suit 0-3 | Phase `trump`, your turn, you hold that suit in your first five |
| `hide` | `c` card | Phase `hide`, your turn, card is in your first five |
| `open` | none | `canOpen` is true (see 4) |
| `play` | `c` card | Card is in `legal(S, seat)` |
| `resolve` | seat `-1` | Phase `trickEnd` (system only) |
| `next` | seat `-1` | Phase `roundEnd` (system only) |

`legal(S, seat)`:
1. Not `play` phase, or not your turn → none.
2. If you are the must-trump seat and hold hukum → only hukum cards.
3. If leading → whole hand.
4. If you hold the led suit → only that suit; else whole hand.

## 9. Bot behaviour (Mindi Kot)

Heuristic cost per card: `rank + (hukum ? 40 : 0) + (a ten ? 20 : 0)`. Bots play the **lowest-cost** card when they just want to throw, and avoid wasting tens or hukum.

**Hukum setup**
- `trump` (pick): score each suit using only the first five cards (`2 + (rank-7)/4` per card), name the highest.
- `hide` (band): from the first five, hide the card whose suit is the **longest/strongest** in the full hand (honours count extra); ties prefer the lower rank.

**Opening band hukum:** with an empty hand always open. Otherwise open only if the current winner is an opponent **and** a ten is in play or in the bot's hand. The chooser always does this, others do it 75% of the time.

**Leading**
- Lead an off-hukum Ace if held, otherwise the lowest-cost card.

**Following**
- Partner is currently winning:
  - Give them a ten if the bot is last to play or the partner's card is strong (K/A or hukum).
  - Otherwise play the lowest card that does not need to win.
- Opponent is winning and the bot can win:
  - If last to play and it can win with a ten, play the ten.
  - Otherwise win with the cheapest non-ten card (or cheapest winner).
- Cannot win → throw the lowest-cost card.
- In `cut` mode with no hukum yet, an off-suit card is treated as winning because it would set hukum.

## 10. Porting notes (for the Godot version)

- Keep the engine pure: no scene, node or timer references. Input is a state dictionary plus an action; output is the changed state.
- The state holds every hand. In multiplayer, the server must send each client only its own hand and the public data (trick, hukum, counts, tens captured).
- Use a seeded or secure RNG on the server for shuffling, not a plain `randf()`.
- Make the **[Variant]** items configurable: hukum mode, dealer rotation, kot and whitewash multipliers, tie rule, who leads first.

## 11. Other games in the same engine (summary only)

**2-3-5 (Do Teen Paanch)**
- 3 players, 30 cards: ranks 8 to Ace in every suit, plus 7♠ and 7♥.
- Targets per round: dealer 2, player after dealer 5, third player 3.
- Hukum is chosen in the `trump` phase. Round score is `tricks - target`. 6 rounds.

**Kachuful (Judgement)**
- 3 to 6 players. Cards per round fall from `min(7, floor(52*d/n))` down to 1.
- Hukum rotates: Spade, Diamond, Club, Heart.
- Each player bids tricks. The last bidder may not make the total bids equal the cards dealt.
- Score is `10 + tricks` if the bid is exactly met, otherwise 0. Highest total after the last round wins the pot (`boot * n`).
