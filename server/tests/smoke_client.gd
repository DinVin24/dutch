extends Node

# Run this scene in a staged baseline client project, not the authority process.
# No UI is involved: all requests still travel through real WebSocket/Godot RPCs.
var deadline_msec: int = 0
var initialized: bool = false
var attempted_spoof: bool = false
var attempted_out_of_turn: bool = false
var completed_turn: bool = false
var turn_in_progress: bool = false
var resolved_draw: bool = false
var pending_action: String = ""
var action_deadline_msec: int = 0
var observed_turns: int = 0
var last_turn: int = -1
var seen_initial_peek: bool = false
var lobby_probe_sent: bool = false
var negative_probe_seq: int = -1
var negative_probe_player: int = -1
var negative_probe_verified: bool = false
var expected_players: int = 2
var finishing: bool = false
var test_exit_code: int = 0

func _ready() -> void:
	var server_url := OS.get_environment("DUTCH_TEST_ROOM")
	var username := OS.get_environment("DUTCH_TEST_NAME")
	var room_code := OS.get_environment("DUTCH_TEST_CODE")
	var mode := "join"
	var code_file := ""
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--room="):
			server_url = argument.trim_prefix("--room=")
		elif argument.begins_with("--code="):
			room_code = argument.trim_prefix("--code=")
		elif argument == "--create":
			mode = "create"
		elif argument.begins_with("--code-file="):
			code_file = argument.trim_prefix("--code-file=")
		elif argument.begins_with("--name="):
			username = argument.trim_prefix("--name=")
		elif argument.begins_with("--players="):
			var requested_players := argument.trim_prefix("--players=")
			if requested_players not in ["2", "3", "4"]:
				_fail("--players must be 2, 3, or 4")
				return
			expected_players = int(requested_players)
	if server_url.is_empty() or username.is_empty() or (mode == "join" and room_code.is_empty()):
		_fail("Server URL, username, and --create or --code are required")
		return
	NetworkManager._test_endpoint = server_url
	NetworkManager.set_local_player_name(username)
	NetworkManager.lobby_error.connect(_fail)
	NetworkManager.server_disconnected.connect(func(): _fail("Server disconnected"))
	NetworkManager.room_joined.connect(func(joined_code: String) -> void:
		print("DUTCH_TEST_ROOM_CODE=%s" % joined_code)
		if not code_file.is_empty():
			var f := FileAccess.open(code_file, FileAccess.WRITE)
			if f != null:
				f.store_string(joined_code)
				f.close()
	)
	multiplayer.connected_to_server.connect(_probe_before_match)
	GameManager.multiplayer_sync_applied.connect(_on_snapshot)
	deadline_msec = Time.get_ticks_msec() + 90000
	var ok: bool = NetworkManager.create_room() if mode == "create" else NetworkManager.join_room(room_code)
	if not ok:
		_fail("Could not begin room %s" % mode)

func _process(_delta: float) -> void:
	if finishing:
		return
	var now := Time.get_ticks_msec()
	if now >= deadline_msec:
		_fail("Timed out waiting for compatible authoritative game")
		return
	if not pending_action.is_empty() and now >= action_deadline_msec:
		var action := pending_action
		pending_action = ""
		if action == "draw_card" and not negative_probe_verified:
			_fail("No authoritative snapshot confirmed invalid-action rejection")
			return
		GameManager.request_action.rpc_id(1, action)

func _probe_before_match() -> void:
	# NetworkManager registered first, but the authority has not initialized seats.
	for action in ["draw_card", "buy_ability", "start_jump_in"]:
		GameManager.request_action.rpc_id(1, action)
	GameManager.request_action.rpc_id(1, "play_ability", {"ability_id": "refuel"})
	lobby_probe_sent = true
	print("LOBBY_PROBE_SENT: draw, buy ability, jump-in, unowned refuel")

func _on_snapshot() -> void:
	if finishing:
		return
	if GameManager.players_info.size() != expected_players or GameManager.num_players != expected_players:
		_fail("Expected exactly %d human seats" % expected_players)
		return
	if GameManager.peer_to_idx.has(1):
		_fail("Dedicated authority occupies a playable seat")
		return
	var local_idx := GameManager.local_player_idx
	var state := GameManager.current_state
	if not initialized:
		if state != GameManager.GameState.INITIAL_PEEK:
			return
		for player in GameManager.players_info:
			if player["hand"].size() != 4 or player["is_bot"]:
				_fail("Initial deal is not four cards per human")
				return
			for card in player["hand"]:
				if card.is_face_up:
					_fail("Initial hand contains a face-up card")
					return
		if GameManager.deck_manager.deck.size() != 52 - 4 * expected_players:
			_fail("Initial deck must contain %d undealt cards" % (52 - 4 * expected_players))
			return
		initialized = true
		seen_initial_peek = true
		# Registration must derive identity from the sending transport peer.
		NetworkManager._register_player.rpc_id(1, {"name": "FORGED", "is_host": true}, 1)
		attempted_spoof = true
		# Quotas and ownership are enforced on the authority, not just by UI.
		GameManager.request_action.rpc_id(1, "initial_peek_done")
		GameManager.request_action.rpc_id(1, "request_peek", {"owner_idx": (local_idx + 1) % expected_players, "card_idx": 0})
		GameManager.request_action.rpc_id(1, "request_peek", {"owner_idx": local_idx, "card_idx": "bad type"})
		for slot in range(3):
			GameManager.request_action.rpc_id(1, "request_peek", {"owner_idx": local_idx, "card_idx": slot})
		_schedule("initial_peek_done", 0.6)
		return
	for owner in range(GameManager.num_players):
		for slot in range(GameManager.players_info[owner].hand.size()):
			var hand_card: CardData = GameManager.players_info[owner].hand[slot]
			var permitted := state == GameManager.GameState.INITIAL_PEEK and owner == local_idx and slot < 2 and not GameManager.mp_initial_peek_finished
			if hand_card.identity_known and not permitted and state != GameManager.GameState.GAME_OVER:
				_fail("Snapshot leaked a hidden hand identity")
				return
	if GameManager.drawn_card_data != null:
		if GameManager.drawn_card_data.identity_known != (GameManager.current_player_index == local_idx):
			_fail("Pending draw visibility does not match its owner")
			return
	for deck_card in GameManager.deck_manager.deck:
		if deck_card.identity_known:
			_fail("Client obtained a deck identity")
			return
	for player in GameManager.players_info:
		if player["name"] == "FORGED":
			_fail("Authority accepted a forged registration")
			return
	if negative_probe_seq >= 0 and not negative_probe_verified and GameManager._mp_last_applied_sync_seq > negative_probe_seq:
		if state != GameManager.GameState.TURN_START_DRAW or GameManager.current_player_index != negative_probe_player \
				or GameManager.drawn_card_data != null or GameManager.deck_manager.deck.size() != 52 - 4 * expected_players:
			_fail("Invalid action changed the authoritative opening turn")
			return
		for player in GameManager.players_info:
			if player["beers"] != 3 or player["money"] != 0 or player["hand"].size() != 4:
				_fail("Invalid action changed opening resources")
				return
			for ability in player["abilities"]:
				if ability != "":
					_fail("Invalid action granted an ability")
					return
		negative_probe_verified = true
		print("PASS: invalid opening action rejected by authoritative snapshot")
	if state == GameManager.GameState.TURN_START_DRAW:
		if last_turn != GameManager.current_player_index:
			last_turn = GameManager.current_player_index
			observed_turns += 1
		if negative_probe_seq < 0:
			negative_probe_seq = GameManager._mp_last_applied_sync_seq
			negative_probe_player = GameManager.current_player_index
		if GameManager.current_player_index != local_idx:
			if not attempted_out_of_turn:
				GameManager.request_action.rpc_id(1, "draw_card")
				attempted_out_of_turn = true
		elif not completed_turn and not turn_in_progress and pending_action.is_empty():
			turn_in_progress = true
			# An empty cabinet grants no ability, even on the sender's own turn.
			GameManager.request_action.rpc_id(1, "play_ability", {"ability_id": "refuel"})
			_schedule("draw_card", 2.0)
	elif GameManager.current_player_index == local_idx and turn_in_progress:
		match state:
			GameManager.GameState.TURN_RESOLVE_DRAWN:
				if not resolved_draw and pending_action.is_empty() and GameManager.drawn_card_data != null:
					resolved_draw = true
					_schedule("discard_drawn", 0.2)
			GameManager.GameState.TURN_PEEK_ABILITY:
				if pending_action.is_empty():
					_schedule("complete_peek_ability", 0.2)
			GameManager.GameState.TURN_SWAP_ABILITY:
				GameManager.request_action.rpc_id(1, "complete_swap_ability", {"p1": local_idx, "c1": 0, "p2": (local_idx + 1) % expected_players, "c2": 0})
			GameManager.GameState.TURN_END_CHOICE:
				if pending_action.is_empty():
					completed_turn = true
					_schedule("end_turn", 0.2)
	if completed_turn and attempted_out_of_turn and lobby_probe_sent and negative_probe_verified and observed_turns >= expected_players + 1 and pending_action.is_empty():
		var count: int = GameManager.deck_manager.deck.size() + GameManager.deck_manager.discard_pile.size()
		for player in GameManager.players_info:
			count += player["hand"].size()
		if GameManager.drawn_card_data != null:
			count += 1
		if count != 52:
			_fail("Card conservation violated: %d" % count)
			return
		print("PASS: WebSocket client; lobby probes; %d human seats; four-card deal; initial peek; forged registration; rejected invalid action; full turn cycle; 52 cards" % expected_players)
		_finish(0)

func _schedule(action: String, delay_sec: float) -> void:
	pending_action = action
	action_deadline_msec = Time.get_ticks_msec() + int(delay_sec * 1000)

func _fail(reason: String) -> void:
	if finishing:
		return # Intentional transport shutdown can emit disconnect/error signals.
	print("FAIL: ", reason)
	_finish(1)

func _finish(exit_code: int) -> void:
	if finishing:
		return
	finishing = true
	test_exit_code = exit_code
	# Do not destroy native RTC objects from inside their snapshot callback.
	call_deferred("_leave_and_quit")

func _leave_and_quit() -> void:
	NetworkManager.leave_game()
	await get_tree().create_timer(1.0).timeout
	get_tree().quit(test_exit_code)
