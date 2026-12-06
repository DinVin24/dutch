# Implementation Plan: Multi-Room WebSocket Codes & Lobby Layout Repair

## Scope and context

Follow-up on PR #78 (`codex/secure-websocket-multiplayer`), branched to `codex/restore-room-codes`.
Open GitHub issues were checked (`gh issue list --state open`): none.
Jira task `KAN-180` (audio/server-dependency refactor) stays in backlog and out of scope.
Jira integration is not connected in this local environment; Jira status notes are recorded in `task.md` and `walkthrough.md` for manual sync or post-handoff update.

### Existing server finding

The `codex/secure-websocket-multiplayer` server (`server/dedicated_server.gd`, `network_manager.gd`, `game_manager.gd`) supports **only one match per Godot process**:
- `GameManager` and `NetworkManager` hold single global match state (`players`, `players_info`, `deck_manager`, `peer_to_idx`, `_seat_tokens`, `_match_generation`).
- `server/dedicated_server.gd` runs one `Lifecycle` state machine and quits the process (`get_tree().quit(0)`) when a finished match drops below `minimum_players`.

### Multi-room design (Single VPS process, isolated rooms)

Keep one headless Godot 4.6.1 process on `127.0.0.1:9080` behind NixOS Nginx TLS (`wss://maestriisigma.ro` in production, `ws://127.0.0.1:<port>` for local development), preserving recipient-specific card privacy, server-validated draws/peeks, cryptographic reconnect tokens, and strict FSM.

1. **Room representation (`server/room_session.gd`)**:
   - `ServerRoomSession` is an isolated `Node` child managed by `server/dedicated_server.gd`.
   - Each room owns: `room_code`, `lifecycle` (`WAITING`, `COUNTDOWN`, `MATCH`, `STOPPING`), `players` roster, `match_settings`, `play_again_votes`, `_match_generation`, `_seat_tokens`, and its own `GameManager` instance (`is_room_instance = true`) with independent `DeckManager`, `AbilityManager`, hands, peeks, grace deadlines, and sync sequence.
2. **Room creation & code generation**:
   - Client connects to the configured server endpoint and sends `_register_player` with `mode = "create"`.
   - Server checks `rooms.size() < max_rooms` (`DUTCH_MAX_ROOMS`, default 32), generates a collision-free 6-character code from unambiguous uppercase alphabet `ABCDEFGHJKLMNPQRSTUVWXYZ23456789` using `Crypto.generate_random_bytes`, creates the room in `WAITING`, adds the peer, and sends `room_joined(room_code)` + `sync_match_settings` + `sync_roster`.
3. **Room lookup, joining & capacity**:
   - Client connects with `mode = "join"` and normalized `room_code` (`^[A-Z0-9]{4,12}$`).
   - Server looks up `rooms[room_code]`.
   - Clear error reasons are delivered via `registration_rejected(reason)` before the server closes the peer after a short flush window (150ms):
     - Invalid/missing code format
     - Unknown room code
     - Room is `STOPPING`
     - Room is `MATCH` without a valid room-scoped reconnect token (or invalid/expired token)
     - Room is full (`players.size() >= maximum_players`, max 4)
     - Duplicate display name in the target waiting room
4. **Access & reconnect scoping**:
   - Knowing a room code is sufficient to join a **waiting/countdown** room (up to 4 seats, unique display name). It is **not** sufficient to enter an active `MATCH`.
   - Reconnecting to an active `MATCH` requires the 32-byte cryptographic bearer token delivered privately for `(server_url, room_code, match_generation, seat)` within the 15-second disconnect grace window.
   - Client `NetworkManager` binds `_reconnect_token` to both `_token_endpoint` and `_token_room_code` and omits/clears it when creating a room or joining a different room or endpoint.
5. **Room lifecycle & isolation**:
   - Empty rooms in `WAITING`, `COUNTDOWN`, `GAME_OVER`, or `MATCH` with no pending disconnect grace are destroyed immediately without exiting the server process.
   - `NetworkManager` and `GameManager` autoloads route incoming peer RPCs (`request_action`, `request_player_emote`, `vote_play_again`) strictly through `peer_to_room[sender_id]`.
   - All outbound RPCs (`sync_roster`, `sync_match_settings`, `start_match`, `update_play_again_status`, `receive_reconnect_token`, `sync_match_state`, `acknowledge_private_peek`, `broadcast_player_emote`) are sent per-peer via `rpc_id` to members of that room only; no global `.rpc()` broadcasts remain.

## Lobby layout repair

Reproduced on `lobby.tscn` with two real instances connected to `ws://127.0.0.1:19091`:
- Root cause 1: `RoomCodeLabel` inside `HBoxRoomCode` had `autowrap_mode = TextServer.AUTOWRAP_WORD_SMART` set in `lobby.gd` without `size_flags_horizontal = SIZE_EXPAND_FILL`, so `HBoxContainer` squeezed `RoomCodeLabel` to `1px` width and wrapped `"Server: ws://127.0.0.1:19091"` into 28 vertical lines (`865px` tall), pushing `LeftMargin` off-screen.
- Root cause 2: `LeftMargin` had `offset_right = 520.0` in `lobby.tscn` while `_apply_responsive_layout()` only updated `anchor_right`, causing `LeftMargin` to overflow horizontally (`1134.4px` wide at `1280x720`).
- Fix:
  - Reset `LeftMargin` offsets to `0` and apply proper margins (`margin_left`, `margin_right`, `margin_top`, `margin_bottom`) in `_apply_responsive_layout()`.
  - Separate `HBoxRoomCode` (`RoomCodeLabel` with `SIZE_EXPAND_FILL` + `CopyCodeButton` for `COPY_CODE`) from `ServerStatusLabel` (direct child of `ActiveLobbyPanel` with `SIZE_EXPAND_FILL` + `AUTOWRAP_WORD_SMART`).
  - Ensure `StatusLabel` and `StartHintLabel` also use `SIZE_EXPAND_FILL` + `AUTOWRAP_WORD_SMART`.
  - Pre-fill `ServerEdit` from `SettingsManager.get_server_url()` (default `wss://maestriisigma.ro`), separate from `CodeEdit` (`ROOM CODE`), with `CREATE_ROOM` and `JOIN_ROOM` actions.

## Verification plan

- Reproduce and visually inspect the repaired lobby at normal (`1280x720`) and narrow (`640x720`) viewports with real Godot instances.
- Focused tests:
  - `verify_private_views.tscn` (payload privacy, peeks, scoring)
  - `verify_reconnect_tokens.tscn` (room creation/join, room-scoped tokens, cross-room rejection, unknown/full/active-match errors)
  - `verify_unknown_render.tscn`
  - `test_multiplayer_polish_smoke.gd` (room code + default/saved server URL persistence)
- Real WebSocket integration tests:
  - `run_websocket_smoke.py` (create room -> join by code for 2 and 4 clients, full turn cycles)
  - `run_websocket_reconnect.py` (create/join by code, name-only & wrong-token rejection, valid token recovery)
  - Multi-room isolation & lifecycle test: two concurrent rooms (`Room A`, `Room B`) on one server process verifying isolated rosters, private card payloads, emotes, rematches, invalid-code/full-room/started-room rejections, cross-room token rejection, and clean room cleanup without killing sibling rooms.
- Check Nix packaging (`nix/package.nix`, `nix/stage-source.py`, `nix/module.nix`) and document `run_experimental_qa.sh` status (Linux-only; prior Lead opt-in was for the preceding migration, and we are on macOS so it runs in Linux CI on PR push if authorized).
