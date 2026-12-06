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

## Checkpoint and resume

Implementation is committed in 57b6c3a, live reconnect/Nix runtime evidence in
003ae26, and the completed validation record in 4064b1e. PR #78 targets develop
and is ready for review, not merged. CI run 47579494861 passed test and build on
4064b1e, including Linux QA/security/reconnect tests and Windows/Web/Android
exports. The current HEAD may include this additional documentation checkpoint;
use git log and the PR checks for its exact hash/status. All source is pushed.

Resume with git status --short --branch and gh pr view 78. No implementation
approval is pending. Lead review/acceptance is the next integration gate; do not
merge, close GitHub issues or activate production merely because work resumed.
Jira KAN-157/KAN-158/KAN-56 remain In Review. For a separately authorized rollout,
obtain the operator's real domain, DNS and ACME contact, follow nix/DEPLOYMENT.md,
and verify public certificate issuance/renewal plus interactive native/web/Android
play. Rebuild/publish clients from the same protocol revision. Temporary runtime
tests/tunnel were stopped and test listeners were absent; production was not
activated or restarted by this work. Linux QA opt-in has already been granted.

## Preservation before Codex worktree removal

The Lead requested retiring this Codex checkout so Antigravity can use
codex/secure-websocket-multiplayer in the primary laptop checkout. The preservation
pass found no untracked source work and one tracked local change: Godot's detected
3D compression/mipmap metadata for chicken.bmp. That generated source metadata
is retained in this checkpoint; the image bytes and gameplay code are unchanged.
No new gameplay or visual verification is claimed for this metadata-only change.

All delegated workers had completed. The Godot editor that held this checkout
open is no longer present in the process inspection. Ignored files were only
Godot cache/editor state, regenerable UIDs, Python bytecode and screenshot import
metadata; no additional meaningful ignored source work required upload or a
separate recovery archive. Credentials and generated caches are not added.
The branch and PR #78 stay intact; no merge or deployment is part of removal.
After verifying this commit on the authoritative GitHub branch and a clean tree,
the coordinator may remove/archive the idle worktree through the app lifecycle.
Do not switch or overwrite the primary laptop checkout's existing changes.
