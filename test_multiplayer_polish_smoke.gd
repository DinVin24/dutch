extends SceneTree

func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	var failures: Array[String] = []
	var sm: Node = load("res://settings_manager.gd").new()
	root.add_child(sm)
	await process_frame
	_test_room_code_persistence(sm, failures)
	if failures.is_empty():
		print("PASS: multiplayer polish smoke")
		quit(0)
	else:
		for f in failures:
			print("FAIL: ", f)
		quit(1)

func _test_room_code_persistence(sm: Node, failures: Array[String]) -> void:
	if sm.DEFAULT_SERVER_URL != "wss://maestriisigma.ro":
		failures.append("DEFAULT_SERVER_URL should be wss://maestriisigma.ro")
	sm.config.clear()
	# Old persisted values must never redirect the managed service.
	sm.config.set_value("multiplayer", "server_url", "wss://untrusted.example")
	sm.config.set_value("multiplayer", "last_room_code", "wss://legacy.example")
	var actual_settings: Node = root.get_node("SettingsManager")
	var previous_config: ConfigFile = actual_settings.config
	actual_settings.config = sm.config
	var nm: Node = load("res://network_manager.gd").new()
	if nm._client_endpoint() != "wss://maestriisigma.ro":
		failures.append("saved endpoints must not override the production service")
	nm._test_endpoint = "wss://untrusted.example"
	if nm._client_endpoint() != "wss://maestriisigma.ro":
		failures.append("test seam must reject remote endpoints")
	nm._test_endpoint = "ws://127.0.0.1.evil.example:9080"
	if nm._client_endpoint() != "wss://maestriisigma.ro":
		failures.append("test seam must reject loopback lookalikes")
	nm._test_endpoint = "ws://127.0.0.1:19094"
	if OS.is_debug_build() and nm._client_endpoint() != nm._test_endpoint:
		failures.append("debug tests may use literal loopback")
	nm.free()
	actual_settings.config = previous_config
	sm.set_last_room_code("xk7p2q")
	sm.set_player_name("SmokeTester")
	if sm.get_last_room_code() != "xk7p2q":
		failures.append("last_room_code round-trip failed")
	if sm.get_player_name() != "SmokeTester":
		failures.append("player_name round-trip failed")
	sm.set_last_room_code("  wss://game.example.test/MixedCase  ")
	if sm.get_last_room_code() != "wss://game.example.test/MixedCase":
		failures.append("last_room_code setter should preserve trimmed case")
