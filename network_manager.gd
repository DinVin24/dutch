extends Node

const DEFAULT_PORT = 8910
const MAX_CLIENTS = 4
const MAX_NAME_LENGTH = 16
const DEFAULT_PLAYER_NAME = "Player"
const PROFILE_PATH = "user://player_profile.cfg"

var listen_port: int = DEFAULT_PORT
var peer: ENetMultiplayerPeer = null
var player_name: String = DEFAULT_PLAYER_NAME

signal player_connected(id: int)
signal player_disconnected(id: int)
signal connected_to_server
signal connection_failed
signal server_disconnected
signal lobby_roster_updated

# peer_id -> {"name": String, "is_ready": bool}
var players : Dictionary = {} 

func _ready() -> void:
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)
	_load_profile()

func override_port(p: int) -> void:
	listen_port = clampi(p, 1024, 65535)


func get_listen_port() -> int:
	return listen_port


func set_player_name(new_name: String, persist: bool = true) -> void:
	player_name = _sanitize_name(new_name)
	if persist:
		_save_profile()


func _sanitize_name(raw: String) -> String:
	var trimmed: String = raw.strip_edges()
	if trimmed.is_empty():
		return DEFAULT_PLAYER_NAME
	if trimmed.length() > MAX_NAME_LENGTH:
		trimmed = trimmed.substr(0, MAX_NAME_LENGTH)
	return trimmed


func _load_profile() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(PROFILE_PATH) == OK:
		var stored = cfg.get_value("profile", "player_name", DEFAULT_PLAYER_NAME)
		player_name = _sanitize_name(str(stored))
	else:
		player_name = DEFAULT_PLAYER_NAME


func _save_profile() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("profile", "player_name", player_name)
	cfg.save(PROFILE_PATH)


func host_game() -> Error:
	peer = ENetMultiplayerPeer.new()
	var error = peer.create_server(listen_port, MAX_CLIENTS)
	if error != OK:
		return error
		
	multiplayer.multiplayer_peer = peer
	
	# Register host locally using the configured player name.
	players[1] = {"name": player_name, "is_ready": true}
	lobby_roster_updated.emit()
	return OK

func join_game(address: String) -> Error:
	peer = ENetMultiplayerPeer.new()
	if address.is_empty():
		address = "127.0.0.1" # Default to localhost
	var error = peer.create_client(address, listen_port)
	if error != OK:
		return error
		
	multiplayer.multiplayer_peer = peer
	return OK

func stop_network() -> void:
	if peer:
		peer.close()
	multiplayer.multiplayer_peer = null
	players.clear()
	lobby_roster_updated.emit()

func _on_peer_connected(id: int) -> void:
	print("NetworkManager: Player connected ", id)

func _on_peer_disconnected(id: int) -> void:
	print("NetworkManager: Player disconnected ", id)
	if players.has(id):
		players.erase(id)
		player_disconnected.emit(id)
		lobby_roster_updated.emit()

func _on_connected_to_server() -> void:
	print("NetworkManager: Connected to server successfully.")
	# When connected, tell the server our chosen player name.
	rpc_id(1, "register_player", player_name)
	connected_to_server.emit()
	
func _on_connection_failed() -> void:
	print("NetworkManager: Failed to connect to server.")
	multiplayer.multiplayer_peer = null
	connection_failed.emit()

func _on_server_disconnected() -> void:
	print("NetworkManager: Server disconnected.")
	multiplayer.multiplayer_peer = null
	players.clear()
	server_disconnected.emit()

@rpc("any_peer", "call_remote", "reliable")
func register_player(requested_name: String) -> void:
	var id = multiplayer.get_remote_sender_id()
	var clean_name := _sanitize_name(requested_name)
	# Ensure uniqueness on the host side so UI stays readable.
	var final_name := _make_unique_name(clean_name, id)
	players[id] = {"name": final_name, "is_ready": false}
	
	if multiplayer.is_server():
		# Sync the updated roster back to all clients
		sync_players.rpc(players)
		lobby_roster_updated.emit()


func _make_unique_name(base: String, owner_id: int) -> String:
	var taken := {}
	for id in players.keys():
		if id == owner_id:
			continue
		taken[str(players[id].name).to_lower()] = true
	if not taken.has(base.to_lower()):
		return base
	var suffix := 2
	while taken.has(("%s_%d" % [base, suffix]).to_lower()):
		suffix += 1
	return "%s_%d" % [base, suffix]

@rpc("authority", "call_local", "reliable")
func sync_players(server_players: Dictionary) -> void:
	players = server_players
	lobby_roster_updated.emit()
