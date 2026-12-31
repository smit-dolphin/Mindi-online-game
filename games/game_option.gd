class_name GameOption
extends Resource
## One rule the host can choose when creating a table, such as the hukum mode.

@export var id: StringName
@export var label: String
## What the rules code receives, and the text shown for it. Same order.
@export var values: PackedStringArray
@export var value_labels: PackedStringArray
## What each value looks like, see OptionPicture. Same order.
@export var pictures: PackedStringArray
@export var default_index: int = 0


func default_value() -> String:
	return values[default_index]


func label_for(value: String) -> String:
	var index := values.find(value)
	return value_labels[index] if index >= 0 else ""
