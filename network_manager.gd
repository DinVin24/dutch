extends Node

const MAX_PLAYERS = 4
const DEFAULT_PORT = 9080
const DEFAULT_MAX_ROOMS = 32
const ROOM_CODE_LENGTH = 6
# 32 unambiguous characters (no 0/O/1/I) so random byte % 32 has zero modulo bias.
const ROOM_CODE_ALPHABET = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"

signal player_connected(id: int, info: Dictionary)
signal player_disconnected(id: int)
signal server_disconnected
signal players_updated
signal game_started
signal match_settings_updated
signal host_lan_ip_updated(ip: String)
signal lobby_error(message: String)
signal room_joined(code: String)
signal play_again_votes_updated(voted_count: int, total_humans: int)

var play_again_votes: Array = []
var multiplayer_peer: WebSocketMultiplayerPeer = null
# Internal test seam: release clients always use the managed production service.
var _test_endpoint: String = ""
var server_endpoint: String = ""
var room_code: String = ""
var is_connecting: bool = false
var dedicated_server: bool = false
var dedicated_minimum_players: int = 2
var dedicated_maximum_players: int = MAX_PLAYERS
var dedicated_start_delay: float = 5.0
var max_rooms: int = DEFAULT_MAX_ROOMS
var registration_validator: Callable
var local_player_info = {"name": "Player", "is_host": false}
var players: Dictionary = {}
var match_settings = {"no_abilities": false, "beers": 3, "cards_visibility": 0, "fill_bots": false}

# Dedicated-server multi-room registry.
var rooms: Dictionary = {} # room_code -> Node (ServerRoomSession)
var peer_to_room: Dictionary = {} # peer_id -> Node (ServerRoomSession)
var _room_session_script: Script = null
var _pending_join_mode: String = "join"
var _pending_room_code: String = ""
var _last_rejection_reason: String = ""

# Credentials never enter players, snapshots, logs or persistent settings.
# Tokens survive a temporary disconnect/return to the lobby in this app process
# for the exact (server_endpoint, room_code) pair. Each new match rotates them.
var _reconnect_token: String = ""
var _token_endpoint: String = ""
var _token_room_code: String = ""
var _unregistered_deadlines: Dictionary = {}
var _pending_reject_disconnects: Dictionary = {}

func _ready() -> void:
	multiplayer.peer_connected.connect(_on_player_connected)
	multiplayer.peer_disconnected.connect(_on_player_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_ok)
	multiplayer.connection_failed.connect(_on_connected_fail)
	multiplayer.server_disconnected.connect(_on_server_disconnected)

func mp_log(category: String, message: String, _fields: Dictionary = {}) -> void:
	# Do not serialize arbitrary dictionaries: registration can contain a credential.
	print("[MP] %s | %s" % [category, message])

func set_local_player_name(new_name: String) -> void:
	local_player_info["name"] = new_name.strip_edges().left(32)

static func normalize_room_code(code: String) -> String:
	return code.strip_edges().to_upper()

static func is_valid_room_code(code: String) -> bool:
	var normalized := normalize_room_code(code)
	var expression := RegEx.new()
	expression.compile("^[A-Z0-9]{4,12}$")
	return expression.search(normalized) != null

func host_game() -> bool:
	if not dedicated_server:
		_emit_lobby_error("Player hosting has been replaced by the dedicated server. Create a room on the server instead.")
		return false
	var port_text := OS.get_environment("DUTCH_PORT")
	if not port_text.is_empty() and (not port_text.is_valid_int() or int(port_text) < 1 or int(port_text) > 65535):
		_emit_lobby_error("DUTCH_PORT must be a valid TCP port.")
		return false
	var port := DEFAULT_PORT if port_text.is_empty() else int(port_text)
	multiplayer_peer = WebSocketMultiplayerPeer.new()
	var error := multiplayer_peer.create_server(port, "127.0.0.1")
	if error != OK:
		multiplayer_peer = null
		_emit_lobby_error("Could not listen on the loopback game port.")
		return false
	multiplayer.multiplayer_peer = multiplayer_peer
	# The authority is the only RPC destination; clients cannot relay to each other.
	multiplayer.server_relay = false
	local_player_info["is_host"] = true
	server_endpoint = "ws://127.0.0.1:%d" % port
	room_code = ""
	print("DUTCH_WEBSOCKET_READY=127.0.0.1:%d" % port)
	players_updated.emit()
	return true

func is_valid_endpoint(endpoint: String) -> bool:
	# No TLS bypass is provided. Plaintext is reserved for a literal loopback URL.
	var expression := RegEx.new()
	expression.compile("^wss://[A-Za-z0-9.-]+(?::[0-9]{1,5})?(?:/[^\\s#?]*)?$")
	if expression.search(endpoint) != null:
		return true
	expression.compile("^ws://(?:127\\.0\\.0\\.1|\\[::1\\])(?::[0-9]{1,5})?(?:/[^\\s#?]*)?$")
	return expression.search(endpoint) != null

func _client_endpoint() -> String:
	if OS.is_debug_build() and not _test_endpoint.is_empty():
		# Test infrastructure can only redirect to literal loopback, never another host.
		if _test_endpoint.begins_with("ws://") and is_valid_endpoint(_test_endpoint):
			return _test_endpoint
	return SettingsManager.DEFAULT_SERVER_URL

func create_room() -> bool:
	var endpoint := _client_endpoint()
	leave_game()
	forget_reconnect_token()
	_last_rejection_reason = ""
	_pending_join_mode = "create"
	_pending_room_code = ""
	server_endpoint = endpoint
	return _connect_client(endpoint)

func join_room(target_code: String) -> bool:
	var endpoint := _client_endpoint()
	var normalized_code := normalize_room_code(target_code)
	if not is_valid_room_code(normalized_code):
		_emit_lobby_error("Enter a valid room code (4-12 letters or numbers).")
		return false
	leave_game()
	if endpoint != _token_endpoint or normalized_code != _token_room_code:
		_reconnect_token = ""
		_token_endpoint = endpoint
		_token_room_code = normalized_code
	_last_rejection_reason = ""
	_pending_join_mode = "join"
	_pending_room_code = normalized_code
	server_endpoint = endpoint
	room_code = normalized_code
	SettingsManager.set_last_room_code(normalized_code)
	return _connect_client(endpoint)

func _connect_client(endpoint: String) -> bool:
	multiplayer_peer = WebSocketMultiplayerPeer.new()
	var error := multiplayer_peer.create_client(endpoint)
	if error != OK:
		multiplayer_peer = null
		server_endpoint = ""
		room_code = ""
		_pending_room_code = ""
		_emit_lobby_error("Could not connect to the game server.")
		return false
	local_player_info["is_host"] = false
	is_connecting = true
	multiplayer.multiplayer_peer = multiplayer_peer
	return true

func leave_game() -> void:
	if multiplayer.multiplayer_peer != null:
		multiplayer.multiplayer_peer.close()
		multiplayer.multiplayer_peer = null
	multiplayer_peer = null
	server_endpoint = ""
	room_code = ""
	_pending_room_code = ""
	players.clear()
	_unregistered_deadlines.clear()
	_pending_reject_disconnects.clear()
	if dedicated_server:
		for code in rooms.keys():
			var room: Node = rooms[code]
			if is_instance_valid(room):
				room.queue_free()
		rooms.clear()
		peer_to_room.clear()
	local_player_info["is_host"] = false
	is_connecting = false

func forget_reconnect_token() -> void:
	_reconnect_token = ""
	_token_endpoint = ""
	_token_room_code = ""

func get_room_code() -> String:
	return room_code

func get_server_endpoint() -> String:
	return server_endpoint

func get_detected_host_lan_ip() -> String:
	return "Dedicated server"

func get_room_for_peer(peer_id: int) -> Node:
	return peer_to_room.get(peer_id, null)

func get_room_game_manager_for_peer(peer_id: int) -> Node:
	var room: Node = peer_to_room.get(peer_id, null)
	return room.game_manager if room != null else null

func _emit_lobby_error(message: String) -> void:
	lobby_error.emit(message)

func _process(_delta: float) -> void:
	if not dedicated_server or multiplayer_peer == null:
		return
	var now := Time.get_ticks_msec()
	for peer_id in _unregistered_deadlines.keys():
		if now >= int(_unregistered_deadlines[peer_id]):
			_unregistered_deadlines.erase(peer_id)
			_disconnect_rejected_peer(int(peer_id))
	for peer_id in _pending_reject_disconnects.keys():
		if now >= int(_pending_reject_disconnects[peer_id]):
			_pending_reject_disconnects.erase(peer_id)
			_disconnect_rejected_peer(int(peer_id))
	for room in rooms.values():
		if is_instance_valid(room):
			room.tick(now)

func _on_player_connected(peer_id: int) -> void:
	if dedicated_server:
		if multiplayer.get_peers().size() > max_rooms * MAX_PLAYERS + 16:
			call_deferred("_disconnect_rejected_peer", peer_id)
			return
		_unregistered_deadlines[peer_id] = Time.get_ticks_msec() + 10000

func _on_player_disconnected(peer_id: int) -> void:
	_unregistered_deadlines.erase(peer_id)
	_pending_reject_disconnects.erase(peer_id)
	if dedicated_server:
		var room: Node = peer_to_room.get(peer_id, null)
		peer_to_room.erase(peer_id)
		if room != null and is_instance_valid(room):
			room.remove_peer(peer_id)
		return
	var was_registered := players.has(peer_id)
	players.erase(peer_id)
	if was_registered:
		player_disconnected.emit(peer_id)
		players_updated.emit()

func _on_connected_ok() -> void:
	is_connecting = false
	var token_to_send := ""
	if _pending_join_mode == "join" \
			and server_endpoint == _token_endpoint \
			and _pending_room_code == _token_room_code:
		token_to_send = _reconnect_token
	_register_player.rpc_id(1, {
		"mode": _pending_join_mode,
		"room_code": _pending_room_code,
		"name": local_player_info["name"],
		"token": token_to_send
	})

func _on_connected_fail() -> void:
	leave_game()
	_emit_lobby_error("Cannot reach the game service. Please try again shortly.")

func _on_server_disconnected() -> void:
	var rejection := _last_rejection_reason
	_last_rejection_reason = ""
	leave_game()
	if not rejection.is_empty():
		_emit_lobby_error(rejection)
		return
	server_disconnected.emit()

func _public_info(info: Dictionary) -> Dictionary:
	return {"name": str(info.get("name", "Player")), "is_host": false}

@rpc("authority", "call_remote", "reliable")
func sync_roster(roster: Dictionary) -> void:
	players = roster.duplicate(true)
	players_updated.emit()

@rpc("authority", "call_remote", "reliable")
func sync_room_joined(joined_code: String) -> void:
	room_code = normalize_room_code(joined_code)
	SettingsManager.set_last_room_code(room_code)
	room_joined.emit(room_code)

@rpc("authority", "call_remote", "reliable")
func registration_rejected(reason: String) -> void:
	_last_rejection_reason = reason
	leave_game()
	_last_rejection_reason = ""
	_emit_lobby_error(reason)

func _generate_room_code() -> String:
	var crypto := Crypto.new()
	var alphabet_len := ROOM_CODE_ALPHABET.length()
	for _attempt in range(64):
		var bytes := crypto.generate_random_bytes(ROOM_CODE_LENGTH)
		if bytes.size() != ROOM_CODE_LENGTH:
			break
		var code := ""
		for b in bytes:
			code += ROOM_CODE_ALPHABET[int(b) % alphabet_len]
		if not rooms.has(code):
			return code
	return ""

func _create_room_session() -> Node:
	var code := _generate_room_code()
	if code.is_empty():
		return null
	if _room_session_script == null:
		_room_session_script = load("res://server/room_session.gd")
	if _room_session_script == null:
		push_error("Could not load res://server/room_session.gd")
		return null
	var room: Node = _room_session_script.new()
	room.name = "Room_%s" % code
	room.room_code = code
	room.minimum_players = dedicated_minimum_players
	room.maximum_players = dedicated_maximum_players
	room.start_delay_sec = dedicated_start_delay
	room.room_empty.connect(_on_room_empty)
	rooms[code] = room
	add_child(room)
	print("DUTCH_ROOM_CREATED=%s" % code)
	return room

func _on_room_empty(room: Node) -> void:
	if not is_instance_valid(room):
		return
	for pid in peer_to_room.keys():
		if peer_to_room[pid] == room:
			peer_to_room.erase(pid)
	rooms.erase(room.room_code)
	room.queue_free()

func _reject_peer(peer_id: int, reason: String) -> void:
	_unregistered_deadlines.erase(peer_id)
	if multiplayer_peer != null and multiplayer.get_peers().has(peer_id):
		registration_rejected.rpc_id(peer_id, reason)
		_pending_reject_disconnects[peer_id] = Time.get_ticks_msec() + 150

@rpc("any_peer", "call_remote", "reliable")
func _register_player(info: Dictionary, explicit_id: int = -1) -> void:
	if not dedicated_server or not multiplayer.is_server():
		return
	var sender_id := multiplayer.get_remote_sender_id()
	if sender_id <= 1 or (explicit_id != -1 and explicit_id != sender_id) or peer_to_room.has(sender_id):
		return
	if not (info.get("name") is String) \
			or not (info.get("mode", "join") is String) \
			or not (info.get("room_code", "") is String) \
			or not (info.get("token", "") is String):
		_reject_peer(sender_id, "Invalid room registration payload.")
		return

	var mode := str(info.get("mode", "join")).strip_edges().to_lower()
	var canonical_info := {"name": str(info["name"]).strip_edges().left(32), "is_host": false, "reconnect_idx": -1}
	if str(canonical_info["name"]).is_empty():
		canonical_info["name"] = "Player"

	_unregistered_deadlines.erase(sender_id)

	if mode == "create":
		if rooms.size() >= max_rooms:
			_reject_peer(sender_id, "Server is at room capacity. Please try again later.")
			return
		var created_room: Node = _create_room_session()
		if created_room == null:
			_reject_peer(sender_id, "Could not allocate a room code.")
			return
		if registration_validator.is_valid() and not registration_validator.call(sender_id, canonical_info):
			_on_room_empty(created_room)
			_reject_peer(sender_id, "Registration was rejected by server policy.")
			return
		peer_to_room[sender_id] = created_room
		created_room.add_peer(sender_id, canonical_info)
		return

	if mode != "join":
		_reject_peer(sender_id, "Unsupported room action.")
		return

	var target_code := normalize_room_code(str(info.get("room_code", "")))
	if not is_valid_room_code(target_code):
		_reject_peer(sender_id, "Enter a valid room code (4-12 letters or numbers).")
		return
	var room: Node = rooms.get(target_code, null)
	if room == null or not is_instance_valid(room):
		_reject_peer(sender_id, "Room '%s' was not found." % target_code)
		return

	var token := str(info.get("token", ""))
	var join_check: Dictionary = room.can_accept_join(sender_id, canonical_info, token)
	if not bool(join_check.get("ok", false)):
		_reject_peer(sender_id, str(join_check.get("reason", "Could not join room.")))
		return

	var reconnect_idx := int(join_check.get("reconnect_idx", -1))
	canonical_info["reconnect_idx"] = reconnect_idx
	if reconnect_idx >= 0:
		canonical_info["name"] = str(room.game_manager.players_info[reconnect_idx]["name"])

	if registration_validator.is_valid() and not registration_validator.call(sender_id, canonical_info):
		_reject_peer(sender_id, "Registration was rejected by server policy.")
		return

	peer_to_room[sender_id] = room
	room.add_peer(sender_id, canonical_info)

func _disconnect_rejected_peer(peer_id: int) -> void:
	_pending_reject_disconnects.erase(peer_id)
	if multiplayer_peer != null and multiplayer.get_peers().has(peer_id):
		multiplayer_peer.disconnect_peer(peer_id)

@rpc("authority", "call_remote", "reliable")
func receive_reconnect_token(token: String, token_room_code: String = "") -> void:
	if token.length() == 64:
		_reconnect_token = token
		_token_endpoint = server_endpoint
		var normalized := normalize_room_code(token_room_code)
		_token_room_code = normalized if not normalized.is_empty() else room_code

@rpc("authority", "call_remote", "reliable")
func sync_match_settings(settings: Dictionary) -> void:
	match_settings = settings.duplicate(true)
	match_settings_updated.emit()

@rpc("authority", "call_local", "reliable")
func start_match(total_players: int) -> void:
	GameManager.is_multiplayer = true
	GameManager.pending_mp_player_count = clampi(total_players, 2, 4)
	GameManager.pending_match_seed = -1
	GameManager._mp_game_over_scores_applied = false
	if not multiplayer.is_server():
		# A fresh match/reconnect is filled exclusively by the recipient snapshot.
		# Clients never create a deck using a transmitted shuffle seed.
		GameManager.players_info.clear()
		GameManager.deck_manager.deck.clear()
		GameManager.deck_manager.discard_pile.clear()
		GameManager.drawn_card_data = null
		GameManager.current_state = GameManager.GameState.INITIALIZING
		GameManager._mp_last_applied_sync_seq = -1
	play_again_votes.clear()
	game_started.emit()

@rpc("any_peer", "call_remote", "reliable")
func vote_play_again() -> void:
	if not dedicated_server or not multiplayer.is_server():
		return
	var sender_id := multiplayer.get_remote_sender_id()
	var room: Node = peer_to_room.get(sender_id, null)
	if room != null and is_instance_valid(room):
		room.handle_vote_play_again(sender_id)

@rpc("authority", "call_local", "reliable")
func update_play_again_status(voted_count: int, total_humans: int) -> void:
	play_again_votes_updated.emit(voted_count, total_humans)
