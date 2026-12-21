class_name BevelPanel
extends MarginContainer

## Classic 3D beveled frame container (raised or sunken) for Minesweeper panels.

const COLOR_BG := Color("#C9CDD4")
const COLOR_LIGHT := Color("#F2F4F7")
const COLOR_DARK := Color("#787E88")

@export var sunken: bool = false:
	set(value):
		sunken = value
		queue_redraw()

@export var bevel_width: float = 3.0:
	set(value):
		bevel_width = maxf(1.0, value)
		queue_redraw()


func _draw() -> void:
	var rect := Rect2(Vector2.ZERO, size)
	var b := bevel_width
	var top_left_color := COLOR_DARK if sunken else COLOR_LIGHT
	var bottom_right_color := COLOR_LIGHT if sunken else COLOR_DARK

	var x0 := rect.position.x
	var y0 := rect.position.y
	var x1 := rect.end.x
	var y1 := rect.end.y

	draw_colored_polygon(PackedVector2Array([
		Vector2(x0, y1), Vector2(x0, y0), Vector2(x1, y0),
		Vector2(x1 - b, y0 + b), Vector2(x0 + b, y0 + b), Vector2(x0 + b, y1 - b),
	]), top_left_color)

	draw_colored_polygon(PackedVector2Array([
		Vector2(x1, y0), Vector2(x1, y1), Vector2(x0, y1),
		Vector2(x0 + b, y1 - b), Vector2(x1 - b, y1 - b), Vector2(x1 - b, y0 + b),
	]), bottom_right_color)

	var inner := Rect2(x0 + b, y0 + b, maxf(0.0, rect.size.x - b * 2.0), maxf(0.0, rect.size.y - b * 2.0))
	draw_rect(inner, COLOR_BG, true)
