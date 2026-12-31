class_name StepperRow
extends Container
## Minus and plus buttons that walk through a list of amounts. A scene may also
## have a %Label and a %Stack of chips that grows with the amount.

signal value_changed(value: int)

@export var label: String

var steps: Array[int] = []
var value: int:
	set(new_value):
		value = new_value
		%Value.text = ChipFormat.amount(value)
		%Minus.disabled = steps.is_empty() or value <= steps.front()
		%Plus.disabled = steps.is_empty() or value >= steps.back()
		if has_node(^"%Stack"):
			(%Stack as ChipStack).show_amount(value)


func _ready() -> void:
	if has_node(^"%Label"):
		%Label.text = label
	%Minus.pressed.connect(_step.bind(-1))
	%Plus.pressed.connect(_step.bind(1))


func _step(direction: int) -> void:
	value = steps[clampi(steps.find(value) + direction, 0, steps.size() - 1)]
	value_changed.emit(value)
