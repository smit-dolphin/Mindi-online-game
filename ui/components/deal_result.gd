class_name DealResult
extends Control
## Shown when a deal ends: the outcome, the chips won or lost, and the host's
## choice of the next bet.

signal next_pressed
signal end_pressed
signal bet_changed(bet: int)
signal refill_pressed
signal leave_pressed

const LOST := Color(0.36, 0.42, 0.46)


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
	show()


## problem explains why the next deal cannot start, or is empty.
func show_host_controls(steps: Array[int], bet: int, problem: String) -> void:
	%Buttons.show()
	%Waiting.hide()
	%NextBet.steps = steps
	%NextBet.value = bet
	%Problem.text = problem
	%Problem.visible = not problem.is_empty()
	%Next.disabled = not problem.is_empty()


func show_waiting() -> void:
	%Buttons.hide()
	%Problem.hide()
	%Waiting.show()


func show_refill(is_available: bool) -> void:
	%Refill.visible = is_available
