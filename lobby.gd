extends Control

@onready var setup_panel = $LeftMargin/VBox/SetupPanel
@onready var active_lobby_panel = $LeftMargin/VBox/ActiveLobbyPanel
@onready var name_edit = $LeftMargin/VBox/SetupPanel/HBoxName/NameEdit
@onready var code_edit = $LeftMargin/VBox/SetupPanel/HBoxConnection/CodeEdit
@onready var status_label = $LeftMargin/VBox/SetupPanel/StatusLabel
@onready var item_list = $LeftMargin/VBox/ActiveLobbyPanel/HBoxContainer/PlayersList/ItemList
@onready var room_code_label = $LeftMargin/VBox/ActiveLobbyPanel/HBoxRoomCode/RoomCodeLabel
@onready var copy_code_button = $LeftMargin/VBox/ActiveLobbyPanel/HBoxRoomCode/CopyCodeButton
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
	NetworkManager.game_started.connect(_on_game_started)
	NetworkManager.server_disconnected.connect(_on_server_disconnected)
	NetworkManager.host_lan_ip_updated.connect(_on_host_lan_ip_updated)
	NetworkManager.lobby_error.connect(_on_lobby_error)

	var host_btn = $LeftMargin/VBox/SetupPanel/HBoxConnection/HostButton
	var join_btn = $LeftMargin/VBox/SetupPanel/HBoxConnection/JoinButton
	host_btn.hide()
	$LeftMargin/VBox/SetupPanel/HBoxConnection/OrLabel.hide()
	code_edit.placeholder_text = "wss://your-server/"
	code_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	join_btn.pressed.connect(_on_join_pressed)
	start_button.pressed.connect(_on_start_pressed)
	$LeftMargin/VBox/BackButton.pressed.connect(_on_back_pressed)
	copy_code_button.pressed.connect(_on_copy_code_pressed)
	copy_code_button.hide()

	abilities_check.toggled.connect(_on_settings_changed)
	fill_bots_check.toggled.connect(_on_settings_changed)
	beers_spinbox.value_changed.connect(_on_settings_changed)
	visibility_option.item_selected.connect(_on_settings_changed)

	_register_arcade_button(join_btn, "JOIN_SERVER", "JOIN_SERVER")
	_register_arcade_button($LeftMargin/VBox/BackButton, "[ BACK_TO_MENU ]", "[ BACK_TO_MENU ]")
	_register_arcade_button(start_button, "> START_MATCH <", "> START_MATCH <")
	_register_arcade_button(copy_code_button, "COPY_URL", "COPY_URL")

	_clear_status()
	var saved_name := SettingsManager.get_player_name()
	if saved_name != "":
		name_edit.text = saved_name
	var saved_code := SettingsManager.get_last_room_code()
	if NetworkManager.is_valid_endpoint(saved_code):
		code_edit.text = saved_code
	$LeftMargin/VBox/SetupPanel/StatsLabel.text = "STAT_WINS // " + str(SettingsManager.get_matches_won())
	name_edit.grab_focus()
	if not get_viewport().size_changed.is_connected(_apply_responsive_layout):
		get_viewport().size_changed.connect(_apply_responsive_layout)
	call_deferred("_apply_responsive_layout")

func _apply_responsive_layout() -> void:
	var left_margin: Control = $LeftMargin
	left_margin.anchor_right = 0.95 if ResponsiveUI.is_narrow_screen() else 0.48
	$LeftMargin/VBox/Title.add_theme_font_size_override("font_size", ResponsiveUI.scaled_font(64))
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
			node.add_theme_font_size_override("font_size", ResponsiveUI.scaled_font(30))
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

func _on_join_pressed():
	_play_click()
	NetworkManager.mp_log("ui.lobby", "join pressed", {"name": name_edit.text.strip_edges(), "code": code_edit.text.strip_edges()})
	if name_edit.text.strip_edges() == "":
		_set_status("Enter a username.")
		name_edit.grab_focus()
		return
	if code_edit.text.strip_edges() == "":
		_set_status("Enter the secure server URL.")
		code_edit.grab_focus()
		return
	_clear_status()
	var player_name: String = name_edit.text.strip_edges()
	SettingsManager.set_player_name(player_name)
	NetworkManager.set_local_player_name(player_name)
	if NetworkManager.join_game(code_edit.text):
		NetworkManager.mp_log("ui.lobby", "join_game started -> transition", {})
		_transition_to_lobby(false)

func _transition_to_lobby(_is_host: bool):
	setup_panel.hide()
	active_lobby_panel.show()
	_clear_status()
	room_code_label.text = "Server: " + NetworkManager.get_room_code()
	room_code_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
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

	start_hint_label.text = "The server starts automatically when enough players join (%d connected)." % players.size()

func _on_settings_changed(_val = null):
	pass # The dedicated server owns match configuration.

func _on_start_pressed():
	pass # Dedicated matches start after the server's player countdown.

func _on_game_started():
	SceneLoader.change_scene("res://game_board_3d.tscn")

func _on_server_disconnected():
	NetworkManager.mp_log("ui.lobby", "server_disconnected signal", {})
	setup_panel.show()
	active_lobby_panel.hide()
	_set_status("Connection lost. Join the same server within 15 seconds to recover your seat.")
	name_edit.grab_focus()
	NetworkManager.leave_game()

func _on_host_lan_ip_updated(_ip: String):
	if active_lobby_panel.visible and NetworkManager.local_player_info["is_host"]:
		_refresh_host_room_label()

func _refresh_host_room_label():
	var code = NetworkManager.get_room_code()
	room_code_label.text = "Server: %s" % code

func _on_copy_code_pressed():
	_play_click()
	var code = NetworkManager.get_room_code()
	NetworkManager.mp_log("ui.lobby", "copy room code", {"code": code})
	DisplayServer.clipboard_set(code)
	copy_code_button.text = "> COPIED <"
	await get_tree().create_timer(2.0).timeout
	copy_code_button.text = "COPY_URL"

func _on_back_pressed():
	_play_click()
	_clear_status()
	NetworkManager.mp_log("ui.lobby", "back pressed", {})
	NetworkManager.leave_game()
	setup_panel.show()
	active_lobby_panel.hide()
	get_tree().change_scene_to_file("res://main_menu.tscn")
