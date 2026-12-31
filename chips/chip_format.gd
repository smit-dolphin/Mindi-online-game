class_name ChipFormat
extends RefCounted


## Indian digit grouping: 10,000 then 1,00,000.
static func amount(value: int) -> String:
	var digits := str(absi(value))
	var text := digits.right(3)
	digits = digits.left(-3)
	while not digits.is_empty():
		text = digits.right(2) + "," + text
		digits = digits.left(-2)
	return ("-" if value < 0 else "") + text


static func signed(value: int) -> String:
	return ("+" if value > 0 else "") + amount(value)
