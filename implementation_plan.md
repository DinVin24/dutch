# Implementation Plan: Secure Dedicated WebSocket Multiplayer

## Scope and workflow

Planner: replace Render-signaled WebRTC with one authoritative headless Godot server on one NixOS VPS. Use built-in WebSocketMultiplayerPeer with Nginx providing TLS and automatic certificate renewal. Keep the implementation small enough for an undergraduate to explain: no containers, accounts, custom encryption, extra hosting platform, or replacement gameplay architecture.

Baseline: develop at 7ba2dca, including merged PRs #76 and #77. Branch: codex/secure-websocket-multiplayer. Open GitHub issues were checked; none were returned. KAN-157 (snapshot privacy), KAN-158 (reconnect ownership), and KAN-56 (hosting/guides) are assigned to the authenticated user and active. The board lacks Planning/Execution columns; use In Progress with phase evidence, then Validation/In Review. Do not mark accepted/integrated Done or close GitHub issues without Lead approval.

Implementation and a reviewable PR are authorized. Production activation is separate. Domain/DNS/certificate configuration requires operator-provided values; do not invent a domain or claim deployment. Preserve SSH, host policy, private configuration and Git identity. Historical deployment evidence applies to the former WebRTC service, not this new protocol. The Executor owns task.md; the Validator owns walkthrough.md and provides exact reproduction steps for defects.

## Authoritative game rules

The README remains authoritative: four face-down cards per player, exactly two permitted initial peeks of the player's own hand, Ace=1 through King=13 with King of Diamonds=0. Draws, replacement/discard, matching-rank Jump-In, Queen peek, blind Jack swap, Dutch final turns, economy, elimination and hammers keep their current rules. Preserve the strict match FSM and server-side phase, turn and ownership validation. Normal multiplayer must not enable an all-cards-visible debug mode accidentally.

## Implementation contract

1. Replace networking with dedicated-only WebSocket client/server operation. Peer 1 remains the seatless authority, with two to four human seats and the existing start countdown. Godot listens on loopback; clients join an explicitly configured wss:// endpoint. Plain ws:// is allowed only for explicit loopback development/testing. Preserve native, web and Android export support. Explain that player-hosting and former room-code signaling are replaced by the dedicated endpoint. Remove active Render, SDP/ICE, STUN/TURN and native WebRTC extension dependencies; no insecure compatibility fallback.
2. Retain the full deck, hidden identities and shuffle seed only on the server. Build snapshots for each authenticated recipient seat: hidden hand slots are empty dictionaries, the deck is deck_count, public discard/FSM/roster/economy data remain public, and active authorized reveals are recipient-specific. Even the player's own face-down cards start unknown. Send the pending draw only to its current owner. Do not leak identities through startup, ability events, reconnects, debug RPCs or alternative sync paths. Final game-over hands and scores may be revealed publicly.
3. Represent unknown cards explicitly and render backs without inventing Ace identities. Match client hand visuals by slot so identical unknown placeholders cannot be confused. Route initial/Queen peeks through request_peek; the server validates actual sender, phase, ownership, indices and quota, then synchronizes the recipient view and sends private_peek_ready before the UI flips the card. Grant at most two distinct own initial slots until initial_done, and one Queen target until completion. Accept initial_done only after exactly two unique own slots have been revealed, as the README requires. Repeated permitted initial peeks cannot expose a third identity. Snapshots carry only an active authorized reveal; completing the phase removes it. Jack swaps remain blind. Clear stale authorizations on replacement, shuffle, Perfect Match/reset and phase completion. Reconnect cannot grant additional initial or Queen peeks.
4. Preserve transport-sender-to-seat mapping, typed arguments, turn checks, ability ownership, match/lobby boundaries and eliminated-seat restrictions. Reject forged peer/seat IDs, client settings/start/state changes and unregistered snapshot recipients. Keep public action/ability events free of hidden card details.
5. Replace display-name reconnect lookup with cryptographically random per-player bearer tokens from Godot's cryptographic random generator. Deliver tokens privately over TLS and bind them server-side to seat and match/session through NetworkManager's registry. Never put tokens in roster, snapshot, public event, logs or source. Accept only the disconnected seat's credential within the existing grace deadline. Reject missing, wrong, expired, previous-match and already-connected credentials. Rotate/invalidate at a documented lifecycle boundary. Names remain labels, with no name-based fallback. Document simple client storage and explicit-leave behavior.
6. Update existing NixOS modules/package/deployment checks. Use built-in Nginx and ACME with parameterized domain/contact settings, WebSocket upgrade forwarding and suitable read timeout. Remove signalingUrl and the game-added UDP 1024-65535 opening; expose HTTP/HTTPS as needed, preserve SSH and host policy, and leave Godot's port private. Keep unprivileged systemd state and restart/resource policy. Check evaluation, resulting firewall/proxy/service settings and package staging. Distinguish evaluation/build from activation.
7. Update README, deployment instructions, maintainer explanation and execution/validation records. Explain client/Nginx/Godot, why TLS alone cannot hide data sent to clients, token lifetime, one-server capacity/single-match behavior, endpoint configuration, coordinated client/server rebuild, and remaining manual/production checks. Old published exports cannot use the new protocol.

## Acceptance and verification

- [ ] Inspect actual per-recipient payloads: hidden hands including own hand lack identity, deck is a count, pending draw reaches only its owner, public discard reaches everyone, and no seed or hidden ability-event data is sent.
- [ ] Initial peeks reveal at most two distinct own slots; opponent targets, a third slot, invalid types/bounds, and requests after initial_done are rejected. Reject initial_done before exactly two unique peeks; clear reveal caches on Perfect Match. Queen requires the active owner and valid phase/target, then cannot select another target. Jack reveals neither swapped identity. Reconnect/reset does not grant unauthorized extra identities.
- [ ] Real loopback WebSocket clients complete registration, seat mapping, four-card deal, initial-peek acknowledgment and turn flow for two and four players where feasible. Validate out-of-turn actions, forged registration/state changes, unknown senders and unowned abilities leave state unchanged.
- [ ] Token tests cover valid reconnect within grace, name impersonation without a token, wrong token, expired grace, duplicate live-seat attempt and previous-match token. The returning client receives its own current view only.
- [ ] README scenario checks cover Queen, blind Jack swap, correct/incorrect Jump-In with penalty, Dutch final turns/scoring and King of Diamonds=0. Report automated and manual visual checks separately. Unknown cards render backs; authorized peeks visibly work and then hide.
- [ ] Nix evaluation has no failed assertions; evaluated listener/proxy/firewall settings show loopback Godot, Nginx upgrade/TLS/renewal, required web ports, preserved SSH and no game-added broad UDP range. Real WSS/certificate renewal remains unverified until domain and activation are available.
- [ ] Godot parse/import checks and relevant focused tests pass. Do not execute run_experimental_qa.sh without explicit Lead opt-in; Lead explicitly authorized this pipeline in GitHub Actions on 2026-12-06; its first PR run passed.
- [ ] Validator checks the final diff/PR against this plan and README, records commands/outcomes in walkthrough.md, and leaves unverified visual/export/production gates explicit. Open a PR targeting develop or epic/* with a Conventional Commit and plain-text PR description. Do not merge from this request.

## Assumptions and limits

Trust the VPS operator. A bearer token proves possession of a session credential, not an account identity. Clients may remember legitimately revealed information, but cannot obtain unrevealed identities from network traffic. TLS terminates at Nginx and the loopback hop stays on the trusted host. One dedicated process deliberately avoids multi-room orchestration. Domain ownership, DNS, production certificate issuance/renewal, published builds and visual multi-device checks require their own observed evidence.

## Validation outcome

Executor commit 57b6c3a and follow-up validation changes are reviewed in PR #78
against develop. Actual recipient/private-peek, token, renderer, saved-URL,
two/four-client and full reconnect checks pass. Linux QA and native/Web/Android
export CI passed on the first implementation commit. The Nix package built and
two clients passed full gameplay through an isolated instance of the generated
NixOS Nginx TLS configuration with certificate verification. See walkthrough.md
for exact evidence, repaired regressions and subsequent CI state. Public ACME,
production activation and manual multi-device visuals remain separate gates.
