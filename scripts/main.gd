extends Control

## Main Minesweeper game controller.
## Connects the pure BoardModel rules engine to the BoardView, HUD counters,
## SmileyButton, difficulty selector, timer, and keyboard shortcuts.

const TILE_SIZES := {
	BoardModel.Difficulty.BEGINNER: 40,
	BoardModel.Difficulty.INTERMEDIATE: 28,
	BoardModel.Difficulty.EXPERT: 28,
}

const COLOR_STATUS_NEUTRAL := Color("#AEB6C2")
const COLOR_STATUS_WIN := Color("#66BB6A")
const COLOR_STATUS_LOSS := Color("#EF5350")

@onready var beginner_btn: Button = %BeginnerBtn
@onready var intermediate_btn: Button = %IntermediateBtn
@onready var expert_btn: Button = %ExpertBtn
@onready var mine_counter: LedDisplay = %MineCounter
@onready var smiley_button: SmileyButton = %SmileyButton
@onready var time_counter: LedDisplay = %TimeCounter
@onready var board_view: BoardView = %BoardView
@onready var status_label: Label = %StatusLabel

var _model: BoardModel = BoardModel.new()
var _elapsed_time: float = 0.0
var _difficulty_buttons: Dictionary = {}


func _ready() -> void:
	_difficulty_buttons = {
		BoardModel.Difficulty.BEGINNER: beginner_btn,
		BoardModel.Difficulty.INTERMEDIATE: intermediate_btn,
		BoardModel.Difficulty.EXPERT: expert_btn,
	}

	_style_difficulty_buttons()

	beginner_btn.pressed.connect(func() -> void: _start_difficulty(BoardModel.Difficulty.BEGINNER))
	intermediate_btn.pressed.connect(func() -> void: _start_difficulty(BoardModel.Difficulty.INTERMEDIATE))
	expert_btn.pressed.connect(func() -> void: _start_difficulty(BoardModel.Difficulty.EXPERT))

	smiley_button.pressed.connect(_restart_game)

	board_view.cell_reveal_requested.connect(_on_cell_reveal_requested)
	board_view.cell_flag_requested.connect(_on_cell_flag_requested)
	board_view.cell_chord_requested.connect(_on_cell_chord_requested)
	board_view.interaction_pressed_changed.connect(_on_board_interaction_pressed_changed)

	_start_difficulty(BoardModel.Difficulty.BEGINNER)


func _process(delta: float) -> void:
	if _model.state == BoardModel.GameState.PLAYING:
		_elapsed_time += delta
		time_counter.value = mini(999, int(_elapsed_time))


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey:
		var key_event := event as InputEventKey
		if key_event.pressed and not key_event.echo:
			match key_event.keycode:
				KEY_R:
					_restart_game()
				KEY_1:
					_start_difficulty(BoardModel.Difficulty.BEGINNER)
				KEY_2:
					_start_difficulty(BoardModel.Difficulty.INTERMEDIATE)
				KEY_3:
					_start_difficulty(BoardModel.Difficulty.EXPERT)


func _style_difficulty_buttons() -> void:
	var normal_style := _make_button_style(Color("#2B323C"), Color("#3F4856"))
	var hover_style := _make_button_style(Color("#36404D"), Color("#566375"))
	var pressed_style := _make_button_style(Color("#1976D2"), Color("#64B5F6"))

	for btn in _difficulty_buttons.values():
		btn.focus_mode = Control.FOCUS_NONE
		btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		btn.add_theme_stylebox_override("normal", normal_style)
		btn.add_theme_stylebox_override("hover", hover_style)
		btn.add_theme_stylebox_override("pressed", pressed_style)
		btn.add_theme_stylebox_override("hover_pressed", pressed_style)
		btn.add_theme_color_override("font_color", Color("#DCE2EC"))
		btn.add_theme_color_override("font_hover_color", Color("#FFFFFF"))
		btn.add_theme_color_override("font_pressed_color", Color("#FFFFFF"))
		btn.add_theme_font_size_override("font_size", 14)


func _make_button_style(bg: Color, border: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = border
	style.set_border_width_all(1)
	style.set_corner_radius_all(5)
	style.content_margin_left = 14
	style.content_margin_right = 14
	style.content_margin_top = 7
	style.content_margin_bottom = 7
	return style


func _start_difficulty(difficulty: BoardModel.Difficulty) -> void:
	_model.setup_difficulty(difficulty)
	_elapsed_time = 0.0
	var tile_size: int = TILE_SIZES[difficulty]
	board_view.bind_model(_model, tile_size)
	_sync_difficulty_buttons()
	_sync_hud()


func _restart_game() -> void:
	_model.reset()
	_elapsed_time = 0.0
	var tile_size: int = TILE_SIZES[_model.difficulty]
	board_view.bind_model(_model, tile_size)
	_sync_hud()


func _sync_difficulty_buttons() -> void:
	for diff in _difficulty_buttons:
		var btn: Button = _difficulty_buttons[diff]
		btn.set_pressed_no_signal(diff == _model.difficulty)


func _on_cell_reveal_requested(x: int, y: int) -> void:
	if _model.reveal(x, y):
		board_view.refresh()
		_sync_hud()


func _on_cell_flag_requested(x: int, y: int) -> void:
	if _model.toggle_flag(x, y):
		board_view.refresh()
		_sync_hud()


func _on_cell_chord_requested(x: int, y: int) -> void:
	if _model.chord(x, y):
		board_view.refresh()
		_sync_hud()


func _on_board_interaction_pressed_changed(is_pressed: bool) -> void:
	if _model.is_game_over():
		return
	smiley_button.face_state = SmileyButton.FaceState.SURPRISED if is_pressed else SmileyButton.FaceState.NORMAL


func _sync_hud() -> void:
	mine_counter.value = _model.get_remaining_mines()
	if _model.state == BoardModel.GameState.READY:
		time_counter.value = 0

	match _model.state:
		BoardModel.GameState.READY:
			smiley_button.face_state = SmileyButton.FaceState.NORMAL
			status_label.text = "Click any tile to start — first click is always safe!"
			status_label.add_theme_color_override("font_color", COLOR_STATUS_NEUTRAL)
		BoardModel.GameState.PLAYING:
			smiley_button.face_state = SmileyButton.FaceState.NORMAL
			var cfg: Dictionary = BoardModel.DIFFICULTY_CONFIGS[_model.difficulty]
			status_label.text = "%s (%dx%d) — %d mines" % [cfg["name"], _model.width, _model.height, _model.mine_count]
			status_label.add_theme_color_override("font_color", COLOR_STATUS_NEUTRAL)
		BoardModel.GameState.WON:
			smiley_button.face_state = SmileyButton.FaceState.WON
			time_counter.value = mini(999, int(_elapsed_time))
			status_label.text = "You cleared the minefield in %ds! Click the smiley or press R to play again." % time_counter.value
			status_label.add_theme_color_override("font_color", COLOR_STATUS_WIN)
		BoardModel.GameState.LOST:
			smiley_button.face_state = SmileyButton.FaceState.LOST
			status_label.text = "Boom! You hit a mine. Click the smiley or press R to try again."
			status_label.add_theme_color_override("font_color", COLOR_STATUS_LOSS)
