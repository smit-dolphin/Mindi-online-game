class_name AppScreen
extends Control
## Base class for every full screen. Nav sets params before _ready runs.

## The room drawn behind this screen, see Backdrop.
@export_enum("stage", "felt", "table") var backdrop: String = "stage"

var params: Dictionary = {}


## Return true when the screen dealt with "back" itself, for example by asking
## for confirmation first.
func handle_back() -> bool:
	return false
