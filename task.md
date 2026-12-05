# Secure dedicated multiplayer execution

Executor/Reviewer: codex/secure-websocket-multiplayer, based on develop 7ba2dca.
Jira: KAN-157 (privacy), KAN-158 (secret reconnect), KAN-56 (hosting).
Open GitHub issues checked before branching: none. Tickets assigned to the
current authenticated Jira user; In Progress covered planning/execution because
those separate columns do not exist. Now In Review with PR #78. Git identity unchanged.

- [x] Planner produced README-based implementation_plan.md.
- [x] Replace WebRTC/Render/STUN transport with dedicated WebSocketMultiplayerPeer.
- [x] Remove obsolete native extension and Node signaling source/dependencies.
- [x] Add per-recipient protocol v2, explicit unknown cards, count-only deck and private draws.
- [x] Server-validate two initial peeks and one Queen target; connect private reply to rendering.
- [x] Preserve blind Jack, gameplay FSM and transport-sender action validation.
- [x] Replace name-based reconnect with private cryptographic tokens bound to seat/match/grace.
- [x] NixOS Nginx/ACME configuration, loopback listener and web-port firewall policy.
- [x] Focused payload tests and real two/four-client WebSocket turn-cycle tests pass.
- [x] Review and regress initial-peek elimination/expiry, unknown texture and saved URL case fixes.
- [x] Focused token/reconnect, Nix package/proxy runtime and final validation.
- [x] Document coordinated rebuild, single-match operation and operator activation steps.
- [x] Conventional Commits and PR #78 to develop; implementation and validation CI passed. Latest documentation-head checks are recorded in the PR.
- [ ] Lead acceptance/integration; no merge or GitHub issue closure authorized by this task.

Lead explicitly authorized Linux experimental QA in GitHub Actions on 2026-12-06.
The focused tests are separate from that pipeline. No production activation is
part of this change. A real operator-owned domain/DNS/contact and observed public
certificate issuance/renewal are required before claiming production WSS success.
