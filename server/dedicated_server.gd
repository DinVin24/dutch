extends Node

func _ready() -> void:
	var minimum_players := _env_int("DUTCH_MIN_PLAYERS", 2, 2, 4)
	var maximum_players := _env_int("DUTCH_MAX_PLAYERS", 4, minimum_players, 4)
	var start_delay_sec := float(_env_int("DUTCH_START_DELAY", 5, 0, 300))
	var max_rooms := _env_int("DUTCH_MAX_ROOMS", NetworkManager.DEFAULT_MAX_ROOMS, 1, 256)

	NetworkManager.dedicated_server = true
	NetworkManager.dedicated_minimum_players = minimum_players
	NetworkManager.dedicated_maximum_players = maximum_players
	NetworkManager.dedicated_start_delay = start_delay_sec
	NetworkManager.max_rooms = max_rooms
	NetworkManager.set_local_player_name("Dedicated authority")
	NetworkManager.lobby_error.connect(_on_lobby_error)
	NetworkManager.server_disconnected.connect(_on_server_disconnected)

	GameManager.llm_player_enabled = false
	GameManager.assistant_lm_enabled = false
	GameManager.show_game_assistant = false
	GameManager.dev_console_enabled = false

	if not NetworkManager.host_game():
		_stop("Could not start the loopback listener.", 1)

func _env_int(key: String, fallback: int, lower: int, upper: int) -> int:
	var value := OS.get_environment(key)
	if value.is_empty():
		return fallback
	if not value.is_valid_int() or int(value) < lower or int(value) > upper:
		push_error("Invalid %s: expected %d..%d" % [key, lower, upper])
		get_tree().quit(2)
		return fallback
	return int(value)

func _on_lobby_error(message: String) -> void:
	_stop(message, 1)

func _on_server_disconnected() -> void:
	_stop("Authority transport disconnected.", 1)

func _stop(reason: String, code: int) -> void:
	print("DUTCH_SERVER_STOP=%s" % reason)
	get_tree().quit(code)
