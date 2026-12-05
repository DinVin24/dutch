extends Node

# The match FSM stays in GameManager. This FSM controls room lifecycle only.
enum Lifecycle { CONNECTING, WAITING, COUNTDOWN, MATCH, STOPPING }

var lifecycle: Lifecycle = Lifecycle.CONNECTING
var minimum_players: int = 2
var maximum_players: int = 4
var start_delay_sec: float = 5.0
var countdown_deadline_msec: int = 0
var connect_deadline_msec: int = 0
var next_snapshot_msec: int = 0

func _ready() -> void:
	minimum_players = _env_int("DUTCH_MIN_PLAYERS", 2, 2, 4)
	NetworkManager.dedicated_minimum_players = minimum_players
	maximum_players = _env_int("DUTCH_MAX_PLAYERS", 4, minimum_players, 4)
	start_delay_sec = float(_env_int("DUTCH_START_DELAY", 5, 0, 300))
	NetworkManager.dedicated_server = true
	NetworkManager.registration_validator = _can_register_player
	NetworkManager.set_local_player_name("Dedicated authority")
	NetworkManager.players_updated.connect(_on_players_updated)
	NetworkManager.game_started.connect(_on_game_started)
	NetworkManager.lobby_error.connect(_on_lobby_error)
	NetworkManager.server_disconnected.connect(_on_server_disconnected)
	GameManager.game_state_changed.connect(_on_game_state_changed)
	GameManager.llm_player_enabled = false
	GameManager.assistant_lm_enabled = false
	GameManager.show_game_assistant = false
	GameManager.dev_console_enabled = false
	connect_deadline_msec = Time.get_ticks_msec() + 120000
	if not NetworkManager.host_game():
		_stop("Could not begin room creation.", 1)

func _env_int(key: String, fallback: int, lower: int, upper: int) -> int:
	var value := OS.get_environment(key)
	if value.is_empty():
		return fallback
	if not value.is_valid_int() or int(value) < lower or int(value) > upper:
		push_error("Invalid %s: expected %d..%d" % [key, lower, upper])
		get_tree().quit(2)
		return fallback
	return int(value)

func _process(_delta: float) -> void:
	var now := Time.get_ticks_msec()
	if lifecycle == Lifecycle.CONNECTING:
		if not NetworkManager.room_code.is_empty() and NetworkManager.multiplayer_peer != null:
			lifecycle = Lifecycle.WAITING
			print("DUTCH_ROOM_CODE=%s" % NetworkManager.room_code)
			_on_players_updated()
		elif now >= connect_deadline_msec:
			_stop("Timed out waiting for signaling room.", 1)
	elif lifecycle == Lifecycle.COUNTDOWN and now >= countdown_deadline_msec:
		_start_match()
	elif lifecycle == Lifecycle.MATCH:
		# Periodic snapshots also carry disconnect grace and non-state-changing actions.
		if now >= next_snapshot_msec:
			next_snapshot_msec = now + 500
			GameManager._mp_broadcast_state_if_server()

func _can_register_player(peer_id: int, info: Dictionary) -> bool:
	if NetworkManager.players.has(peer_id):
		return true
	if NetworkManager.players.size() >= maximum_players:
		return false
	if lifecycle == Lifecycle.MATCH:
		# Existing builds reconnect by display name. This is not a secret credential.
		return GameManager._find_pending_disconnect_player_idx_by_name(str(info["name"])) >= 0
	if lifecycle not in [Lifecycle.WAITING, Lifecycle.COUNTDOWN]:
		return false
	for registered in NetworkManager.players.values():
		if str(registered["name"]) == str(info["name"]):
			return false
	return true

func _on_players_updated() -> void:
	if lifecycle == Lifecycle.STOPPING or lifecycle == Lifecycle.CONNECTING:
		return
	var count := NetworkManager.players.size()
	if lifecycle == Lifecycle.MATCH:
		if count == 0:
			_stop("All players left; restart with a fresh room.", 0)
		elif count < minimum_players and GameManager.current_state == GameManager.GameState.GAME_OVER:
			_stop("Too few players remain for a rematch; restart with a fresh room.", 0)
		return
	if count < minimum_players:
		lifecycle = Lifecycle.WAITING
		return
	if lifecycle == Lifecycle.WAITING:
		lifecycle = Lifecycle.COUNTDOWN
		countdown_deadline_msec = Time.get_ticks_msec() + int(start_delay_sec * 1000)
		print("DUTCH_START_COUNTDOWN=%d" % int(start_delay_sec))

func _start_match() -> void:
	var count := NetworkManager.players.size()
	if count < minimum_players:
		lifecycle = Lifecycle.WAITING
		return
	lifecycle = Lifecycle.MATCH
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	NetworkManager.start_match.rpc(count, rng.randi())

func _on_game_started() -> void:
	if lifecycle == Lifecycle.STOPPING:
		return
	lifecycle = Lifecycle.MATCH
	GameManager.initialize_game(NetworkManager.players.size())
	print("DUTCH_MATCH_STARTED=%d" % GameManager.num_players)

func _on_game_state_changed(new_state: int) -> void:
	if new_state == GameManager.GameState.DEAL_CARDS:
		# Deal after change_state finishes emitting/broadcasting its transition.
		call_deferred("_deal_cards")
	elif new_state == GameManager.GameState.GAME_OVER:
		# Grace expiry can end a match long after the last roster update.
		call_deferred("_on_players_updated")

func _deal_cards() -> void:
	if GameManager.current_state != GameManager.GameState.DEAL_CARDS:
		return
	for _card in range(4):
		for player_idx in range(GameManager.num_players):
			var card: CardData = GameManager.deck_manager.draw_card()
			if card == null:
				_stop("Deck exhausted while dealing.", 1)
				return
			card.is_face_up = false
			GameManager.players_info[player_idx].hand.append(card)
	GameManager.change_state(GameManager.GameState.INITIAL_PEEK)

func _on_lobby_error(message: String) -> void:
	_stop(message, 1)

func _on_server_disconnected() -> void:
	_stop("Authority transport disconnected.", 1)

func _stop(reason: String, code: int) -> void:
	if lifecycle == Lifecycle.STOPPING:
		return
	lifecycle = Lifecycle.STOPPING
	print("DUTCH_SERVER_STOP=%s" % reason)
	get_tree().quit(code)
