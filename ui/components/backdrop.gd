class_name Backdrop
extends TextureRect
## The 3D room behind a screen. Tables have a version for wide phones, normal
## phones and tablets, so that they are not squashed.

const SHAPES: Dictionary[String, float] = {"20x9": 2.23, "16x9": 1.778, "4x3": 1.333}

var _room := ""


func _ready() -> void:
	expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(_refresh)


## "stage", "felt" or "table".
func show_room(room: String) -> void:
	_room = room
	_refresh()


func _refresh() -> void:
	if _room.is_empty() or size.y <= 0.0:
		return
	var file := _room
	if _room == "stage":
		stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	else:
		stretch_mode = TextureRect.STRETCH_SCALE
		var best := ""
		for shape in SHAPES:
			if best.is_empty() or absf(SHAPES[shape] - size.aspect()) < absf(SHAPES[best] - size.aspect()):
				best = shape
		file += "_" + best
	var path := "res://ui/art/%s.webp" % file
	if texture == null or texture.resource_path != path:
		texture = load(path)
