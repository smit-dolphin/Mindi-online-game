# Architecture

A landscape, mobile-first platform for Indian card games. Mindi is the first game. Requirements are in `prompt.md`, the table rules are in `RULES.md`, and the Mindi rules are in `mindi game engine.md`.

Orientation is **landscape**. This replaces the "portrait by default" line in `prompt.md`.

## Status

| Phase | Content | State |
|---|---|---|
| 1 | Core structure, game selection, navigation | Built |
| 2 | Player profile and chips | Built |
| 3 | Table creation, configuration, lobby | Built |
| 4 | Wi-Fi LAN networking and discovery | Built |
| 5 | Mindi, one deck, Hide and Cut Hukum | Built |
| 6 | Betting, settlement, results | Built, waiting for a test on two phones |
| 7 | Two-deck Mindi | Built, waiting for a test on phones |
| 8 | Reconnect, edge cases, optimisation | Built, waiting for a test on phones |
| 3D redesign | Every screen redrawn with the pictures in `assets/`, sounds, vibration, settings (0.10.0) | Built, waiting for a test on phones |
| 9 | Preparation for online play and more games | Next |

## Modules

| Folder | Responsibility | Must not know about |
|---|---|---|
| `core/` | App start, navigation, safe area, settings, sounds | Any specific game |
| `cards/` | Card ids, suits, ranks, later deck building and shuffling | Rules, UI |
| `games/` | Game registry, plus one folder per game with its definition, rules and table UI | Networking, wallet |
| `match/` | Turn clock, bots, and the base classes every game extends | Any specific game, networking |
| `ui/` | Theme and reusable components | Rules |
| `screens/` | One scene and script per screen | Rules |
| `player/` | Player id, name, avatar | Games |
| `chips/` | Wallet, ledger, escrow and payouts | Which game is being played |
| `persistence/` | Saving to `user://` | Everything else |
| `lobby/` | Table configuration, seats, ready state | Transport details |
| `multiplayer/` | Connections, discovery, messages | Rules |

Autoloads: `Settings` (sound, vibration, card look), `Sfx` (sounds), `Games` (the registry), `Player` (this phone's profile), `Chips` (this phone's wallet), `Table` (the table this phone is at) and `Nav` (the screen history).

## Look

- **Pictures:** the originals stay in `assets/` and are not shipped. `tools/prepare_art.py` makes the trimmed copies of the pictures in `ui/art/`, which is what the app uses. `tools/make_sounds.py` makes the sounds in `ui/sounds/`.
- **Rooms:** each screen names its background with `backdrop` ("stage", "felt" or "table"). `Backdrop` picks the version for a wide phone, a normal phone or a tablet.
- **Whole screen:** screens keep clear of notches. A `Cover` inside a screen fills everything, which is how things are placed on the table.
- **Buttons and panels:** all from `ui/theme/app_theme.tres`. `Button` is teal, `PrimaryButton` gold, plus `PillButton`, `RoundButton` and `IconButton`.
- **Pop-ups in a game** are parts of the game screen, not screens of their own. The table must stay open to receive what the host sends.
- **Fonts:** Baloo 2 and Mukta, both under the Open Font License (texts in `ui/fonts/`).

## Game rules

Each game's rules are one class extending `GameRules` (`match/game_rules.gd`), with no nodes, timers or networking. The main calls:

| Call | Purpose |
|---|---|
| `setup(options, seat_count, rng)` | Start a match with the host's table options |
| `start_deal()` | Shuffle and deal |
| `apply(seat, action)` | Carry out a move, or return false if it is illegal |
| `view_for(seat)` | Only what that seat may see. The only state that leaves the host |
| `bot_action(seat)` | A sensible legal move, for bots and for players out of time |

`MatchSession` (`match/match_session.gd`) runs any `GameRules`: the 30-second clock, bots, and the pause after each trick. `screens/game_screen` shows any table scene extending `GameTable`.

### Adding a game

1. Create `games/<name>/definition.tres` using `GameDefinition`.
2. Add its path to `DEFINITION_PATHS` in `games/game_registry.gd`. It now appears as "Coming soon".
3. Set `logo`, and fill in the "Table" fields: players, teams, highest bet multiple, and one `GameOption` per rule the host can choose, with a picture for each value (see `ui/components/option_picture.gd`). The create screen builds itself from these.
4. Add the rules class and the table scene to the same folder, and set `rules_path` and `table_scene_path`. A scene with the rules as pictures is optional (`guide_scene_path`).
5. Set `playable = true`.

## LAN flow

1. The host creates a table and starts a server (Godot's `ENetMultiplayerPeer`).
2. A phone on the Join screen asks the whole network "which tables exist?" once a second. Hosts answer that phone directly with the table name, game, seats taken, port and whether there is a password.
3. Tables that stop answering leave the list after 3.5 seconds. Joining by typing the host's address is hidden for now.
4. A client connects and sends its protocol version, player id, secret key, name, chips and password. The key proves a returning player is the same one, so nobody can take over a seat. The host accepts it or gives a reason for refusing.
5. The host sends lobby updates. It can start once every seat is filled and ready.
6. In play, a client sends an action. The host validates it, applies it, and sends each player their own view.
7. The host's own player uses the same path as everyone else, so there is only one code path.

## Table rules

These come from `RULES.md` and apply to every game, so they live in the shared table session, not in a game's rules.

| Rule | How it will work | Phase |
|---|---|---|
| 30 seconds per turn | The host runs the clock. Phones only display it | 5 |
| Time runs out | The host plays a valid move for that player, chosen by the game's bot. This also covers choosing or hiding hukum | 5 |
| Two turns missed in a row | A bot plays, and the player counts as away until they tap "I'm back" | 8 |
| Player closes the game | A bot takes the seat and play continues. The player can come back to the same seat | 5, 8 |
| Host closes mid-game | Everyone leaves the table and gets their bet back. The table is gone with its host, so players land on the Join table screen | 6 |
| Host removes a player | The lobby lists everyone who joined, with a Remove button for the host. The freed seat opens for someone else, and the removed player cannot rejoin that table | 3 and 4 |

### Lost connections

| What happens | What the players see |
|---|---|
| A player's Wi-Fi drops | A bot sits in after about 8 seconds. Their phone stays at the table, shows "Connection lost" and tries again for 30 seconds, then takes the seat back |
| A player's phone was asleep or in a call | It connects again as soon as the app is open |
| The host's phone was asleep | The others wait up to 30 seconds. The turn clock does not run meanwhile, and bots give players 4 seconds to return |
| The host's Wi-Fi drops | The host's game pauses. After 30 seconds, or after sleeping that long, the deal is cancelled, bets are returned and the host is back in the lobby |
| The host closes the table | Everyone is told at once and running bets are returned |
| The host's app crashes | After about 40 seconds players leave the table, and the bet is checked as below |

`ClientSession` does the reconnecting, `Table` handles the phone going to sleep, and `MatchSession` stops the clock.

### When reconnecting fails, or a player leaves during a deal

A phone cannot tell whether the host closed the table or its own Wi-Fi dropped, so the bet stays held and the app asks the table (`lobby/bet_collector.gd`):

| Answer | What happens to the bet |
|---|---|
| The deal has finished | A loss is paid. After a win only the bet comes back |
| The deal is still running | Stays in. The Join table screen offers "Return to game" |
| The table is gone (three tries, about 10 seconds) | Refunded |
| This phone has no network | Stays held until it does |

This also works after the app was closed and opened again. A host's own bet is refunded at the next launch, because the table is gone with it.

## Public and private tables

| Table | In the Wi-Fi list | To join |
|---|---|---|
| Public | Yes | Tap it |
| Private (password required) | Yes, with a lock | Enter the password |

## Network code

| File in `multiplayer/` | Job | Reused online |
|---|---|---|
| `transport.gd` | Sends messages over any Godot network peer | Yes |
| `protocol.gd` | Message names and the protocol version | Yes |
| `host_session.gd` | Host side: who is connected, checks every request | Yes, on the server |
| `client_session.gd` | Player side: shows what the host sends | Yes |
| `lan_network.gd` | Ports, Wi-Fi addresses, ENet setup | No |
| `lan_responder.gd`, `lan_scanner.gd` | Finding tables on the Wi-Fi | No |

Ports are UDP 45870 to 45873 for tables and 45880 to 45883 for discovery. A lost phone is noticed within about 8 seconds.

## Online later

The table session (lobby, rules, chips) only sees "a message from this player" and "send this to that player". Moving online means:

- running the same session code in a headless Godot build on a server
- replacing ENet with `WebSocketMultiplayerPeer`
- replacing UDP discovery with a matchmaking service
- replacing the locally saved wallet with a server ledger and real accounts

The game rules do not change.

## Chips

- A new player starts with 10,000 chips. They are for play only, with no purchase or cash-out.
- Before each deal the host sets one equal bet within the table limits. It is held from each player until the deal ends, and is the most they can lose.
- After the deal the losers pay their bets to the winners. A Kot or Whitewash gives extra score points, never extra chips. A draw returns everything.
- The rules class only reports bets won or lost per seat (`chip_results`). `match/deal_bets.gd` turns that into chips for any game, and refunds everyone if the numbers do not add up to zero.
- Every bet has an id (`match/deal`). Holding or settling the same id twice does nothing, so repeated messages cannot move chips twice.
- Each player's phone checks that a bet is within the limits it agreed to when joining.
- **Away when the deal ends** (closed the app, left, lost contact, or missed two turns in a row): a loss is paid as usual, but a win only returns the bet. The winnings go to the partner who stayed. Back before the end means nothing changes. If no partner with a bet stayed, nobody gets them.
- Bots never bet. The winners share what the losers paid, so no chips appear or vanish. If one side has only bots, nobody bets on that deal. A player who left bets on no further deals.

## Risks

- **LAN trust:** the host's phone holds every hand and each phone stores its own balance. A modified app could cheat. This is acceptable among friends, but LAN balances must never carry over to online play.
- **Host leaves:** the table ends and bets are refunded (see Table rules).
- **Phone in background:** Android and iOS may suspend the app and drop the connection, so reconnecting matters.
- **Routers:** guest Wi-Fi often blocks phones from seeing each other. A phone hotspot is the usual workaround.
- **Permissions:** Android needs network permissions in the export preset. iOS shows a local network prompt, and broadcast discovery needs an entitlement from Apple.

## Decisions needed

The default is what will be built unless you choose otherwise.

### Before Phase 5 (Mindi rules)

| # | Question | Default |
|---|---|---|
| 1 | Which way does play go round the table? | **Decided:** clockwise, to the left |
| 2 | Cut Hukum: does the first off-suit card always set hukum? | **Built as:** yes, always |
| 3 | Hide Hukum: must the player who opens it play a hukum card? | **Built as:** yes, if they have one |
| 4 | Hide Hukum: who hides the card, and from which cards? | **Built as:** player after the dealer, from their first five |
| 5 | Who deals next? | **Built as:** losing side, as in `mindi game engine.md` |

### Before Phase 6 (betting)

| # | Question | Default |
|---|---|---|
| 6 | When do players bet? | **Built as:** one equal bet per player before each deal, set by the host within the table limits |
| 7 | Do Kot (x2) and Whitewash (x3) multiply the chips? | **Decided:** no. They only multiply the score, so nobody loses more than their bet |
| 8 | What happens on a full draw? | **Built as:** everyone is refunded |
| 9 | What happens when a player disconnects? | **Decided:** a bot takes over at once. The player can rejoin and take the seat back. Away at the end: no winnings, they go to the partner |
| 10 | What happens when chips run out? | Free refill to 10,000 when below 1,000 with no open bets |

### Before Phase 7 (two decks)

| # | Question | Default |
|---|---|---|
| 11 | Two identical cards in one trick: which wins? | **Built as:** the first one played |
| 12 | Tens split 4-4? | **Built as:** more tricks wins; if those are level too, it is a draw |

### Any time

| # | Question | Default |
|---|---|---|
| 13 | What is the app called? | **Decided for now:** "Card Games" |
| 14 | How many players for Kadi Tiri, and which rules? | Undecided |

## Testing

```
godot --headless --path . res://tests/phase1_test.tscn
godot --headless --path . res://tests/phase2_test.tscn
godot --headless --path . res://tests/phase3_test.tscn
godot --headless --path . res://tests/phase4_test.tscn
godot --headless --path . res://tests/phase5_test.tscn
godot --headless --path . res://tests/phase6_test.tscn
godot --headless --path . res://tests/phase7_test.tscn
godot --headless --path . res://tests/phase8_test.tscn
```

Exit code 0 means every check passed. Run the Phase 4 test with no other copy of the game open on the network.

To run several players on one computer, start extra copies with `-- --profile=2`, `-- --profile=3` and so on. Each gets its own name, chips and saves (debug builds only). Open the project in the editor once first, so Godot registers the script classes.
