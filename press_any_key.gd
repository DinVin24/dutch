extends Control

@onready var prompt_label = $PromptLabel
@onready var music_player_1 = $MusicPlayer1
@onready var music_player_2 = $MusicPlayer2

var current_player: AudioStreamPlayer
var next_player: AudioStreamPlayer

var wave_amplitude = 10.0
var wave_speed = 4.0
var base_y = 0.0

func _ready() -> void:
	# Ensure background music in GameManager is stopped if any
	if GameManager:
		GameManager.stop_all_music()

	if _handle_cli_boot():
		return

	# Wait for one frame to ensure layout anchors are processed for centering
	await get_tree().process_frame
	base_y = prompt_label.position.y
	
	# Setup Music
	var stream = preload("res://assets/music/press_any_key.mp3")
	music_player_1.stream = stream
	music_player_2.stream = stream
	
	current_player = music_player_1
	next_player = music_player_2
	
	current_player.play()
	
	# Initial volume setup
	current_player.volume_db = 0
	next_player.volume_db = -80

func _process(delta: float) -> void:
	# Wave animation
	var time = Time.get_ticks_msec() / 1000.0
	prompt_label.position.y = base_y + sin(time * wave_speed) * wave_amplitude
	
	# Manual crossfade loop logic
	if current_player.playing:
		var pos = current_player.get_playback_position()
		var length = current_player.stream.get_length()
		
		# Start crossfade 2 seconds before end
		if pos > length - 2.0 and not next_player.playing:
			_start_crossfade()

func _start_crossfade() -> void:
	next_player.play()
	var tween = create_tween().set_parallel(true)
	tween.tween_property(current_player, "volume_db", -80, 2.0)
	tween.tween_property(next_player, "volume_db", 0, 2.0)
	
	# Swap roles
	var temp = current_player
	current_player = next_player
	next_player = temp

func _input(event: InputEvent) -> void:
	if event is InputEventKey or event is InputEventMouseButton:
		if event.is_pressed():
			_transition_to_menu()

func _transition_to_menu() -> void:
	# Stop crossfade processing
	set_process(false)
	
	# Fade out current music before switching
	var tween = create_tween()
	tween.tween_property(current_player, "volume_db", -80, 0.5)
	tween.finished.connect(func():
		get_tree().change_scene_to_file("res://main_menu.tscn")
	)

# CLI boot helpers: allow skipping the splash + menu and jumping
# straight into the multiplayer lobby as host or client. Useful for
# LAN verification with two instances on the same machine.
#
# Supported user args (after `--`):
#   --host-lobby              Host a LAN session and open the lobby.
#   --join-lobby=<ip>         Join a LAN session at <ip> (default 127.0.0.1).
#   --port=<port>             Override NetworkManager listen/connect port.
#   --name=<tag>              Override the player tag for this session
#                             (not persisted to the profile).
func _handle_cli_boot() -> bool:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var wants_host: bool = false
	var wants_join: bool = false
	var join_ip: String = "127.0.0.1"
	for a in args:
		if a == "--host-lobby":
			wants_host = true
		elif a.begins_with("--join-lobby"):
			wants_join = true
			if a.begins_with("--join-lobby="):
				join_ip = a.substr("--join-lobby=".length())
		elif a.begins_with("--port="):
			var port_str: String = a.substr("--port=".length())
			if port_str.is_valid_int():
				NetworkManager.override_port(int(port_str))
		elif a.begins_with("--name="):
			var cli_name: String = a.substr("--name=".length())
			# Don't clobber the persisted profile for quick CLI tests.
			NetworkManager.set_player_name(cli_name, false)
	if not wants_host and not wants_join:
		return false

	set_process(false)
	if wants_host:
		var err := NetworkManager.host_game()
		if err != OK:
			push_error("CLI host failed: %s" % err)
			return false
	elif wants_join:
		var err := NetworkManager.join_game(join_ip)
		if err != OK:
			push_error("CLI join failed: %s" % err)
			return false

	# Defer scene change so we don't swap scenes while the current
	# scene tree is still in the middle of adding children.
	get_tree().call_deferred("change_scene_to_file", "res://lobby.tscn")
	return true
