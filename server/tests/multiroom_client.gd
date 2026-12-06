extends Node

var server_url: String = ""
var room_code: String = ""
var role: String = ""
var username: String = ""
var code_file: String = ""
var done_flag_file: String = ""
var expected_substr: String = ""

var finishing: bool = false
var exit_code: int = 0
var deadline_msec: int = 0

var saw_initial_peek: bool = false
var sent_peek_done: bool = false
var sent_game_over_trigger: bool = false
var voted_rematch: bool = false
var saw_rematch_peek: bool = false
var initial_token: String = ""
var saw_foreign_emote: bool = false
var watcher_verified_after_flag: bool = false
var watcher_drew: bool = false
var watcher_discarded: bool = false
var last_error: String = ""

func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--room="):
			server_url = arg.trim_prefix("--room=")
		elif arg.begins_with("--code="):
			room_code = arg.trim_prefix("--code=")
		elif arg.begins_with("--role="):
			role = arg.trim_prefix("--role=")
		elif arg.begins_with("--name="):
			username = arg.trim_prefix("--name=")
		elif arg.begins_with("--code-file="):
			code_file = arg.trim_prefix("--code-file=")
		elif arg.begins_with("--done-file="):
			done_flag_file = arg.trim_prefix("--done-file=")
		elif arg.begins_with("--expect="):
			expected_substr = arg.trim_prefix("--expect=")

	deadline_msec = Time.get_ticks_msec() + 45000
	NetworkManager._test_endpoint = server_url
	NetworkManager.set_local_player_name(username)
	NetworkManager.lobby_error.connect(_on_lobby_error)
	NetworkManager.server_disconnected.connect(_on_server_disconnected)
	NetworkManager.room_joined.connect(_on_room_joined)
	NetworkManager.players_updated.connect(func(): print("DUTCH_TEST_ROSTER=%d" % NetworkManager.players.size()))
	GameManager.multiplayer_sync_applied.connect(_on_snapshot)
	GameManager.player_emoted.connect(_on_emote)

	if role in ["room_a_leader", "room_b_leader", "room_c_leader"]:
		if not NetworkManager.create_room():
			_fail("Could not create room")
	elif role == "probe_bogus_token":
		NetworkManager._reconnect_token = "f".repeat(64)
		NetworkManager._token_endpoint = server_url
		NetworkManager._token_room_code = NetworkManager.normalize_room_code(room_code)
		if not NetworkManager.join_room(room_code):
			_fail("Could not start bogus-token probe")
	elif role.begins_with("probe_"):
		NetworkManager.forget_reconnect_token()
		if not NetworkManager.join_room(room_code):
			_fail("Could not start error probe")
	else:
		if not NetworkManager.join_room(room_code):
			_fail("Could not join room")

func _process(_delta: float) -> void:
	if finishing:
		return
	if Time.get_ticks_msec() >= deadline_msec:
		_fail("Timed out in role %s (last_error=%s)" % [role, last_error])
		return
	if role == "room_b_leader" and not watcher_verified_after_flag and not done_flag_file.is_empty() and FileAccess.file_exists(done_flag_file):
		watcher_verified_after_flag = true
		if saw_foreign_emote:
			_fail("Room B received an emote from Room A")
			return
		if GameManager.current_state != GameManager.GameState.TURN_START_DRAW:
			_fail("Room B state was disrupted by Room A (%s)" % GameManager.GameState.keys()[GameManager.current_state])
			return
		# Prove Room B still plays normally after Room A finished and exited.
		if GameManager.current_player_index == GameManager.local_player_idx and not watcher_drew:
			watcher_drew = true
			GameManager.request_action.rpc_id(1, "draw_card")
		elif not watcher_drew:
			# Even if follower starts first, verify isolation and finish cleanly.
			print("PASS: room_b_leader isolated from Room A")
			_finish(0)

func _on_room_joined(joined_code: String) -> void:
	room_code = joined_code
	if not code_file.is_empty():
		var f := FileAccess.open(code_file, FileAccess.WRITE)
		if f != null:
			f.store_string(joined_code)
			f.close()
	if role.begins_with("probe_"):
		_fail("Expected probe rejection '%s', but joined room %s" % [expected_substr, joined_code])

func _on_lobby_error(msg: String) -> void:
	last_error = msg
	if role.begins_with("probe_"):
		if expected_substr in msg:
			print("PASS: %s -> %s" % [role, msg])
			_finish(0)
		else:
			_fail("Probe %s got unexpected error '%s' (expected '%s')" % [role, msg, expected_substr])
		return
	_fail("Unexpected lobby error: %s" % msg)

func _on_server_disconnected() -> void:
	if finishing:
		return
	if role.begins_with("probe_"):
		_fail("Probe disconnected without error message")
		return
	_fail("Unexpected server disconnect")

func _on_emote(player_idx: int, emote_id: String) -> void:
	if role in ["room_b_leader", "room_b_follower"]:
		saw_foreign_emote = true
		_fail("Cross-room emote leak: P%d %s" % [player_idx, emote_id])

func _on_snapshot() -> void:
	if finishing or role.begins_with("probe_"):
		return
	for p in GameManager.players_info:
		var pname := str(p.get("name", ""))
		if role.begins_with("room_a_") and not pname.begins_with("A_"):
			_fail("Room A saw non-Room-A player: %s" % pname)
			return
		if role.begins_with("room_b_") and not pname.begins_with("B_"):
			_fail("Room B saw non-Room-B player: %s" % pname)
			return

	var state := GameManager.current_state
	if not saw_initial_peek and state == GameManager.GameState.INITIAL_PEEK:
		print("DUTCH_TEST_MATCH_READY")
	if role.begins_with("room_c_"):
		return

	if state == GameManager.GameState.INITIAL_PEEK:
		if not saw_initial_peek:
			saw_initial_peek = true
			initial_token = NetworkManager._reconnect_token
			var seat := GameManager.local_player_idx
			GameManager.request_action.rpc_id(1, "request_peek", {"owner_idx": seat, "card_idx": 0})
			GameManager.request_action.rpc_id(1, "request_peek", {"owner_idx": seat, "card_idx": 1})
			call_deferred("_send_peek_done")
		elif voted_rematch and not saw_rematch_peek:
			saw_rematch_peek = true
			if NetworkManager._reconnect_token == initial_token or NetworkManager._reconnect_token.length() != 64:
				_fail("Rematch did not rotate reconnect token")
				return
			for p in GameManager.players_info:
				if int(p["beers"]) != 3 or p["hand"].size() != 4:
					_fail("Rematch did not reset player resources")
					return
			print("PASS: %s isolated, rematch reset hands and rotated token" % role)
			_finish(0)
		return

	if role == "room_a_leader":
		if state == GameManager.GameState.TURN_START_DRAW and not sent_game_over_trigger:
			sent_game_over_trigger = true
			GameManager.request_emote("laugh")
			for _i in range(3):
				GameManager.request_action.rpc_id(1, "drink_beer")
		elif state == GameManager.GameState.GAME_OVER and not voted_rematch:
			voted_rematch = true
			NetworkManager.vote_play_again.rpc()
	elif role == "room_a_follower":
		if state == GameManager.GameState.GAME_OVER and not voted_rematch:
			voted_rematch = true
			NetworkManager.vote_play_again.rpc()
	elif role == "room_b_leader":
		if watcher_drew and not watcher_discarded and state == GameManager.GameState.TURN_RESOLVE_DRAWN:
			watcher_discarded = true
			GameManager.request_action.rpc_id(1, "discard_drawn")
		elif watcher_discarded and state in [GameManager.GameState.TURN_END_CHOICE, GameManager.GameState.TURN_PEEK_ABILITY, GameManager.GameState.TURN_SWAP_ABILITY, GameManager.GameState.TURN_START_DRAW]:
			print("PASS: room_b_leader completed isolated turn after Room A exited")
			_finish(0)
	elif role == "room_b_follower":
		if not done_flag_file.is_empty() and FileAccess.file_exists(done_flag_file):
			if saw_foreign_emote:
				_fail("Room B follower received Room A emote")
				return
			print("PASS: room_b_follower isolated from Room A")
			_finish(0)

func _send_peek_done() -> void:
	await get_tree().create_timer(0.15).timeout
	if not finishing and GameManager.current_state == GameManager.GameState.INITIAL_PEEK:
		GameManager.request_action.rpc_id(1, "initial_peek_done")

func _fail(reason: String) -> void:
	if finishing:
		return
	print("FAIL: [%s] %s" % [role, reason])
	_finish(1)

func _finish(code: int) -> void:
	if finishing:
		return
	finishing = true
	exit_code = code
	call_deferred("_quit_clean")

func _quit_clean() -> void:
	NetworkManager.leave_game()
	await get_tree().create_timer(0.2).timeout
	get_tree().quit(exit_code)
