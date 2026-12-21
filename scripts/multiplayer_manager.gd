class_name MultiplayerManager
extends Node

## Manages locally hosted 1v1 multiplayer sessions using ENetMultiplayerPeer.
## Enforces a strict 2-player maximum (1 host + 1 guest), handles friend code
## pin verification, lobby state sync, deterministic match starts, live progress
## updates, authoritative match resolution, and rematches.

signal lobby_created(friend_code: String, ip: String, port: int)
signal lobby_state_changed
signal connection_status_changed(message: String, is_error: bool)
signal join_succeeded
signal join_failed(reason: String)
signal match_started(difficulty: BoardModel.Difficulty, seed_value: int, start_x: int, start_y: int, round_number: int)
signal opponent_progress_updated(revealed_count: int, total_safe: int, flags_remaining: int)
signal match_ended(winner_peer_id: int, finisher_peer_id: int, reason: String, finish_time: float, host_wins: int, guest_wins: int)
signal rematch_requested_by_guest
signal opponent_disconnected(reason: String)
signal session_closed(reason: String)

enum Role {
	NONE,
	HOST,
	GUEST,
}

const PORT_SEARCH_COUNT := 32
const CONNECT_TIMEOUT_SEC := 8.0

var role: Role = Role.NONE
var host_ip: String = "127.0.0.1"
var host_port: int = FriendCode.DEFAULT_PORT
var lobby_pin: int = 0
var friend_code: String = ""

var local_name: String = "Player"
var host_name: String = "Player 1"
var guest_name: String = ""
var guest_peer_id: int = 0
var selected_difficulty: BoardModel.Difficulty = BoardModel.Difficulty.BEGINNER

var host_wins: int = 0
var guest_wins: int = 0
var round_number: int = 0
var match_active: bool = false
var guest_wants_rematch: bool = false

var _is_connecting: bool = false
var _connect_elapsed: float = 0.0
var _pending_pin: int = -1
var _peer_joined_accepted: bool = false
var _closing_intentionally: bool = false
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)


func _process(delta: float) -> void:
	if _is_connecting:
		_connect_elapsed += delta
		if _connect_elapsed >= CONNECT_TIMEOUT_SEC:
			_is_connecting = false
			_teardown_peer()
			_reset_session_fields()
			join_failed.emit("Connection timed out. Verify the friend code and check that the host lobby is open.")


func is_in_session() -> bool:
	return role != Role.NONE


func is_host() -> bool:
	return role == Role.HOST


func is_guest() -> bool:
	return role == Role.GUEST


func has_opponent() -> bool:
	if role == Role.HOST:
		return guest_peer_id != 0
	if role == Role.GUEST:
		return _peer_joined_accepted
	return false


func get_local_peer_id() -> int:
	if role == Role.HOST:
		return 1
	if role == Role.GUEST and multiplayer.multiplayer_peer != null:
		return multiplayer.get_unique_id()
	return 0


func get_opponent_name() -> String:
	if role == Role.HOST:
		return guest_name if guest_peer_id != 0 else "Waiting..."
	if role == Role.GUEST:
		return host_name
	return ""


func get_local_score() -> int:
	return host_wins if role == Role.HOST else guest_wins


func get_opponent_score() -> int:
	return guest_wins if role == Role.HOST else host_wins


## Starts hosting a local 1v1 lobby and generates its friend code.
func create_lobby(player_name: String, ip: String, difficulty: BoardModel.Difficulty) -> Error:
	close_session("", false)

	var clean_name := _sanitize_name(player_name, "Host")
	var bound_port := -1
	var last_err: Error = ERR_CANT_CREATE
	var bound_peer: ENetMultiplayerPeer = null

	# Allow 2 low-level ENet slots temporarily so a 3rd player trying to join a full
	# 1v1 lobby receives an immediate "Lobby is full" message before being disconnected.
	for offset in range(PORT_SEARCH_COUNT):
		var candidate_port := FriendCode.DEFAULT_PORT + offset
		var candidate_peer := ENetMultiplayerPeer.new()
		var err := candidate_peer.create_server(candidate_port, 2)
		if err == OK:
			bound_port = candidate_port
			bound_peer = candidate_peer
			last_err = OK
			break
		last_err = err

	if last_err != OK or bound_port == -1 or bound_peer == null:
		connection_status_changed.emit("Failed to start local server (error %d)." % last_err, true)
		return last_err

	multiplayer.multiplayer_peer = bound_peer
	role = Role.HOST
	host_ip = ip
	host_port = bound_port
	lobby_pin = _rng.randi_range(0, 255)
	friend_code = FriendCode.encode(host_ip, host_port, lobby_pin)
	local_name = clean_name
	host_name = clean_name
	guest_name = ""
	guest_peer_id = 0
	selected_difficulty = difficulty
	host_wins = 0
	guest_wins = 0
	round_number = 0
	match_active = false
	guest_wants_rematch = false

	lobby_created.emit(friend_code, host_ip, host_port)
	lobby_state_changed.emit()
	return OK


## Updates the displayed friend code when the host switches network interface (e.g. LAN vs 127.0.0.1).
## The server listens on all interfaces, so no restart is needed.
func set_host_advertised_ip(ip: String) -> String:
	host_ip = ip
	if role == Role.HOST:
		friend_code = FriendCode.encode(host_ip, host_port, lobby_pin)
		lobby_state_changed.emit()
	return friend_code


func set_host_name(new_name: String) -> void:
	if role != Role.HOST:
		return
	var clean := _sanitize_name(new_name, "Host")
	if clean == host_name:
		return
	local_name = clean
	host_name = clean
	_sync_lobby_state_to_guest()
	lobby_state_changed.emit()


func set_host_difficulty(difficulty: BoardModel.Difficulty) -> void:
	if role != Role.HOST or match_active:
		return
	selected_difficulty = difficulty
	_sync_lobby_state_to_guest()
	lobby_state_changed.emit()


## Joins a locally hosted 1v1 lobby using a friend code (or IP:port).
func join_lobby(player_name: String, code_text: String) -> Error:
	var decoded := FriendCode.decode(code_text)
	if not bool(decoded.get("ok", false)):
		var msg := str(decoded.get("error", "Invalid friend code."))
		join_failed.emit(msg)
		return ERR_INVALID_PARAMETER

	close_session("", false)

	var clean_name := _sanitize_name(player_name, "Player 2")
	var target_ip: String = str(decoded["ip"])
	var target_port: int = int(decoded["port"])
	var pin: int = int(decoded["pin"])

	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(target_ip, target_port)
	if err != OK:
		join_failed.emit("Could not create client connection (error %d)." % err)
		return err

	multiplayer.multiplayer_peer = peer
	role = Role.GUEST
	host_ip = target_ip
	host_port = target_port
	_pending_pin = pin
	_peer_joined_accepted = false
	local_name = clean_name
	guest_name = clean_name
	host_name = "Host"
	_is_connecting = true
	_connect_elapsed = 0.0

	connection_status_changed.emit("Connecting to %s:%d..." % [target_ip, target_port], false)
	return OK


func cancel_connecting() -> void:
	if _is_connecting:
		close_session("", false)


func close_session(reason: String = "", emit_signal: bool = true) -> void:
	var was_active := role != Role.NONE or _is_connecting
	_closing_intentionally = true

	if role == Role.HOST and guest_peer_id != 0 and multiplayer.multiplayer_peer != null:
		_rpc_lobby_closed.rpc_id(guest_peer_id, "Host closed the multiplayer lobby.")

	_teardown_peer()
	_reset_session_fields()
	_closing_intentionally = false

	if emit_signal and was_active:
		session_closed.emit(reason)


## Host starts a new 1v1 round with a deterministic seed and guaranteed safe opening.
func start_match(difficulty_override: int = -1) -> bool:
	if role != Role.HOST or guest_peer_id == 0:
		return false

	if difficulty_override >= 0:
		selected_difficulty = difficulty_override as BoardModel.Difficulty

	var cfg: Dictionary = BoardModel.DIFFICULTY_CONFIGS[selected_difficulty]
	var board_w: int = int(cfg["width"])
	var board_h: int = int(cfg["height"])

	var seed_value := _rng.randi_range(1, 2147483646)
	var start_x := _rng.randi_range(1, board_w - 2)
	var start_y := _rng.randi_range(1, board_h - 2)
	round_number += 1
	guest_wants_rematch = false
	match_active = true

	_rpc_start_match.rpc(int(selected_difficulty), seed_value, start_x, start_y, round_number)
	return true


func send_progress(revealed_count: int, total_safe: int, flags_remaining: int) -> void:
	if not match_active or not has_opponent():
		return
	var target_id := guest_peer_id if role == Role.HOST else 1
	if target_id > 0:
		_rpc_progress_update.rpc_id(target_id, revealed_count, total_safe, flags_remaining)


func report_local_finish(won: bool, elapsed_seconds: float) -> void:
	if not match_active:
		return
	if role == Role.HOST:
		_resolve_player_finish(1, won, elapsed_seconds)
	elif role == Role.GUEST:
		_rpc_player_finished.rpc_id(1, won, elapsed_seconds)


func request_rematch() -> void:
	if role == Role.HOST:
		start_match()
	elif role == Role.GUEST and _peer_joined_accepted and not match_active:
		_rpc_request_rematch.rpc_id(1)


func _teardown_peer() -> void:
	_is_connecting = false
	_connect_elapsed = 0.0
	if multiplayer.multiplayer_peer != null:
		multiplayer.multiplayer_peer.close()
		multiplayer.multiplayer_peer = null


func _reset_session_fields() -> void:
	role = Role.NONE
	friend_code = ""
	lobby_pin = 0
	guest_name = ""
	guest_peer_id = 0
	host_wins = 0
	guest_wins = 0
	round_number = 0
	match_active = false
	guest_wants_rematch = false
	_pending_pin = -1
	_peer_joined_accepted = false


func _sanitize_name(raw: String, fallback: String) -> String:
	var trimmed := raw.strip_edges()
	if trimmed.is_empty():
		return fallback
	if trimmed.length() > 18:
		trimmed = trimmed.substr(0, 18)
	return trimmed


func _sync_lobby_state_to_guest() -> void:
	if role == Role.HOST and guest_peer_id != 0:
		_rpc_lobby_state.rpc_id(
			guest_peer_id,
			host_name,
			guest_name,
			int(selected_difficulty),
			host_wins,
			guest_wins
		)


func _resolve_player_finish(finisher_id: int, won: bool, elapsed_seconds: float) -> void:
	if role != Role.HOST or not match_active:
		return
	match_active = false

	var winner_id: int
	var reason: String
	if won:
		winner_id = finisher_id
		reason = "cleared"
	else:
		winner_id = guest_peer_id if finisher_id == 1 else 1
		reason = "mine"

	if winner_id == 1:
		host_wins += 1
	else:
		guest_wins += 1

	_rpc_match_ended.rpc(winner_id, finisher_id, reason, elapsed_seconds, host_wins, guest_wins)


func _on_peer_connected(peer_id: int) -> void:
	if role != Role.HOST:
		return
	# Reject immediately if 2 players are already in the lobby.
	if guest_peer_id != 0 and guest_peer_id != peer_id:
		_rpc_join_rejected.rpc_id(peer_id, "This 1v1 lobby is already full (2/2 players).")
		_schedule_disconnect_peer(peer_id)


func _on_peer_disconnected(peer_id: int) -> void:
	if role != Role.HOST or _closing_intentionally:
		return
	if peer_id == guest_peer_id:
		var old_name := guest_name
		guest_peer_id = 0
		guest_name = ""
		guest_wants_rematch = false
		var was_playing := match_active
		match_active = false
		lobby_state_changed.emit()
		var msg := "%s disconnected." % (old_name if not old_name.is_empty() else "Opponent")
		if was_playing:
			msg += " Match ended."
		opponent_disconnected.emit(msg)


func _on_connected_to_server() -> void:
	if role != Role.GUEST:
		return
	_is_connecting = false
	connection_status_changed.emit("Connected! Verifying friend code...", false)
	_rpc_join_request.rpc_id(1, local_name, _pending_pin)


func _on_connection_failed() -> void:
	if role != Role.GUEST or _closing_intentionally:
		return
	_teardown_peer()
	_reset_session_fields()
	join_failed.emit("Could not connect to lobby. Check the friend code and network connection.")


func _on_server_disconnected() -> void:
	if _closing_intentionally:
		return
	var was_joined := _peer_joined_accepted
	_teardown_peer()
	_reset_session_fields()
	if was_joined:
		session_closed.emit("Disconnected from host lobby.")
	else:
		join_failed.emit("Disconnected before joining the lobby.")


func _schedule_disconnect_peer(peer_id: int) -> void:
	var timer := get_tree().create_timer(0.15)
	timer.timeout.connect(func() -> void:
		if multiplayer.multiplayer_peer is ENetMultiplayerPeer:
			var enet := multiplayer.multiplayer_peer as ENetMultiplayerPeer
			if enet.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED:
				enet.disconnect_peer(peer_id, false)
	)


# --- RPCs ---

@rpc("any_peer", "call_remote", "reliable")
func _rpc_join_request(player_name: String, pin: int) -> void:
	if role != Role.HOST:
		return
	var sender_id := multiplayer.get_remote_sender_id()

	if guest_peer_id != 0 and guest_peer_id != sender_id:
		_rpc_join_rejected.rpc_id(sender_id, "This 1v1 lobby is already full (2/2 players).")
		_schedule_disconnect_peer(sender_id)
		return

	if match_active:
		_rpc_join_rejected.rpc_id(sender_id, "A 1v1 match is already in progress.")
		_schedule_disconnect_peer(sender_id)
		return

	if pin != -1 and pin != lobby_pin:
		_rpc_join_rejected.rpc_id(sender_id, "Wrong or expired friend code for this lobby.")
		_schedule_disconnect_peer(sender_id)
		return

	guest_peer_id = sender_id
	guest_name = _sanitize_name(player_name, "Player 2")
	guest_wants_rematch = false
	_sync_lobby_state_to_guest()
	lobby_state_changed.emit()


@rpc("authority", "call_remote", "reliable")
func _rpc_join_rejected(reason: String) -> void:
	if role != Role.GUEST:
		return
	_closing_intentionally = true
	_teardown_peer()
	_reset_session_fields()
	_closing_intentionally = false
	join_failed.emit(reason)


@rpc("authority", "call_remote", "reliable")
func _rpc_lobby_state(
	synced_host_name: String,
	synced_guest_name: String,
	difficulty_int: int,
	synced_host_wins: int,
	synced_guest_wins: int
) -> void:
	if role != Role.GUEST:
		return
	var first_accept := not _peer_joined_accepted
	_peer_joined_accepted = true
	host_name = synced_host_name
	guest_name = synced_guest_name
	selected_difficulty = difficulty_int as BoardModel.Difficulty
	host_wins = synced_host_wins
	guest_wins = synced_guest_wins
	lobby_state_changed.emit()
	if first_accept:
		join_succeeded.emit()


@rpc("authority", "call_remote", "reliable")
func _rpc_lobby_closed(reason: String) -> void:
	if role != Role.GUEST:
		return
	_closing_intentionally = true
	_teardown_peer()
	_reset_session_fields()
	_closing_intentionally = false
	session_closed.emit(reason)


@rpc("authority", "call_local", "reliable")
func _rpc_start_match(
	difficulty_int: int,
	seed_value: int,
	start_x: int,
	start_y: int,
	synced_round: int
) -> void:
	selected_difficulty = difficulty_int as BoardModel.Difficulty
	round_number = synced_round
	match_active = true
	guest_wants_rematch = false
	match_started.emit(selected_difficulty, seed_value, start_x, start_y, synced_round)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_progress_update(revealed_count: int, total_safe: int, flags_remaining: int) -> void:
	if not match_active:
		return
	opponent_progress_updated.emit(revealed_count, total_safe, flags_remaining)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_player_finished(won: bool, elapsed_seconds: float) -> void:
	if role != Role.HOST:
		return
	var sender_id := multiplayer.get_remote_sender_id()
	if sender_id != guest_peer_id:
		return
	_resolve_player_finish(sender_id, won, elapsed_seconds)


@rpc("authority", "call_local", "reliable")
func _rpc_match_ended(
	winner_peer_id: int,
	finisher_peer_id: int,
	reason: String,
	finish_time: float,
	synced_host_wins: int,
	synced_guest_wins: int
) -> void:
	match_active = false
	host_wins = synced_host_wins
	guest_wins = synced_guest_wins
	match_ended.emit(winner_peer_id, finisher_peer_id, reason, finish_time, host_wins, guest_wins)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_request_rematch() -> void:
	if role != Role.HOST or match_active:
		return
	var sender_id := multiplayer.get_remote_sender_id()
	if sender_id != guest_peer_id:
		return
	guest_wants_rematch = true
	rematch_requested_by_guest.emit()
