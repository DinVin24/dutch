extends Node

# One process, real WebSocket MultiplayerAPI roots. Client NetworkManager instances
# receive room codes, errors, and tokens through real authority RPCs.
var client_network: Node
var client_two: Node
var failures: Array[String] = []
var last_client_error: String = ""

func _ready() -> void:
	call_deferred("_run")

func _check(condition: bool, description: String) -> void:
	if not condition:
		failures.append(description)
		push_error(description)

func _make_client(root_name: String, player_name: String) -> Node:
	var client_root := Node.new()
	client_root.name = root_name
	add_child(client_root)
	get_tree().set_multiplayer(MultiplayerAPI.create_default_interface(), client_root.get_path())
	var nm: Node = load("res://network_manager.gd").new()
	nm.name = "NetworkManager"
	client_root.add_child(nm)
	nm.set_local_player_name(player_name)
	nm.lobby_error.connect(func(msg: String) -> void:
		last_client_error = msg
	)
	return nm

func _wait_for(check: Callable, timeout_sec: float = 2.5) -> bool:
	var attempts := int(timeout_sec / 0.02)
	for _i in range(attempts):
		if check.call():
			return true
		await get_tree().create_timer(0.02).timeout
	return false

func _run() -> void:
	NetworkManager.dedicated_server = true
	_check(NetworkManager.host_game(), "Loopback WebSocket authority starts")
	if NetworkManager.multiplayer_peer == null:
		_finish()
		return
	var endpoint: String = NetworkManager.server_endpoint
	_check(not NetworkManager.is_valid_endpoint("ws://example.com:9080"), "Non-loopback plaintext is rejected")
	_check(not NetworkManager.is_valid_endpoint("wss://user:secret@example.com"), "Credentials in endpoint URLs are rejected")
	_check(NetworkManager.is_valid_endpoint("wss://game.example.test/play"), "Secure endpoint is accepted")
	_check(NetworkManager.is_valid_endpoint(endpoint), "Literal loopback development endpoint is accepted")
	_check(NetworkManager.is_valid_room_code("ab12cd"), "Alphanumeric room code validates")
	_check(not NetworkManager.is_valid_room_code("wss://maestriisigma.ro"), "URL is rejected as a room code")
	_check(not NetworkManager.is_valid_room_code("ab"), "Short room code is rejected")

	client_network = _make_client("TokenClient", "Token owner")
	client_network._test_endpoint = endpoint
	_check(client_network.create_room(), "Client 1 begins room creation")
	await _wait_for(func() -> bool: return not client_network.room_code.is_empty())
	var room_code: String = client_network.room_code
	_check(NetworkManager.is_valid_room_code(room_code) and NetworkManager.rooms.has(room_code), "Authority created isolated room with valid code")
	if not NetworkManager.rooms.has(room_code):
		_finish()
		return

	var room: Node = NetworkManager.rooms[room_code]
	var peer_id := int(room.players.keys()[0])
	var gm: Node = room.game_manager
	gm.players_info = [{"name": "Token owner", "is_eliminated": false, "is_bot": false}]
	gm.peer_to_idx = {peer_id: 0}
	gm.idx_to_peer = {0: peer_id}
	room.bind_match_tokens()
	await _wait_for(func() -> bool: return str(client_network._reconnect_token).length() == 64)
	var token: String = client_network._reconnect_token
	_check(token.length() == 64, "32 cryptographic random bytes arrive via private token RPC")
	_check(client_network._token_room_code == room_code, "Client scopes token to its room code")
	_check(not JSON.stringify(room.players).contains(token), "Server room roster excludes token")
	_check(not JSON.stringify(client_network.players).contains(token), "Client roster excludes token")
	_check(NetworkManager._public_info({"name": "A", "token": token, "reconnect_idx": 0}) == {"name": "A", "is_host": false}, "Canonical public info excludes secrets and reconnect seat")

	gm._pending_disconnect_deadlines_msec[0] = Time.get_ticks_msec() + 15000
	_check(room.find_reconnect_seat(token) == -1, "Token cannot claim a live seat")
	gm.idx_to_peer.clear()
	_check(room.find_reconnect_seat(token) == 0, "Valid token resolves disconnected seat during grace")
	_check(room.find_reconnect_seat("") == -1, "Missing token is rejected")
	_check(room.find_reconnect_seat("0".repeat(64)) == -1, "Wrong token is rejected")
	gm._pending_disconnect_deadlines_msec[0] = Time.get_ticks_msec() - 1
	_check(room.find_reconnect_seat(token) == -1, "Expired grace rejects token")
	gm._pending_disconnect_deadlines_msec[0] = Time.get_ticks_msec() + 15000
	gm.players_info[0]["is_eliminated"] = true
	_check(room.find_reconnect_seat(token) == -1, "Eliminated seat rejects token")
	gm.players_info[0]["is_eliminated"] = false
	room._match_generation += 1
	_check(room.find_reconnect_seat(token) == -1, "Previous generation is rejected")
	room.bind_match_tokens()
	var rotated: String = room._seat_tokens[0]["token"]
	_check(rotated != token and rotated.length() == 64, "New match generates a new token")
	_check(room.find_reconnect_seat(token) == -1, "Previous match token is rejected after rotation")
	_check(room.find_reconnect_seat(rotated) == 0, "Current match credential resolves its seat")
	await _wait_for(func() -> bool: return client_network._reconnect_token == rotated)
	_check(client_network._reconnect_token == rotated, "Rotated token reaches only its intended client")

	# Duplicate registration must not replace canonical active player name.
	client_network._register_player.rpc_id(1, {"mode": "join", "room_code": room_code, "name": "FORGED", "token": rotated, "is_host": true}, 1)
	await get_tree().create_timer(0.1).timeout
	_check(room.players[peer_id]["name"] == "Token owner", "Forged and duplicate registration cannot replace identity")

	# Second client creates a second isolated room; Room A's token cannot access Room B.
	client_two = _make_client("SecondClient", "OtherOwner")
	client_two._test_endpoint = endpoint
	_check(client_two.create_room(), "Client 2 begins creating separate room")
	await _wait_for(func() -> bool: return not client_two.room_code.is_empty())
	var room_code_b: String = client_two.room_code
	_check(room_code_b != room_code and NetworkManager.rooms.has(room_code_b), "Second room receives distinct code")
	var room_b: Node = NetworkManager.rooms[room_code_b]
	_check(room_b.find_reconnect_seat(rotated) == -1, "Room A token is rejected by Room B")

	# Unknown room error reaches client cleanly.
	last_client_error = ""
	client_two.leave_game()
	await _wait_for(func() -> bool: return not NetworkManager.rooms.has(room_code_b))
	_check(not NetworkManager.rooms.has(room_code_b), "Empty waiting room is cleaned up without stopping server")
	client_two.join_room("ZZZZZZ")
	await _wait_for(func() -> bool: return not last_client_error.is_empty())
	_check("not found" in last_client_error, "Unknown room code produces clear error: %s" % last_client_error)

	# Leaving retains same-room credential in memory; joining a different room clears it; forget clears it.
	client_network.leave_game()
	_check(client_network._reconnect_token == rotated and client_network._token_room_code == room_code, "Temporary leave retains same-room credential in memory")
	client_network.forget_reconnect_token()
	_check(client_network._reconnect_token == "" and client_network._token_room_code == "", "Explicit forget clears client credential and room binding")

	gm._pending_disconnect_deadlines_msec.clear()
	gm.peer_to_idx.clear()
	gm.idx_to_peer.clear()
	_finish()

func _finish() -> void:
	if client_network != null:
		client_network.leave_game()
	if client_two != null:
		client_two.leave_game()
	NetworkManager.leave_game()
	if failures.is_empty():
		print("PASS: multi-room registration, room-scoped private tokens, cross-room isolation, unknown-room errors, and lifecycle cleanup")
	else:
		print("FAIL: %d transport checks" % failures.size())
	get_tree().quit(0 if failures.is_empty() else 1)
