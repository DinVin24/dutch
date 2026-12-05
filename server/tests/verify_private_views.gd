extends Node

var failures: Array[String] = []
var gm: Node

func check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
		push_error(message)

func identities(payload: Dictionary) -> int:
	var count := 0
	for player in payload.players:
		for card in player.hand:
			if card.has("r") or card.has("s"):
				count += 1
	return count

func _ready() -> void:
	gm = GameManager
	gm.sfx_beer_drink = null # Logic test: do not start audio playback during synchronous teardown.
	gm.initialize_game(2)
	gm.peer_to_idx = {101: 0, 102: 1}
	gm.idx_to_peer.clear() # No real transport peers in these focused payload tests.
	for player in gm.players_info:
		player.is_bot = false
		for _slot in range(4):
			player.hand.append(gm.deck_manager.draw_card())
	gm.current_state = gm.GameState.INITIAL_PEEK
	var view: Dictionary = gm._build_mp_sync_payload(101)
	check(view.v == 2 and view.deck_count == 44 and not view.has("deck"), "Deck must be count-only in protocol v2")
	check(identities(view) == 0 and identities(gm._build_mp_sync_payload(102)) == 0, "All hands, including own, begin unknown")
	check(identities(gm._build_mp_sync_payload(999)) == 0, "Unknown recipient must not see cards")
	check(not view.has("seed"), "No shuffle seed in snapshots")
	var unknown: CardData = gm._dict_to_card({})
	check(not unknown.identity_known and unknown.rank == "" and unknown.suit == "" and unknown.display_name() == "Unknown card", "Unknown card must not invent an identity")

	gm.is_multiplayer = true
	gm.report_mp_initial_peek_done(0)
	check(not gm._mp_initial_peek_done.has(0), "Cannot skip the required two initial peeks")
	gm.is_multiplayer = false
	check(not gm._request_private_peek(0, 1, 0), "Initial peek cannot target opponent")
	check(not gm._request_private_peek(0, 0, -1), "Negative initial index rejected")
	check(gm._request_private_peek(0, 0, 0), "First own initial peek allowed")
	check(gm._request_private_peek(0, 0, 0), "Retry same initial peek does not consume quota")
	check(gm._request_private_peek(0, 0, 1), "Second own initial peek allowed")
	check(not gm._request_private_peek(0, 0, 2), "Third distinct initial peek rejected")
	check(identities(gm._build_mp_sync_payload(101)) == 2, "Only two granted identities in recipient payload")
	check(identities(gm._build_mp_sync_payload(102)) == 0, "Private initial peeks do not reach opponent")
	gm.is_multiplayer = true
	gm.report_mp_initial_peek_done(0)
	check(gm.current_state == gm.GameState.INITIAL_PEEK, "Wait for the other human")
	check(identities(gm._build_mp_sync_payload(101)) == 0, "Completion removes active initial reveals")
	gm.is_multiplayer = false
	check(not gm._request_private_peek(0, 0, 2), "Finished/reconnected player cannot gain new initial peeks")
	check(gm._request_private_peek(1, 1, 0) and gm._request_private_peek(1, 1, 1), "Other human has independent quota")
	gm.is_multiplayer = true
	gm.report_mp_initial_peek_done(1)
	check(gm.current_state == gm.GameState.TURN_START_DRAW, "Exactly two per human allows opening turn")
	gm.is_multiplayer = false

	gm.drawn_card_data = gm.deck_manager.draw_card()
	gm.current_player_index = 0
	gm.current_state = gm.GameState.TURN_RESOLVE_DRAWN
	check(gm._build_mp_sync_payload(101).drawn.has("r"), "Current player sees private draw")
	check(gm._build_mp_sync_payload(102).drawn == {}, "Opponent receives a back for pending draw")
	gm.last_ability_event = {"caster": 0, "id": "boulder", "target": 1, "secret_card": "King of Hearts", "seed": 42}
	check(not gm._build_mp_sync_payload(102).last_ab.has("secret_card") and not gm._build_mp_sync_payload(102).last_ab.has("seed"), "Ability metadata allowlist excludes hidden values")
	var discard: CardData = gm.deck_manager.draw_card()
	gm.deck_manager.discard_pile.append(discard)
	check(gm._build_mp_sync_payload(101).discard[0].r == discard.rank and gm._build_mp_sync_payload(102).discard[0].s == discard.suit, "Discard is public to both recipients")

	gm.current_state = gm.GameState.TURN_PEEK_ABILITY
	gm.active_ability_player = 0
	check(not gm._request_private_peek(1, 0, 0), "Queen restricted to active ability owner")
	check(gm._request_private_peek(0, 1, 2), "Queen may target any valid hand")
	check(not gm._request_private_peek(0, 1, 3), "Queen cannot select a second identity")
	check(identities(gm._build_mp_sync_payload(101)) == 1 and identities(gm._build_mp_sync_payload(102)) == 0, "Queen disclosure reaches only caster")
	var saved: CardData = gm.players_info[1].hand[2]
	gm.players_info[1].hand[2] = CardData.new("King", "Diamonds")
	check(identities(gm._build_mp_sync_payload(101)) == 0, "Replacing a granted slot cannot reveal its new identity")
	gm.players_info[1].hand[2] = saved
	gm.complete_peek_ability()
	check(identities(gm._build_mp_sync_payload(101)) == 0, "Queen completion revokes active reveal")
	gm.current_state = gm.GameState.TURN_SWAP_ABILITY
	gm.complete_swap_ability(0, 0, 1, 0)
	check(identities(gm._build_mp_sync_payload(101)) == 0 and identities(gm._build_mp_sync_payload(102)) == 0, "Jack remains blind for both players")
	gm.change_state(gm.GameState.INITIAL_PEEK, true)
	check(gm._mp_initial_peeks.is_empty() and gm._mp_queen_peeks.is_empty(), "New deal/Perfect Match clears old grants")
	check(CardData.new("King", "Diamonds").recalc_point_value() == 0 and CardData.new("King", "Hearts").recalc_point_value() == 13 and CardData.new("Ace", "Spades").recalc_point_value() == 1, "README point values preserved")
	gm.current_state = gm.GameState.GAME_OVER
	check(identities(gm._build_mp_sync_payload(101)) == 8 and gm._build_mp_sync_payload(101).has("scores"), "Final hands and scores are public")
	# Regression: an eliminated/grace-expired human must not strand initial peek.
	gm.initialize_game(3)
	for player in gm.players_info:
		player.is_bot = false
		for _slot in range(4):
			player.hand.append(gm.deck_manager.draw_card())
	gm.current_state = gm.GameState.INITIAL_PEEK
	for survivor in [0, 2]:
		gm._request_private_peek(survivor, survivor, 0)
		gm._request_private_peek(survivor, survivor, 1)
		gm.is_multiplayer = true
		gm.report_mp_initial_peek_done(survivor)
		gm.is_multiplayer = false
	gm.is_multiplayer = true
	gm.drink_beer(1)
	gm.drink_beer(1)
	gm.drink_beer(1)
	check(gm.current_state == gm.GameState.TURN_START_DRAW, "Eliminated human cannot block initial-peek quorum")
	gm.players_info[1].is_eliminated = false
	gm.change_state(gm.GameState.INITIAL_PEEK, true)
	gm.is_multiplayer = false
	for survivor in [0, 2]:
		gm._request_private_peek(survivor, survivor, 0)
		gm._request_private_peek(survivor, survivor, 1)
		gm.is_multiplayer = true
		gm.report_mp_initial_peek_done(survivor)
		gm.is_multiplayer = false
	gm.is_multiplayer = true
	gm._resolve_peer_disconnect_timeout(1, 999)
	check(gm.current_state == gm.GameState.TURN_START_DRAW, "Grace expiry reevaluates initial-peek quorum")
	if failures.is_empty():
		print("PASS: recipient payloads, private draws, initial/Queen quotas, completion/reset revocation, blind Jack, public discard, scoring")
	# Test-owned beer sound players must not outlive a synchronous headless test.
	gm.stop_all_music()
	for child in gm.get_children():
		if child is AudioStreamPlayer:
			child.stop()
			child.stream = null
			child.queue_free()
	await get_tree().process_frame
	get_tree().quit(0 if failures.is_empty() else 1)
