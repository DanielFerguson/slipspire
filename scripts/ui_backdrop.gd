@tool
class_name SlipspireBackdrop
extends Control

## A lightweight, code-drawn foundation shared by every app screen. Generated
## portrait atmospheres layer above it where required, while this deterministic
## fallback keeps safe areas and transitions in one visual system.

const TOP_COLOR := Color("071521")
const BOTTOM_COLOR := Color("04101a")
const TEAL := Color("25d9c0")
const PERIWINKLE := Color("776cff")
const ICE_BLUE := Color("70cfff")

const FLECKS := [
	Vector2(0.08, 0.14), Vector2(0.18, 0.32), Vector2(0.31, 0.09),
	Vector2(0.43, 0.24), Vector2(0.57, 0.12), Vector2(0.71, 0.29),
	Vector2(0.88, 0.17), Vector2(0.12, 0.66), Vector2(0.25, 0.83),
	Vector2(0.41, 0.72), Vector2(0.62, 0.88), Vector2(0.76, 0.68),
	Vector2(0.93, 0.79),
]


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		queue_redraw()


func _draw() -> void:
	if size.x <= 0.0 or size.y <= 0.0:
		return

	_draw_vertical_gradient()
	_draw_soft_glow(Vector2(size.x * 0.12, size.y * 0.12), size.x * 0.72, TEAL, 0.085)
	_draw_soft_glow(Vector2(size.x * 0.96, size.y * 0.38), size.x * 0.82, PERIWINKLE, 0.075)
	_draw_soft_glow(Vector2(size.x * 0.45, size.y * 0.96), size.x * 0.66, ICE_BLUE, 0.055)
	_draw_aurora_ribbons()
	_draw_frost_grid()
	_draw_flecks()

	# The bright top edge reads as a deliberate app surface rather than a flat
	# debug background, while remaining subtle beneath phone safe-area insets.
	draw_rect(Rect2(0.0, 0.0, size.x, 4.0), Color(0.20, 0.91, 0.82, 0.72), true)
	draw_rect(Rect2(0.0, 4.0, size.x, 1.0), Color(0.48, 0.43, 1.0, 0.38), true)


func _draw_vertical_gradient() -> void:
	var bands := 32
	var band_height := size.y / float(bands)
	for band in range(bands):
		var t := float(band) / float(bands - 1)
		var color := TOP_COLOR.lerp(BOTTOM_COLOR, t)
		draw_rect(Rect2(0.0, band * band_height, size.x, band_height + 1.0), color, true)


func _draw_soft_glow(center: Vector2, radius: float, color: Color, opacity: float) -> void:
	for layer in range(9):
		var t := float(layer) / 8.0
		var layer_radius := radius * (1.0 - t * 0.72)
		var layer_color := color
		layer_color.a = opacity * (0.11 + t * 0.12)
		draw_circle(center, layer_radius, layer_color, true, -1.0, true)


func _draw_aurora_ribbons() -> void:
	var first := PackedVector2Array([
		Vector2(-size.x * 0.08, size.y * 0.22),
		Vector2(size.x * 0.22, size.y * 0.16),
		Vector2(size.x * 0.55, size.y * 0.23),
		Vector2(size.x * 1.08, size.y * 0.11),
	])
	var second := PackedVector2Array([
		Vector2(-size.x * 0.12, size.y * 0.72),
		Vector2(size.x * 0.30, size.y * 0.64),
		Vector2(size.x * 0.66, size.y * 0.76),
		Vector2(size.x * 1.10, size.y * 0.62),
	])
	draw_polyline(first, Color(0.25, 0.94, 0.82, 0.055), maxf(28.0, size.x * 0.055), true)
	draw_polyline(first, Color(0.55, 0.48, 1.0, 0.075), maxf(8.0, size.x * 0.014), true)
	draw_polyline(second, Color(0.36, 0.73, 1.0, 0.045), maxf(24.0, size.x * 0.045), true)


func _draw_frost_grid() -> void:
	var spacing := maxf(72.0, size.x * 0.13)
	var line_color := Color(0.56, 0.89, 1.0, 0.022)
	var x := -size.y
	while x < size.x + size.y:
		draw_line(Vector2(x, 0.0), Vector2(x + size.y, size.y), line_color, 1.0, true)
		x += spacing


func _draw_flecks() -> void:
	for index in range(FLECKS.size()):
		var point: Vector2 = FLECKS[index] * size
		var radius := 1.4 + float(index % 3) * 0.75
		var color := Color(0.82, 0.97, 1.0, 0.16 if index % 2 == 0 else 0.10)
		draw_circle(point, radius, color, true, -1.0, true)
