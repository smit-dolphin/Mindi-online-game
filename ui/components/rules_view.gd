class_name RulesView
extends VBoxContainer
## The rules of one game: pictures first, if it has them, and the full text.

signal play_pressed

var _has_pictures := false


func _ready() -> void:
	%All.pressed.connect(func() -> void: _show_text(not %Tray.visible))
	%Play.pressed.connect(play_pressed.emit)


func show_game(game: GameDefinition, can_play: bool) -> void:
	_has_pictures = not game.guide_scene_path.is_empty()
	if _has_pictures and %Guide.get_child_count() == 0:
		%Guide.add_child((load(game.guide_scene_path) as PackedScene).instantiate())
	%Rules.text = "%s\n%s\n\n%s" % [game.tagline, game.players_text, game.rules_text]
	%Play.visible = can_play and game.playable
	%ComingSoon.visible = not game.playable
	%All.visible = _has_pictures
	_show_text(not _has_pictures)


func _show_text(on: bool) -> void:
	%Tray.visible = on
	%Guide.visible = not on
	%All.text = "Pictures" if on else "All rules"
