class_name JoinLobbyWindow
extends Control

## Modal window for joining a locally hosted 1v1 multiplayer lobby via Friend Code.

signal window_closed

const COLOR_TEXT_MAIN := Color("#F0F4F8")
const COLOR_TEXT_MUTED := Color("#8A96A8")
const COLOR_TEXT_ACCENT := Color("#64B5F6")
const COLOR_TEXT_SUCCESS := Color("#66BB6A")
const COLOR_TEXT_ERROR := Color("#EF5350")

var _mp: MultiplayerManager
var _connecting: bool = false

var _join_form_box: VBoxContainer
var _name_input: LineEdit
var _code_input: LineEdit
var _paste_btn: Button
var _join_btn: Button
var _cancel_btn: Button

var _connected_box: VBoxContainer
var _host_slot_label: Label
var _guest_slot_label: Label
var _difficulty_label: Label
var _connected_status_label: Label
var _leave_btn: Button

var _status_label: Label


func _ready() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build_ui()


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventKey:
		var key_event := event as InputEventKey
		if key_event.pressed and not key_event.echo and key_event.keycode == KEY_ESCAPE:
			get_viewport().set_input_as_handled()
			_on_close_requested()


func setup(mp: MultiplayerManager) -> void:
	_mp = mp
	_mp.connection_status_changed.connect(_on_connection_status_changed)
	_mp.join_succeeded.connect(_on_join_succeeded)
	_mp.join_failed.connect(_on_join_failed)
	_mp.lobby_state_changed.connect(_refresh_ui)
	_mp.match_started.connect(_on_match_started)
	_mp.session_closed.connect(_on_session_closed)


func open_window() -> void:
	visible = true
	if _mp != null and not _mp.is_guest():
		_connecting = false
		_set_join_status("", COLOR_TEXT_MUTED)
	_refresh_ui()
	if not (_mp != null and _mp.is_guest() and _mp.has_opponent()):
		_code_input.grab_focus()


func close_window() -> void:
	visible = false
	window_closed.emit()


func _build_ui() -> void:
	var backdrop := ColorRect.new()
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.color = Color(0.03, 0.05, 0.08, 0.72)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(backdrop)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(470, 0)
	UiThemeHelper.style_window_card(card)
	center.add_child(card)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 22)
	margin.add_theme_constant_override("margin_top", 18)
	margin.add_theme_constant_override("margin_right", 22)
	margin.add_theme_constant_override("margin_bottom", 20)
	card.add_child(margin)

	var root_vbox := VBoxContainer.new()
	root_vbox.add_theme_constant_override("separation", 14)
	margin.add_child(root_vbox)

	# --- Title Bar ---
	var header_hbox := HBoxContainer.new()
	header_hbox.add_theme_constant_override("separation", 10)
	root_vbox.add_child(header_hbox)

	var title_vbox := VBoxContainer.new()
	title_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_vbox.add_theme_constant_override("separation", 2)
	header_hbox.add_child(title_vbox)

	var title_label := Label.new()
	title_label.text = "Join 1v1 Multiplayer Lobby"
	title_label.add_theme_font_size_override("font_size", 18)
	title_label.add_theme_color_override("font_color", COLOR_TEXT_MAIN)
	title_vbox.add_child(title_label)

	var subtitle_label := Label.new()
	subtitle_label.text = "Enter your friend's lobby code to connect"
	subtitle_label.add_theme_font_size_override("font_size", 12)
	subtitle_label.add_theme_color_override("font_color", COLOR_TEXT_MUTED)
	title_vbox.add_child(subtitle_label)

	var x_btn := Button.new()
	x_btn.text = "✕"
	x_btn.custom_minimum_size = Vector2(34, 34)
	UiThemeHelper.style_button(x_btn, "secondary", 14)
	x_btn.pressed.connect(_on_close_requested)
	header_hbox.add_child(x_btn)

	var sep1 := HSeparator.new()
	root_vbox.add_child(sep1)

	# --- Join Form Section ---
	_join_form_box = VBoxContainer.new()
	_join_form_box.add_theme_constant_override("separation", 12)
	root_vbox.add_child(_join_form_box)

	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 10)
	_join_form_box.add_child(grid)

	grid.add_child(_make_form_label("Your Name"))
	_name_input = LineEdit.new()
	_name_input.text = "Player 2"
	_name_input.max_length = 18
	_name_input.placeholder_text = "Enter your name"
	_name_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UiThemeHelper.style_line_edit(_name_input, 14)
	grid.add_child(_name_input)

	grid.add_child(_make_form_label("Friend Code"))
	var code_row := HBoxContainer.new()
	code_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	code_row.add_theme_constant_override("separation", 8)
	grid.add_child(code_row)

	_code_input = LineEdit.new()
	_code_input.placeholder_text = "XXXX-XXXX-XXXX"
	_code_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UiThemeHelper.style_line_edit(_code_input, 16)
	_code_input.text_submitted.connect(func(_t: String) -> void: _on_join_pressed())
	code_row.add_child(_code_input)

	_paste_btn = Button.new()
	_paste_btn.text = "Paste"
	UiThemeHelper.style_button(_paste_btn, "secondary", 13)
	_paste_btn.pressed.connect(_on_paste_pressed)
	code_row.add_child(_paste_btn)

	var hint_label := Label.new()
	hint_label.text = "Ask the host to click 'Copy Code' and send you the 12-character Friend Code (or direct IP:port)."
	hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint_label.add_theme_font_size_override("font_size", 12)
	hint_label.add_theme_color_override("font_color", COLOR_TEXT_MUTED)
	_join_form_box.add_child(hint_label)

	# Status / Error label positioned clearly above action buttons
	_status_label = Label.new()
	_status_label.text = ""
	_status_label.visible = false
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_label.add_theme_font_size_override("font_size", 13)
	_status_label.add_theme_color_override("font_color", COLOR_TEXT_MUTED)
	_join_form_box.add_child(_status_label)

	var join_btn_row := HBoxContainer.new()
	join_btn_row.add_theme_constant_override("separation", 10)
	join_btn_row.alignment = BoxContainer.ALIGNMENT_END
	_join_form_box.add_child(join_btn_row)

	_cancel_btn = Button.new()
	_cancel_btn.text = "Cancel"
	UiThemeHelper.style_button(_cancel_btn, "secondary", 14)
	_cancel_btn.pressed.connect(_on_close_requested)
	join_btn_row.add_child(_cancel_btn)

	_join_btn = Button.new()
	_join_btn.text = "Join Lobby"
	UiThemeHelper.style_button(_join_btn, "primary", 14)
	_join_btn.pressed.connect(_on_join_pressed)
	join_btn_row.add_child(_join_btn)

	# --- Connected Waiting Section ---
	_connected_box = VBoxContainer.new()
	_connected_box.add_theme_constant_override("separation", 12)
	_connected_box.visible = false
	root_vbox.add_child(_connected_box)

	var roster_card := PanelContainer.new()
	UiThemeHelper.style_subcard(roster_card, Color("#121916"), Color("#2E5C3A"))
	_connected_box.add_child(roster_card)

	var roster_vbox := VBoxContainer.new()
	roster_vbox.add_theme_constant_override("separation", 6)
	roster_card.add_child(roster_vbox)

	var roster_header := Label.new()
	roster_header.text = "CONNECTED TO 1v1 LOBBY (2 / 2)"
	roster_header.add_theme_font_size_override("font_size", 11)
	roster_header.add_theme_color_override("font_color", COLOR_TEXT_SUCCESS)
	roster_vbox.add_child(roster_header)

	_host_slot_label = Label.new()
	_host_slot_label.add_theme_font_size_override("font_size", 14)
	_host_slot_label.add_theme_color_override("font_color", COLOR_TEXT_MAIN)
	roster_vbox.add_child(_host_slot_label)

	_guest_slot_label = Label.new()
	_guest_slot_label.add_theme_font_size_override("font_size", 14)
	_guest_slot_label.add_theme_color_override("font_color", COLOR_TEXT_ACCENT)
	roster_vbox.add_child(_guest_slot_label)

	_difficulty_label = Label.new()
	_difficulty_label.add_theme_font_size_override("font_size", 13)
	_difficulty_label.add_theme_color_override("font_color", COLOR_TEXT_MUTED)
	roster_vbox.add_child(_difficulty_label)

	_connected_status_label = Label.new()
	_connected_status_label.text = ""
	_connected_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_connected_status_label.add_theme_font_size_override("font_size", 13)
	_connected_status_label.add_theme_color_override("font_color", COLOR_TEXT_SUCCESS)
	_connected_box.add_child(_connected_status_label)

	var connected_btn_row := HBoxContainer.new()
	connected_btn_row.alignment = BoxContainer.ALIGNMENT_END
	_connected_box.add_child(connected_btn_row)

	_leave_btn = Button.new()
	_leave_btn.text = "Leave Lobby"
	UiThemeHelper.style_button(_leave_btn, "danger", 14)
	_leave_btn.pressed.connect(_on_leave_pressed)
	connected_btn_row.add_child(_leave_btn)


func _set_join_status(text: String, color: Color) -> void:
	_status_label.text = text
	_status_label.add_theme_color_override("font_color", color)
	_status_label.visible = not text.is_empty()


func _make_form_label(caption: String) -> Label:
	var lbl := Label.new()
	lbl.text = caption
	lbl.custom_minimum_size = Vector2(96, 0)
	lbl.add_theme_font_size_override("font_size", 14)
	lbl.add_theme_color_override("font_color", Color("#C4CDD8"))
	return lbl


func _refresh_ui() -> void:
	if _mp == null:
		return

	var joined := _mp.is_guest() and _mp.has_opponent()
	_join_form_box.visible = not joined
	_connected_box.visible = joined

	if joined:
		_connecting = false
		_host_slot_label.text = "●  %s  (Host)" % _mp.host_name
		_guest_slot_label.text = "●  %s  (Guest — You)" % _mp.guest_name
		var cfg: Dictionary = BoardModel.DIFFICULTY_CONFIGS[_mp.selected_difficulty]
		_difficulty_label.text = "Board: %s (%dx%d, %d mines)" % [
			cfg["name"], cfg["width"], cfg["height"], cfg["mines"]
		]
		_connected_status_label.text = "Waiting for %s to start the 1v1 match..." % _mp.host_name
	else:
		_join_btn.disabled = _connecting
		_join_btn.text = "Connecting..." if _connecting else "Join Lobby"
		_name_input.editable = not _connecting
		_code_input.editable = not _connecting
		_paste_btn.disabled = _connecting


func _on_paste_pressed() -> void:
	var clip := DisplayServer.clipboard_get().strip_edges()
	if not clip.is_empty():
		_code_input.text = clip


func _on_join_pressed() -> void:
	if _mp == null or _connecting:
		return
	_connecting = true
	_set_join_status("Connecting...", COLOR_TEXT_ACCENT)
	_refresh_ui()
	var err := _mp.join_lobby(_name_input.text, _code_input.text)
	if err != OK:
		_connecting = false
		_refresh_ui()


func _on_close_requested() -> void:
	if _connecting and _mp != null:
		_connecting = false
		_mp.cancel_connecting()
	close_window()


func _on_leave_pressed() -> void:
	if _mp != null:
		_mp.close_session("Left multiplayer lobby.")
	close_window()


func _on_connection_status_changed(message: String, is_error: bool) -> void:
	if _mp != null and (_mp.is_guest() or _connecting):
		_set_join_status(message, COLOR_TEXT_ERROR if is_error else COLOR_TEXT_ACCENT)


func _on_join_succeeded() -> void:
	_connecting = false
	_set_join_status("", COLOR_TEXT_MUTED)
	_refresh_ui()


func _on_join_failed(reason: String) -> void:
	_connecting = false
	_set_join_status(reason, COLOR_TEXT_ERROR)
	_refresh_ui()


func _on_match_started(
	_difficulty: BoardModel.Difficulty,
	_seed_value: int,
	_start_x: int,
	_start_y: int,
	_round_number: int
) -> void:
	visible = false


func _on_session_closed(reason: String) -> void:
	_connecting = false
	if visible and not reason.is_empty():
		_set_join_status(reason, COLOR_TEXT_ERROR)
	_refresh_ui()
