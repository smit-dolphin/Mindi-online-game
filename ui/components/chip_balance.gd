extends PanelContainer
## The player's current chips. Updates itself.

const CHIP := preload("res://ui/art/chip_club_gold.png")


func _ready() -> void:
	Chips.changed.connect(_refresh)
	_refresh()


func _refresh() -> void:
	%Amount.text = ChipFormat.amount(Chips.wallet.balance)


func _draw() -> void:
	Art.draw_fitted(self, CHIP, Rect2(-44, size.y / 2.0 - 72, 144, 144))
