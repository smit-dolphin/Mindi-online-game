class_name OptionPicker
extends VBoxContainer
## One setting of a game, chosen by tapping a picture.

signal selected(index: int)

var _group := ButtonGroup.new()


func setup(label: String, pictures: PackedStringArray, labels: PackedStringArray, selected_index: int) -> void:
	add_theme_constant_override(&"separation", 26)
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var heading := Label.new()
	heading.theme_type_variation = &"StrongLabel"
	heading.text = label
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(heading)
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 48)
	add_child(row)
	for i in labels.size():
		var choice := PictureChoice.new()
		choice.setup(pictures[i] if i < pictures.size() else labels[i], labels[i])
		choice.button_group = _group
		row.add_child(choice)
		choice.button_pressed = i == selected_index
		choice.pressed.connect(selected.emit.bind(i))
