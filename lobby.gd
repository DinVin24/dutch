extends Control

@onready var setup_panel = $LeftMargin/VBox/SetupPanel
@onready var active_lobby_panel = $LeftMargin/VBox/ActiveLobbyPanel
@onready var name_edit = $LeftMargin/VBox/SetupPanel/HBoxName/NameEdit
@onready var code_edit = $LeftMargin/VBox/SetupPanel/HBoxConnection/CodeEdit
@onready var server_edit = $LeftMargin/VBox/SetupPanel/HBoxServer/ServerEdit
@onready var status_label = $LeftMargin/VBox/SetupPanel/StatusLabel
@onready var item_list = $LeftMargin/VBox/ActiveLobbyPanel/HBoxContainer/PlayersList/ItemList
@onready var room_code_label = $LeftMargin/VBox/ActiveLobbyPanel/HBoxRoomCode/RoomCodeLabel
@onready var copy_code_button = $LeftMargin/VBox/ActiveLobbyPanel/HBoxRoomCode/CopyCodeButton
@onready var server_status_label = $LeftMargin/VBox/ActiveLobbyPanel/ServerStatusLabel
@onready var start_button = $LeftMargin/VBox/ActiveLobbyPanel/StartButton
@onready var start_hint_label = $LeftMargin/VBox/ActiveLobbyPanel/StartHintLabel
@onready var settings_container = $LeftMargin/VBox/ActiveLobbyPanel/HBoxContainer/Settings
@onready var glitch_player = $GlitchSound

@onready var abilities_check = $LeftMargin/VBox/ActiveLobbyPanel/HBoxContainer/Settings/AbilitiesCheck
@onready var fill_bots_check = $LeftMargin/VBox/ActiveLobbyPanel/HBoxContainer/Settings/FillBotsCheck
@onready var beers_spinbox = $LeftMargin/VBox/ActiveLobbyPanel/HBoxContainer/Settings/HBoxBeers/BeersSpinBox
@onready var visibility_option = $LeftMargin/VBox/ActiveLobbyPanel/HBoxContainer/Settings/HBoxVisibility/VisibilityOption

var _btn_original: Dictionary = {}
var _btn_hover: Dictionary = {}

func _ready():
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	NetworkManager.leave_game()
	GameManager.play_menu_music()
	NetworkManager.players_updated.connect(_update_lobby_ui)
	NetworkManager.match_settings_updated.connect(_update_lobby_ui)
	NetworkManager.room_joined.connect(_on_room_joined)
	NetworkManager.game_started.connect(_on_game_started)
	NetworkManager.server_disconnected.connect(_on_server_disconnected)
	NetworkManager.host_lan_ip_updated.connect(_on_host_lan_ip_updated)
	NetworkManager.lobby_error.connect(_on_lobby_error)

	var host_btn = $LeftMargin/VBox/SetupPanel/HBoxConnection/HostButton
	var join_btn = $LeftMargin/VBox/SetupPanel/HBoxConnection/JoinButton
	host_btn.pressed.connect(_on_create_room_pressed)
	join_btn.pressed.connect(_on_join_pressed)
	start_button.pressed.connect(_on_start_pressed)
	$LeftMargin/VBox/BackButton.pressed.connect(_on_back_pressed)
	copy_code_button.pressed.connect(_on_copy_code_pressed)
	copy_code_button.hide()

	abilities_check.toggled.connect(_on_settings_changed)
	fill_bots_check.toggled.connect(_on_settings_changed)
	beers_spinbox.value_changed.connect(_on_settings_changed)
	visibility_option.item_selected.connect(_on_settings_changed)

	_register_arcade_button(host_btn, "CREATE_ROOM", "CREATE_ROOM")
	_register_arcade_button(join_btn, "JOIN_ROOM", "JOIN_ROOM")
	_register_arcade_button($LeftMargin/VBox/BackButton, "[ BACK_TO_MENU ]", "[ BACK_TO_MENU ]")
	_register_arcade_button(start_button, "> START_MATCH <", "> START_MATCH <")
	_register_arcade_button(copy_code_button, "COPY_CODE", "COPY_CODE")

	_clear_status()
	var saved_name := SettingsManager.get_player_name()
	if saved_name != "":
		name_edit.text = saved_name
	server_edit.text = SettingsManager.get_server_url()
	var saved_code := SettingsManager.get_last_room_code()
	if NetworkManager.is_valid_room_code(saved_code) and not NetworkManager.is_valid_endpoint(saved_code):
		code_edit.text = NetworkManager.normalize_room_code(saved_code)
	$LeftMargin/VBox/SetupPanel/StatsLabel.text = "STAT_WINS // " + str(SettingsManager.get_matches_won())
	name_edit.grab_focus()
	if not get_viewport().size_changed.is_connected(_apply_responsive_layout):
		get_viewport().size_changed.connect(_apply_responsive_layout)
	call_deferred("_apply_responsive_layout")

func _apply_responsive_layout() -> void:
	var vp_size := get_viewport().get_visible_rect().size
	var win_size := Vector2(DisplayServer.window_get_size())
	var narrow := ResponsiveUI.is_narrow_screen() \
		or (vp_size.y > vp_size.x * 1.05) \
		or (win_size.x > 0.0 and win_size.x < 900.0)
	var left_margin: MarginContainer = $LeftMargin
	left_margin.anchor_right = 0.96 if narrow else 0.56
	left_margin.offset_right = 0.0
	left_margin.add_theme_constant_override("margin_left", 24 if narrow else 50)
	left_margin.add_theme_constant_override("margin_right", 24 if narrow else 20)
	left_margin.add_theme_constant_override("margin_top", 24 if narrow else 40)
	left_margin.add_theme_constant_override("margin_bottom", 24)
	$LeftMargin/VBox/Title.add_theme_font_size_override("font_size", ResponsiveUI.scaled_font(56 if narrow else 64))
	for node_path in [
		"SetupPanel/HBoxName/Label",
		"SetupPanel/HBoxConnection/HostButton",
		"SetupPanel/HBoxConnection/JoinButton",
		"ActiveLobbyPanel/HBoxContainer/PlayersList/Label",
		"ActiveLobbyPanel/HBoxContainer/Settings/SettingsTitle",
		"ActiveLobbyPanel/StartButton",
	]:
		var node := get_node("LeftMargin/VBox/" + node_path)
		if node is Label:
			node.add_theme_font_size_override("font_size", ResponsiveUI.scaled_font(22))
		elif node is Button:
			node.add_theme_font_size_override("font_size", ResponsiveUI.scaled_font(22 if narrow else 28))
	room_code_label.add_theme_font_size_override("font_size", ResponsiveUI.scaled_font(24))
	server_status_label.add_theme_font_size_override("font_size", ResponsiveUI.scaled_font(16))
	start_hint_label.add_theme_font_size_override("font_size", ResponsiveUI.scaled_font(15))
	$LeftMargin/VBox/BackButton.add_theme_font_size_override("font_size", ResponsiveUI.scaled_font(24))

func _input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		if DevConsole and DevConsole.window.is_visible():
			return
		_on_back_pressed()
		get_viewport().set_input_as_handled()

func _clear_status() -> void:
	status_label.text = ""

func _set_status(message: String) -> void:
	status_label.text = message

func _on_lobby_error(message: String) -> void:
	setup_panel.show()
	active_lobby_panel.hide()
	_set_status(message)

func _register_arcade_button(btn: Button, original: String, hover: String):
	_btn_original[btn] = original
	_btn_hover[btn] = hover
	btn.mouse_entered.connect(_on_arcade_mouse_entered.bind(btn))
	btn.mouse_exited.connect(_on_arcade_mouse_exited.bind(btn))

func _on_arcade_mouse_entered(btn: Button):
	glitch_player.play_glitch_hover()
	btn.text = "> " + _btn_hover[btn]
	var tween = create_tween()
	tween.tween_property(btn, "scale", Vector2(1.06, 1.06), 0.1).set_trans(Tween.TRANS_QUAD)

func _on_arcade_mouse_exited(btn: Button):
	btn.text = _btn_original[btn]
	var tween = create_tween()
	tween.tween_property(btn, "scale", Vector2(1.0, 1.0), 0.1).set_trans(Tween.TRANS_QUAD)

func _play_click():
	glitch_player.play_glitch_click()

func _validate_common_inputs() -> Dictionary:
	var player_name := str(name_edit.text).strip_edges()
	if player_name == "":
		_set_status("Enter a username.")
		name_edit.grab_focus()
		return {}
	var server_url := str(server_edit.text).strip_edges()
	if server_url == "":
		server_url = SettingsManager.DEFAULT_SERVER_URL
		server_edit.text = server_url
	if not NetworkManager.is_valid_endpoint(server_url):
		_set_status("Enter a wss:// server URL (or ws://127.0.0.1:9080 for local testing).")
		server_edit.grab_focus()
		return {}
	return {"name": player_name, "server": server_url}

func _on_create_room_pressed():
	_play_click()
	var inputs := _validate_common_inputs()
	if inputs.is_empty():
		return
	var player_name: String = inputs["name"]
	var server_url: String = inputs["server"]
	NetworkManager.mp_log("ui.lobby", "create room pressed", {"name": player_name})
	SettingsManager.set_player_name(player_name)
	NetworkManager.set_local_player_name(player_name)
	_set_status("Connecting to %s to create a room..." % server_url)
	NetworkManager.create_room(server_url)

func _on_join_pressed():
	_play_click()
	var inputs := _validate_common_inputs()
	if inputs.is_empty():
		return
	var raw_code := str(code_edit.text)
	var normalized_code := NetworkManager.normalize_room_code(raw_code)
	code_edit.text = normalized_code
	if normalized_code == "":
		_set_status("Enter a room code.")
		code_edit.grab_focus()
		return
	var player_name: String = inputs["name"]
	var server_url: String = inputs["server"]
	NetworkManager.mp_log("ui.lobby", "join room pressed", {"name": player_name, "code": normalized_code})
	SettingsManager.set_player_name(player_name)
	NetworkManager.set_local_player_name(player_name)
	_set_status("Joining room %s on %s..." % [normalized_code, server_url])
	NetworkManager.join_room(server_url, normalized_code)

func _on_room_joined(joined_code: String) -> void:
	code_edit.text = joined_code
	_transition_to_lobby(joined_code)

func _transition_to_lobby(joined_code: String):
	setup_panel.hide()
	active_lobby_panel.show()
	_clear_status()
	room_code_label.text = "Room Code: %s" % joined_code
	server_status_label.text = "Server: %s (Connected)" % NetworkManager.get_server_endpoint()
	copy_code_button.show()
	start_button.hide()
	start_hint_label.show()
	settings_container.hide()
	_enable_settings(false)
	_update_lobby_ui()

func _enable_settings(enabled: bool):
	abilities_check.disabled = not enabled
	fill_bots_check.disabled = not enabled
	beers_spinbox.editable = enabled
	visibility_option.disabled = not enabled

func _human_player_count() -> int:
	return NetworkManager.players.size()

func _update_lobby_ui():
	item_list.clear()
	var players = NetworkManager.players
	for id in players:
		var info = players[id]
		var suffix = " (Host)" if info.get("is_host", false) else ""
		var text = str(info["name"]) + suffix
		if id == multiplayer.get_unique_id():
			text += " [You]"
		item_list.add_item(text)

	if not NetworkManager.local_player_info["is_host"]:
		var s = NetworkManager.match_settings
		abilities_check.button_pressed = s.get("no_abilities", false)
		fill_bots_check.button_pressed = s.get("fill_bots", false)
		beers_spinbox.value = s.get("beers", 3)
		visibility_option.selected = s.get("cards_visibility", 0)

	var code := NetworkManager.get_room_code()
	if code.is_empty():
		start_hint_label.text = "Match starts automatically when 2+ players join (%d connected)." % players.size()
	else:
		start_hint_label.text = "Share room code %s. Match starts automatically when 2+ players join (%d connected)." % [code, players.size()]

func _on_settings_changed(_val = null):
	pass # The dedicated server owns match configuration.

func _on_start_pressed():
	pass # Dedicated matches start after the server's player countdown.

func _on_game_started():
	SceneLoader.change_scene("res://game_board_3d.tscn")

func _on_server_disconnected():
	NetworkManager.mp_log("ui.lobby", "server_disconnected signal", {})
	var last_code := NetworkManager.get_room_code()
	setup_panel.show()
	active_lobby_panel.hide()
	if not last_code.is_empty():
		code_edit.text = last_code
		_set_status("Connection lost. Rejoin room %s within 15 seconds to recover your seat." % last_code)
	else:
		_set_status("Connection lost. Join the same room within 15 seconds to recover your seat.")
	name_edit.grab_focus()
	NetworkManager.leave_game()

func _on_host_lan_ip_updated(_ip: String):
	if active_lobby_panel.visible and NetworkManager.local_player_info["is_host"]:
		_refresh_host_room_label()

func _refresh_host_room_label():
	var code = NetworkManager.get_room_code()
	room_code_label.text = "Room Code: %s" % code

func _on_copy_code_pressed():
	_play_click()
	var code = NetworkManager.get_room_code()
	NetworkManager.mp_log("ui.lobby", "copy room code", {"code": code})
	DisplayServer.clipboard_set(code)
	_btn_original[copy_code_button] = "> COPIED <"
	_btn_hover[copy_code_button] = "> COPIED <"
	copy_code_button.text = "> COPIED <"
	await get_tree().create_timer(2.0).timeout
	if is_instance_valid(copy_code_button):
		_btn_original[copy_code_button] = "COPY_CODE"
		_btn_hover[copy_code_button] = "COPY_CODE"
		copy_code_button.text = "COPY_CODE"

func _on_back_pressed():
	_play_click()
	_clear_status()
	NetworkManager.mp_log("ui.lobby", "back pressed", {})
	NetworkManager.leave_game()
	setup_panel.show()
	active_lobby_panel.hide()
	get_tree().change_scene_to_file("res://main_menu.tscn")
