class_name HostLobbyWindow
extends Control

## Modal window for creating and managing a locally hosted 1v1 multiplayer lobby.
## Generates an invite Friend Code, shows the 2-player roster, and starts the match.

signal window_closed

const COLOR_TEXT_MAIN := Color("#F0F4F8")
const COLOR_TEXT_MUTED := Color("#8A96A8")
const COLOR_TEXT_ACCENT := Color("#64B5F6")
const COLOR_TEXT_SUCCESS := Color("#66BB6A")
const COLOR_TEXT_WARN := Color("#FFB74D")
const COLOR_TEXT_ERROR := Color("#EF5350")

var _mp: MultiplayerManager
var _ip_candidates: Array[Dictionary] = []

var _name_input: LineEdit
var _difficulty_option: OptionButton
var _address_option: OptionButton

var _pre_host_box: VBoxContainer
var _pre_status_label: Label
var _create_btn: Button

var _active_lobby_box: VBoxContainer
var _code_label: Label
var _copy_btn: Button
var _host_info_label: Label
var _players_header_label: Label
var _slot1_label: Label
var _slot2_label: Label
var _status_label: Label
var _start_btn: Button
var _close_lobby_btn: Button

var _copy_feedback_timer: float = 0.0


func _ready() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build_ui()


func _process(delta: float) -> void:
	if _copy_feedback_timer > 0.0:
		_copy_feedback_timer -= delta
		if _copy_feedback_timer <= 0.0 and _copy_btn != null:
			_copy_btn.text = "Copy Code"


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventKey:
		var key_event := event as InputEventKey
		if key_event.pressed and not key_event.echo and key_event.keycode == KEY_ESCAPE:
			get_viewport().set_input_as_handled()
			close_window()


func setup(mp: MultiplayerManager) -> void:
	_mp = mp
	_mp.lobby_created.connect(_on_lobby_created)
	_mp.lobby_state_changed.connect(_refresh_ui)
	_mp.connection_status_changed.connect(_on_connection_status_changed)
	_mp.opponent_disconnected.connect(_on_opponent_disconnected)
	_mp.session_closed.connect(_on_session_closed)


func open_window(current_difficulty: BoardModel.Difficulty) -> void:
	_refresh_ip_candidates()
	if _mp != null and not _mp.is_host():
		_difficulty_option.select(int(current_difficulty))
		_set_status("", COLOR_TEXT_MUTED)
	visible = true
	_refresh_ui()
	if _mp != null and not _mp.is_host():
		_name_input.grab_focus()


func close_window() -> void:
	visible = false
	window_closed.emit()


func _build_ui() -> void:
	# Dimmed backdrop
	var backdrop := ColorRect.new()
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.color = Color(0.03, 0.05, 0.08, 0.72)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(backdrop)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(500, 0)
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
	title_label.text = "Create 1v1 Multiplayer Lobby"
	title_label.add_theme_font_size_override("font_size", 18)
	title_label.add_theme_color_override("font_color", COLOR_TEXT_MAIN)
	title_vbox.add_child(title_label)

	var subtitle_label := Label.new()
	subtitle_label.text = "Locally hosted on this computer — up to 2 players (1v1)"
	subtitle_label.add_theme_font_size_override("font_size", 12)
	subtitle_label.add_theme_color_override("font_color", COLOR_TEXT_MUTED)
	title_vbox.add_child(subtitle_label)

	var x_btn := Button.new()
	x_btn.text = "✕"
	x_btn.custom_minimum_size = Vector2(34, 34)
	UiThemeHelper.style_button(x_btn, "secondary", 14)
	x_btn.pressed.connect(close_window)
	header_hbox.add_child(x_btn)

	var sep1 := HSeparator.new()
	root_vbox.add_child(sep1)

	# --- Lobby Settings Form ---
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 10)
	root_vbox.add_child(grid)

	grid.add_child(_make_form_label("Your Name"))
	_name_input = LineEdit.new()
	_name_input.text = "Player 1"
	_name_input.max_length = 18
	_name_input.placeholder_text = "Enter your name"
	_name_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UiThemeHelper.style_line_edit(_name_input, 14)
	_name_input.text_changed.connect(_on_name_changed)
	grid.add_child(_name_input)

	grid.add_child(_make_form_label("Difficulty"))
	_difficulty_option = OptionButton.new()
	_difficulty_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_difficulty_option.add_item("Beginner (9x9 — 10 mines)", BoardModel.Difficulty.BEGINNER)
	_difficulty_option.add_item("Intermediate (16x16 — 40 mines)", BoardModel.Difficulty.INTERMEDIATE)
	_difficulty_option.add_item("Expert (30x16 — 99 mines)", BoardModel.Difficulty.EXPERT)
	UiThemeHelper.style_option_button(_difficulty_option, 14)
	_difficulty_option.item_selected.connect(_on_difficulty_selected)
	grid.add_child(_difficulty_option)

	grid.add_child(_make_form_label("Host Address"))
	_address_option = OptionButton.new()
	_address_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UiThemeHelper.style_option_button(_address_option, 13)
	_address_option.item_selected.connect(_on_address_selected)
	grid.add_child(_address_option)

	# --- Pre-Host Action Box ---
	_pre_host_box = VBoxContainer.new()
	_pre_host_box.add_theme_constant_override("separation", 10)
	root_vbox.add_child(_pre_host_box)

	var pre_tip := Label.new()
	pre_tip.text = "Creating a lobby starts a local host and generates a Friend Code you can send to your opponent."
	pre_tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	pre_tip.add_theme_font_size_override("font_size", 12)
	pre_tip.add_theme_color_override("font_color", COLOR_TEXT_MUTED)
	_pre_host_box.add_child(pre_tip)

	_pre_status_label = Label.new()
	_pre_status_label.text = ""
	_pre_status_label.visible = false
	_pre_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_pre_status_label.add_theme_font_size_override("font_size", 13)
	_pre_status_label.add_theme_color_override("font_color", COLOR_TEXT_ERROR)
	_pre_host_box.add_child(_pre_status_label)

	var pre_btn_row := HBoxContainer.new()
	pre_btn_row.add_theme_constant_override("separation", 10)
	pre_btn_row.alignment = BoxContainer.ALIGNMENT_END
	_pre_host_box.add_child(pre_btn_row)

	var cancel_btn := Button.new()
	cancel_btn.text = "Cancel"
	UiThemeHelper.style_button(cancel_btn, "secondary", 14)
	cancel_btn.pressed.connect(close_window)
	pre_btn_row.add_child(cancel_btn)

	_create_btn = Button.new()
	_create_btn.text = "Create Lobby"
	UiThemeHelper.style_button(_create_btn, "primary", 14)
	_create_btn.pressed.connect(_on_create_pressed)
	pre_btn_row.add_child(_create_btn)

	# --- Active Lobby Box ---
	_active_lobby_box = VBoxContainer.new()
	_active_lobby_box.add_theme_constant_override("separation", 12)
	_active_lobby_box.visible = false
	root_vbox.add_child(_active_lobby_box)

	# Friend Code card
	var code_card := PanelContainer.new()
	UiThemeHelper.style_subcard(code_card, Color("#121720"), Color("#2E4868"))
	_active_lobby_box.add_child(code_card)

	var code_vbox := VBoxContainer.new()
	code_vbox.add_theme_constant_override("separation", 6)
	code_card.add_child(code_vbox)

	var code_caption := Label.new()
	code_caption.text = "INVITE FRIEND CODE"
	code_caption.add_theme_font_size_override("font_size", 11)
	code_caption.add_theme_color_override("font_color", Color("#7CA7D9"))
	code_vbox.add_child(code_caption)

	var code_row := HBoxContainer.new()
	code_row.add_theme_constant_override("separation", 10)
	code_vbox.add_child(code_row)

	_code_label = Label.new()
	_code_label.text = "---- ---- ----"
	_code_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_code_label.add_theme_font_size_override("font_size", 24)
	_code_label.add_theme_color_override("font_color", COLOR_TEXT_ACCENT)
	code_row.add_child(_code_label)

	_copy_btn = Button.new()
	_copy_btn.text = "Copy Code"
	_copy_btn.custom_minimum_size = Vector2(106, 0)
	UiThemeHelper.style_button(_copy_btn, "accent", 13)
	_copy_btn.pressed.connect(_on_copy_code_pressed)
	code_row.add_child(_copy_btn)

	_host_info_label = Label.new()
	_host_info_label.text = ""
	_host_info_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_host_info_label.add_theme_font_size_override("font_size", 11)
	_host_info_label.add_theme_color_override("font_color", COLOR_TEXT_MUTED)
	code_vbox.add_child(_host_info_label)

	# Players Roster card
	var roster_card := PanelContainer.new()
	UiThemeHelper.style_subcard(roster_card)
	_active_lobby_box.add_child(roster_card)

	var roster_vbox := VBoxContainer.new()
	roster_vbox.add_theme_constant_override("separation", 6)
	roster_card.add_child(roster_vbox)

	_players_header_label = Label.new()
	_players_header_label.text = "PLAYERS (1 / 2)"
	_players_header_label.add_theme_font_size_override("font_size", 11)
	_players_header_label.add_theme_color_override("font_color", COLOR_TEXT_MUTED)
	roster_vbox.add_child(_players_header_label)

	_slot1_label = Label.new()
	_slot1_label.add_theme_font_size_override("font_size", 14)
	_slot1_label.add_theme_color_override("font_color", COLOR_TEXT_MAIN)
	roster_vbox.add_child(_slot1_label)

	_slot2_label = Label.new()
	_slot2_label.add_theme_font_size_override("font_size", 14)
	roster_vbox.add_child(_slot2_label)

	# Status label (placed above action buttons for clear visibility)
	_status_label = Label.new()
	_status_label.text = ""
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_label.add_theme_font_size_override("font_size", 13)
	_status_label.add_theme_color_override("font_color", COLOR_TEXT_MUTED)
	_active_lobby_box.add_child(_status_label)

	# Active lobby action buttons
	var active_btn_row := HBoxContainer.new()
	active_btn_row.add_theme_constant_override("separation", 10)
	_active_lobby_box.add_child(active_btn_row)

	_close_lobby_btn = Button.new()
	_close_lobby_btn.text = "Close Lobby"
	UiThemeHelper.style_button(_close_lobby_btn, "danger", 14)
	_close_lobby_btn.pressed.connect(_on_close_lobby_pressed)
	active_btn_row.add_child(_close_lobby_btn)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	active_btn_row.add_child(spacer)

	_start_btn = Button.new()
	_start_btn.text = "Start 1v1 Match"
	UiThemeHelper.style_button(_start_btn, "success", 14)
	_start_btn.pressed.connect(_on_start_match_pressed)
	active_btn_row.add_child(_start_btn)


func _set_status(text: String, color: Color) -> void:
	_status_label.text = text
	_status_label.add_theme_color_override("font_color", color)
	_status_label.visible = not text.is_empty()
	_pre_status_label.text = text
	_pre_status_label.add_theme_color_override("font_color", color)
	_pre_status_label.visible = not text.is_empty()


func _make_form_label(caption: String) -> Label:
	var lbl := Label.new()
	lbl.text = caption
	lbl.custom_minimum_size = Vector2(105, 0)
	lbl.add_theme_font_size_override("font_size", 14)
	lbl.add_theme_color_override("font_color", Color("#C4CDD8"))
	return lbl


func _refresh_ip_candidates() -> void:
	var previous_ip := _get_selected_ip()
	_ip_candidates = FriendCode.get_host_ip_candidates()
	_address_option.clear()

	var select_idx := 0
	for i in range(_ip_candidates.size()):
		var item: Dictionary = _ip_candidates[i]
		_address_option.add_item(str(item["label"]), i)
		if not previous_ip.is_empty() and str(item["ip"]) == previous_ip:
			select_idx = i
		elif _mp != null and _mp.is_host() and str(item["ip"]) == _mp.host_ip:
			select_idx = i

	if _ip_candidates.size() > 0:
		_address_option.select(select_idx)


func _get_selected_ip() -> String:
	var idx := _address_option.selected
	if idx >= 0 and idx < _ip_candidates.size():
		return str(_ip_candidates[idx]["ip"])
	return "127.0.0.1"


func _refresh_ui() -> void:
	if _mp == null:
		return

	var hosting := _mp.is_host()
	_pre_host_box.visible = not hosting
	_active_lobby_box.visible = hosting
	_difficulty_option.disabled = hosting and _mp.match_active

	if not hosting:
		return

	_difficulty_option.select(int(_mp.selected_difficulty))
	_code_label.text = _mp.friend_code
	var addr_note := "Same PC only (127.0.0.1)" if _mp.host_ip == "127.0.0.1" else "Local network / LAN"
	_host_info_label.text = "Hosting on %s:%d (UDP) • %s. Share this code with your opponent." % [
		_mp.host_ip, _mp.host_port, addr_note
	]

	var opponent_connected := _mp.has_opponent()
	_players_header_label.text = "PLAYERS (%d / 2)" % (2 if opponent_connected else 1)
	_slot1_label.text = "●  %s  (Host — You)" % _mp.host_name

	if opponent_connected:
		_slot2_label.text = "●  %s  (Guest — Connected)" % _mp.guest_name
		_slot2_label.add_theme_color_override("font_color", COLOR_TEXT_SUCCESS)
		_start_btn.disabled = false
		_start_btn.text = "Return to Match" if _mp.match_active else "Start 1v1 Match"
		if not _mp.match_active:
			_set_status("%s joined the lobby! Click Start 1v1 Match when ready." % _mp.guest_name, COLOR_TEXT_SUCCESS)
		else:
			_set_status("1v1 match is currently in progress.", COLOR_TEXT_ACCENT)
	else:
		_slot2_label.text = "○  Waiting for opponent to join..."
		_slot2_label.add_theme_color_override("font_color", COLOR_TEXT_WARN)
		_start_btn.disabled = true
		_start_btn.text = "Start 1v1 Match"
		if _status_label.text.is_empty():
			_set_status("Lobby is open! Send your Friend Code to a friend.", COLOR_TEXT_MUTED)


func _on_create_pressed() -> void:
	if _mp == null:
		return
	var diff := _difficulty_option.get_selected_id() as BoardModel.Difficulty
	var ip := _get_selected_ip()
	var err := _mp.create_lobby(_name_input.text, ip, diff)
	if err != OK:
		_set_status("Could not create lobby (error %d)." % err, COLOR_TEXT_ERROR)


func _on_copy_code_pressed() -> void:
	if _mp == null or _mp.friend_code.is_empty():
		return
	DisplayServer.clipboard_set(_mp.friend_code)
	_copy_btn.text = "Copied!"
	_copy_feedback_timer = 2.0


func _on_name_changed(new_text: String) -> void:
	if _mp != null and _mp.is_host():
		_mp.set_host_name(new_text)


func _on_difficulty_selected(index: int) -> void:
	if _mp != null and _mp.is_host():
		var diff := _difficulty_option.get_item_id(index) as BoardModel.Difficulty
		_mp.set_host_difficulty(diff)


func _on_address_selected(_index: int) -> void:
	if _mp != null and _mp.is_host():
		_mp.set_host_advertised_ip(_get_selected_ip())


func _on_start_match_pressed() -> void:
	if _mp == null or not _mp.is_host():
		return
	if _mp.match_active:
		close_window()
		return
	var diff := _difficulty_option.get_selected_id()
	if _mp.start_match(diff):
		close_window()


func _on_close_lobby_pressed() -> void:
	if _mp != null:
		_mp.close_session("Lobby closed.")
	close_window()


func _on_lobby_created(_code: String, _ip: String, _port: int) -> void:
	_set_status("Lobby created! Share the Friend Code with your opponent.", COLOR_TEXT_ACCENT)
	_refresh_ui()


func _on_connection_status_changed(message: String, is_error: bool) -> void:
	if _mp != null and (_mp.is_host() or not _mp.is_in_session()):
		_set_status(message, COLOR_TEXT_ERROR if is_error else COLOR_TEXT_MUTED)


func _on_opponent_disconnected(reason: String) -> void:
	_set_status(reason, COLOR_TEXT_WARN)
	_refresh_ui()


func _on_session_closed(_reason: String) -> void:
	_refresh_ui()
