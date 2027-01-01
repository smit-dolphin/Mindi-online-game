class_name DealResult
extends Control
## Shown when a deal ends: the outcome, the chips won or lost, and the host's
## choice of the next bet.

signal next_pressed
signal end_pressed
signal bet_changed(bet: int)
signal refill_pressed
signal leave_pressed

## How long the table stays in view after the last trick. Tests set it to 0,
## which also leaves out the animation.
static var delay := 1.8

const LOST := Color(0.36, 0.42, 0.46)


var _entrance: Tween


func _ready() -> void:
	hide()
	%Next.pressed.connect(next_pressed.emit)
	%End.pressed.connect(end_pressed.emit)
	%NextBet.value_changed.connect(bet_changed.emit)
	%Refill.pressed.connect(refill_pressed.emit)
	%Leave.pressed.connect(leave_pressed.emit)


## result comes from GameTable.describe_result. chips is null when this player
## had no bet on the deal.
func show_result(result: Dictionary, chips: Variant) -> void:
	var won: bool = result.get("outcome", 0) > 0
	%Title.text = result["title"]
	%Details.text = result["details"]
	%Details.visible = not %Details.text.is_empty()
	# The entrance is still counting up to it.
	if _entrance == null or not _entrance.is_running():
		%Chips.text = "No bet" if chips == null else ChipFormat.signed(chips)
	%Cards.card_ids = PackedInt32Array(result.get("cards", []))
	%Cards.degrees_per_card = 11.0 if %Cards.card_ids.size() <= 4 else 7.0
	%Score.text = result.get("score", "")
	%Tricks.text = result.get("tricks", "")
	%TrickRow.visible = not %Tricks.text.is_empty()
	%Rays.visible = won
	%Shine.visible = won
	%Party.visible = won
	%Trophy.self_modulate = Color.WHITE if won else LOST
	if not visible:
		show()
		if delay > 0.0:
			_enter(chips)


func _enter(chips: Variant) -> void:
	if _entrance != null:
		_entrance.kill()
	for node: Control in [%Trophy, %Title, %Party]:
		node.pivot_offset = node.size / 2.0
	_entrance = create_tween().set_parallel()
	_entrance.tween_property(self, "modulate:a", 1.0, 0.35).from(0.0)
	_entrance.tween_property(%Trophy, "scale", Vector2.ONE, 0.6).from(Vector2(0.4, 0.4)) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_entrance.tween_property(%Party, "scale", Vector2.ONE, 0.7).from(Vector2(0.6, 0.6)) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if chips != null:
		%Chips.text = ChipFormat.signed(0)
		_entrance.tween_method(func(amount: int) -> void: %Chips.text = ChipFormat.signed(amount), 0, int(chips), 0.9) \
				.set_delay(0.5).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)


## problem explains why the next deal cannot start, or is empty.
func show_host_controls(steps: Array[int], bet: int, problem: String) -> void:
	%Buttons.show()
	%Waiting.hide()
	%NextBet.steps = steps
	%NextBet.value = bet
	%Problem.text = problem
	%Problem.visible = not problem.is_empty()
	%Next.disabled = not problem.is_empty()


func show_waiting(problem: String) -> void:
	%Buttons.hide()
	%Problem.text = problem
	%Problem.visible = not problem.is_empty()
	%Waiting.show()


func show_refill(is_available: bool) -> void:
	%Refill.visible = is_available
