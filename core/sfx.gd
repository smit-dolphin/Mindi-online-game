extends Node
## Autoload "Sfx": short sounds. Every button taps by itself.

const SOUNDS: Dictionary[StringName, AudioStream] = {
	&"tap": preload("res://ui/sounds/tap.wav"),
	&"card": preload("res://ui/sounds/card.wav"),
	&"turn": preload("res://ui/sounds/turn.wav"),
	&"chips": preload("res://ui/sounds/chips.wav"),
	&"win": preload("res://ui/sounds/win.wav"),
	&"lose": preload("res://ui/sounds/lose.wav"),
}
const VOICES := 4

var _players: Array[AudioStreamPlayer] = []
var _next := 0


func _ready() -> void:
	for i in VOICES:
		var player := AudioStreamPlayer.new()
		add_child(player)
		_players.append(player)
	get_tree().node_added.connect(_on_node_added)


func _exit_tree() -> void:
	for player in _players:
		player.stop()


func play(sound: StringName) -> void:
	# Without a screen there is nobody to hear it.
	if not Settings.is_on("sound") or DisplayServer.get_name() == "headless":
		return
	_players[_next].stream = SOUNDS[sound]
	_players[_next].play()
	_next = (_next + 1) % VOICES


func _on_node_added(node: Node) -> void:
	if node is BaseButton and not node.pressed.is_connected(_tap):
		node.pressed.connect(_tap)


func _tap() -> void:
	play(&"tap")
