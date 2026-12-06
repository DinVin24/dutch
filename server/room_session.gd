extends Node

# Manages one isolated multiplayer room and its dedicated GameManager authority.
enum Lifecycle { WAITING, COUNTDOWN, MATCH, STOPPING }

signal room_empty(room: Node)

var room_code: String = ""
var lifecycle: Lifecycle = Lifecycle.WAITING
var minimum_players: int = 2
var maximum_players: int = 4
var start_delay_sec: float = 5.0
var countdown_deadline_msec: int = 0
var next_snapshot_msec: int = 0

var players: Dictionary = {} # peer_id -> {"name": String, "is_host": false}
var match_settings: Dictionary = {
	"no_abilities": false,
	"beers": 3,
	"cards_visibility": 0,
	"fill_bots": false
}
var play_again_votes: Array = []

var _seat_tokens: Dictionary = {} # seat -> {"token": String, "generation": int}
var _match_generation: int = 0
var game_manager: Node = null

func _ready() -> void:
	var gm_script := load("res://game_manager.gd")
	game_manager = gm_script.new()
	game_manager.name = "GameManager"
	game_manager.is_room_instance = true
	game_manager.room_session = self
	add_child(game_manager)
	game_manager.game_state_changed.connect(_on_game_state_changed)

func tick(now: int) -> void:
	if lifecycle == Lifecycle.STOPPING:
		return
	if lifecycle == Lifecycle.COUNTDOWN and now >= countdown_deadline_msec:
		_start_match()
	elif lifecycle == Lifecycle.MATCH:
		if now >= next_snapshot_msec:
			next_snapshot_msec = now + 500
			game_manager._mp_broadcast_state_if_server()
		if players.is_empty() and game_manager._pending_disconnect_deadlines_msec.is_empty():
			_mark_stopping("All players left room %s." % room_code)

func can_accept_join(peer_id: int, canonical_info: Dictionary, token: String) -> Dictionary:
	if players.has(peer_id):
		return {"ok": true, "reconnect_idx": -1}
	if lifecycle == Lifecycle.STOPPING:
		return {"ok": false, "reason": "Room '%s' is closing and cannot accept players." % room_code}
	if lifecycle == Lifecycle.MATCH:
		var reconnect_idx := find_reconnect_seat(token)
		if reconnect_idx >= 0:
			return {"ok": true, "reconnect_idx": reconnect_idx}
		if token.is_empty():
			return {"ok": false, "reason": "Room '%s' has already started and cannot accept new players." % room_code}
		return {"ok": false, "reason": "Reconnect failed for room '%s': token is invalid or expired." % room_code}
	if players.size() >= maximum_players:
		return {"ok": false, "reason": "Room '%s' is full (%d/%d players)." % [room_code, players.size(), maximum_players]}
	var requested_name := str(canonical_info.get("name", "Player"))
	for registered in players.values():
		if str(registered["name"]) == requested_name:
			return {"ok": false, "reason": "Name '%s' is already taken in room '%s'." % [requested_name, room_code]}
	return {"ok": true, "reconnect_idx": -1}

func add_peer(peer_id: int, canonical_info: Dictionary) -> void:
	players[peer_id] = NetworkManager._public_info(canonical_info)
	NetworkManager.sync_room_joined.rpc_id(peer_id, room_code)
	NetworkManager.sync_match_settings.rpc_id(peer_id, match_settings)
	if int(canonical_info.get("reconnect_idx", -1)) >= 0:
		game_manager._on_network_player_connected(peer_id, canonical_info)
	broadcast_roster()
	on_players_updated()

func remove_peer(peer_id: int) -> void:
	if not players.has(peer_id):
		return
	players.erase(peer_id)
	game_manager._on_peer_disconnected(peer_id)
	broadcast_roster()
	refresh_play_again_quorum()
	on_players_updated()

func broadcast_roster() -> void:
	if NetworkManager.multiplayer_peer == null:
		return
	var roster: Dictionary = {}
	for peer_id in players:
		roster[peer_id] = NetworkManager._public_info(players[peer_id])
	for peer_id in players:
		NetworkManager.sync_roster.rpc_id(int(peer_id), roster)

func on_players_updated() -> void:
	if lifecycle == Lifecycle.STOPPING:
		return
	var count := players.size()
	if lifecycle == Lifecycle.MATCH:
		if count == 0 and game_manager._pending_disconnect_deadlines_msec.is_empty():
			_mark_stopping("All players left room %s." % room_code)
		elif game_manager.current_state == game_manager.GameState.GAME_OVER and count == 0:
			_mark_stopping("All players left room %s after match." % room_code)
		return
	if count == 0:
		_mark_stopping("Empty waiting room %s closed." % room_code)
		return
	if count < minimum_players:
		lifecycle = Lifecycle.WAITING
		return
	if lifecycle == Lifecycle.WAITING:
		lifecycle = Lifecycle.COUNTDOWN
		countdown_deadline_msec = Time.get_ticks_msec() + int(start_delay_sec * 1000)
		print("DUTCH_ROOM_COUNTDOWN=%s:%d" % [room_code, int(start_delay_sec)])

func _start_match() -> void:
	var count := players.size()
	if count < minimum_players:
		lifecycle = Lifecycle.WAITING
		return
	lifecycle = Lifecycle.MATCH
	play_again_votes.clear()
	for peer_id in players:
		NetworkManager.start_match.rpc_id(int(peer_id), count)
	game_manager.initialize_game(count)
	bind_match_tokens()
	print("DUTCH_ROOM_MATCH_STARTED=%s:%d" % [room_code, game_manager.num_players])

func bind_match_tokens() -> void:
	_match_generation += 1
	_seat_tokens.clear()
	var crypto := Crypto.new()
	for peer_id in game_manager.peer_to_idx:
		var seat: int = int(game_manager.peer_to_idx[peer_id])
		var bytes := crypto.generate_random_bytes(32)
		if bytes.size() != 32:
			push_error("Could not generate reconnect credential for room %s" % room_code)
			return
		var token := bytes.hex_encode()
		_seat_tokens[seat] = {"token": token, "generation": _match_generation}
		NetworkManager.receive_reconnect_token.rpc_id(int(peer_id), token, room_code)

func find_reconnect_seat(token: String) -> int:
	if token.length() != 64:
		return -1
	var now := Time.get_ticks_msec()
	var crypto := Crypto.new()
	for seat in _seat_tokens:
		var credential: Dictionary = _seat_tokens[seat]
		if int(credential["generation"]) != _match_generation:
			continue
		if not crypto.constant_time_compare(str(credential["token"]).to_utf8_buffer(), token.to_utf8_buffer()):
			continue
		if not game_manager._pending_disconnect_deadlines_msec.has(seat) \
				or int(game_manager._pending_disconnect_deadlines_msec[seat]) <= now \
				or game_manager.idx_to_peer.has(seat):
			return -1
		if int(seat) < 0 or int(seat) >= game_manager.players_info.size() \
				or game_manager.players_info[int(seat)].get("is_eliminated", true):
			return -1
		return int(seat)
	return -1

func handle_vote_play_again(sender_id: int) -> void:
	if game_manager.current_state != game_manager.GameState.GAME_OVER:
		return
	if not players.has(sender_id) or not game_manager.peer_to_idx.has(sender_id):
		return
	if players.size() < minimum_players:
		return
	if not play_again_votes.has(sender_id):
		play_again_votes.append(sender_id)
	refresh_play_again_quorum()

func refresh_play_again_quorum() -> void:
	if game_manager.current_state != game_manager.GameState.GAME_OVER:
		return
	var eligible_peers: Array = []
	for peer_id in game_manager.peer_to_idx:
		var player_idx: int = int(game_manager.peer_to_idx[peer_id])
		if players.has(peer_id) and player_idx >= 0 and player_idx < game_manager.players_info.size() \
				and not game_manager.players_info[player_idx].get("is_bot", false):
			eligible_peers.append(peer_id)
	for voted_peer in play_again_votes.duplicate():
		if not eligible_peers.has(voted_peer):
			play_again_votes.erase(voted_peer)
	var human_count := eligible_peers.size()
	for peer_id in players:
		NetworkManager.update_play_again_status.rpc_id(int(peer_id), play_again_votes.size(), human_count)
	if human_count >= minimum_players and play_again_votes.size() >= human_count:
		play_again_votes.clear()
		for peer_id in players:
			NetworkManager.start_match.rpc_id(int(peer_id), human_count)
		game_manager.initialize_game(human_count)
		bind_match_tokens()

func _on_game_state_changed(new_state: int) -> void:
	if new_state == game_manager.GameState.DEAL_CARDS:
		call_deferred("_deal_cards")
	elif new_state == game_manager.GameState.GAME_OVER:
		call_deferred("refresh_play_again_quorum")
		call_deferred("on_players_updated")

func _deal_cards() -> void:
	if game_manager.current_state != game_manager.GameState.DEAL_CARDS:
		return
	for _card in range(4):
		for player_idx in range(game_manager.num_players):
			var card: CardData = game_manager.deck_manager.draw_card()
			if card == null:
				_mark_stopping("Deck exhausted while dealing in room %s." % room_code)
				return
			card.is_face_up = false
			game_manager.players_info[player_idx].hand.append(card)
	game_manager.change_state(game_manager.GameState.INITIAL_PEEK)

func _mark_stopping(reason: String) -> void:
	if lifecycle == Lifecycle.STOPPING:
		return
	lifecycle = Lifecycle.STOPPING
	print("DUTCH_ROOM_STOP=%s:%s" % [room_code, reason])
	room_empty.emit(self)
