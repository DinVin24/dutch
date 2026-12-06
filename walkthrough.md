# Authoritative NixOS server validation

Verified on 2026-12-05 against original client baseline `890f83b`.
The Lead waived Jira synchronization. No PR was opened or merged and no issue
was closed. The public source manifest identifies this implementation's exact
contents independently of its Git commit; the baseline is for compatibility.

## Installed system and final state

NixOS 26.11 was installed on the VPS disk. The Lead ejected the installation DVD
and powered the server on with disk first. SSH with the retained key and sudo
worked. The boot ID changed; root and boot were ext4 disk filesystems, and the
read-only Nix store was backed by the root disk. These were post-boot runtime
observations, not conclusions from evaluation.

The game service was enabled, started automatically, ran Godot 4.6.1 as a non-root
dynamic user and advertised a room. Both the two-client and four-client tests
passed against that installed service. The final state is an enabled, active
service waiting in a fresh room, with no failed systemd units.

Addresses, access records, host-key fingerprints, disk identifiers, room codes,
peer IDs and raw host logs are excluded from this public record.

## Original-client checks

Six staged core files were compared byte-for-byte with `git show 890f83b:<file>`:
`game_manager.gd`, `network_manager.gd`, `settings_manager.gd`, `card_data.gd`,
`deck_manager.gd` and `ability_manager.gd`. Only the separate new smoke scene
drove actions. The original signaling endpoint, transport and gameplay were
preserved. Four GameManager and five NetworkManager RPC declarations retain
their baseline annotations and signatures; autoload paths and version-1 snapshots
remain compatible.

The clients were real headless Godot 4.6.1 macOS processes, connected through
Render signaling, WebRTC and Godot RPCs to the Linux authority. These were
automatically driven clients, not a visual playthrough of published exports.

| Check | Two clients | Four clients |
| --- | --- | --- |
| Clean completion | Both exited 0 | All four exited 0 |
| Human seats | Exactly two; peer 1 absent | Exactly four; peer 1 absent |
| Initial hands | Four face-down cards each | Four face-down cards each |
| Undealt cards | 44 | 36 |
| Initial peek handoff | Both acknowledgments accepted | All four acknowledged |
| Before-match probes | Draw, buy, Jump-In and unowned-refuel rejected | Same probes rejected |
| Forged registration | Explicit peer-1 claims rejected | Explicit peer-1 claims rejected |
| Invalid opening actions | Newer snapshot retained actor, draw phase, deck count, no pending card, three beers, zero money and empty cabinets | Same unchanged-state assertions passed |
| Normal play | Both completed a turn; three turn starts | All four completed a turn; five turn starts |
| Card integrity | Hands + deck + discard + pending draw totaled 52 | Same total of 52 |

The driver accepts `--players=2|3|4`, defaulting to two. Expected deck size,
opponent and full-cycle assertions depend on that count. Three clients were not
separately run. A prior compatibility run reached Jack's swap state and completion
request; that is logic/protocol evidence, not visual blind-swap verification.

From a complete developer checkout with Git history, stage using
`python3 nix/stage-source.py --output /tmp/dutch-baseline --revision 890f83b`.
Import twice with Godot 4.6.1; the second import must be clean. Start the required
number of clients together, each using a distinct name and the current new room:

```sh
godot --headless --path /tmp/dutch-baseline \
  res://server/tests/smoke_client.tscn -- --room=CODE --name=NAME --players=4
```

## Test-driver cleanup repair

The first post-boot two-client attempt passed every gameplay assertion, but one
macOS process exited 139 after its final PASS; the other exited 0. The server
exited cleanly after both left and restarted normally.

Reproduction: finish a two-client test and immediately quit the engine from the
snapshot callback. Expected: clean exit after success. Observed: one process
crashed during exit. The driver now records its result once, defers cleanup
outside the RPC callback, calls existing `leave_game`, ignores its intentional
disconnect notifications and waits one second before quitting. No baseline core
or production protocol changed for this repair. Repeated two-client and subsequent
four-client runs all exited 0. This does not establish that published clients'
native shutdown behavior has been repaired.

## NixOS and recovery checks

| Check | Observation |
| --- | --- |
| OS source | Official NixOS 26.11 channel, version `26.11.937.dd3cfcafd316` |
| Package | Official hash-pinned Godot 4.6.1, patched native dependencies, clean checked final import |
| Full target evaluation | No failed assertions with actual private hardware/host configuration |
| Isolated module evaluation | Latest `check.nix`, including `host-policy.nix`, returned no failed assertions |
| Permanent boot | Disk root/boot and disk-backed store verified after the real power cycle |
| SSH policy | Retained key accepted; sudo worked; root, password and keyboard-interactive logins disabled |
| Service identity | Non-root dynamic UID; managed persistent writable state; immutable package |
| Active firewall | IPv4/IPv6 rules allowed SSH TCP and the declared UDP 1024-65535 range |
| Controlled failure | Main process killed; automatic restart after 15 seconds; new process and new room observed |
| Empty-room recovery | Clients left, server exited 0 and systemd created a fresh room after 15 seconds |
| Host maintenance | Compressed swap active; weekly Nix GC and trim timers scheduled; no failed units |
| Final state | Enabled, active service and fresh advertised room; no incoming TCP game listener |

The first automatic boot attempt lost signaling; the retry recovered without an
interactive start. No service changes were needed during external client tests.
Measured cgroup peaks were approximately 47.2 MiB for two clients and 47.5 MiB for
four. A cold startup recorded about 172.4 MiB. These are below the 256 MiB soft
threshold and 768 MiB hard limit. Brief smoke tests are not a long match, stress
test or capacity guarantee.

Native WebRTC, ObjectDB and resource cleanup messages still appear at shutdown,
including an SCTP stream-reset warning in the four-client run. Observed server
exits were 0 and automatic recovery succeeded. Passing gameplay checks do not
prove an empty error log or a repaired native library.

The persistent application source is a minimal copy sufficient for Nix package
inputs, not a full Git checkout. Hardware, boot, network and SSH values remain
private. Supply reviewed source before rebuilding; `git pull` cannot update
this minimal copy by itself.

## Application repair verified by invalid-request probes

Before the fix, an online request arriving before match initialization could
follow the offline path because `is_multiplayer` was still false. A lobby client
calling `start_jump_in` or an unowned refuel could index an empty player array.
The request boundary now detects online transport independently, requires an
initialized match and derives the player from the real sender. Both final client
counts exercised that boundary before normal play.

Disconnect-timeout room recovery and rematch vote pruning/quorum recomputation
were also reviewed in code. Their exact scenarios remain release checks below.

## Remaining release checks and limits

The unchanged snapshots transmit all hand identities, deck order and pending
draw. Face-down cards are a UI rule, not network secrecy. Reconnect uses a name,
not a secret token. Strong card privacy and reconnect ownership require a
coordinated client update. This authority controls decisions and is suitable
for trusted players under those current-build limits.

Original exports need rebuilding for the included second-round results-flag
reset. Monotonic snapshots preserve updates across rounds but cannot change old
UI code. No TURN relay is configured; restrictive networks that block direct
WebRTC remain a connectivity limit.

Before a player-facing release:

- Play the real board UI, including three humans, resizing and exactly two visual
  initial peeks while other cards stay face down.
- Exercise Queen peeks, Jack blind swaps and resumption of the interrupted turn.
- Exercise matching/mismatching Jump-Ins, hand reduction and the one-card plus
  one-beer penalty, including out-of-turn attempts.
- Call Dutch and verify final-turn flow and scoring: Ace=1 through King=13,
  King of Diamonds=0. Existing rules logic was preserved rather than rewritten.
- Test disconnects shorter/longer than 15 seconds, reconnect, elimination and
  fresh-room recovery when too few people remain.
- Complete consecutive rounds with rebuilt clients, including rematch votes
  when a voter leaves, and regression-test rebuilt player-hosted games.
- Test actual published desktop, Web and Android exports.

The separately gated `run_experimental_qa.sh` pipeline was not run.

## Documentation-only follow-up: new VPS guide (initial version)

This records the initial guide before workstation-specific setup was abstracted.
The Validator independently reviewed `nix/DEPLOYMENT.md` and its main/Nix README
entry points. Its 18 Bash terminal blocks and both quoted inner `--run` bodies
passed syntax checking without execution. Review covered the raw-archive versus
unpacked-tree hash distinction, exact pinned metadata, fail-closed checksum gates,
explicit Nixpkgs propagation through sudo, classic/non-flake scope, root-owned
Git bundle clone/update, preserved private hardware and access configuration,
build/test/boot/switch semantics, runtime versus source/configuration rollback,
and concurrent client exit-status/PASS collection. New guide links resolve and
the privacy scan found no actual target, keys, disk identifiers or test room codes.

The integration lead separately downloaded and verified the immutable official
archive's checksum and metadata, tested local Git bundle clone/fetch/detach
against the recorded exact commit, and exercised the concurrent launcher with
stub processes. Two/four successful stubs were accepted; a stub printing PASS
and then exiting 139 was rejected. These are archive/Git/launcher checks, not
additional gameplay tests.

No Nix CLI was available on the reviewing Mac, so this review does not claim
execution of the complete target Nix procedure or deployment to another fresh
VPS. This follow-up changed documentation only, performed no live VPS operations
or new game/experimental-QA runs, and left unrelated texture imports and Jira
reconstruction files untouched. The earlier real installed-host results above
remain the runtime evidence.

## Documentation refinement: workstation-neutral setup

The refined guide leaves workstation tooling, paths, key management, transfer
and process launching to each maintainer. Only the VPS Linux commands remain
executable shell blocks: all 13 Bash blocks and both inner `--run` bodies passed
syntax checking without execution. The immutable pin, raw-archive checksum
semantics, fail-closed VPS checks, Git ownership, activation/rollback scope and
links remain consistent. Transfer requirements explicitly define the GNU checksum
record's VPS filename and UTF-8/no-BOM/LF text format without assuming a local
checksum tool or temporary directory. Privacy checks passed.

Optional client checks retain the Godot/native-extension prerequisites, original
six-script baseline, two/four-process counts and final PASS plus exit-zero
requirements. The staging helper's `--revision 890f83b` selects baseline cores;
its platform limits are explicit rather than claiming support for every device.
Historical Mac test results above remain evidence of those runs, not a local
setup requirement. This refinement ran no target Nix commands, new VPS operations,
game tests or experimental QA, and changed no runtime or PDF artifacts. The
18-block/mock-launcher checks above belong to the initial guide version.

## Minimal deployment helpers

The final university-scoped implementation uses `deploy/deploy.py`,
`deploy/setup.sh` and `nix/deployment.nix`, with the shared fixed source in
`nix/nixpkgs.nix`. Independent review confirmed committed-source upload,
matching setup-script selection, quoted SSH execution, installed-host checks,
the one-time application import and current systemd-invocation room readiness.
The upload replaces the selected source trees; private files must remain outside
that destination. It is not a custom transactional release manager.

Both local unit tests passed: the real temporary Git archive retained committed
bytes while excluding dirty/untracked private fixtures and Git metadata, and
SSH option/shell target payloads were rejected. The setup script and generated
remote shell passed syntax checks. Focused inspection also confirmed managed-tree
replacement and a correctly newline-terminated revision marker.

The integration lead separately checked the real fixed NAR hash and isolated
Nix evaluation: the application was enabled, assertions were empty, the package
matched the shared pin, Godot remained 4.6.1 and the application module did not
enable SSH. These helpers were not used for a new VPS deployment or production
activation. Failed builds leave the running store-based game unchanged, but
uploaded source is already replaced; ordinary NixOS rollback does not restore
that source. No game tests or experimental QA were rerun for this helper slice.

## Model texture cleanup

The chicken GLB referenced missing `skin.bmp`; its URI now points to the existing
`chicken.bmp` already applied by the board. JSON comparison found only that URI
change, and the BIN chunk stayed byte-for-byte identical. The take-animation
texture's existing Godot-generated VRAM compression settings are now retained
in version control, matching its sibling textures rather than being reset.

Godot 4.6.1 passed two full-project imports and fresh/repeated imports of an
isolated model fixture without errors. The imported chicken mesh had a loaded,
nonempty albedo texture. Import metadata remained byte-for-byte unchanged on
repeat, and no other tracked assets changed. Gameplay and server code are
unchanged; unrelated untracked Jira reconstruction files are preserved.
Independent review also confirmed GLB alignment, identical BIN bytes and import
parameters matching the stable sibling texture. PR checks record the later CI result.

## Secure dedicated WebSocket validation — 2026-12-06

Validator reviewed Executor commit `57b6c3a` on
`codex/secure-websocket-multiplayer` against `implementation_plan.md` and the
README rules. Draft PR #78 targets `develop`. Jira KAN-157, KAN-158 and KAN-56
are in review; acceptance, merge and production activation remain separate.
The Lead explicitly authorized Linux experimental QA in GitHub Actions on
2026-12-06. The integration agent subsequently observed the test job in
[run 47577463673](https://github.com/DinVin24/dutch/actions/runs/47577463673)
succeed at 22:33:58 UTC on December 5 (00:33:58 on December 6 in Bucharest).
The Validator did not execute `run_experimental_qa.sh` locally.

### Review of protocol, rules and lifecycle

The active transport is dedicated-only `WebSocketMultiplayerPeer`, with peer 1
remaining a non-playing authority. The Godot listener binds to `127.0.0.1`.
Clients accept secure URLs and explicit literal-loopback development URLs;
player-hosting, Render signaling, STUN/TURN and the native WebRTC extension have
been removed from the active implementation. Client and server must be rebuilt
together for protocol v2; old exported clients are incompatible.

Recipient snapshots now contain empty dictionaries for unrevealed hand slots,
including the recipient's own cards, a count instead of deck identities, public
discards, and the pending draw identity only for its owner. Startup transmits no
shuffle seed. Ability metadata uses a public allowlist. Snapshot broadcasts
iterate registered mapped peers; reconnect snapshots use the same recipient
builder. Initial peeks validate sender/owner/indices and at most two distinct
slots, and completion requires exactly two. Queen authorizes one target for the
active ability owner. The UI applies the private snapshot before acknowledging
and flipping its card. Jack stays blind. Phase completion and new-deal/Perfect
Match transitions revoke the relevant grants. Game-over hands and scores are
intentionally public. No additional hidden-identity leak was found in the
reviewed active RPC paths.

Reconnect tokens are generated from 32 cryptographic random bytes, delivered
through a private authority RPC, held in client process memory, and excluded
from roster/snapshot/log dictionaries. The server registry binds credentials to
seat and match generation and checks the existing disconnect deadline, live-seat
mapping and elimination state. Display names do not prove ownership. Rematches
rotate credentials and reset client snapshot/results state. Existing FSM,
transport-sender action mapping and ability ownership checks are retained;
public emote broadcasts now require authority.

### Defects found during review and repairs

The following reproduction cases were reported to the Executor and repaired in
the reviewed commit:

- Start three humans in INITIAL_PEEK; before one has two grants, eliminate that
  human by drinking its remaining beers, then let both survivors complete their
  peeks. Previously the eliminated human could no longer request peeks but still
  blocked the completion quorum. The quorum now skips eliminated seats and is
  reevaluated on elimination. Disconnect-grace expiry also reevaluates it, so
  the last missing acknowledgment cannot strand the survivors.
- Create a real Card3D from a new unknown card before any identity is revealed.
  Previously the empty rank/suit matched the empty texture cache and returned
  before either atlas material was created. The cache now requires initialized
  front/back materials. The renderer regression checks unknown, Queen reveal,
  then unknown again, including correct atlas cells and face-down state.
- Join a mixed-case secure URL/path and return to the lobby. Previously the
  legacy room-code setter uppercased the entire URL, changing its scheme/path
  and preventing restoration. Settings now preserve the trimmed URL verbatim;
  the persistence smoke checks URL case.

### Verified checks and their source

These are checks run and reported by the integration lead or implementation
agents, with logs inspected where available; they are not represented as
independent Validator executions:

| Check | Observed result and boundary |
| --- | --- |
| Focused recipient payloads | PASS in `/tmp/dutch-private-test.log`; the integration agent also reported a clean final rerun including eliminated/grace-expired initial-peek regressions. Covers unknown own/opponent hands, count-only deck, no seed, private draw, initial/Queen quotas and revocation, blind Jack, public discard and README point values. |
| Actual two/four-client WebSocket sessions | PASS for every client in `/var/folders/v4/hmh_p7yj47zbsfmtttpmtzlm0000gn/T/dutch-websocket-smoke-b3kazipf`. Exercises real loopback transport/RPC registration, privacy checks, forged/type/ownership/turn probes, four-card deal and a full turn cycle. This is native loopback protocol evidence, not public TLS or visual play. |
| Reconnect-token checks | Integration agent reported PASS for `verify_reconnect_tokens.tscn`: actual WebSocket registration/private token delivery plus registry checks for missing/wrong tokens, live seat, deadline expiry, elimination, generation and rotation. Registry checks do not substitute for a full visual reconnect/rematch session. |
| Real Card3D materials | Integration agent independently ran `verify_unknown_render.tscn`, exit 0 and PASS for unknown/reveal/unknown atlas materials and face-down state. The Validator's first attempt was blocked by the sandbox's Godot user-log directory before the test started; no pass is attributed to that attempt. |
| Settings persistence | PASS reported and logged in `/tmp/dutch-final-settings.log`, including exact secure URL/path case. |
| Full-project import | Integration agent reported successful final import without SCRIPT ERROR. The inspected earlier clean import log is `/tmp/dutch-secure-import-clean.log`; it contains the expected nested server project warning. macOS engine environment warnings are distinguished from script failures. |
| NixOS evaluation | Nix agent reported no failed assertions, TCP SSH/80/443, no added UDP allowance, loopback upstream and Nginx WebSocket/TLS/ACME settings. This verifies evaluated configuration, not package/proxy runtime or production activation. |
| Authorized Linux CI test job | Integration agent observed SUCCESS in run 47577463673: experimental QA, focused privacy/token/render/settings checks and actual two/four-client WebSocket sessions passed. Windows/Web/Android build/export job was still running at this append. |

### Remaining evidence gates

At the initial append, isolated Nix package/proxy runtime checks and export
results were pending; they were completed below. Do not equate Nix evaluation with a
built package, running reverse proxy, issued certificate or deployed service.
No production activation was performed for this change. A real operator-owned
domain, DNS/contact configuration and observed certificate issuance/renewal are
still required for a production WSS claim.

Manual native/web/Android visual sessions remain necessary for card animations,
private initial/Queen peek open/hide behavior, blind Jack, correct/incorrect
Jump-In and penalty presentation, Dutch final turns/results, a real returning
client within/after grace, and consecutive rematch results. Headless payload,
material and turn-cycle checks support those gates but do not claim they have
been played visually. The VPS operator is trusted; bearer tokens identify a
session credential, not an account. No GitHub issue was closed or PR merged by
this validation work. Earlier deployment evidence above belongs to the former
WebRTC generation and does not establish deployment of this new protocol.

### Completed package, TLS-proxy and live-reconnect evidence

The integration agent subsequently completed the isolated runtime check against
the committed gameplay source from `57b6c3a`. Nix built
`/nix/store/cilala3qlqybdsdz65yg2wdmlg4vin8a-dutch-server-0.1.0`, including a clean
second Godot import. The actual NixOS-generated Nginx configuration was realized
with its referenced include files; its build-time configuration analysis reported
zero issues. `nginx -t` passed after isolating its listeners, certificate and
runtime paths. Production NixOS configuration and systemd services were not
activated or restarted.

The packaged Godot listened on loopback 29080. The generated proxy ran on high
loopback HTTP/TLS ports 29081/29443 with a temporary localhost certificate. A
certificate-verified TLS request returned `HTTP/1.1 101 Switching Protocols`.
Two native Godot clients then connected through an SSH tunnel to
`wss://localhost:29443`, trusting only that temporary public certificate in a
throwaway project's certificate-bundle setting. Both exited 0 with the full
WebSocket-client PASS: registration, four-card deal, private initial peeks,
forged/invalid-action rejection, full turn cycle and 52-card conservation.
No insecure TLS option or production client trust override was introduced.

The isolated harness initially needed two test-only repairs: retaining the Nix
string dependency context when realizing the generated configuration, and
isolating Nginx's default log paths and IPv6 wildcard listener spelling. Those
repairs did not change the application module. The final reproducible harness is
in `nix/tests/isolated-proxy.nix` and `nix/tests/isolated-proxy.sh`. Its test
processes and SSH tunnel were stopped after validation; a final socket check
found none of the three high test listeners, and the original game service was
still active. This is package/proxy/gameplay runtime evidence, beyond evaluation,
but it does not verify the production systemd unit or public ACME lifecycle.

The new bounded `run_websocket_reconnect.py` scenario also passed through the
actual dedicated match and registration path. An owner and passive buddy finish
two initial peeks each. The owner disconnects, attempts the same display name
without a credential and then with a wrong token, and receives no snapshot in
either attempt. Its retained valid token then binds a new transport ID to the
original seat before grace expires, preserving resources and keeping all hidden
hand/deck identities unknown. The main WebSocket smoke runner includes this test.
The final local two/four-client and reconnect runs all exited successfully.

[CI run 47577463673](https://github.com/DinVin24/dutch/actions/runs/47577463673)
completed successfully for both test and build jobs: the authorized Linux
experimental QA and focused checks passed, and Windows, Web and Android exports
were produced. This is export/build evidence, not interactive play on all three
platforms. The subsequent validation/test commit is checked by PR CI again.

Public DNS, a real operator-owned domain/contact, certificate issuance and
observed renewal remain required before production WSS activation. Manual
native/browser/Android visual play and client publishing remain separate gates.
No GitHub issue was closed, PR merged, production service activated or domain
invented by this change.

### Final Validator review of the validation follow-up

The Validator read the follow-up diff adding the actual reconnect client/runner,
its invocation from the two/four-client smoke runner, the isolated NixOS proxy
harness and instructions, and exclusion of the renderer-only test from minimal
server staging. The reconnect scenario uses real authority registration and
match snapshots, rejects disclosure during its negative probes, and checks a
new transport peer recovers the original seat/resources with unknown hand/deck
identities. The isolated harness builds the package and generated proxy
configuration, uses loopback test ports and verified temporary certificate trust,
and cleans up its own processes without activating a system generation. The
record distinguishes these runtime checks from production ACME and visual play.
No additional actionable blocker was found in this bounded read-only review.
The integration agent's final runs passed.
[CI run 47578808717](https://github.com/DinVin24/dutch/actions/runs/47578808717)
then passed both Linux tests and Windows/Web/Android builds for validation commit
003ae26, including the live reconnect scenario. Latest documentation-head checks
remain visible on PR #78. No further commands or runtime tests were executed by
the Validator for this final review.

## Multi-room codes & lobby layout repair — 2026-12-06

Executed on branch `codex/restore-room-codes` (branched from `codex/secure-websocket-multiplayer` at `50e99a8`).

### Reproduced lobby regression

Running two live `lobby.tscn` instances against a staged local server on `ws://127.0.0.1:19091` reproduced the reported vertical text defect before any UI fix:
- `RoomCodeLabel` inside `HBoxRoomCode` had `autowrap_mode = TextServer.AUTOWRAP_WORD_SMART` (3) without `size_flags_horizontal = SIZE_EXPAND_FILL` (stuck at `1`).
- `HBoxContainer` squeezed `RoomCodeLabel` to `S: (1.0, 865.0)`, wrapping `"Server: ws://127.0.0.1:19091"` across 28 vertical single-character lines and pushing `LeftMargin` to `1332px` height outside the `1280x720` viewport.
- Additionally, `LeftMargin` retained `offset_right = 520.0` alongside `anchor_right`, causing horizontal width overflow (`1134.4px` at `1280x720`).

### Implemented architecture and repairs

- **Multi-room authoritative server (`server/room_session.gd`, `server/dedicated_server.gd`, `network_manager.gd`, `game_manager.gd`)**:
  - One headless Godot process hosts up to `DUTCH_MAX_ROOMS` (default 32) isolated `ServerRoomSession` instances simultaneously, each with a random 6-character code (`ABCDEFGHJKLMNPQRSTUVWXYZ23456789`, `Crypto.generate_random_bytes`), independent lifecycle (`WAITING`, `COUNTDOWN`, `MATCH`, `STOPPING`), independent `GameManager`/`DeckManager`/`AbilityManager` state, and automatic cleanup of empty rooms without terminating the server process.
  - Incoming RPCs (`request_action`, `request_player_emote`, `vote_play_again`) route strictly by `peer_to_room[sender_id]`. Outbound RPCs (`sync_roster`, `sync_match_settings`, `sync_room_joined`, `start_match`, `update_play_again_status`, `receive_reconnect_token`, `sync_match_state`, `acknowledge_private_peek`, `broadcast_player_emote`) target only peers in that room via `rpc_id` (eliminating global `.rpc()` broadcasts).
  - Clear `registration_rejected` error messages are sent before closing invalid/full/started/duplicate-name join attempts.
  - Reconnect tokens are scoped to `(server_endpoint, room_code, match_generation, seat)` and omitted/rejected across different rooms or endpoints.
  - Client `NetworkManager` loads `res://server/room_session.gd` dynamically only when `dedicated_server` is true so `export_presets.cfg` (`exclude_filter="server/*,..."`) continues exporting Windows/Web/Android clients cleanly.
- **Lobby UI & configured endpoint (`lobby.tscn`, `lobby.gd`, `settings_manager.gd`)**:
  - Separated room code (`CREATE_ROOM`, `JOIN_ROOM`, `CodeEdit`, `RoomCodeLabel`, `COPY_CODE`) from server endpoint (`ServerEdit` defaulting to `SettingsManager.DEFAULT_SERVER_URL = "wss://maestriisigma.ro"`, `ServerStatusLabel`).
  - Fixed `LeftMargin` offsets/margins, gave `RoomCodeLabel`, `ServerStatusLabel`, `StartHintLabel`, and `StatusLabel` `SIZE_EXPAND_FILL` + smart word wrap, and detected narrow/portrait windows accurately under `canvas_items + expand`.

### Verification performed (macOS local Godot 4.6.1)

| Check | Result & evidence |
| --- | --- |
| Live lobby UI (normal `1280x720` & narrow `640x720`) | Two real `lobby.tscn` instances created a room (`2W28DL`), joined by code, verified 1-line `Room Code: 2W28DL` + `COPY_CODE`, 1-line `Server: ws://127.0.0.1:19092 (Connected)`, wrapped hint/error labels, clipboard copy (`N9C863`), and `"Room 'ZZZZZZ' was not found."` UI error display. |
| Focused recipient privacy (`verify_private_views.tscn`) | PASS (exit 0). |
| Focused multi-room & token checks (`verify_reconnect_tokens.tscn`) | PASS (exit 0): room creation, room-scoped token RPC, cross-room token rejection, unknown-room error, and empty-room cleanup. |
| Real Card3D material check (`verify_unknown_render.tscn`) | PASS (exit 0). |
| Settings persistence (`test_multiplayer_polish_smoke.gd`) | PASS (exit 0): default `wss://maestriisigma.ro`, case-preserving URL round-trip, room code round-trip. |
| Real 2- and 4-client WebSocket smoke (`run_websocket_smoke.py`) | PASS (exit 0): both counts create a room, join by room code, verify private views, reject forged/invalid actions, complete turn cycles, and conserve 52 cards. |
| Real reconnect smoke (`run_websocket_reconnect.py`) | PASS (exit 0): create/join by code, reject name-only and wrong-token attempts, recover seat/resources via valid token. |
| Real multi-room isolation & errors (`run_multiroom_isolation.py`) | PASS (exit 0): concurrent Room A & Room B on one server, distinct codes, isolated rosters/states/emotes, unknown-code / active-match / bogus-token / full-room (4/4) error rejections, Room A game-over + rematch rotating tokens without affecting Room B, and Room A cleanup while Room B completes a turn. |
| Gameplay regressions (`verify_turn_pacing.gd`, `verify_hand_layout_after_beer.gd`) | PASS (exit 0; 5/5 layout assertions passed). |

### Remaining limits and operator gates

- **Experimental Linux QA (`run_experimental_qa.sh`)**: Not executed locally because this workstation is macOS (script enforces Linux) and `AGENTS.md` requires explicit Lead opt-in per pipeline run; the prior opt-in was granted for the preceding migration (`codex/secure-websocket-multiplayer` / PR #78). GitHub Actions `qa-pipeline.yml` runs it automatically on Linux once authorized/triggered on PR targeting `develop`.
- **Nix build & VPS runtime**: `nix/stage-source.py` and `nix/package.nix` were updated to include `server/room_session.gd`; Nix build/evaluation (`nix-build`, `nix-instantiate`) and live `wss://maestriisigma.ro` tests were not re-run on macOS (no Nix CLI / no production activation from this handoff).
- **Coordinated rebuild required**: Both the NixOS server (`wss://maestriisigma.ro`) and all distributed clients (Windows/Web/Android) must be rebuilt and redeployed together because protocol v2 now exchanges `mode`/`room_code` and `sync_room_joined`/`registration_rejected` RPCs.
- **Jira sync**: Jira was not connected in this local environment; update Jira tickets (`KAN-157`, `KAN-158`, `KAN-56`, and room-code follow-up) on review/handoff while leaving `KAN-180` in backlog.

## Final secure multiplayer consolidation — 2026-12-06

Validator reviewed `codex/final-secure-room-multiplayer` against the final
`implementation_plan.md`, the `origin/develop` diff, and README rules. The branch
retains PR #78's secure transport/private recipient views and PR #79's isolated
room sessions and Container layout repair. This section supersedes earlier
endpoint-selection and Jira-access notes for the final consolidation; those
sections remain historical evidence of the preceding PRs.

### Final implementation review

Player actions are now `create_room()` and `join_room(code)`. Both obtain their
destination from `_client_endpoint()`, which defaults to the constant
`wss://maestriisigma.ro`. The lobby has no server URL field; saved custom or
legacy endpoints no longer select a destination. An internal debug-only test
seam accepts literal plaintext loopback URLs only and cannot select another
remote service. Release behavior follows the fixed endpoint branch. Disconnect
messaging obtains the remembered room code after transport cleanup.

The review found no cross-room broadcast or shared AbilityManager regression:
actual transport senders map to their room authority, outgoing snapshots and
private replies target room members individually, and each AbilityManager uses
its parent room GameManager. The gameplay and room lifecycle FSMs remain intact.
No gameplay rule changes were introduced by the final endpoint/UI repair.

### Checks performed

Validation used macOS Godot 4.6.1 at
`/Applications/Godot.app/Contents/MacOS/Godot`. The final server scripts were
staged with `python3 nix/stage-source.py --output /tmp/dutch-final-validation`
and imported twice. No project script parse errors occurred. The sandboxed
editor import emitted macOS certificate-store and editor-settings write
warnings; the real listener tests were run with loopback access and passed.

| Check | Observed result |
| --- | --- |
| `verify_private_views.tscn` in the staged project | PASS: hidden own/opponent hands, count-only deck, private pending draw, initial/Queen quotas, completion/reset revocation, blind Jack, public discard, and scoring. |
| `verify_reconnect_tokens.tscn` in the staged project | PASS: room registration, private room-scoped tokens, cross-room rejection, unknown-room errors, rotation, and cleanup. |
| `run_websocket_smoke.py --godot /Applications/Godot.app/Contents/MacOS/Godot --project /tmp/dutch-final-validation` | PASS: two and four real clients create/join rooms, reject forged/type/ownership/turn probes, and complete turn cycles. The runner also passed its reconnect and multiroom subtests. |
| `run_websocket_reconnect.py` against the staged project | PASS: name impersonation and wrong token rejected; valid token recovers the original seat/resources and private view. |
| `run_multiroom_isolation.py` against the staged project | PASS: concurrent rooms; roster/state/emote isolation; unknown/full/started/bogus-token errors; rematch rotation; independent room cleanup. |
| Full-project `verify_unknown_render.tscn` | PASS: actual Card3D unknown/reveal/unknown materials and face-down state. |
| Full-project `test_multiplayer_polish_smoke.gd` | PASS: fixed endpoint ignores stale saved URLs, rejects remote and loopback-lookalike test overrides, accepts debug loopback, and preserves room/name persistence. |
| `run_lobby_flow.py` with the full client project and staged server | PASS in headless and rendered runs: actual CREATE/JOIN button signals, normalized room-code entry, room acknowledgement, SceneLoader transition, two human four-card hands, private card-click peeks, draw/discard, and end-turn controls. Both clients completed a turn. |
| Rendered lobby layout | Captured 1280x720 and 640x720 screenshots; geometry checks passed and the coordinator inspected the narrow screenshot. Room-code/copy and server status remain readable horizontal rows without a URL input. |
| `git diff --check` | PASS. |

Local protocol logs are under the temporary directories
`dutch-websocket-smoke-_a5a_y2d`, `dutch-websocket-reconnect-_3ya5v6h`, and
`dutch-multiroom-bqfcriyq` in the macOS temporary directory. The UI Validator's
headless and rendered evidence is in `dutch-lobby-flow-j69mpoq7` and
`dutch-lobby-flow-bsjijoum`; both clients' logs contain the complete UI-flow PASS
marker. These temporary paths are local execution evidence, not committed
artifacts or a substitute for CI. The client-only UI test is excluded from the
minimal server staging, and the full-project flow is included in PR CI.

### Production compatibility finding and reproduction

Initial state: the public `wss://maestriisigma.ro` endpoint remains on its existing
deployment. No service restart or activation was performed. A read-only HTTP
HEAD returned 502, while a WebSocket upgrade returned HTTP 101; the HEAD result
alone therefore does not establish a WebSocket service outage.

Action: the coordinator connected the final Godot multiroom test client using
`--role=probe_unknown --room=wss://maestriisigma.ro --code=ZZZZZZ`.
Expected: a compatible room-code server rejects the unknown code with the
`registration_rejected` RPC and a clear room-not-found reason.
Actual: Godot reported a NetworkManager RPC node checksum failure and a
`start_match` Dictionary-to-int argument mismatch. This confirms that the public
server and final client expose incompatible RPC contracts. It does not identify
the exact deployed commit. Matching local final server/client revisions pass.

The remedy for rollout is a coordinated rebuild/deployment of this final server
and all distributed clients from the same supported revision. The PR prepares
that source; it does not repair production merely by being opened or merged.
No production deployment, certificate renewal validation, or client publication
is claimed. Nix evaluation/build was not repeated on this macOS host because no
Nix CLI is installed; staging and packaging inclusion were reviewed instead.
The Linux-only experimental QA script was not executed locally.

### Handoff state

Jira became available during the consolidation. KAN-181 is assigned to the
current agent account and In Review; related privacy/reconnect/hosting
items remain In Review. No issue or original PR was closed and no PR merged.
The final draft [PR #80](https://github.com/DinVin24/dutch/pull/80) targets
`develop` and supersedes the two original integration PRs.


### Published PR verification

Validator explicitly inspected `gh pr view 80` and `gh pr diff 80`, including
its published file list and full diff, against `implementation_plan.md` and the
README. At verification the PR was OPEN and draft, with base `develop`, source
`codex/final-secure-room-multiplayer`, and head
`4e49cac477563c1f274c4f276c07c85fa2280e26`. Its Conventional Commit includes the
Executor role in the body, and its plain-text PR description identifies #78/#79
as superseded without closing them.

The published diff contains the intended fixed production endpoint, removed URL
control/persistence, debug-only loopback seam, preserved recipient privacy and
room-scoped authority/reconnect handling, Container-based readable rows, and the
new actual lobby-to-board regression in CI. README rules remain unchanged by the
consolidation. No additional actionable discrepancy was found in this published
PR review. No runtime tests were repeated for this final metadata/diff check.

At that observation, the QA Pipeline test job for source head `4e49cac` was
IN_PROGRESS, with no conclusion yet; build/export completion was not established.
The authoritative [CI run 47669017300](https://github.com/DinVin24/dutch/actions/runs/47669017300)
and [PR checks](https://github.com/DinVin24/dutch/pull/80/checks) show subsequent
results. A documentation checkpoint after this review changes the PR head and
must receive its own CI result; this record does not predict a passing run.

## Authorized live deployment and product verification — 2026-12-06

The Lead subsequently explicitly authorized server deployment and final product
testing. This section supersedes the earlier unactivated-production limitation:
the coordinator deployed the reviewed server/client source revision `3a4c40c`
and the post-deployment checks below passed against `wss://maestriisigma.ro`.
The preceding RPC mismatch observation describes the deployment before this
activation, not the current verified service.

### Deployment identity, preservation, and health

The coordinator recorded successful NixOS activation of generation
`pz5bb3ipwp652jav0x82zg9l44bsf3yr-nixos-system-dutch-game-26.11.937.dd3cfcafd316`
using package `12c7qmqf941di9jrjm6zlpi28r5xs7zb-dutch-server-0.1.0` from revision
`3a4c40c`. The private `/etc/nixos/configuration.nix` SHA-256 remained unchanged:
`32e0a032b825281b901fdcdebe264ba978a58deffeedce39c941c47fe3451b0a`.
The pre-deployment source was backed up at
`/var/backups/dutch/source-before-final-20261206.tar.gz`, with the prior system
reference retained in the corresponding `system-before-final` file. No Git
identity or private host configuration rewrite was required.

Post-test service inspection recorded invocation
`d6349b25c30747f2a4246f9fdcd097dd`, `NRestarts=0`, and approximately 55 MB memory.
Godot remained bound to its private loopback listener; Nginx and SSH were active.
The journal recorded cleanup of the test rooms. Client test processes were
closed by their harness cleanup; the live service was left running.

Normal certificate trust and TLS 1.3 were verified for `maestriisigma.ro`, with a
Let's Encrypt YE1 certificate valid from 2026-12-06 through 2027-03-06. The ACME
renewal timer was enabled with its next run on 2026-12-07. Actual future renewal
was not forced or claimed. The WSS clients used standard certificate validation,
without insecure trust or hostname overrides.

### Live core multiplayer checks

The Validator ran the existing aggregate protocol suite against the deployed
managed endpoint, creating fresh isolated test rooms:

```sh
python3 server/tests/run_websocket_smoke.py \
  --godot /Applications/Godot.app/Contents/MacOS/Godot \
  --project /tmp/dutch-final-validation \
  --endpoint wss://maestriisigma.ro
```

The command exited 0. Both two- and four-player rooms completed full turn cycles
with private recipient views, exactly four initial face-down cards per human,
a seatless authority, valid initial peeks, count-only deck/52-card conservation,
and rejection of forged registration and invalid type/ownership/turn actions.
The live reconnect subtest rejected name-only impersonation and a wrong token,
then recovered the original seat/resources and private view using the valid
credential. The live multiroom subtest passed concurrent room isolation,
unknown/full/started/bogus-token error handling, rematch resource reset and token
rotation, and independent room cleanup. No client SCRIPT ERROR or FAIL marker was
found in these logs.

Local evidence directories in the macOS temporary directory are:

- `dutch-websocket-smoke-hlmkl60c`: two/four-client production WSS turn cycles.
- `dutch-websocket-reconnect-m5h5n31v`: live ownership rejection and recovery.
- `dutch-multiroom-y1qwpipe`: live isolation, errors, capacity, rematch, and cleanup.

The test runners now optionally accept only the managed production WSS endpoint,
skipping local authority startup when that explicit argument is used. Their
existing loopback CI mode remains the default. Client roster/match markers let
the multiroom runner synchronize without reading a remote service journal; the
fifth-seat probe follows the confirmed four-seat roster within the normal
production countdown. These changes are test-only, with no runtime gameplay or
RPC contract change; the deployed reviewed package remains revision `3a4c40c`.
Python syntax and diff-whitespace checks passed, and the Validator found no
additional actionable defect in the harness source diff.

### Live native and exported Web product checks

The UI Validator completed two native rendered two-client flows against the
real service. Both clients' logs in `dutch-lobby-flow-pkbj9l84` and
`dutch-lobby-flow-sa6qmtx1` contain the full UI-flow PASS marker: actual lobby
CREATE/JOIN, SceneLoader, private card clicks, draw/discard, and end-turn controls.
The second run saved both lobby and game-board screenshots for each client,
including normal/narrow lobby layouts; no server URL field or collapsed text
column reappeared.

The coordinator additionally tested the actual Web export artifact from
[CI run 47669122705](https://github.com/DinVin24/dutch/actions/runs/47669122705),
served locally over HTTP, using two in-app browser instances connecting to the
production WSS server. Through actual coordinate clicks, the first client
created room `QQV444`, copied its code, and the second joined it. Both players
completed their two initial peeks, then exercised synchronized draw/discard/end
and draw/swap/end turns. Neither browser produced a SCRIPT ERROR log. Existing
procedural `GlitchSound` sample-playback warnings were observed as a nonblocking
audio limitation, not treated as an unqualified clean audio result.

### Remaining scope and handoff

Interactive Windows and Android play was not performed. Exported clients were
not published or distributed by this rollout, and no pull request was merged.
Future ACME renewal and long-running service stability require their own later
observations. The Linux-only experimental QA script was not invoked locally.
Jira KAN-182 tracks the authorized deployment/verification; it moved through
In Progress and Validation to In Review with the final evidence handoff.

### Default local-runner compatibility after live harness changes

The Validator also staged a fresh `/tmp/dutch-postdeploy-local`, imported it
twice, and ran the modified aggregate runner without `--endpoint`. It exited 0:
two/four-client turn cycles, reconnect rejection/recovery, and concurrent-room
isolation/errors/capacity/rematch/cleanup all passed with temporary local
authorities. The second import had no ERROR or SCRIPT ERROR lines. Logs are in
`dutch-websocket-smoke-zncs_5g0`, `dutch-websocket-reconnect-4vc_ldsz`, and
`dutch-multiroom-bi9nw5o4` in the macOS temporary directory. Python syntax checks
for all four changed runners and `git diff --check` passed. This confirms the
existing default loopback mode still works alongside the new explicit live mode;
it does not substitute for the final pushed head's Linux CI/export results.


## Lead-requested PR and lobby cleanup — 2026-12-06

The Lead explicitly requested closing superseded PRs #78/#79 and removing the
draft state from #80. GitHub confirmed both old PRs CLOSED and #80 ready for
review. Their source branches were retained; no merge was performed.

Removed ServerStatusLabel from lobby.tscn and all corresponding lobby.gd
bindings, font setup and text assignments. The player lobby now shows the
roster, room code/copy and start guidance, with no server address or server
connection-status row. The fixed connection destination remains internal.
The existing UI regression now rejects the removed debug node and still checks
room-code width. DESIGN.md reflects the actual player-facing layout.

Validation: the rendered live WSS lobby/game flow passed for both native clients
at 1280x720 and 640x720, including room create/join, loading, private peeks and
full turns. Logs and screenshots are in temporary folder
`dutch-lobby-flow-t1q1nli6`; the narrow lobby screenshot was inspected and shows
no server address/status. `git diff --check` passed. This client UI change does
not alter network RPCs or the deployed server package. PR CI produces the new
client exports; earlier downloaded builds retain their original UI.
