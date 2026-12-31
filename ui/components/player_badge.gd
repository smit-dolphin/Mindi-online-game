class_name PlayerBadge
extends Control
## A player at the table: avatar, turn timer ring, name and the cards they hold.

const RING_NORMAL := Color("7fe3d8")
const RING_HURRY := Color("ff7a55")
const HURRY_BELOW := 0.33

var diameter := 180.0:
	set(value):
		diameter = value
		size = Vector2(value, value + 40.0)
		_arrange()
## Where the held cards appear, from the middle of the avatar.
var backs_offset := Vector2.ZERO:
	set(value):
		backs_offset = value
		_arrange()

var _fraction := 0.0
var _name := ""


func _ready() -> void:
	%Ring.draw.connect(_draw_ring)
	diameter = diameter


## The label may be "You"; the avatar always shows the real initial.
func show_player(label: String, player_name: String, avatar: int, is_bot: bool, is_dealer: bool) -> void:
	%Avatar.player_name = player_name
	%Avatar.avatar = avatar
	%Avatar.is_bot = is_bot
	%Dealer.visible = is_dealer
	if label != _name:
		_name = label
		_arrange()


func show_backs(count: int) -> void:
	%Backs.count = count


## 1 is a full turn left, 0 hides the ring.
func set_time_left(fraction: float) -> void:
	# In small steps: redrawing on every frame would only use up the battery.
	fraction = snappedf(fraction, 0.005)
	if fraction != _fraction:
		_fraction = fraction
		%Ring.queue_redraw()


## Hidden when negative.
func set_seconds(seconds: int) -> void:
	%Seconds.visible = seconds >= 0
	if %Seconds.visible and %Seconds.text != str(seconds):
		%Seconds.text = str(seconds)


## Where cards come from and go to, in global coordinates.
func card_anchor() -> Vector2:
	return %Avatar.get_global_rect().get_center()


func _arrange() -> void:
	if not is_node_ready():
		return
	var whole := Vector2(diameter, diameter)
	%Avatar.size = whole
	%Ring.size = whole
	%Backs.position = whole / 2.0 + backs_offset
	%Dealer.position = Vector2(diameter - 42.0, diameter - 122.0)
	%Seconds.position = Vector2(diameter - 62.0, -16.0)
	%Name.show_text(_name, Vector2(diameter / 2.0, diameter - 38.0), 250.0)


func _draw_ring() -> void:
	if _fraction <= 0.0:
		return
	var ring: Control = %Ring
	var c := ring.size / 2.0
	var color := RING_HURRY if _fraction < HURRY_BELOW else RING_NORMAL
	ring.draw_arc(c, c.x + 6.0, 0.0, TAU, 64, Color(color, 0.22), 22.0, true)
	ring.draw_arc(c, c.x + 5.0, 0.0, TAU, 64, Color("071214"), 15.0, true)
	ring.draw_arc(c, c.x + 5.0, -PI / 2.0, -PI / 2.0 + TAU * _fraction, 64, color, 13.0, true)
