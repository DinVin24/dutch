extends Node

# One process, two real WebSocket MultiplayerAPI roots. The second NetworkManager
# receives the token through its actual private authority RPC, not a test stub.
var client_network: Node
var failures: Array[String] = []
var peer_id: int = -1

func _ready() -> void:
	call_deferred("_run")

func _check(condition: bool, description: String) -> void:
	if not condition:
		failures.append(description)
		push_error(description)

func _run() -> void:
	NetworkManager.dedicated_server = true
	NetworkManager.registration_validator = func(_peer: int, _info: Dictionary) -> bool: return true
	_check(NetworkManager.host_game(), "Loopback WebSocket authority starts")
	if NetworkManager.multiplayer_peer == null:
		_finish()
		return
	_check(not NetworkManager.is_valid_endpoint("ws://example.com:9080"), "Non-loopback plaintext is rejected")
	_check(not NetworkManager.is_valid_endpoint("wss://user:secret@example.com"), "Credentials in endpoint URLs are rejected")
	_check(NetworkManager.is_valid_endpoint("wss://game.example.test/play"), "Secure endpoint is accepted")
	_check(NetworkManager.is_valid_endpoint(NetworkManager.room_code), "Literal loopback development endpoint is accepted")
	var client_root := Node.new()
	client_root.name = "TokenClient"
	add_child(client_root)
	get_tree().set_multiplayer(MultiplayerAPI.create_default_interface(), client_root.get_path())
	client_network = load("res://network_manager.gd").new()
	client_network.name = "NetworkManager"
	client_root.add_child(client_network)
	client_network.set_local_player_name("Token owner")
	_check(client_network.join_game(NetworkManager.room_code), "Real WebSocket client begins connecting")
	for _attempt in range(100):
		if NetworkManager.players.size() == 1:
			break
		await get_tree().create_timer(0.02).timeout
	_check(NetworkManager.players.size() == 1, "Real WebSocket client registers")
	if NetworkManager.players.size() != 1:
		_finish()
		return
	peer_id = int(NetworkManager.players.keys()[0])
	GameManager.players_info = [{"name": "Token owner", "is_eliminated": false, "is_bot": false}]
	GameManager.peer_to_idx = {peer_id: 0}
	GameManager.idx_to_peer = {0: peer_id}
	NetworkManager.bind_match_tokens()
	for _attempt in range(100):
		if str(client_network._reconnect_token).length() == 64:
			break
		await get_tree().create_timer(0.02).timeout
	var token: String = client_network._reconnect_token
	_check(token.length() == 64, "32 cryptographic random bytes arrive via private token RPC")
	_check(not JSON.stringify(NetworkManager.players).contains(token), "Server roster excludes token")
	_check(not JSON.stringify(client_network.players).contains(token), "Client roster excludes token")
	_check(NetworkManager._public_info({"name": "A", "token": token, "reconnect_idx": 0}) == {"name": "A", "is_host": false}, "Canonical public info excludes secrets and reconnect seat")
	GameManager._pending_disconnect_deadlines_msec[0] = Time.get_ticks_msec() + 15000
	_check(NetworkManager.find_reconnect_seat(token) == -1, "Token cannot claim a live seat")
	GameManager.idx_to_peer.clear()
	_check(NetworkManager.find_reconnect_seat(token) == 0, "Valid token resolves disconnected seat during grace")
	_check(NetworkManager.find_reconnect_seat("") == -1, "Missing token is rejected")
	_check(NetworkManager.find_reconnect_seat("0".repeat(64)) == -1, "Wrong token is rejected")
	GameManager._pending_disconnect_deadlines_msec[0] = Time.get_ticks_msec() - 1
	_check(NetworkManager.find_reconnect_seat(token) == -1, "Expired grace rejects token")
	GameManager._pending_disconnect_deadlines_msec[0] = Time.get_ticks_msec() + 15000
	GameManager.players_info[0]["is_eliminated"] = true
	_check(NetworkManager.find_reconnect_seat(token) == -1, "Eliminated seat rejects token")
	GameManager.players_info[0]["is_eliminated"] = false
	NetworkManager._match_generation += 1
	_check(NetworkManager.find_reconnect_seat(token) == -1, "Previous generation is rejected")
	NetworkManager.bind_match_tokens()
	var rotated: String = NetworkManager._seat_tokens[0]["token"]
	_check(rotated != token and rotated.length() == 64, "New match generates a new token")
	_check(NetworkManager.find_reconnect_seat(token) == -1, "Previous match token is rejected after rotation")
	_check(NetworkManager.find_reconnect_seat(rotated) == 0, "Current match credential resolves its seat")
	await get_tree().create_timer(0.1).timeout
	_check(client_network._reconnect_token == rotated, "Rotated token reaches only its intended client")
	# Duplicate registration must not replace the canonical active player name.
	client_network._register_player.rpc_id(1, {"name": "FORGED", "token": rotated, "reconnect_idx": 3, "is_host": true}, 1)
	await get_tree().create_timer(0.1).timeout
	_check(NetworkManager.players[peer_id]["name"] == "Token owner", "Forged and duplicate registration cannot replace identity")
	client_network.leave_game()
	_check(client_network._reconnect_token == rotated, "Temporary leave retains same-endpoint credential in memory")
	client_network.forget_reconnect_token()
	_check(client_network._reconnect_token == "", "Explicit forget clears client credential")
	GameManager._pending_disconnect_deadlines_msec.clear()
	GameManager.peer_to_idx.clear()
	GameManager.idx_to_peer.clear()
	_finish()

func _finish() -> void:
	if client_network != null:
		client_network.leave_game()
	NetworkManager.leave_game()
	if failures.is_empty():
		print("PASS: WebSocket registration, private token delivery, roster confidentiality, ownership/grace/generation checks and credential rotation")
	else:
		print("FAIL: %d transport checks" % failures.size())
	get_tree().quit(0 if failures.is_empty() else 1)
