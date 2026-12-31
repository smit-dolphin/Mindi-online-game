class_name Countdown
extends Control
## Covers the table while a game is about to start, and keeps taps off it. The
## host starts the count once every phone shows the game, so all count together.

var _ends_at := 0
var _shown := 0


func _ready() -> void:
	hide()
	set_process(false)


## While waiting for the other phones there are no numbers yet.
func run(msec: int, waiting: bool = false) -> void:
	_ends_at = Time.get_ticks_msec() + msec
	show()
	set_process(not waiting)
	if waiting:
		_shown = 0
		%Number.text = "..."
	else:
		_process(0.0)


func _process(_delta: float) -> void:
	var left := _ends_at - Time.get_ticks_msec()
	if left <= 0:
		_shown = 0
		hide()
		set_process(false)
		return
	var number := ceili(left / 1000.0)
	if number != _shown:
		_shown = number
		%Number.text = str(number)
