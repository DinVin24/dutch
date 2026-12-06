# Implementation Plan: Final Secure Multiplayer and Room Codes

## Scope and workflow

Planner: consolidate PR #78 (secure dedicated WebSockets) and PR #79 (restored room codes and lobby layout) into one reviewable PR targeting `develop` on `codex/final-secure-room-multiplayer`. Use the room-code branch as the additive implementation baseline because it already contains the secure transport and recipient-privacy changes. The Lead subsequently requested closing both superseded PRs and marking #80 ready for review; do not merge from this task.

The Lead reports that the secure branch connects successfully but lacks room codes and has vertically wrapped server text; the room-code branch repairs layout but fails functionally. An ordinary HTTP HEAD returned 502, while a WebSocket upgrade returned 101. A subsequent Godot unknown-code registration probe observed RPC checksum failures and a start_match argument mismatch, establishing an incompatible deployed RPC contract without identifying its exact revision. Open GitHub issues were checked and none were returned. Jira became connected during execution. KAN-181 is assigned to the authenticated user and tracks this consolidation (In Progress during implementation, Validation during checks, In Review at PR handoff). KAN-157/KAN-158/KAN-56 retain their existing In Review state; KAN-180 remains outside scope.

Executor owns code, scenes, focused regression coverage, and `task.md`. Validator checks the final implementation against this plan and README, records actual results and remaining limitations in `walkthrough.md`, and returns exact initial state/actions/expected/actual reproduction details for any defect. Cross-role signal dependencies are the lobby's room-joined/game-started notifications, scene loading, and singleton RPC dispatch to each room authority.

## Authoritative rules and preserved security

README remains authoritative: four face-down cards, exactly two initial own-card peeks, Ace=1 through King=13 with King of Diamonds=0, matching-rank Jump-In, Queen peek, blind Jack swap, Dutch final turns, economy, elimination, and ability behavior. This repair must preserve the strict gameplay FSM and room lifecycle FSM.

Retain built-in WebSocket transport with Nginx TLS, a seatless dedicated authority, recipient-specific unknown hand slots and count-only deck, private pending draws and authorized peek acknowledgments, actual transport-sender validation, and 32-byte cryptographic reconnect credentials scoped to endpoint, room, match generation, and seat. Do not introduce global room broadcasts or client-generated decks/seeds. Preserve private reveals, quotas, disconnect grace, rematch credential rotation, and room isolation.

## Implementation contract

1. Fix the player connection destination to `wss://maestriisigma.ro`. Remove the server URL input from the scene and its lobby bindings, validation, focus, and status prompts. Remove saved-URL selection and legacy URL migration as sources of player connection configuration. Previously saved custom endpoints must not redirect either room creation or joining. Player-facing actions accept a username and, for joining, a room code only.
2. Retain a narrowly scoped internal loopback testing seam in debug builds. It must reject non-loopback plaintext and arbitrary remote endpoint overrides, be unavailable to release players, and never appear as an editable lobby setting. Tests may explicitly connect to their isolated loopback authority without changing the shipped destination or persisting test endpoints.
3. Salvage room creation and joining from PR #79: cryptographically generated codes, normalized lookup, clear invalid/unknown/full/started-room errors, independent room authorities, two-to-four-player countdown/deal, empty-room cleanup, room-scoped reconnect, and rematch voting. Route incoming actions by the actual sender's room; send all room state and private events only to registered room members.
4. Investigate deployment revision compatibility alongside application failures. PR #79 changes registration and RPC methods/signatures; a restored client and the secure-only server may be incompatible. Observe what can be verified at the production endpoint without modifying production, compare matching and mismatched revisions where practical, and distinguish confirmed evidence from hypotheses. Document that server and distributed clients must be rebuilt from the same supported revision. Do not deploy, restart production, or claim production repair solely from local tests.
5. Preserve PR #79's Container-based layout repairs: expanding/wrapping labels, a readable room-code/copy row without server endpoint/status information, correct anchored margins, and narrow-screen layout. Keep CREATE_ROOM/JOIN_ROOM and copy-code behavior usable after removing the URL field. If disconnect cleanup loses the room code before UI recovery messaging, preserve the last room through the appropriate signal/state dependency.
6. Update README and maintainer/deployment documentation to describe the fixed private-service endpoint, room codes, debug-only test access, coordinated rebuild requirements, and observed validation. Remove active instructions telling players to select/self-host a server. Keep packaging of `server/room_session.gd` and existing NixOS TLS/firewall/service behavior intact.

## Acceptance and verification

- [ ] A fresh player and a player with a previously saved custom URL both create/join only through `wss://maestriisigma.ro`; no server URL control exists in the lobby.
- [ ] Debug loopback tests can reach their isolated authority; unsafe or remote overrides are rejected and release behavior remains fixed.
- [ ] Exercise two actual lobby scenes through CREATE_ROOM, copy/entry of the returned code, JOIN_ROOM, countdown, SceneLoader, and game-board attachment. Complete both initial peeks and at least one authorized turn through the actual UI integration; existing protocol-only clients do not cover scene transition failures.
- [ ] Verify normal and narrow lobby layouts, no server endpoint/status text, usable room-code/copy controls, and clear unknown-room errors. Separate automated geometry assertions from any manual visual evidence.
- [ ] Focused recipient privacy, initial/Queen peek validation, reconnect-token, and unknown-card-render checks pass. Preserve hidden own/opponent cards, count-only deck, private draws, blind Jack behavior, and README scoring.
- [ ] Matching staged server/client revisions pass real two/four-client room creation/join and turn-cycle smoke, secret-token reconnect, multiroom isolation, error/capacity cases, rematch rotation, and cleanup.
- [ ] Record any actual production endpoint/protocol observation and revision-mismatch reproduction separately. Do not infer a live deployment version solely from successful TLS or a WebSocket handshake.
- [ ] Relevant Godot parse/import checks pass; review staged server packaging and test syntax. The Linux-only `run_experimental_qa.sh` remains subject to AGENTS.md's explicit Lead opt-in requirement; do not execute it locally on this macOS workstation.
- [ ] Validator reviews the final diff and draft PR against this plan and README and records commands, outcomes, and unverified production/export/visual limits in `walkthrough.md`.
- [ ] Use Conventional Commits with role context, check `git status` before/after major changes, push the consolidation branch, and maintain a ready-for-review PR targeting `develop` with a plain-text description identifying #78/#79 as superseded. Close superseded PRs #78/#79 as requested; do not merge or close unrelated issues.

## Assumptions and limits

The product is a privately operated service, so configurable player hosting is outside scope. A room code identifies a waiting room; the secret reconnect token proves ownership of an active seat. The VPS operator is trusted and TLS terminates at Nginx on the same host as the loopback Godot authority. Public ACME, production activation, and published client rollout require their own observed evidence and are not implied by preparing this PR.

## Authorized production rollout follow-up

After PR #80 passed CI, the Lead explicitly requested deploying the server and
testing the final product. That request authorizes activation and supersedes the
prior no-deployment scope for this follow-up. Deploy reviewed commit `3a4c40c` to
the configured `dutch-vps`, back up the existing source/system generation, retain
private host configuration and SSH policy, and verify real public WSS/TLS.

Add opt-in live endpoint modes to the test harnesses (local remains default),
creating fresh QA rooms only and never restarting the service from a test.
Validate two/four humans, private views/peeks, turn cycles, room isolation,
reconnect ownership, rematch and cleanup. Exercise rendered native UI and the
actual exported Web artifact with browser clicks through the public service.
Record exact deployed revision, TLS validity, health, evidence and limitations
in walkthrough.md. These follow-up changes affect tests/docs only, so the
reviewed gameplay/server package remains the deployed revision. Client publishing
and PR merging are not requested by this rollout instruction.

## Lead UI/review correction

The Lead requested closing superseded PRs #78/#79 and marking #80 ready for
review. Both closures and the draft-to-ready transition are authorized. Remove
the connected server address/status from the player lobby entirely, retaining
room code/copy and player-facing start guidance. Update the existing real UI
regression to require that the debug status node is absent. This is a client UI
change; the deployed server and network protocol remain unchanged.
