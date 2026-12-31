class_name GameDefinition
extends Resource
## What the platform needs to know to list a game. One .tres per game.
## Rules logic never goes here: it lives in the game's own folder.

@export var id: StringName
@export var title: String
@export var tagline: String
## Shown as text because some games allow a range, or are not settled yet.
@export var players_text: String
## BBCode.
@export_multiline var rules_text: String
@export var logo: Texture2D
## False shows the game as "Coming soon" and blocks table creation.
@export var playable: bool = false

@export_group("Table")
@export var seats_min: int = 4
@export var seats_max: int = 4
## 0 when everyone plays alone. Otherwise seat % team_count is the team.
@export var team_count: int = 0
## The most a player can lose in one deal, as a multiple of the bet.
@export var max_bet_multiplier: int = 1
@export var options: Array[GameOption]

@export_group("Play")
## Paths, not references, so listing the games does not load them all.
## A GameRules script and a scene whose root extends GameTable.
@export_file("*.gd") var rules_path: String
@export_file("*.tscn") var table_scene_path: String
## Optional: the rules as pictures.
@export_file("*.tscn") var guide_scene_path: String
