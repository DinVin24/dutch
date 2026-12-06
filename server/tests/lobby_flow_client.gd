extends Node

# Exercise shipped scene/button/card signal hookups, rather than issuing action RPCs.
var deadline: int
var finishing := false
var code_file := ""
var screenshot := ""

func _ready() -> void:
	call_deferred("_run")

func _wait_until(condition: Callable, description: String) -> bool:
	while not condition.call():
		if Time.get_ticks_msec() > deadline or finishing:
			_fail("Timed out waiting for " + description)
			return false
		await get_tree().create_timer(0.05).timeout
	return true

func _run() -> void:
	deadline = Time.get_ticks_msec() + 90000
	var endpoint := ""
	var code := ""
	var username := "LobbyCreator"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--endpoint="):
			endpoint = arg.trim_prefix("--endpoint=")
		elif arg.begins_with("--code="):
			code = arg.trim_prefix("--code=")
		elif arg.begins_with("--code-file="):
			code_file = arg.trim_prefix("--code-file=")
		elif arg.begins_with("--screenshot="):
			screenshot = arg.trim_prefix("--screenshot=")
		elif arg.begins_with("--name="):
			username = arg.trim_prefix("--name=")
	# Production checks exercise the shipped endpoint with no debug redirection.
	NetworkManager._test_endpoint = "" if endpoint == SettingsManager.DEFAULT_SERVER_URL else endpoint
	NetworkManager.lobby_error.connect(_fail)
	NetworkManager.server_disconnected.connect(func(): _fail("Unexpected server disconnect"))
	NetworkManager.room_joined.connect(_record_code)
	GameManager.llm_player_enabled = false
	GameManager.assistant_lm_enabled = false
	GameManager.show_game_assistant = false
	# Keep this test driver outside current_scene so real SceneLoader transitions retain it.
	get_tree().current_scene = null
	var lobby: Node = load("res://lobby.tscn").instantiate()
	get_tree().root.add_child(lobby)
	get_tree().current_scene = lobby
	lobby.name_edit.text = username
	if lobby.has_node("LeftMargin/VBox/SetupPanel/HBoxServer/ServerEdit"):
		_fail("Players can still choose the server URL")
		return
	if code.is_empty():
		lobby.get_node("LeftMargin/VBox/SetupPanel/HBoxConnection/HostButton").pressed.emit()
	else:
		lobby.code_edit.text = "  " + code.to_lower() + "  "
		lobby.get_node("LeftMargin/VBox/SetupPanel/HBoxConnection/JoinButton").pressed.emit()
	if not await _wait_until(func(): return lobby.active_lobby_panel.visible, "room acknowledgement in lobby"):
		return
	await get_tree().process_frame
	await get_tree().process_frame
	if lobby.room_code_label.size.x < 100:
		_fail("Room-code label collapsed to a narrow column")
		return
	if lobby.has_node("LeftMargin/VBox/ActiveLobbyPanel/ServerStatusLabel"):
		_fail("Lobby exposes server debug information")
		return
	if not screenshot.is_empty() and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(screenshot)
	print("PASS: lobby acknowledged room; readable rows; fixed server; ", NetworkManager.get_room_code())
	if not await _wait_until(func(): return get_tree().current_scene != null and get_tree().current_scene.scene_file_path == "res://game_board_3d.tscn", "SceneLoader to real game board"):
		return
	var board: Node = get_tree().current_scene
	if not await _wait_until(func(): return GameManager.current_state == GameManager.GameState.INITIAL_PEEK and board.player_hands[GameManager.local_player_idx].size() == 4, "four-card board attachment"):
		return
	if GameManager.players_info.size() != 2 or not GameManager.is_multiplayer:
		_fail("Board initialized a solo match or wrong roster")
		return
	for player in GameManager.players_info:
		if player.is_bot or player.hand.size() != 4:
			_fail("Expected two human four-card hands")
			return
		for card in player.hand:
			if card.identity_known or card.is_face_up:
				_fail("Initial board exposed a hidden card")
				return
	var local: int = GameManager.local_player_idx
	if not screenshot.is_empty() and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(screenshot.get_basename() + "-board.png")
	for slot in range(2):
		var card: Node = board.player_hands[local][slot]
		card.card_clicked.emit(card, card.data)
		if not await _wait_until(func(): return card in board._initial_peek_open, "private peek acknowledgement and card opening"):
			return
		await get_tree().create_timer(0.5).timeout
		card.card_clicked.emit(card, card.data)
		await get_tree().create_timer(0.5).timeout
	if not await _wait_until(func(): return GameManager.current_state == GameManager.GameState.TURN_START_DRAW, "both humans completing two peeks"):
		return
	if not await _wait_until(func(): return GameManager.current_player_index == local, "own turn"):
		return
	board._on_deck_clicked()
	if not await _wait_until(func(): return GameManager.current_state == GameManager.GameState.TURN_RESOLVE_DRAWN and is_instance_valid(board.pending_card), "visible private drawn card"):
		return
	if not GameManager.drawn_card_data.identity_known:
		_fail("Drawer did not receive the drawn identity")
		return
	board._on_discard_clicked()
	if not await _wait_until(func(): return GameManager.current_state != GameManager.GameState.TURN_RESOLVE_DRAWN, "discard interaction"):
		return
	if GameManager.current_state == GameManager.GameState.TURN_PEEK_ABILITY:
		var target: Node = board.player_hands[local][0]
		target.card_clicked.emit(target, target.data)
		if not await _wait_until(func(): return target.is_being_peeked, "Queen private reveal"):
			return
		await get_tree().create_timer(0.5).timeout
		target.card_clicked.emit(target, target.data)
	elif GameManager.current_state == GameManager.GameState.TURN_SWAP_ABILITY:
		var first: Node = board.player_hands[local][0]
		first.card_clicked.emit(first, first.data)
		await get_tree().create_timer(0.5).timeout
		var second: Node = board.player_hands[1 - local][0]
		second.card_clicked.emit(second, second.data)
	if not await _wait_until(func(): return GameManager.current_state == GameManager.GameState.TURN_END_CHOICE, "end-turn choice after discard/ability"):
		return
	board.end_turn_btn.pressed.emit()
	if not await _wait_until(func(): return GameManager.current_player_index != local, "authoritative next turn"):
		return
	print("PASS: actual lobby CREATE/JOIN, SceneLoader, private card clicks, draw/discard and end-turn controls")
	# Stay connected until the other client has also completed its turn.
	var done := FileAccess.open(code_file + "." + username + ".done", FileAccess.WRITE)
	done.store_string("done")
	done.close()
	if not await _wait_until(func(): return FileAccess.file_exists(code_file + ".Lobby0.done") and FileAccess.file_exists(code_file + ".Lobby1.done"), "both clients finishing their turns"):
		return
	await get_tree().create_timer(0.5).timeout
	finishing = true
	NetworkManager.leave_game()
	get_tree().quit(0)

func _record_code(code: String) -> void:
	if not code_file.is_empty():
		var file := FileAccess.open(code_file, FileAccess.WRITE)
		file.store_string(code)
		file.close()

func _fail(reason: String) -> void:
	if finishing:
		return
	finishing = true
	print("FAIL: ", reason)
	get_tree().quit(1)
