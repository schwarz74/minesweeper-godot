class_name BoardView
extends Control

## Custom-drawn Minesweeper grid control.
## Renders classic beveled tiles, crisp vector flags/mines, colored numbers,
## hover highlights, and pressed/chord depression previews.

signal cell_reveal_requested(x: int, y: int)
signal cell_flag_requested(x: int, y: int)
signal cell_chord_requested(x: int, y: int)
signal interaction_pressed_changed(is_pressed: bool)

const INVALID_CELL := Vector2i(-1, -1)

const COLOR_TILE_UNREVEALED := Color("#C9CDD4")
const COLOR_TILE_HOVER := Color("#D8DCE3")
const COLOR_TILE_REVEALED := Color("#B8BDC6")
const COLOR_TILE_TRIGGERED := Color("#E53935")
const COLOR_TILE_BORDER := Color("#969CA6")
const COLOR_BEVEL_LIGHT := Color("#F2F4F7")
const COLOR_BEVEL_DARK := Color("#787E88")

const COLOR_FLAG_RED := Color("#D92626")
const COLOR_FLAG_POLE := Color("#20242A")
const COLOR_MINE_BODY := Color("#1B1F24")
const COLOR_MINE_SHINE := Color("#FFFFFF")
const COLOR_WRONG_CROSS := Color("#D32F2F")

const NUMBER_COLORS: Array[Color] = [
	Color.TRANSPARENT,     # 0 (unused)
	Color("#1565C0"),      # 1 - Blue
	Color("#2E7D32"),      # 2 - Green
	Color("#C62828"),      # 3 - Red
	Color("#283593"),      # 4 - Navy
	Color("#6A1B1A"),      # 5 - Maroon
	Color("#00695C"),      # 6 - Teal
	Color("#212121"),      # 7 - Black
	Color("#546E7A"),      # 8 - Slate Gray
]

var model: BoardModel
var tile_size: int = 36
var input_locked: bool = false:
	set(value):
		if input_locked != value:
			input_locked = value
			if input_locked:
				_reset_input_state()
			queue_redraw()

var _hover_cell: Vector2i = INVALID_CELL
var _left_held: bool = false
var _right_held: bool = false
var _middle_held: bool = false
var _chord_mode: bool = false
var _suppress_left_release: bool = false
var _is_visual_pressed: bool = false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_exited.connect(_on_mouse_exited)


func bind_model(board_model: BoardModel, new_tile_size: int) -> void:
	model = board_model
	tile_size = new_tile_size
	_reset_input_state()
	_update_board_size()
	queue_redraw()


func refresh() -> void:
	queue_redraw()


func _update_board_size() -> void:
	if model == null:
		return
	var board_px := Vector2(model.width * tile_size, model.height * tile_size)
	custom_minimum_size = board_px
	size = board_px


func _reset_input_state() -> void:
	_hover_cell = INVALID_CELL
	_left_held = false
	_right_held = false
	_middle_held = false
	_chord_mode = false
	_suppress_left_release = false
	_set_visual_pressed(false)


func _on_mouse_exited() -> void:
	if not _left_held and not _right_held and not _middle_held:
		_hover_cell = INVALID_CELL
		queue_redraw()


func _point_to_cell(pos: Vector2) -> Vector2i:
	if model == null or tile_size <= 0:
		return INVALID_CELL
	if pos.x < 0.0 or pos.y < 0.0:
		return INVALID_CELL
	var cx := int(floorf(pos.x / float(tile_size)))
	var cy := int(floorf(pos.y / float(tile_size)))
	if not model.is_in_bounds(cx, cy):
		return INVALID_CELL
	return Vector2i(cx, cy)


func _set_visual_pressed(pressed: bool) -> void:
	if _is_visual_pressed != pressed:
		_is_visual_pressed = pressed
		interaction_pressed_changed.emit(pressed)


func _update_visual_pressed() -> void:
	if model == null or model.is_game_over() or input_locked:
		_set_visual_pressed(false)
		return
	var active := (_left_held or _middle_held or _chord_mode) and _hover_cell != INVALID_CELL
	_set_visual_pressed(active)


func _gui_input(event: InputEvent) -> void:
	if model == null or model.is_game_over() or input_locked:
		if _is_visual_pressed:
			_reset_input_state()
			queue_redraw()
		return

	if event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		var new_cell := _point_to_cell(mm.position)
		if new_cell != _hover_cell:
			_hover_cell = new_cell
			_update_visual_pressed()
			queue_redraw()
		return

	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		_hover_cell = _point_to_cell(mb.position)

		match mb.button_index:
			MOUSE_BUTTON_LEFT:
				_handle_left_button(mb.pressed)
			MOUSE_BUTTON_RIGHT:
				_handle_right_button(mb.pressed)
			MOUSE_BUTTON_MIDDLE:
				_handle_middle_button(mb.pressed)

		_update_visual_pressed()
		queue_redraw()


func _handle_left_button(pressed: bool) -> void:
	if pressed:
		_left_held = true
		if _right_held:
			_chord_mode = true
			_suppress_left_release = true
		else:
			_chord_mode = false
			_suppress_left_release = false
	else:
		_left_held = false
		if _chord_mode:
			_try_emit_chord()
			_chord_mode = false
			_suppress_left_release = false
		elif not _suppress_left_release:
			_try_emit_left_action()
		_suppress_left_release = false


func _handle_right_button(pressed: bool) -> void:
	if pressed:
		_right_held = true
		if _left_held:
			_chord_mode = true
			_suppress_left_release = true
		elif _hover_cell != INVALID_CELL and not model.is_revealed(_hover_cell.x, _hover_cell.y):
			cell_flag_requested.emit(_hover_cell.x, _hover_cell.y)
	else:
		_right_held = false
		if _chord_mode:
			_try_emit_chord()
			_chord_mode = false


func _handle_middle_button(pressed: bool) -> void:
	if pressed:
		_middle_held = true
		_chord_mode = true
	else:
		_middle_held = false
		if _chord_mode:
			_try_emit_chord()
			_chord_mode = false


func _try_emit_left_action() -> void:
	if _hover_cell == INVALID_CELL:
		return
	var cx := _hover_cell.x
	var cy := _hover_cell.y
	if model.is_revealed(cx, cy):
		if model.get_adjacent_mines(cx, cy) > 0:
			cell_chord_requested.emit(cx, cy)
	elif not model.is_flagged(cx, cy):
		cell_reveal_requested.emit(cx, cy)


func _try_emit_chord() -> void:
	if _hover_cell == INVALID_CELL:
		return
	var cx := _hover_cell.x
	var cy := _hover_cell.y
	if model.is_revealed(cx, cy) and model.get_adjacent_mines(cx, cy) > 0:
		cell_chord_requested.emit(cx, cy)


func _is_cell_depressed(x: int, y: int) -> bool:
	if model == null or model.is_game_over() or input_locked or _hover_cell == INVALID_CELL:
		return false
	if model.is_revealed(x, y) or model.is_flagged(x, y):
		return false

	var is_chord_preview := _chord_mode or _middle_held or (
		_left_held
		and model.is_revealed(_hover_cell.x, _hover_cell.y)
		and model.get_adjacent_mines(_hover_cell.x, _hover_cell.y) > 0
	)

	if is_chord_preview:
		return absi(x - _hover_cell.x) <= 1 and absi(y - _hover_cell.y) <= 1

	return _left_held and _hover_cell.x == x and _hover_cell.y == y


func _draw() -> void:
	if model == null:
		return

	var font := get_theme_default_font()
	var font_size := maxi(12, int(tile_size * 0.62))
	var bevel := maxf(2.0, floorf(tile_size * 0.095))
	var lost := model.state == BoardModel.GameState.LOST

	for y in range(model.height):
		for x in range(model.width):
			var rect := Rect2(x * tile_size, y * tile_size, tile_size, tile_size)
			var revealed := model.is_revealed(x, y)
			var flagged := model.is_flagged(x, y)
			var mine := model.has_mine(x, y)

			if revealed:
				_draw_revealed_tile(rect, x, y, mine, font, font_size)
			elif lost and mine and not flagged:
				# Reveal all remaining unflagged mines when the game is lost.
				_draw_flat_tile(rect, COLOR_TILE_REVEALED)
				_draw_mine_icon(rect)
			elif lost and flagged and not mine:
				# Mark wrongly placed flags with a mine + red X.
				_draw_flat_tile(rect, COLOR_TILE_REVEALED)
				_draw_mine_icon(rect)
				_draw_wrong_cross(rect)
			elif _is_cell_depressed(x, y):
				_draw_flat_tile(rect, COLOR_TILE_REVEALED)
			else:
				var hovered := (not model.is_game_over()) and (not input_locked) and _hover_cell.x == x and _hover_cell.y == y
				_draw_raised_tile(rect, bevel, hovered)
				if flagged:
					_draw_flag_icon(rect)


func _draw_revealed_tile(rect: Rect2, x: int, y: int, mine: bool, font: Font, font_size: int) -> void:
	var bg := COLOR_TILE_TRIGGERED if model.is_triggered_mine(x, y) else COLOR_TILE_REVEALED
	_draw_flat_tile(rect, bg)

	if mine:
		_draw_mine_icon(rect)
		return

	var count := model.get_adjacent_mines(x, y)
	if count > 0:
		var text := str(count)
		var color := NUMBER_COLORS[clampi(count, 1, 8)]
		var text_size := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
		var ascent := font.get_ascent(font_size)
		var descent := font.get_descent(font_size)
		var pos := Vector2(
			rect.position.x + (rect.size.x - text_size.x) * 0.5,
			rect.position.y + (rect.size.y + ascent - descent) * 0.5
		)
		# Crisp faux-bold double pass for authentic Minesweeper legibility.
		draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
		draw_string(font, pos + Vector2(0.8, 0.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)


func _draw_flat_tile(rect: Rect2, fill_color: Color) -> void:
	draw_rect(rect, fill_color, true)
	draw_rect(rect, COLOR_TILE_BORDER, false, 1.0)


func _draw_raised_tile(rect: Rect2, bevel: float, hovered: bool) -> void:
	var x0 := rect.position.x
	var y0 := rect.position.y
	var x1 := x0 + rect.size.x
	var y1 := y0 + rect.size.y

	# Top and left light bevel polygon.
	var light_poly := PackedVector2Array([
		Vector2(x0, y1),
		Vector2(x0, y0),
		Vector2(x1, y0),
		Vector2(x1 - bevel, y0 + bevel),
		Vector2(x0 + bevel, y0 + bevel),
		Vector2(x0 + bevel, y1 - bevel),
	])
	draw_colored_polygon(light_poly, COLOR_BEVEL_LIGHT)

	# Bottom and right dark bevel polygon.
	var dark_poly := PackedVector2Array([
		Vector2(x1, y0),
		Vector2(x1, y1),
		Vector2(x0, y1),
		Vector2(x0 + bevel, y1 - bevel),
		Vector2(x1 - bevel, y1 - bevel),
		Vector2(x1 - bevel, y0 + bevel),
	])
	draw_colored_polygon(dark_poly, COLOR_BEVEL_DARK)

	# Inner face.
	var inner := Rect2(x0 + bevel, y0 + bevel, rect.size.x - bevel * 2.0, rect.size.y - bevel * 2.0)
	draw_rect(inner, COLOR_TILE_HOVER if hovered else COLOR_TILE_UNREVEALED, true)


func _draw_flag_icon(rect: Rect2) -> void:
	var s := rect.size.x
	var ox := rect.position.x
	var oy := rect.position.y

	# Flagpole
	var pole_x := ox + s * 0.54
	draw_line(
		Vector2(pole_x, oy + s * 0.22),
		Vector2(pole_x, oy + s * 0.74),
		COLOR_FLAG_POLE,
		maxf(1.5, s * 0.065),
		true
	)

	# Stepped base
	draw_rect(Rect2(ox + s * 0.34, oy + s * 0.70, s * 0.36, s * 0.08), COLOR_FLAG_POLE, true)
	draw_rect(Rect2(ox + s * 0.24, oy + s * 0.76, s * 0.54, s * 0.08), COLOR_FLAG_POLE, true)

	# Red triangular pennant
	var pennant := PackedVector2Array([
		Vector2(pole_x + s * 0.02, oy + s * 0.20),
		Vector2(ox + s * 0.22, oy + s * 0.36),
		Vector2(pole_x + s * 0.02, oy + s * 0.52),
	])
	draw_colored_polygon(pennant, COLOR_FLAG_RED)


func _draw_mine_icon(rect: Rect2) -> void:
	var center := rect.get_center()
	var s := rect.size.x
	var body_r := s * 0.24
	var spike_r := s * 0.37
	var spike_w := maxf(1.5, s * 0.065)

	# 8 radiating spikes (4 crossed lines)
	for i in range(4):
		var angle := i * (PI / 4.0)
		var dir := Vector2(cos(angle), sin(angle)) * spike_r
		draw_line(center - dir, center + dir, COLOR_MINE_BODY, spike_w, true)

	# Main mine sphere
	draw_circle(center, body_r, COLOR_MINE_BODY)

	# Classic specular highlight dot
	var shine_pos := center + Vector2(-body_r * 0.36, -body_r * 0.36)
	draw_circle(shine_pos, maxf(1.5, s * 0.055), COLOR_MINE_SHINE)


func _draw_wrong_cross(rect: Rect2) -> void:
	var pad := rect.size.x * 0.18
	var w := maxf(2.0, rect.size.x * 0.08)
	draw_line(
		rect.position + Vector2(pad, pad),
		rect.end - Vector2(pad, pad),
		COLOR_WRONG_CROSS,
		w,
		true
	)
	draw_line(
		Vector2(rect.end.x - pad, rect.position.y + pad),
		Vector2(rect.position.x + pad, rect.end.y - pad),
		COLOR_WRONG_CROSS,
		w,
		true
	)
