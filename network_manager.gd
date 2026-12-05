extends Node

const MAX_PLAYERS = 4
const DEFAULT_PORT = 9080

signal player_connected(id: int, info: Dictionary)
signal player_disconnected(id: int)
signal server_disconnected
signal players_updated
signal game_started
signal match_settings_updated
signal host_lan_ip_updated(ip: String)
signal lobby_error(message: String)
signal play_again_votes_updated(voted_count: int, total_humans: int)

var play_again_votes: Array = []
var multiplayer_peer: WebSocketMultiplayerPeer = null
# Retained name for UI/settings compatibility; its value is now the endpoint URL.
var room_code: String = ""
var is_connecting: bool = false
var dedicated_server: bool = false
var dedicated_minimum_players: int = 2
var registration_validator: Callable
var local_player_info = {"name": "Player", "is_host": false}
var players: Dictionary = {}
var match_settings = {"no_abilities": false, "beers": 3, "cards_visibility": 0, "fill_bots": false}

# Credentials never enter players, snapshots, logs or persistent settings.
# Tokens survive a temporary disconnect/return to the lobby in this app process.
# Changing endpoint or closing the app forgets them. Each new match rotates them.
var _reconnect_token: String = ""
var _token_endpoint: String = ""
var _seat_tokens: Dictionary = {} # seat -> {token, generation}; authority only
var _match_generation: int = 0
var _unregistered_deadlines: Dictionary = {}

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

func host_game() -> bool:
	if not dedicated_server:
		_emit_lobby_error("Player hosting has been replaced by the dedicated server. Enter its secure URL and join.")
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
	room_code = "ws://127.0.0.1:%d" % port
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

func join_game(endpoint: String) -> bool:
	endpoint = endpoint.strip_edges()
	if not is_valid_endpoint(endpoint):
		_emit_lobby_error("Enter a wss:// server URL. Local tests may use ws://127.0.0.1:9080.")
		return false
	leave_game()
	if endpoint != _token_endpoint:
		_reconnect_token = ""
		_token_endpoint = endpoint
	multiplayer_peer = WebSocketMultiplayerPeer.new()
	var error := multiplayer_peer.create_client(endpoint)
	if error != OK:
		multiplayer_peer = null
		_emit_lobby_error("Could not connect to the game server.")
		return false
	room_code = endpoint
	SettingsManager.set_last_room_code(endpoint)
	local_player_info["is_host"] = false
	is_connecting = true
	multiplayer.multiplayer_peer = multiplayer_peer
	return true

func leave_game() -> void:
	if multiplayer.multiplayer_peer != null:
		multiplayer.multiplayer_peer.close()
		multiplayer.multiplayer_peer = null
	multiplayer_peer = null
	room_code = ""
	players.clear()
	_unregistered_deadlines.clear()
	local_player_info["is_host"] = false
	is_connecting = false

func forget_reconnect_token() -> void:
	_reconnect_token = ""
	_token_endpoint = ""

func get_room_code() -> String:
	return room_code

func get_detected_host_lan_ip() -> String:
	return "Dedicated server"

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

func _on_player_connected(peer_id: int) -> void:
	if dedicated_server:
		# Bound the waiting queue as well as registered seats. This is a small
		# single-match service, so there is no reason to retain a large lobby queue.
		if multiplayer.get_peers().size() > MAX_PLAYERS * 2:
			call_deferred("_disconnect_rejected_peer", peer_id)
			return
		_unregistered_deadlines[peer_id] = Time.get_ticks_msec() + 10000

func _on_player_disconnected(peer_id: int) -> void:
	_unregistered_deadlines.erase(peer_id)
	var was_registered := players.has(peer_id)
	players.erase(peer_id)
	if was_registered:
		# GameManager starts grace before the lifecycle reacts to the new roster.
		player_disconnected.emit(peer_id)
		players_updated.emit()
	if dedicated_server:
		_broadcast_roster()
		_refresh_play_again_quorum()

func _on_connected_ok() -> void:
	is_connecting = false
	_register_player.rpc_id(1, {"name": local_player_info["name"], "token": _reconnect_token})

func _on_connected_fail() -> void:
	leave_game()
	_emit_lobby_error("WebSocket connection failed. Check the URL and certificate.")

func _on_server_disconnected() -> void:
	leave_game()
	server_disconnected.emit()

func _public_info(info: Dictionary) -> Dictionary:
	return {"name": str(info.get("name", "Player")), "is_host": false}

func _broadcast_roster() -> void:
	if not dedicated_server or multiplayer_peer == null:
		return
	# Only registered peers receive a roster; tokens are never part of it.
	var roster: Dictionary = {}
	for peer_id in players:
		roster[peer_id] = _public_info(players[peer_id])
	for peer_id in players:
		sync_roster.rpc_id(int(peer_id), roster)

@rpc("authority", "call_remote", "reliable")
func sync_roster(roster: Dictionary) -> void:
	players = roster.duplicate(true)
	players_updated.emit()

@rpc("any_peer", "call_remote", "reliable")
func _register_player(info: Dictionary, explicit_id: int = -1) -> void:
	if not dedicated_server or not multiplayer.is_server():
		return
	var sender_id := multiplayer.get_remote_sender_id()
	if sender_id <= 1 or (explicit_id != -1 and explicit_id != sender_id) or players.has(sender_id):
		return
	if not (info.get("name") is String) or not (info.get("token", "") is String):
		call_deferred("_disconnect_rejected_peer", sender_id)
		return
	var canonical_info := {"name": str(info["name"]).strip_edges().left(32), "is_host": false}
	if str(canonical_info["name"]).is_empty():
		canonical_info["name"] = "Player"
	# Only this lookup can produce the trusted reconnect seat. Client supplied
	# is_host/reconnect_idx/seat fields are ignored.
	var reconnect_idx := find_reconnect_seat(str(info.get("token", "")))
	canonical_info["reconnect_idx"] = reconnect_idx
	if reconnect_idx >= 0:
		canonical_info["name"] = str(GameManager.players_info[reconnect_idx]["name"])
	if not registration_validator.is_valid() or not registration_validator.call(sender_id, canonical_info):
		call_deferred("_disconnect_rejected_peer", sender_id)
		return
	_unregistered_deadlines.erase(sender_id)
	players[sender_id] = _public_info(canonical_info)
	sync_match_settings.rpc_id(sender_id, match_settings)
	# Rebinding happens in GameManager's signal handler before a snapshot is sent.
	player_connected.emit(sender_id, canonical_info)
	_broadcast_roster()
	players_updated.emit()

func _disconnect_rejected_peer(peer_id: int) -> void:
	if multiplayer_peer != null and multiplayer.get_peers().has(peer_id):
		multiplayer_peer.disconnect_peer(peer_id)

func bind_match_tokens() -> void:
	if not dedicated_server or not multiplayer.is_server():
		return
	_match_generation += 1
	_seat_tokens.clear()
	var crypto := Crypto.new()
	for peer_id in GameManager.peer_to_idx:
		var seat: int = int(GameManager.peer_to_idx[peer_id])
		var bytes := crypto.generate_random_bytes(32)
		if bytes.size() != 32:
			push_error("Could not generate reconnect credential")
			get_tree().quit(1)
			return
		var token := bytes.hex_encode()
		_seat_tokens[seat] = {"token": token, "generation": _match_generation}
		receive_reconnect_token.rpc_id(int(peer_id), token)

func find_reconnect_seat(token: String) -> int:
	if not dedicated_server or not multiplayer.is_server() or token.length() != 64:
		return -1
	var now := Time.get_ticks_msec()
	var crypto := Crypto.new()
	for seat in _seat_tokens:
		var credential: Dictionary = _seat_tokens[seat]
		if int(credential["generation"]) != _match_generation:
			continue
		if not crypto.constant_time_compare(str(credential["token"]).to_utf8_buffer(), token.to_utf8_buffer()):
			continue
		if not GameManager._pending_disconnect_deadlines_msec.has(seat) \
				or int(GameManager._pending_disconnect_deadlines_msec[seat]) <= now \
				or GameManager.idx_to_peer.has(seat):
			return -1
		if int(seat) < 0 or int(seat) >= GameManager.players_info.size() \
				or GameManager.players_info[int(seat)].get("is_eliminated", true):
			return -1
		return int(seat)
	return -1

@rpc("authority", "call_remote", "reliable")
func receive_reconnect_token(token: String) -> void:
	if token.length() == 64:
		_reconnect_token = token
		_token_endpoint = room_code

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
	if not dedicated_server or not multiplayer.is_server() \
			or GameManager.current_state != GameManager.GameState.GAME_OVER:
		return
	var sender_id := multiplayer.get_remote_sender_id()
	if not players.has(sender_id) or not GameManager.peer_to_idx.has(sender_id):
		return
	if players.size() < dedicated_minimum_players:
		return
	if not play_again_votes.has(sender_id):
		play_again_votes.append(sender_id)
	_refresh_play_again_quorum()

func _refresh_play_again_quorum() -> void:
	if not dedicated_server or not multiplayer.is_server() \
			or GameManager.current_state != GameManager.GameState.GAME_OVER:
		return
	var eligible_peers: Array = []
	for peer_id in GameManager.peer_to_idx:
		var player_idx: int = int(GameManager.peer_to_idx[peer_id])
		if players.has(peer_id) and not GameManager.players_info[player_idx].get("is_bot", false):
			eligible_peers.append(peer_id)
	for voted_peer in play_again_votes.duplicate():
		if not eligible_peers.has(voted_peer):
			play_again_votes.erase(voted_peer)
	var human_count := eligible_peers.size()
	update_play_again_status.rpc(play_again_votes.size(), human_count)
	if human_count >= dedicated_minimum_players and play_again_votes.size() >= human_count:
		play_again_votes.clear()
		start_match.rpc(human_count)

@rpc("authority", "call_local", "reliable")
func update_play_again_status(voted_count: int, total_humans: int) -> void:
	play_again_votes_updated.emit(voted_count, total_humans)
