extends Control

## Main Minesweeper game controller.
## Connects the pure BoardModel rules engine to the BoardView, HUD counters,
## SmileyButton, difficulty selector, timer, keyboard shortcuts, and 1v1 multiplayer.

const TILE_SIZES := {
	BoardModel.Difficulty.BEGINNER: 40,
	BoardModel.Difficulty.INTERMEDIATE: 28,
	BoardModel.Difficulty.EXPERT: 28,
}

const MP_TILE_SIZES := {
	BoardModel.Difficulty.BEGINNER: 36,
	BoardModel.Difficulty.INTERMEDIATE: 25,
	BoardModel.Difficulty.EXPERT: 25,
}

const COLOR_STATUS_NEUTRAL := Color("#AEB6C2")
const COLOR_STATUS_WIN := Color("#66BB6A")
const COLOR_STATUS_LOSS := Color("#EF5350")
const COLOR_STATUS_INFO := Color("#64B5F6")
const COLOR_STATUS_WARN := Color("#FFB74D")

@onready var root_vbox: VBoxContainer = $CenterContainer/RootVBox
@onready var beginner_btn: Button = %BeginnerBtn
@onready var intermediate_btn: Button = %IntermediateBtn
@onready var expert_btn: Button = %ExpertBtn
@onready var host_btn: Button = %HostBtn
@onready var join_btn: Button = %JoinBtn
@onready var leave_btn: Button = %LeaveBtn
@onready var multiplayer_bar: PanelContainer = %MultiplayerBar
@onready var mine_counter: LedDisplay = %MineCounter
@onready var smiley_button: SmileyButton = %SmileyButton
@onready var time_counter: LedDisplay = %TimeCounter
@onready var board_view: BoardView = %BoardView
@onready var status_label: Label = %StatusLabel
@onready var controls_hint: Label = %ControlsHint
@onready var mp_manager: MultiplayerManager = %MultiplayerManager
@onready var host_lobby_window: HostLobbyWindow = %HostLobbyWindow
@onready var join_lobby_window: JoinLobbyWindow = %JoinLobbyWindow

var _model: BoardModel = BoardModel.new()
var _elapsed_time: float = 0.0
var _difficulty_buttons: Dictionary = {}

# 1v1 Multiplayer HUD elements (created inside MultiplayerBar)
var _mp_local_name_lbl: Label
var _mp_local_progress_lbl: Label
var _mp_local_progress_bar: ProgressBar
var _mp_round_lbl: Label
var _mp_score_lbl: Label
var _mp_rematch_btn: Button
var _mp_opp_name_lbl: Label
var _mp_opp_progress_lbl: Label
var _mp_opp_progress_bar: ProgressBar

# 1v1 match state tracked for HUD display
var _mp_round_started: bool = false
var _mp_round_over: bool = false
var _mp_local_won_round: bool = false
var _mp_round_summary: String = ""
var _mp_opp_revealed: int = 0
var _mp_opp_total_safe: int = 1
var _mp_opp_state_text: String = ""
var _mp_rematch_requested_local: bool = false


func _ready() -> void:
	_difficulty_buttons = {
		BoardModel.Difficulty.BEGINNER: beginner_btn,
		BoardModel.Difficulty.INTERMEDIATE: intermediate_btn,
		BoardModel.Difficulty.EXPERT: expert_btn,
	}

	_style_top_bar_buttons()
	_build_multiplayer_bar()

	beginner_btn.pressed.connect(func() -> void: _on_difficulty_button_pressed(BoardModel.Difficulty.BEGINNER))
	intermediate_btn.pressed.connect(func() -> void: _on_difficulty_button_pressed(BoardModel.Difficulty.INTERMEDIATE))
	expert_btn.pressed.connect(func() -> void: _on_difficulty_button_pressed(BoardModel.Difficulty.EXPERT))

	host_btn.pressed.connect(_on_host_btn_pressed)
	join_btn.pressed.connect(_on_join_btn_pressed)
	leave_btn.pressed.connect(_on_leave_btn_pressed)

	smiley_button.pressed.connect(_on_smiley_pressed)

	board_view.cell_reveal_requested.connect(_on_cell_reveal_requested)
	board_view.cell_flag_requested.connect(_on_cell_flag_requested)
	board_view.cell_chord_requested.connect(_on_cell_chord_requested)
	board_view.interaction_pressed_changed.connect(_on_board_interaction_pressed_changed)

	host_lobby_window.setup(mp_manager)
	join_lobby_window.setup(mp_manager)

	mp_manager.lobby_state_changed.connect(_on_mp_lobby_state_changed)
	mp_manager.match_started.connect(_on_mp_match_started)
	mp_manager.opponent_progress_updated.connect(_on_mp_opponent_progress_updated)
	mp_manager.match_ended.connect(_on_mp_match_ended)
	mp_manager.rematch_requested_by_guest.connect(_on_mp_rematch_requested_by_guest)
	mp_manager.opponent_disconnected.connect(_on_mp_opponent_disconnected)
	mp_manager.session_closed.connect(_on_mp_session_closed)

	_start_single_player_difficulty(BoardModel.Difficulty.BEGINNER)
	_sync_multiplayer_controls()


func _process(delta: float) -> void:
	var is_playing_timer := _model.state == BoardModel.GameState.PLAYING
	if mp_manager.is_in_session() and _mp_round_started:
		is_playing_timer = is_playing_timer and mp_manager.match_active

	if is_playing_timer:
		_elapsed_time += delta
		time_counter.value = mini(999, int(_elapsed_time))


func _unhandled_input(event: InputEvent) -> void:
	if _is_modal_open():
		return
	var focused := get_viewport().gui_get_focus_owner()
	if focused is LineEdit or focused is TextEdit:
		return

	if event is InputEventKey:
		var key_event := event as InputEventKey
		if key_event.pressed and not key_event.echo:
			match key_event.keycode:
				KEY_R:
					_on_smiley_pressed()
				KEY_1:
					_on_difficulty_button_pressed(BoardModel.Difficulty.BEGINNER)
				KEY_2:
					_on_difficulty_button_pressed(BoardModel.Difficulty.INTERMEDIATE)
				KEY_3:
					_on_difficulty_button_pressed(BoardModel.Difficulty.EXPERT)


func _is_modal_open() -> bool:
	return host_lobby_window.visible or join_lobby_window.visible


func _style_top_bar_buttons() -> void:
	for btn in _difficulty_buttons.values():
		UiThemeHelper.style_button(btn, "secondary", 14)

	UiThemeHelper.style_button(host_btn, "accent", 14)
	UiThemeHelper.style_button(join_btn, "accent", 14)
	UiThemeHelper.style_button(leave_btn, "danger", 14)


func _build_multiplayer_bar() -> void:
	UiThemeHelper.style_subcard(multiplayer_bar, Color("#171D26"), Color("#344256"))
	multiplayer_bar.custom_minimum_size = Vector2(560, 0)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 18)
	hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	multiplayer_bar.add_child(hbox)

	# --- Local Player Side ---
	var local_vbox := VBoxContainer.new()
	local_vbox.custom_minimum_size = Vector2(185, 0)
	local_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	local_vbox.add_theme_constant_override("separation", 4)
	hbox.add_child(local_vbox)

	var local_top := HBoxContainer.new()
	local_vbox.add_child(local_top)

	_mp_local_name_lbl = Label.new()
	_mp_local_name_lbl.text = "You"
	_mp_local_name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_mp_local_name_lbl.add_theme_font_size_override("font_size", 13)
	_mp_local_name_lbl.add_theme_color_override("font_color", Color("#E8F1FC"))
	local_top.add_child(_mp_local_name_lbl)

	_mp_local_progress_lbl = Label.new()
	_mp_local_progress_lbl.text = "0%"
	_mp_local_progress_lbl.add_theme_font_size_override("font_size", 12)
	_mp_local_progress_lbl.add_theme_color_override("font_color", COLOR_STATUS_INFO)
	local_top.add_child(_mp_local_progress_lbl)

	_mp_local_progress_bar = _make_progress_bar(Color("#29B6F6"))
	local_vbox.add_child(_mp_local_progress_bar)

	# --- Center Score & Rematch ---
	var center_vbox := VBoxContainer.new()
	center_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	center_vbox.add_theme_constant_override("separation", 2)
	hbox.add_child(center_vbox)

	_mp_round_lbl = Label.new()
	_mp_round_lbl.text = "1v1 LOBBY"
	_mp_round_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_mp_round_lbl.add_theme_font_size_override("font_size", 11)
	_mp_round_lbl.add_theme_color_override("font_color", Color("#8A96A8"))
	center_vbox.add_child(_mp_round_lbl)

	_mp_score_lbl = Label.new()
	_mp_score_lbl.text = "0 — 0"
	_mp_score_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_mp_score_lbl.add_theme_font_size_override("font_size", 17)
	_mp_score_lbl.add_theme_color_override("font_color", Color("#FFFFFF"))
	center_vbox.add_child(_mp_score_lbl)

	_mp_rematch_btn = Button.new()
	_mp_rematch_btn.text = "Rematch"
	_mp_rematch_btn.visible = false
	UiThemeHelper.style_button(_mp_rematch_btn, "success", 12)
	_mp_rematch_btn.pressed.connect(_on_rematch_btn_pressed)
	center_vbox.add_child(_mp_rematch_btn)

	# --- Opponent Side ---
	var opp_vbox := VBoxContainer.new()
	opp_vbox.custom_minimum_size = Vector2(185, 0)
	opp_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	opp_vbox.add_theme_constant_override("separation", 4)
	hbox.add_child(opp_vbox)

	var opp_top := HBoxContainer.new()
	opp_vbox.add_child(opp_top)

	_mp_opp_name_lbl = Label.new()
	_mp_opp_name_lbl.text = "Opponent"
	_mp_opp_name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_mp_opp_name_lbl.add_theme_font_size_override("font_size", 13)
	_mp_opp_name_lbl.add_theme_color_override("font_color", Color("#FFE0B2"))
	opp_top.add_child(_mp_opp_name_lbl)

	_mp_opp_progress_lbl = Label.new()
	_mp_opp_progress_lbl.text = "Waiting..."
	_mp_opp_progress_lbl.add_theme_font_size_override("font_size", 12)
	_mp_opp_progress_lbl.add_theme_color_override("font_color", COLOR_STATUS_WARN)
	opp_top.add_child(_mp_opp_progress_lbl)

	_mp_opp_progress_bar = _make_progress_bar(Color("#FFA726"))
	opp_vbox.add_child(_mp_opp_progress_bar)


func _make_progress_bar(fill_color: Color) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.min_value = 0.0
	bar.max_value = 100.0
	bar.value = 0.0
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0, 10)
	bar.add_theme_stylebox_override("background", UiThemeHelper.make_flat_style(Color("#0F1319"), Color("#293240"), 4, 1, 0, 0))
	bar.add_theme_stylebox_override("fill", UiThemeHelper.make_flat_style(fill_color, fill_color, 4, 0, 0, 0))
	return bar


func _on_difficulty_button_pressed(difficulty: BoardModel.Difficulty) -> void:
	if mp_manager.is_in_session():
		if mp_manager.is_host() and not mp_manager.match_active:
			mp_manager.set_host_difficulty(difficulty)
			if _mp_round_over and mp_manager.has_opponent():
				mp_manager.start_match(int(difficulty))
			else:
				_sync_difficulty_buttons(difficulty)
		return

	_start_single_player_difficulty(difficulty)


func _start_single_player_difficulty(difficulty: BoardModel.Difficulty) -> void:
	_model.setup_difficulty(difficulty)
	_elapsed_time = 0.0
	board_view.input_locked = false
	var tile_size: int = TILE_SIZES[difficulty]
	board_view.bind_model(_model, tile_size)
	_sync_difficulty_buttons(_model.difficulty)
	_sync_hud()


func _restart_single_player() -> void:
	_model.reset()
	_elapsed_time = 0.0
	board_view.input_locked = false
	var tile_size: int = TILE_SIZES[_model.difficulty]
	board_view.bind_model(_model, tile_size)
	_sync_hud()


func _on_smiley_pressed() -> void:
	if mp_manager.is_in_session():
		if _mp_round_over and mp_manager.has_opponent():
			if mp_manager.is_host():
				mp_manager.start_match()
			elif not _mp_rematch_requested_local:
				_request_guest_rematch()
		return

	_restart_single_player()


func _sync_difficulty_buttons(active_diff: BoardModel.Difficulty) -> void:
	var in_mp := mp_manager.is_in_session()
	var can_change_diff := (not in_mp) or (mp_manager.is_host() and not mp_manager.match_active)

	for diff in _difficulty_buttons:
		var btn: Button = _difficulty_buttons[diff]
		btn.set_pressed_no_signal(diff == active_diff)
		btn.disabled = not can_change_diff


func _sync_multiplayer_controls() -> void:
	var in_mp := mp_manager.is_in_session()
	root_vbox.add_theme_constant_override("separation", 10 if in_mp else 14)
	multiplayer_bar.visible = in_mp
	leave_btn.visible = in_mp

	if not in_mp:
		host_btn.visible = true
		host_btn.text = "Host 1v1"
		join_btn.visible = true
		join_btn.text = "Join 1v1"
		controls_hint.text = "Left Click: Reveal  |  Right Click: Flag  |  Click Number / Middle Click: Chord  |  R: Restart  |  1-3: Difficulty"
		_sync_difficulty_buttons(_model.difficulty)
		return

	var player_count := 2 if mp_manager.has_opponent() else 1
	if mp_manager.is_host():
		host_btn.visible = true
		host_btn.text = "Lobby (%d/2)" % player_count
		join_btn.visible = false
	else:
		host_btn.visible = false
		join_btn.visible = true
		join_btn.text = "Lobby (%d/2)" % player_count

	controls_hint.text = "1v1 Race: Same minefield! First to clear all safe tiles wins — hit a mine and your opponent wins!"
	_sync_difficulty_buttons(mp_manager.selected_difficulty)
	_sync_multiplayer_bar()


func _sync_multiplayer_bar() -> void:
	if not mp_manager.is_in_session():
		return

	var local_role_tag := "Host" if mp_manager.is_host() else "Guest"
	var opp_role_tag := "Guest" if mp_manager.is_host() else "Host"

	_mp_local_name_lbl.text = "%s (%s)" % [mp_manager.local_name, local_role_tag]
	_mp_opp_name_lbl.text = "%s (%s)" % [mp_manager.get_opponent_name(), opp_role_tag] if mp_manager.has_opponent() else "Waiting for opponent..."
	_mp_score_lbl.text = "%d — %d" % [mp_manager.get_local_score(), mp_manager.get_opponent_score()]

	if _mp_round_started:
		_mp_round_lbl.text = "ROUND %d • %s" % [
			mp_manager.round_number,
			str(BoardModel.DIFFICULTY_CONFIGS[mp_manager.selected_difficulty]["name"]).to_upper()
		]
	else:
		if mp_manager.is_host() and not mp_manager.friend_code.is_empty():
			_mp_round_lbl.text = "CODE: %s" % mp_manager.friend_code
		else:
			_mp_round_lbl.text = "1v1 LOBBY"

	# Local progress
	if _mp_round_started:
		var local_pct := int(roundf(_model.get_progress_ratio() * 100.0))
		_mp_local_progress_bar.value = local_pct
		if _model.state == BoardModel.GameState.LOST:
			_mp_local_progress_lbl.text = "Hit mine!"
			_mp_local_progress_lbl.add_theme_color_override("font_color", COLOR_STATUS_LOSS)
		elif _model.state == BoardModel.GameState.WON:
			_mp_local_progress_lbl.text = "Cleared!"
			_mp_local_progress_lbl.add_theme_color_override("font_color", COLOR_STATUS_WIN)
		else:
			_mp_local_progress_lbl.text = "%d%%" % local_pct
			_mp_local_progress_lbl.add_theme_color_override("font_color", COLOR_STATUS_INFO)
	else:
		_mp_local_progress_bar.value = 0.0
		_mp_local_progress_lbl.text = "Ready"
		_mp_local_progress_lbl.add_theme_color_override("font_color", COLOR_STATUS_SUCCESS if mp_manager.has_opponent() else COLOR_STATUS_INFO)

	# Opponent progress
	if not mp_manager.has_opponent():
		_mp_opp_progress_bar.value = 0.0
		_mp_opp_progress_lbl.text = "Open Lobby"
		_mp_opp_progress_lbl.add_theme_color_override("font_color", COLOR_STATUS_WARN)
	elif _mp_round_started:
		var opp_ratio := clampf(float(_mp_opp_revealed) / float(maxi(1, _mp_opp_total_safe)), 0.0, 1.0)
		var opp_pct := int(roundf(opp_ratio * 100.0))
		_mp_opp_progress_bar.value = opp_pct
		if not _mp_opp_state_text.is_empty():
			_mp_opp_progress_lbl.text = _mp_opp_state_text
			var opp_col := COLOR_STATUS_LOSS if _mp_opp_state_text == "Hit mine!" else COLOR_STATUS_WIN
			_mp_opp_progress_lbl.add_theme_color_override("font_color", opp_col)
		else:
			_mp_opp_progress_lbl.text = "%d%%" % opp_pct
			_mp_opp_progress_lbl.add_theme_color_override("font_color", COLOR_STATUS_WARN)
	else:
		_mp_opp_progress_bar.value = 0.0
		_mp_opp_progress_lbl.text = "Connected"
		_mp_opp_progress_lbl.add_theme_color_override("font_color", COLOR_STATUS_WIN)

	# Rematch button visibility
	var show_rematch := _mp_round_over and mp_manager.has_opponent()
	_mp_rematch_btn.visible = show_rematch
	if show_rematch:
		if mp_manager.is_host():
			_mp_rematch_btn.disabled = false
			_mp_rematch_btn.text = "Start Rematch!" if mp_manager.guest_wants_rematch else "Rematch"
		else:
			_mp_rematch_btn.disabled = _mp_rematch_requested_local
			_mp_rematch_btn.text = "Rematch Sent..." if _mp_rematch_requested_local else "Request Rematch"


func _on_cell_reveal_requested(x: int, y: int) -> void:
	if _model.reveal(x, y):
		_after_board_action()


func _on_cell_flag_requested(x: int, y: int) -> void:
	if _model.toggle_flag(x, y):
		_after_board_action()


func _on_cell_chord_requested(x: int, y: int) -> void:
	if _model.chord(x, y):
		_after_board_action()


func _after_board_action() -> void:
	board_view.refresh()
	if mp_manager.is_in_session() and mp_manager.match_active:
		mp_manager.send_progress(
			_model.revealed_count,
			_model.get_total_safe_cells(),
			_model.get_remaining_mines()
		)
		if _model.is_game_over():
			board_view.input_locked = true
			mp_manager.report_local_finish(_model.state == BoardModel.GameState.WON, _elapsed_time)
	_sync_hud()
	_sync_multiplayer_bar()


func _on_board_interaction_pressed_changed(is_pressed: bool) -> void:
	if _model.is_game_over() or board_view.input_locked:
		return
	smiley_button.face_state = SmileyButton.FaceState.SURPRISED if is_pressed else SmileyButton.FaceState.NORMAL


func _sync_hud() -> void:
	mine_counter.value = _model.get_remaining_mines()
	if _model.state == BoardModel.GameState.READY:
		time_counter.value = 0

	if mp_manager.is_in_session() and _mp_round_started:
		if _mp_round_over:
			smiley_button.face_state = SmileyButton.FaceState.WON if _mp_local_won_round else SmileyButton.FaceState.LOST
			time_counter.value = mini(999, int(_elapsed_time))
			status_label.text = _mp_round_summary
			status_label.add_theme_color_override("font_color", COLOR_STATUS_WIN if _mp_local_won_round else COLOR_STATUS_LOSS)
		else:
			smiley_button.face_state = SmileyButton.FaceState.NORMAL
			var cfg: Dictionary = BoardModel.DIFFICULTY_CONFIGS[_model.difficulty]
			status_label.text = "1v1 Round %d — %s (%dx%d, %d mines) — Race %s!" % [
				mp_manager.round_number, cfg["name"], _model.width, _model.height, _model.mine_count, mp_manager.get_opponent_name()
			]
			status_label.add_theme_color_override("font_color", COLOR_STATUS_INFO)
		return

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


# --- Multiplayer UI Button Handlers ---

func _on_host_btn_pressed() -> void:
	join_lobby_window.visible = false
	host_lobby_window.open_window(_model.difficulty)


func _on_join_btn_pressed() -> void:
	host_lobby_window.visible = false
	join_lobby_window.open_window()


func _on_leave_btn_pressed() -> void:
	mp_manager.close_session("Returned to Single Player.")


func _on_rematch_btn_pressed() -> void:
	if mp_manager.is_host():
		mp_manager.start_match()
	else:
		_request_guest_rematch()


func _request_guest_rematch() -> void:
	_mp_rematch_requested_local = true
	mp_manager.request_rematch()
	_sync_multiplayer_bar()


# --- MultiplayerManager Signal Handlers ---

func _on_mp_lobby_state_changed() -> void:
	_sync_multiplayer_controls()


func _on_mp_match_started(
	difficulty: BoardModel.Difficulty,
	seed_value: int,
	start_x: int,
	start_y: int,
	_round_number: int
) -> void:
	host_lobby_window.visible = false
	join_lobby_window.visible = false

	_mp_round_started = true
	_mp_round_over = false
	_mp_local_won_round = false
	_mp_round_summary = ""
	_mp_opp_state_text = ""
	_mp_rematch_requested_local = false

	_model.setup_seeded_match(difficulty, seed_value, start_x, start_y)
	_elapsed_time = 0.0
	_mp_opp_revealed = _model.revealed_count
	_mp_opp_total_safe = _model.get_total_safe_cells()

	board_view.input_locked = false
	var tile_size: int = MP_TILE_SIZES[difficulty]
	board_view.bind_model(_model, tile_size)

	_sync_multiplayer_controls()
	_sync_hud()


func _on_mp_opponent_progress_updated(revealed_count: int, total_safe: int, _flags_remaining: int) -> void:
	_mp_opp_revealed = revealed_count
	_mp_opp_total_safe = maxi(1, total_safe)
	_sync_multiplayer_bar()


func _on_mp_match_ended(
	winner_peer_id: int,
	finisher_peer_id: int,
	reason: String,
	finish_time: float,
	_host_wins: int,
	_guest_wins: int
) -> void:
	_mp_round_over = true
	board_view.input_locked = true

	var local_id := mp_manager.get_local_peer_id()
	_mp_local_won_round = (winner_peer_id == local_id)
	var opp_name := mp_manager.get_opponent_name()
	var secs := int(roundf(finish_time))

	if reason == "cleared":
		if finisher_peer_id == local_id:
			_mp_round_summary = "You win Round %d! You cleared the minefield in %ds!" % [mp_manager.round_number, secs]
		else:
			_mp_opp_revealed = _mp_opp_total_safe
			_mp_opp_state_text = "Cleared!"
			_mp_round_summary = "%s wins Round %d — they cleared the minefield in %ds." % [opp_name, mp_manager.round_number, secs]
	else:
		if finisher_peer_id == local_id:
			_mp_round_summary = "Boom! You hit a mine — %s wins Round %d." % [opp_name, mp_manager.round_number]
		else:
			_mp_opp_state_text = "Hit mine!"
			_mp_round_summary = "You win Round %d! %s hit a mine!" % [mp_manager.round_number, opp_name]

	_sync_multiplayer_controls()
	_sync_hud()


func _on_mp_rematch_requested_by_guest() -> void:
	_sync_multiplayer_bar()
	if _mp_round_over:
		status_label.text = "%s wants a rematch! Click 'Start Rematch!' or press R." % mp_manager.get_opponent_name()
		status_label.add_theme_color_override("font_color", COLOR_STATUS_INFO)


func _on_mp_opponent_disconnected(reason: String) -> void:
	if _mp_round_started and not _mp_round_over:
		board_view.input_locked = true
		_mp_round_over = true
		_mp_local_won_round = false
		_mp_round_summary = "%s Click 'Lobby (1/2)' to invite someone new or 'Leave 1v1'." % reason
	_sync_multiplayer_controls()
	_sync_hud()


func _on_mp_session_closed(reason: String) -> void:
	_mp_round_started = false
	_mp_round_over = false
	_mp_local_won_round = false
	_mp_round_summary = ""
	_mp_opp_state_text = ""
	_mp_rematch_requested_local = false

	_start_single_player_difficulty(_model.difficulty)
	_sync_multiplayer_controls()

	if not reason.is_empty():
		status_label.text = reason
		status_label.add_theme_color_override("font_color", COLOR_STATUS_WARN)
