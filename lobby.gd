extends Control

@onready var setup_panel = $CenterContainer/SetupPanel
@onready var room_panel = $CenterContainer/RoomPanel

@onready var name_line_edit: LineEdit = $CenterContainer/SetupPanel/NameLineEdit
@onready var ip_line_edit = $CenterContainer/SetupPanel/IPLineEdit
@onready var player_list = $CenterContainer/RoomPanel/PlayerList
@onready var start_button: Button = $CenterContainer/RoomPanel/StartButton
@onready var player_count_label: Label = $CenterContainer/RoomPanel/StatusRow/PlayerCountLabel
@onready var host_ip_label: Label = $CenterContainer/RoomPanel/StatusRow/HostIPLabel
@onready var waiting_label: Label = $CenterContainer/RoomPanel/WaitingLabel

const MIN_PLAYERS_TO_START: int = 2

var _dedicated_autostart_done: bool = false

func _ready() -> void:
	NetworkManager.lobby_roster_updated.connect(_update_lobby_ui)
	NetworkManager.connected_to_server.connect(_on_connected_ok)
	NetworkManager.connection_failed.connect(_on_connection_fail)
	NetworkManager.server_disconnected.connect(_on_server_disconnected)
	GameManager.play_menu_music()

	# Preload the player tag from the persisted profile.
	name_line_edit.text = NetworkManager.player_name
	name_line_edit.text_submitted.connect(_on_name_submitted)
	name_line_edit.focus_exited.connect(_commit_name_from_field)

	if NetworkManager.peer != null and multiplayer.multiplayer_peer != null:
		setup_panel.hide()
		room_panel.show()
		_update_lobby_ui()
	else:
		setup_panel.show()
		room_panel.hide()

func _on_host_pressed() -> void:
	_commit_name_from_field()
	if NetworkManager.peer != null and multiplayer.multiplayer_peer != null:
		_transition_to_room()
		return
	var err = NetworkManager.host_game()
	if err == OK:
		_transition_to_room()
	else:
		print("Failed to host! Error code: ", err)

func _on_join_pressed() -> void:
	_commit_name_from_field()
	var ip = ip_line_edit.text
	var err = NetworkManager.join_game(ip)
	if err != OK:
		print("Failed to start join process! Error code: ", err)

func _on_name_submitted(_new_text: String) -> void:
	_commit_name_from_field()

func _commit_name_from_field() -> void:
	NetworkManager.set_player_name(name_line_edit.text)
	# Reflect any sanitization (trim / truncation / fallback) back into the UI.
	name_line_edit.text = NetworkManager.player_name

func _on_connected_ok() -> void:
	_transition_to_room()

func _on_connection_fail() -> void:
	print("Connection failed callback.")
	setup_panel.show()
	room_panel.hide()

func _on_server_disconnected() -> void:
	print("Lobby: Server disconnected, returning to setup panel.")
	setup_panel.show()
	room_panel.hide()

func _transition_to_room() -> void:
	setup_panel.hide()
	room_panel.show()
	_update_lobby_ui()

func _update_lobby_ui() -> void:
	for child in player_list.get_children():
		child.queue_free()

	var sorted_ids: Array = NetworkManager.players.keys()
	sorted_ids.sort()

	var seat_index: int = 1
	for id in sorted_ids:
		var p_info = NetworkManager.players[id]
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		player_list.add_child(row)

		var index_label := Label.new()
		index_label.text = "[P%d]" % seat_index
		index_label.add_theme_color_override("font_color", Color(1, 0.1, 0.6, 1))
		index_label.add_theme_font_size_override("font_size", 22)
		row.add_child(index_label)

		var name_label := Label.new()
		name_label.text = str(p_info.name) + (" // HOST" if id == 1 else "")
		name_label.add_theme_color_override("font_color", Color(0, 1, 1, 1))
		name_label.add_theme_color_override("font_outline_color", Color(1, 0.1, 0.6, 1))
		name_label.add_theme_constant_override("outline_size", 2)
		name_label.add_theme_font_size_override("font_size", 22)
		row.add_child(name_label)

		if id == multiplayer.get_unique_id():
			var you_label := Label.new()
			you_label.text = "// YOU"
			you_label.add_theme_color_override("font_color", Color(1, 0.85, 0, 1))
			you_label.add_theme_font_size_override("font_size", 18)
			row.add_child(you_label)

		seat_index += 1

	var connected: int = NetworkManager.players.size()
	var max_clients: int = NetworkManager.MAX_CLIENTS
	player_count_label.text = "// PLAYERS: %d/%d" % [connected, max_clients]

	if multiplayer.is_server():
		host_ip_label.text = "// HOST_IP: %s:%d" % [_get_local_ip(), NetworkManager.get_listen_port()]
		start_button.show()
		waiting_label.hide()
		start_button.text = "> START_MATCH (%d/%d)" % [connected, max_clients]
		start_button.disabled = connected < MIN_PLAYERS_TO_START
	else:
		host_ip_label.text = "// STATUS: CONNECTED"
		start_button.hide()
		waiting_label.show()
		if connected < MIN_PLAYERS_TO_START:
			waiting_label.text = "// AWAITING_PLAYERS... (%d/%d)" % [connected, max_clients]
		else:
			waiting_label.text = "// AWAITING_HOST_START... (%d/%d)" % [connected, max_clients]

	_maybe_autostart_dedicated()

func _get_local_ip() -> String:
	for addr in IP.get_local_addresses():
		if addr.begins_with("127.") or addr.find(":") != -1:
			continue
		return addr
	return "127.0.0.1"

func _maybe_autostart_dedicated() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if not ("--dedicated-autostart" in args):
		return
	if _dedicated_autostart_done or not multiplayer.is_server():
		return
	if NetworkManager.players.size() >= NetworkManager.MAX_CLIENTS:
		_dedicated_autostart_done = true
		rpc("start_game_rpc")

func _process(_delta: float) -> void:
	_maybe_autostart_dedicated()

func _on_start_game_pressed() -> void:
	if not multiplayer.is_server():
		return
	if NetworkManager.players.size() < MIN_PLAYERS_TO_START:
		return
	rpc("start_game_rpc")

@rpc("authority", "call_local", "reliable")
func start_game_rpc() -> void:
	get_tree().change_scene_to_file("res://game_board_3d.tscn")

func _on_back_pressed() -> void:
	NetworkManager.stop_network()
	get_tree().change_scene_to_file("res://main_menu.tscn")
