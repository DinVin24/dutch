extends Node

# Run one owner and one passive buddy against the temporary dedicated authority.
# The owner attempts name-only and wrong-token re-entry, then recovers its seat.
enum Phase { INITIAL, WAITING, NAME_ONLY, WRONG_TOKEN, REJOIN, FINISHING }
var phase: Phase = Phase.INITIAL
var endpoint: String = ""
var target_room_code: String = ""
var code_file: String = ""
var role: String = "owner"
var username: String = "ReconnectOwner"
var deadline_msec: int = 0
var peek_started: bool = false
var rejection_seen: bool = false
var started_reconnect: bool = false
var saved_seat: int = -1
var saved_peer: int = -1
var saved_token: String = ""
var saved_beers: int = -1
var saved_money: int = -1
var saved_deck_count: int = -1
var resumed: bool = false
var result_code: int = 0

func _ready() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--room="):
			endpoint = argument.trim_prefix("--room=")
		elif argument.begins_with("--code="):
			target_room_code = argument.trim_prefix("--code=")
		elif argument.begins_with("--code-file="):
			code_file = argument.trim_prefix("--code-file=")
		elif argument.begins_with("--role="):
			role = argument.trim_prefix("--role=")
	username = "ReconnectOwner" if role == "owner" else "ReconnectBuddy"
	deadline_msec = Time.get_ticks_msec() + 30000
	NetworkManager.set_local_player_name(username)
	NetworkManager.lobby_error.connect(_on_connection_error)
	NetworkManager.server_disconnected.connect(_on_disconnected)
	NetworkManager.room_joined.connect(func(joined_code: String) -> void:
		target_room_code = joined_code
		if not code_file.is_empty():
			var f := FileAccess.open(code_file, FileAccess.WRITE)
			if f != null:
				f.store_string(joined_code)
				f.close()
	)
	GameManager.multiplayer_sync_applied.connect(_on_snapshot)
	if endpoint.is_empty() or role not in ["owner", "buddy"]:
		_fail("Invalid test endpoint/role")
		return
	var started: bool = NetworkManager.create_room(endpoint) if role == "buddy" else NetworkManager.join_room(endpoint, target_room_code)
	if not started:
		_fail("Failed connection setup")

func _process(_delta: float) -> void:
	if phase != Phase.FINISHING and Time.get_ticks_msec() >= deadline_msec:
		_fail("Reconnect scenario exceeded its 30-second bound")

func _on_snapshot() -> void:
	if phase == Phase.FINISHING:
		return
	if phase in [Phase.NAME_ONLY, Phase.WRONG_TOKEN]:
		_fail("An unauthorized registration obtained a match snapshot")
		return
	var state := GameManager.current_state
	if state == GameManager.GameState.INITIAL_PEEK and not peek_started:
		peek_started = true
		var seat: int = GameManager.local_player_idx
		for slot in range(2):
			GameManager.request_action.rpc_id(1, "request_peek", {"owner_idx": seat, "card_idx": slot})
		call_deferred("_complete_initial_peek")
	if state != GameManager.GameState.TURN_START_DRAW:
		return
	if phase == Phase.REJOIN:
		var seat: int = GameManager.local_player_idx
		if seat != saved_seat or multiplayer.get_unique_id() == saved_peer:
			_fail("Reconnect did not bind the new transport peer to the original seat")
			return
		var player: Dictionary = GameManager.players_info[seat]
		if player["name"] != username or player["is_eliminated"] \
				or int(player["beers"]) != saved_beers or int(player["money"]) != saved_money \
				or player["hand"].size() != 4 or GameManager.deck_manager.deck.size() != saved_deck_count:
			_fail("Reconnect changed the original seat or authoritative resources")
			return
		for p in GameManager.players_info:
			for card in p["hand"]:
				if card.identity_known:
					_fail("Reconnect snapshot revealed a face-down hand identity")
					return
		for card in GameManager.deck_manager.deck:
			if card.identity_known:
				_fail("Reconnect snapshot revealed a deck identity")
				return
		if GameManager.get_disconnect_pending_remaining_ms_snapshot()[seat] > 0:
			_fail("Successful reconnect retained the seat's disconnect grace")
			return
		resumed = true
		return
	if role == "owner" and not started_reconnect and not NetworkManager._reconnect_token.is_empty():
		started_reconnect = true
		phase = Phase.WAITING
		call_deferred("_run_reconnect")
	elif role == "buddy" and phase == Phase.INITIAL:
		phase = Phase.WAITING
		print("PASS: passive buddy completed initial peeks and is holding the match")

func _complete_initial_peek() -> void:
	await get_tree().create_timer(0.2).timeout
	if phase != Phase.FINISHING:
		GameManager.request_action.rpc_id(1, "initial_peek_done")

func _wait_for(check: Callable, timeout_msec: int) -> bool:
	var until := Time.get_ticks_msec() + timeout_msec
	while phase != Phase.FINISHING and Time.get_ticks_msec() < until:
		if check.call():
			return true
		await get_tree().create_timer(0.02).timeout
	return false

func _run_reconnect() -> void:
	saved_seat = GameManager.local_player_idx
	saved_peer = multiplayer.get_unique_id()
	saved_token = NetworkManager._reconnect_token
	saved_beers = int(GameManager.players_info[saved_seat]["beers"])
	saved_money = int(GameManager.players_info[saved_seat]["money"])
	saved_deck_count = GameManager.deck_manager.deck.size()
	NetworkManager.leave_game()
	await get_tree().create_timer(0.3).timeout
	# The same display name, with no credential, must not reclaim the held seat.
	phase = Phase.NAME_ONLY
	rejection_seen = false
	NetworkManager._reconnect_token = ""
	if not NetworkManager.join_room(endpoint, target_room_code):
		_fail("Could not begin the name-only rejection probe")
		return
	if not await _wait_for(func(): return rejection_seen, 2000):
		_fail("Name-only impersonation was not rejected promptly")
		return
	if phase == Phase.FINISHING:
		return
	phase = Phase.WRONG_TOKEN
	rejection_seen = false
	NetworkManager._reconnect_token = "0".repeat(64)
	NetworkManager._token_endpoint = endpoint
	NetworkManager._token_room_code = target_room_code
	if not NetworkManager.join_room(endpoint, target_room_code):
		_fail("Could not begin the wrong-token rejection probe")
		return
	if not await _wait_for(func(): return rejection_seen, 2000):
		_fail("Wrong-token impersonation was not rejected promptly")
		return
	if phase == Phase.FINISHING:
		return
	phase = Phase.REJOIN
	NetworkManager._reconnect_token = saved_token
	NetworkManager._token_endpoint = endpoint
	NetworkManager._token_room_code = target_room_code
	if not NetworkManager.join_room(endpoint, target_room_code):
		_fail("Could not begin valid-token recovery")
		return
	if not await _wait_for(func(): return resumed, 3000):
		_fail("Valid token did not recover its seat before disconnect grace")
		return
	print("PASS: actual match reconnect; name-only and wrong-token impersonation rejected; original seat and resources recovered on new peer; hidden identities remain private")
	_finish(0)

func _on_connection_error(message: String) -> void:
	if phase in [Phase.NAME_ONLY, Phase.WRONG_TOKEN]:
		rejection_seen = true
	elif phase != Phase.FINISHING:
		_fail("Unexpected connection error: " + message)

func _on_disconnected() -> void:
	if phase in [Phase.NAME_ONLY, Phase.WRONG_TOKEN]:
		rejection_seen = true
	elif phase != Phase.FINISHING:
		_fail("Unexpected server disconnection")

func _fail(reason: String) -> void:
	if phase == Phase.FINISHING:
		return
	print("FAIL: ", reason)
	_finish(1)

func _finish(code: int) -> void:
	phase = Phase.FINISHING
	result_code = code
	call_deferred("_leave_and_quit")

func _leave_and_quit() -> void:
	NetworkManager.leave_game()
	await get_tree().create_timer(0.1).timeout
	get_tree().quit(result_code)
