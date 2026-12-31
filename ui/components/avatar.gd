@tool
class_name Avatar
extends Control
## Glossy ball with the first letter of the player's name, in a metal ring.

const COLORS: Array[Color] = [
	Color("b5402c"), Color("2f6fc0"), Color("2a7d55"), Color("8447ae"),
	Color("a8671c"), Color("1b7f8c"), Color("a83a70"), Color("566975"),
]
const RING := preload("res://ui/art/seat_frame.png")
const BOT := preload("res://ui/art/icon_bot.png")

@export var avatar: int = 0:
	set(value):
		avatar = value
		queue_redraw()
@export var player_name: String = "":
	set(value):
		player_name = value
		queue_redraw()
@export var is_bot: bool = false:
	set(value):
		is_bot = value
		queue_redraw()
@export var has_ring: bool = true

static var _gloss: GradientTexture2D
static var _shade: GradientTexture2D


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		queue_redraw()


static func _round_gradient(from: Color, to: Color, middle: Vector2, radius: float) -> GradientTexture2D:
	var picture := GradientTexture2D.new()
	picture.width = 128
	picture.height = 128
	picture.fill = GradientTexture2D.FILL_RADIAL
	picture.fill_from = middle
	picture.fill_to = middle + Vector2(radius, 0)
	picture.gradient = Gradient.new()
	picture.gradient.set_color(0, from)
	picture.gradient.set_color(1, to)
	return picture


func _draw() -> void:
	var c := size / 2.0
	var full := minf(size.x, size.y) / 2.0
	var r := full * 0.84 if has_ring else full - 1.0
	if r <= 0.0:
		return
	if _gloss == null:
		_gloss = _round_gradient(Color(1, 1, 1, 0.6), Color(1, 1, 1, 0), Vector2(0.34, 0.24), 0.4)
		_shade = _round_gradient(Color(0, 0, 0, 0), Color(0, 0, 0, 0.42), Vector2(0.5, 0.4), 0.62)
	draw_texture_rect(preload("res://ui/art/shadow.png"), Rect2(c.x - full, c.y + full * 0.62, full * 2.0, full * 0.62), false)
	var color := Color("3a4a52") if is_bot else COLORS[posmod(avatar, COLORS.size())]
	draw_circle(c, r, color, true, -1.0, true)
	# Drawn as round pictures: a square one would show at the corners.
	for layer: Texture2D in [_shade, _gloss]:
		_draw_disc(layer, c, r - 0.5)
	if is_bot:
		Art.draw_fitted(self, BOT, Rect2(c - Vector2(r, r) * 0.74, Vector2(r, r) * 1.48))
	else:
		var font := get_theme_font(&"font", &"GoldText")
		var font_size := maxi(1, int(r * 1.08))
		var baseline := c.y + font_size * 0.33
		for shadow in [true, false]:
			draw_string(font, Vector2(c.x - r, baseline + (r * 0.06 if shadow else 0.0)), player_name.left(1).to_upper(),
					HORIZONTAL_ALIGNMENT_CENTER, r * 2.0, font_size, Color(0, 0, 0, 0.4) if shadow else Color.WHITE)
	if has_ring:
		draw_texture_rect(RING, Rect2(c - Vector2(full, full), Vector2(full, full) * 2.0), false)


func _draw_disc(picture: Texture2D, c: Vector2, r: float) -> void:
	var points := PackedVector2Array()
	var uvs := PackedVector2Array()
	for i in 48:
		var direction := Vector2.from_angle(TAU * i / 48.0)
		points.append(c + direction * r)
		uvs.append(Vector2(0.5, 0.5) + direction * 0.5)
	draw_colored_polygon(points, Color.WHITE, uvs, picture)
