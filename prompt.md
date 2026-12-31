# Build a Modular Multiplayer Indian Card Game Platform in Godot

## 1. Project Goal

I want to build a mobile-first multiplayer Indian card game application using Godot.

The application should support multiple card games under one platform.

**First game to implement:** Mindi.

**Games planned for the future:**
- Mindi
- Kadi Tiri
- 2-3-5
- Kachuful

Do not build the application as a Mindi-only project. Design the architecture so that new card games can be added independently without rewriting the common application systems.

## 2. Game Selection

Create a common game-selection screen.

Players should be able to:
- See all available games.
- Select a game.
- View its basic information and rules.
- Create or join a table for that game.

Initially, only Mindi needs to be playable. Other games can appear as coming soon.

Each game should have its own:
- Rules and configuration.
- Gameplay logic.
- Card distribution and turn management.
- Scoring and winning conditions.
- UI components where required.

Shared systems should be reusable across all games.

## 3. Virtual Chip System

The application should use virtual casino-style chips for in-game table betting.

**Initial player balance: 10,000 chips.**

Requirements:
- Display the player's chip balance.
- Allow players to join tables with different betting limits.
- Allow the host to configure the table's minimum and maximum bet.
- Display the current table bet and pot.
- Deduct chips when a player places a bet.
- Distribute the pot according to the game's result and configured payout rules.
- Prevent betting more chips than the player owns.
- Handle players leaving or disconnecting during a hand.
- Keep chip transactions consistent and prevent duplicate rewards or deductions.

These are virtual entertainment chips only, not real-money gambling or cash-out credits.

Keep the chip and transaction systems independent of individual card games.

## 4. Table Creation and Configuration

Players should be able to create and join tables.

The host must be able to configure the table before starting.

Table configuration should include:

- Selected card game.
- Number of players supported by that game.
- Deck configuration (where supported).
- Game-specific rules.
- Betting limits.
- Starting bet.
- Private or public table.
- Optional password for private tables.

For Mindi, initially support:
- 4 players.
- 2 teams.
- 1-deck mode.
- 2-deck mode (custom variant).
- Hide Hukum mode.
- Cut Hukum mode.

Only show configuration options supported by the selected game.

The host should be able to start the game once all required seats are filled and players are ready.

## 5. Multiplayer Networking

### Initial version: Wi-Fi LAN multiplayer

The first release should support multiplayer over the same local Wi-Fi network.

Requirements:
- One player creates a table and becomes the host.
- Other players can discover and join the host's table.
- Provide a manual IP address option as a fallback.
- Show available tables and their player count.
- Support joining and leaving a lobby.
- Show player names, seats and ready status.
- Start the match when the host confirms all players are ready.

Use an authoritative host/server architecture.

The host should control:
- Card shuffling and dealing.
- Player turns.
- Valid card moves.
- Hukum selection.
- Trick resolution.
- Scoring.
- Chip deductions and payouts.
- Final game results.

Other clients should only send player actions and display the server-confirmed game state.

Do not trust clients to decide their own cards, scores or rewards.

### Future version: Online multiplayer

Design networking so that LAN and future online multiplayer can share the same gameplay logic.

Do not tightly couple game rules to the LAN networking implementation.

Keep a clean separation between:
- Game logic.
- Network transport.
- Player identity.
- Lobby and matchmaking.
- Persistent player data.
- Chip transactions.

Future online mode should be able to replace the LAN host with a dedicated authoritative server without rewriting the individual card games.

## 6. Mindi — First Playable Game

Implement Mindi as the first complete game.

Requirements:
- Four players.
- Two teams.
- Partners sit opposite each other.
- One-deck and two-deck configurations.
- Hide Hukum and Cut Hukum.
- Correct dealing and turn order.
- Follow-suit validation.
- Trump/Hukum handling.
- Trick winner calculation.
- Captured 10 tracking.
- Hand-winning conditions.
- Tie handling.
- Match results.

Keep Mindi's rules in its own module. Do not put Mindi-specific rules into shared platform systems.

Use a configurable ruleset so that regional rule variations can be supported later.

Do not invent or silently change rules. Clearly identify uncertain rules before implementing them.

## 7. Mobile UI/UX

The entire application should be designed primarily for mobile phones.

Design requirements:
- landscape orientation by default.
- Clean, modern card-game interface.
- Large touch-friendly buttons.
- Readable card faces.
- Smooth card animations.
- Clear player positions and turn indicators.
- Visible chip balance and betting information.
- Responsive layout for different mobile screen sizes.
- Avoid desktop-style layouts and unnecessary panels.

Important screens:

1. Main home screen.
2. Game selection screen.
3. Player profile and chip balance.
4. Create table screen.
5. Join table screen.
6. Table lobby.
7. Mindi gameplay screen.
8. Betting interface.
9. Match result screen.
10. Settings screen.

Keep the design visually consistent throughout the application.

## 8. Project Architecture

Use a modular architecture.

Suggested separation:

- Core: Application lifecycle and shared systems.
- Games: Independent game implementations.
- Cards: Card models, suits, ranks and deck operations.
- Multiplayer: Network connections and synchronization.
- Lobby: Table creation, joining and player management.
- Chips: Virtual currency, betting and transactions.
- UI: Reusable mobile interface components.
- Player: Profiles and player state.
- Persistence: Saving player data and match history.

Do not create one giant script responsible for everything.

Use clean Godot scenes, scripts, resources and signals.

Keep game-specific logic separate from reusable platform logic.

## 9. Important Development Instructions

Before writing code:

1. Inspect the existing project structure.
2. Propose the complete architecture.
3. Explain the responsibility of each module.
4. Explain the LAN networking flow.
5. Explain how future online networking will fit into the architecture.
6. Explain how new card games will be registered and added.
7. Identify technical risks and missing decisions.

Then implement the project in small, testable phases.

Do not generate the entire application in one step.

After each phase:
- Explain what was implemented.
- List the scenes and scripts created.
- Explain how to test it.
- Identify any incomplete functionality.

Prioritize working multiplayer gameplay over decorative UI.

## 10. Development Phases

**Phase 1:** Core application structure, game selection and mobile navigation.

**Phase 2:** Player profiles and virtual chip system.

**Phase 3:** Table creation, configuration and lobby.

**Phase 4:** Wi-Fi LAN networking and player discovery.

**Phase 5:** Complete Mindi gameplay with one deck and Hide/Cut modes.

**Phase 6:** Betting, chip settlement and match results.

**Phase 7:** Two-deck Mindi mode.

**Phase 8:** Testing, reconnect handling, edge cases and mobile optimization.

**Phase 9:** Prepare the architecture for future online multiplayer and additional card games.

Do not start Phase 2 until Phase 1 has been tested. Continue incrementally.