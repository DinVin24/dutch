extends Node

## Dedicated ENet host entry scene. Run:
##   godot --path . res://dedicated_server.tscn
## Optional: --port=8910
## With autostart when lobby fills: add --dedicated-autostart (see lobby.gd).

const ARG_PORT := "--port="

func _ready() -> void:
	var args: PackedStringArray = OS.get_cmdline_args() + OS.get_cmdline_user_args()
	for a in args:
		if a.begins_with(ARG_PORT):
			var pstr := a.substr(ARG_PORT.length())
			if pstr.is_valid_int():
				NetworkManager.override_port(int(pstr))
			break
	var err: Error = NetworkManager.host_game()
	if err != OK:
		push_error("Dedicated server: host_game failed: ", err)
		get_tree().quit(1)
		return
	print("Dutch dedicated ENet server listening on port ", NetworkManager.get_listen_port())
	get_tree().change_scene_to_file("res://lobby.tscn")
