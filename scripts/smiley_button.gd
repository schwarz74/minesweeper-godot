class_name SmileyButton
extends Control

## Classic Minesweeper interactive smiley face reset button.
## Displays Normal, Surprised (when holding a click), Won (sunglasses), or Lost (X eyes).

signal pressed

enum FaceState {
	NORMAL,
	SURPRISED,
	WON,
	LOST,
}

const COLOR_BG := Color("#C9CDD4")
const COLOR_BG_HOVER := Color("#D8DCE3")
const COLOR_BG_PRESSED := Color("#B8BDC6")
const COLOR_BEVEL_LIGHT := Color("#F2F4F7")
const COLOR_BEVEL_DARK := Color("#787E88")
const COLOR_FACE_FILL := Color("#FFD53D")
const COLOR_FACE_OUTLINE := Color("#1E2229")

var face_state: FaceState = FaceState.NORMAL:
	set(value):
		if face_state != value:
			face_state = value
			queue_redraw()

var _is_pressed: bool = false
var _is_hovered: bool = false


func _ready() -> void:
	custom_minimum_size = Vector2(44, 44)
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	mouse_entered.connect(_on_mouse_entered)
	mouse_exited.connect(_on_mouse_exited)


func _on_mouse_entered() -> void:
	_is_hovered = true
	queue_redraw()


func _on_mouse_exited() -> void:
	_is_hovered = false
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_is_pressed = true
				queue_redraw()
			else:
				var was_pressed := _is_pressed
				_is_pressed = false
				queue_redraw()
				if was_pressed and Rect2(Vector2.ZERO, size).has_point(mb.position):
					pressed.emit()


func _draw() -> void:
	var rect := Rect2(Vector2.ZERO, size)
	var bevel := 3.0

	if _is_pressed:
		draw_rect(rect, COLOR_BG_PRESSED, true)
		draw_rect(rect, COLOR_BEVEL_DARK, false, 2.0)
	else:
		var x0 := rect.position.x
		var y0 := rect.position.y
		var x1 := rect.end.x
		var y1 := rect.end.y

		draw_colored_polygon(PackedVector2Array([
			Vector2(x0, y1), Vector2(x0, y0), Vector2(x1, y0),
			Vector2(x1 - bevel, y0 + bevel), Vector2(x0 + bevel, y0 + bevel), Vector2(x0 + bevel, y1 - bevel),
		]), COLOR_BEVEL_LIGHT)

		draw_colored_polygon(PackedVector2Array([
			Vector2(x1, y0), Vector2(x1, y1), Vector2(x0, y1),
			Vector2(x0 + bevel, y1 - bevel), Vector2(x1 - bevel, y1 - bevel), Vector2(x1 - bevel, y0 + bevel),
		]), COLOR_BEVEL_DARK)

		var inner := Rect2(x0 + bevel, y0 + bevel, rect.size.x - bevel * 2.0, rect.size.y - bevel * 2.0)
		draw_rect(inner, COLOR_BG_HOVER if _is_hovered else COLOR_BG, true)

	var shift := Vector2(1.0, 1.0) if _is_pressed else Vector2.ZERO
	var center := rect.get_center() + shift
	var radius := minf(size.x, size.y) * 0.33

	# Yellow head with crisp dark outline
	draw_circle(center, radius, COLOR_FACE_FILL)
	draw_arc(center, radius, 0.0, TAU, 32, COLOR_FACE_OUTLINE, 1.8, true)

	match face_state:
		FaceState.NORMAL:
			_draw_eyes_normal(center, radius)
			draw_arc(center + Vector2(0.0, radius * 0.08), radius * 0.48, 0.22 * PI, 0.78 * PI, 16, COLOR_FACE_OUTLINE, 1.8, true)
		FaceState.SURPRISED:
			_draw_eyes_normal(center, radius)
			draw_arc(center + Vector2(0.0, radius * 0.34), radius * 0.22, 0.0, TAU, 16, COLOR_FACE_OUTLINE, 1.8, true)
		FaceState.WON:
			_draw_sunglasses(center, radius)
			draw_arc(center + Vector2(0.0, radius * 0.12), radius * 0.45, 0.18 * PI, 0.82 * PI, 16, COLOR_FACE_OUTLINE, 1.8, true)
		FaceState.LOST:
			_draw_eyes_dead(center, radius)
			draw_arc(center + Vector2(0.0, radius * 0.58), radius * 0.38, 1.2 * PI, 1.8 * PI, 16, COLOR_FACE_OUTLINE, 1.8, true)


func _draw_eyes_normal(center: Vector2, radius: float) -> void:
	var eye_dx := radius * 0.34
	var eye_y := center.y - radius * 0.22
	var eye_r := maxf(1.8, radius * 0.14)
	draw_circle(Vector2(center.x - eye_dx, eye_y), eye_r, COLOR_FACE_OUTLINE)
	draw_circle(Vector2(center.x + eye_dx, eye_y), eye_r, COLOR_FACE_OUTLINE)


func _draw_eyes_dead(center: Vector2, radius: float) -> void:
	var eye_dx := radius * 0.34
	var eye_y := center.y - radius * 0.22
	var half := radius * 0.16
	for side: float in [-1.0, 1.0]:
		var ex: float = center.x + side * eye_dx
		draw_line(Vector2(ex - half, eye_y - half), Vector2(ex + half, eye_y + half), COLOR_FACE_OUTLINE, 1.7, true)
		draw_line(Vector2(ex + half, eye_y - half), Vector2(ex - half, eye_y + half), COLOR_FACE_OUTLINE, 1.7, true)


func _draw_sunglasses(center: Vector2, radius: float) -> void:
	var y := center.y - radius * 0.28
	var lens_w := radius * 0.56
	var lens_h := radius * 0.38
	var gap := radius * 0.10
	draw_rect(Rect2(center.x - gap * 0.5 - lens_w, y, lens_w, lens_h), COLOR_FACE_OUTLINE, true)
	draw_rect(Rect2(center.x + gap * 0.5, y, lens_w, lens_h), COLOR_FACE_OUTLINE, true)
	draw_line(Vector2(center.x - radius * 0.92, y + lens_h * 0.25), Vector2(center.x + radius * 0.92, y + lens_h * 0.25), COLOR_FACE_OUTLINE, 2.0, true)
