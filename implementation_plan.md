# Implementation Plan: Permanent Authoritative NixOS Hosting

## Active stage: install, prove persistence, and publish the finished handoff

The Lead requires an actually installed, permanently hosted NixOS game server, followed by public peer-review PDF and Markdown reports describing the verified finished system. Installation, real disk boot, permanent access, automatic startup/restart, activated networking, and external two/four-client checks are verified. Final public-report review, privacy inspection, and handoff are complete; earlier temporary validation is historical evidence rather than the basis for claiming permanent hosting.

The existing Jira waiver continues for this deployment slice. Open GitHub issues were checked again and none were returned. Preserve the Planner/Executor/Validator/Reviewer boundaries, Git identity, Conventional Commits, and the repository's integration workflow. The separate explicit opt-in requirement for `run_experimental_qa.sh` still applies.

This plan is anonymized. Host addresses, device identifiers, filesystem identifiers, hostnames, provider identifiers, access commands, account-specific authentication data, and keys belong in the operator's private deployment record, outside the repository and public artifacts. Refer to the target, operator account, recovery console, and installation media by role only.

### Current boundary and authorization gates

The target now runs the installed NixOS 26.11 system from persistent disk after the operator removed installation media and powered it on. A changed boot identity, ext4 root/boot filesystems, and a disk-backed Nix store with its normal read-only store view distinguish this boot from the former live environment. Firmware is BIOS; GRUB installation and disk boot succeeded. Approximate available RAM is 2 GB.

Before installation, read-only inspection found an existing operating system and partitioned disk, but no Dutch data. The Lead explicitly declined backup and authorized replacement of the prior root and boot filesystems. No backup was created or claimed. Keep that authorization record separate from the verified final hosting state.

The prerequisites for the authorized root/boot replacement are fulfilled:

- [x] Record the Lead's explicit authorization to replace the prior root and boot filesystems. The read-only survey found no Dutch data; the Lead declined backup. Do not create or imply an unrequested backup or broaden the replacement scope to unrelated storage.
- [x] Establish availability of recovery-console, installation-media, and boot-order controls, including selecting the installed disk and recovering if the first boot or SSH fails.
- [x] Save the authorized SSH key permanently outside the repository, include the intended operator-account/access policy in private configuration, and verify installed-host login and administrative access after disk boot. Key-only authentication and the policy forbidding root SSH login are in effect.
- [x] Prepare the concrete private target configuration and authorized disk/boot proposal; resolve the replacement boundaries and generate the actual hardware configuration after mounting the intended filesystems.

The Lead's explicit storage decision, rather than elapsed time or the earlier root-access test, authorized installation. The installed host has now booted successfully and accepted the permanent operator's SSH and administrative access. Future storage or access changes must remain within their own authorized scope; this result does not authorize unrelated host work.

### Private host configuration and public application configuration

Keep the reusable `nix/module.nix`, application package, anonymized example, and generic `nix/host-policy.nix` in the repository. The host-policy module contains general access hardening, resource, journal, and maintenance settings rather than target identities or credentials. Keep the actual host's hardware configuration, root/boot device mapping, bootloader target, network identity, permanent user/authorized-key setup, and recovery notes outside it. Review generated hardware settings rather than copying the isolated `nix/check.nix` container/tmpfs example into a host.

The private installed-host configuration must import the real hardware module and the reviewed application module, preserve SSH reachability, and select the supported x86_64 runtime. Record the exact application source and Nixpkgs revisions in private deployment evidence. Keep private keys and password secrets out of both source and Nix store outputs; authorized public-key material may be present in the private host configuration, but must not be copied into public reports.

Use the existing pinned official Godot 4.6.1 package and patched native WebRTC extension. Preserve peer `1` as the non-playing authority, the existing client RPC surface, all-human seats, default minimum two players, and the five-second start countdown. Keep the application unprivileged with systemd-managed writable state. Apply the reviewed host/provider UDP policy without describing the broad compatibility range as a proven minimum for every network.

### Persistent storage, boot, and installation

The Executor formatted and mounted the authorized persistent root and boot filesystems, generated the private hardware configuration, evaluated the actual target, and completed installation with exit status `0`. GRUB installed successfully for the observed BIOS/GPT arrangement. Private configuration permissions were checked as `0600` and the SSH host identity retained. The subsequent real disk boot confirmed persistent ext4 root/boot mounts, a disk-backed Nix store, operator access, and automatic game-service startup.

The installed target uses the official NixOS 26.11 channel archive pinned to revision `dd3cfcafd3168dacca0c76edcb40f60247041ade`, version `26.11.937.dd3cfcafd316`. Use that same reviewed package collection throughout target evaluation and installation. This software revision is public reproducibility information; host-specific configuration remains private.

- [x] Format/mount only the authorized root and boot filesystems and generate the actual private hardware configuration.
- [x] Select and pin the official target NixOS 26.11 package collection above.
- [x] Evaluate the full actual target configuration and install its system closure and bootloader. Installation completed with exit status `0`; the installed version is `26.11.937.dd3cfcafd316` and BIOS GRUB installation succeeded.
- [x] Check persistent root/boot mounts, the game service's installed boot-time link, retained SSH host identity, permanent access setup, and private configuration permissions `0600` before reboot; confirm actual installed-host runtime and login afterward.
- [x] Remove installation media through the available operator controls and perform the controlled disk boot. Confirm the changed boot identity and the installed system's persistent filesystems rather than relying on a successful installer command alone.
- [x] Re-evaluate the latest isolated application plus host-policy configuration; `failedAssertions = []`.

The actual target evaluation, installation, and disk boot are complete. The application is running independently of the former live environment. Repeat installation/build work only if a real failure or configuration change requires it.

Permanent operator login and administrative access have been verified after disk boot, with the SSH host identity retained and recovery controls available. Keep the private operator record current. Do not publish host-key fingerprints, connection commands, or permanent access details in peer-review artifacts.

### Resource plan for approximately 2 GB RAM

Use the binary Godot package and available trusted caches instead of compiling the engine. The reviewed host policy sets `nix.settings.max-jobs = 1;` and `nix.settings.cores = 1;`; build outputs and application state reside on persistent disk. Avoid unnecessary concurrent imports/builds and do not infer general load capacity from the focused client tests.

The installed generic host policy enables zstd zram swap at 50 percent of RAM, persistent bounded journals, a weekly age-based garbage-collection timer, and filesystem trimming. These services/timers are healthy and no failed units were reported. The game has `MemoryHigh = "256M"`, `MemoryMax = "768M"`, and `TasksMax = 256`; the soft memory threshold is not a reservation or proof of a minimum required allocation.

Observed game-service peaks were approximately 47.2 MiB for two clients and 47.5 MiB for four clients; cold startup reported a 172.4M peak. All were below the configured soft `256M` threshold. These are focused startup/game-session measurements, not a load test or long-running capacity guarantee. Do not add disk swap, alter partitions, delete system-rooted closures, or run broad garbage collection without a demonstrated need and appropriate scope.

### Verification gates: evidence required for completion

Keep each gate unchecked until the Validator has the corresponding observation. Configuration text, a successful evaluation, and an enabled unit are distinct from demonstrated runtime and reboot behavior.

- [x] **Installed storage:** actual target installation and subsequent disk boot succeeded. Persistent ext4 root/boot filesystems, disk-backed Nix store, private configuration, and retained SSH identity were checked.
- [x] **Boot and SSH continuity:** installation media was removed and the host powered on into installed NixOS 26.11 with a new boot identity. The permanent operator key and administrative access work; key-only/no-root-SSH policies are active.
- [x] **Automatic service startup:** after disk boot, `dutch-server.service` was enabled, automatically started as a non-root identity with its pinned runtime and writable state, and advertised a ready room without an interactive start.
- [x] **Activated networking:** actual IPv4 and IPv6 firewall rules allow UDP 1024..65535 and management SSH. External two- and four-client WebRTC/RPC sessions succeeded against the installed host, rather than only against an evaluated or temporary policy.
- [x] **Authoritative game operation:** the postboot two-client rerun passed every smoke assertion and both clients exited `0`; the four-client run likewise passed for all four clients, with 36 undealt cards after dealing, five observed turn starts, 52-card conservation, and no authority seat. Original baseline core scripts remained unchanged. Initial-peek acknowledgments and invalid-action checks are protocol evidence, not visual UI proof.
- [x] **Automatic restart after failure:** a controlled `SIGKILL` produced systemd's automatic restart after 15 seconds, a new process identity and room, and successful readiness. The test did not substitute administrative stop/start for failure recovery.
- [x] **Automatic restart after empty-room exit:** clients leaving caused clean exit `0`; systemd automatically advertised a fresh room after its configured 15-second delay, without a manual invocation.
- [x] **Durable final state:** the installed service remains active, private room discovery and SSH access are available, maintenance services/timers are healthy, and no failed units were reported. Preserve known native shutdown warnings and test-harness failure history in validation notes instead of claiming every log was clean.
- [x] **Reboot persistence proof:** the real disk boot, changed boot identity, persistent filesystems, automatic service startup, and subsequent external client tests jointly establish installed-host persistence. Repeat affected checks if later repairs change the boot/service configuration.

The first postboot two-client harness invocation reached its assertions but a macOS client exited `139` during native teardown. Only the new test harness was repaired: leave transport through a deferred call and wait one second before quitting. The six baseline core scripts stayed unchanged; clean two- and four-client reruns then exited `0`. Record this as a test-driver teardown repair, not a repair to previously published client exports.

The earlier temporary client tests remain historical protocol evidence. They do not substitute for the permanent-host gates. Grace-period reconnect, full rematches, Queen/Jump-In/Dutch/scoring, published exports, and visual board/UI behavior must remain identified as unverified unless separately exercised; installing the host does not change those application limits.

### Final public PDF and Markdown rewrite

Only after the permanent-host gates pass, rewrite the public peer-review reports around the verified finished architecture, exact Nix decisions/settings, reproducible anonymized configuration, and real final test outcomes. Remove obsolete claims that installation is incomplete or that only a stopped temporary service exists; do not remove a limitation that remains true. If any gate is still pending, continue the authorized setup or accurately report the blocker instead of presenting it as finished.

- [x] Complete the final public-report privacy inspection and handoff: rebuild the 14-page finished-state PDF and agent Markdown, inspect every PDF page and the revised glossary/journal/update guidance, and obtain independent read-only review with no concerns. Privacy checks passed for PDF text, metadata, its sole manifest attachment, Markdown, and new public documentation. All 15 recorded source hashes and the combined identity are current, the Markdown copies match exactly, and all four runtime-status flags are true.

Exclude operational access details from the PDF, Markdown, front matter, diagrams, tables, links, metadata, source-manifest attachments, screenshots, and quoted logs. Replace access-only content with generic placeholders and privately retain the actual operator handoff. Do not reproduce an obsolete installer narrative in the public finished-system report merely because it remains in internal plan history.

Add a plain-language glossary covering NixOS, module, option, derivation, immutable store path, system closure/generation, evaluation/build/activation, bootloader, persistent storage, systemd service, dynamic user, firewall/UDP, WebSocket signaling, WebRTC, SDP/ICE, STUN/TURN, RPC, FSM, authority, transport peer, and player seat. Define each term by what it does in this project, alongside the exact setting where helpful.

Regenerate both canonical and downloadable public Markdown, the PDF, and their public-safe manifests together. Render and inspect the PDF, read the extracted text, and review public artifacts for private access facts and stale final-state claims. Keep remaining backward-compatibility and hidden-information limitations explicit. A peer-review report may say the server is permanently hosted only when the installed-host evidence above supports that statement.

---

## Historical stage: authoritative application configuration and temporary validation

The prior plan and checkboxes below are preserved as the earlier stage's record. Their installer-only scope, temporary-service observations, and prohibition on installation describe that earlier stage, not the current permanent-host objective. The active plan above governs further work. Historical text is not the template for the finished public reports.

## Active slice and baseline

Baseline: commit `890f83b` on `main`. This plan supersedes the historical ENet proposal retained below: the implemented game uses WebRTC and WebSocket signaling. Preserve established lobby and gameplay behavior.

Deliver a headless, unprivileged Godot authority that occupies no player seat, a reusable NixOS service module, deployment instructions, and validation against pristine baseline clients. The Lead explicitly authorized proceeding without Jira synchronization because Jira is not connected. Do not claim Jira transitions or close GitHub issues without Lead approval. The Executor owns `task.md`; the Validator records evidence in `walkthrough.md`.

## Protocol findings and compatibility contract

- `NetworkManager` uses `wss://dutch-signaling.onrender.com` for room creation and SDP/ICE exchange. `signaling_server/server.js` is only a signaling relay; it cannot execute authoritative game rules.
- Game traffic uses `WebRTCMultiplayerPeer` with peer `1` as authority. Clients already send actions there, and `GameManager` validates actions and advances its FSM on the server.
- Preserve existing autoload names, RPC paths, method names/signatures, annotations, channels, transfer modes, and version `1` snapshot shape. Keep new orchestration outside the existing autoload RPC surface. Confirm compatibility using clients from commit `890f83b`, rather than merely testing modified clients against each other.
- Retain the Render signaling URL by default. Allow an optional server-side override for tests or future infrastructure. Existing exported clients cannot discover a replacement signaling URL without a client update.
- A match contains two to four human seats; the dedicated authority is an additional transport participant and occupies none of them. Bot fill is outside this configuration.
- Existing exports remain compatible with registration, authoritative gameplay, and server-side rematch startup. Their existing scores-applied flag prevents the second round's results overlay; rebuilding clients with the included `start_match` flag reset fixes that UI limit. Do not equate protocol compatibility with repairing previously exported client code.

## User stories and acceptance criteria

- [ ] A player using the baseline build joins the logged dedicated room code through the existing Join UI, with real WebRTC negotiation and working Godot RPCs.
- [ ] The operator runs the authority as a NixOS systemd service using the pinned official Godot 4.6.1 binary and the project's native WebRTC extension, writable runtime state, journald logs, and restart handling.
- [ ] Two to four registered humans play while peer `1` remains outside the playable roster. The minimum is configurable from two through four, defaults to two, and starts a five-second countdown by default. Transport connections count only after player registration completes.
- [ ] The authority handles dealing, initial peek completion, normal game actions, disconnect grace, scoring, rematch votes, and recovery after everyone leaves without an interactive server operator. New source clients reset their score flag for each round; old exports retain the second-round overlay limitation below.
- [ ] A client cannot forge another registration ID or send gameplay actions for an unmapped seat. Ordinary player-hosted games continue working.

## Proposed implementation

### Dedicated startup

Add a minimal dedicated script and scene, for example `server/dedicated_server.gd` and `server/dedicated_server.tscn`, invoked explicitly by the service. Normal startup remains unchanged. Connect `NetworkManager.player_connected`/`players_updated`, `game_started`, relevant disconnect/error signals, and `GameManager.game_state_changed`; these are the necessary cross-role signal dependencies.

Use the dedicated lifecycle FSM for connecting, waiting, countdown, match, and stopping. Establish dedicated mode before hosting, create a room, and wait for the configured minimum registered humans (`minPlayers`: 2..4, default 2). Start after the configurable countdown (`startDelay`: 0..300 seconds, default 5). Bound playable seats to two through four, exclude peer `1`, and prevent ordinary late joins from entering active seat mappings.

On each `game_started`, including play-again, initialize `GameManager` directly. Disable interactive helpers and local LLM integration in the server process. Handle `DEAL_CARDS` by drawing four face-down cards per seat and then transitioning through `INITIAL_PEEK`: `GameManager._handle_deal_cards()` is currently a stub, and `game_board_3d.gd` currently performs the real dealing. Wait for all remote humans' existing `initial_peek_done` actions; do not require a fictitious server player's acknowledgement. All dedicated seats are humans; do not attach `BotController` or add bot-fill configuration in this slice. Exit for systemd restart when the session becomes unusable, giving the restarted process a fresh room code.

### Shared networking and authority guards

In `network_manager.gd`, add dedicated mode and an optional signaling endpoint override. Exclude the authority from human seat registration, distribute the canonical roster, enforce capacity, and derive each client registration ID from the actual sender. Sanitize user-controlled metadata so a client cannot declare itself host or overwrite another ID. Clients accept canonical roster updates only from the authority. Preserve the existing player-hosted path and all RPC declarations/signatures. Surface signaling/WebRTC initialization failures clearly. Keep snapshot sequence numbers monotonic across room rematches, prune votes to connected mapped humans, and reset `GameManager._mp_game_over_scores_applied` in `start_match` for newly built clients.

In `game_manager.gd`, reject every remotely requested action from an unmapped sender. In particular, prevent `start_jump_in(-1)` from falling back to the current player on behalf of an unregistered peer. Retain the existing action legality checks and strict game FSM.

Do not rewrite unrelated rules in this infrastructure slice. README remains authoritative: Ace=1, Jack=11, Queen=12, King=13, King of Diamonds=0; cards normally remain face down; Queen peeks, Jack swaps without viewing, Jump-In obeys matching/penalties, and Dutch gives the other players their final turn before scoring.

### Reusable NixOS module

Use `nix/module.nix`, `nix/package.nix`, `nix/godot.nix`, `nix/example-vps.nix`, and `nix/README.md` for the reusable service, minimal package, runtime pin, host integration example, and operator instructions. The example is an application module for an installed host, not a disk layout or installation procedure. Expose package, signaling URL, `minPlayers`, `startDelay`, and firewall options. Use systemd's dynamic unprivileged user, writable state under `/var/lib/dutch-server`, journald logs, restart policy, and restrictions compatible with native WebRTC. Do not run Godot as root or require a writable Nix store.

Package the official Linux x86_64 Godot 4.6.1 binary with its pinned SHA-512 hash, matching the existing exports' engine. Bundle the Linux x86_64 WebRTC GDExtension and patch the actual native runtime dependencies for NixOS. Import the minimal `server/project.godot` project during the package build, retaining original autoload/RPC paths and required audio preloads while excluding client UI and 3D assets. Record the deployed game and Nixpkgs revisions. Keep SSH private keys and future secrets out of the repository and Nix store.

WebRTC negotiates UDP candidates; opening a fixed ENet port alone does not enable this protocol. This bundled extension does not implement port-range configuration. The module therefore opens UDP 1024..65535 when `openFirewall` is enabled; document the equivalent provider-firewall requirement. There is no inbound TCP game/signaling listener. Preserve SSH access. TURN and self-hosted signaling are outside this configuration; current exports use Render signaling and public STUN.

### VPS persistence constraint

The inspected VPS is x86_64 NixOS `26.05.15522.8c5f4a7eea85`. Its `/etc/nixos/configuration.nix` imports `installation-cd-minimal-combined.nix`. Treat it as a live installer until persistent storage and a real installed host configuration are confirmed.

Do not assume a disk layout, repartition disks, install a bootloader, or claim reboot persistence from temporary live-system activation. The reusable module should integrate into a real installed host configuration without importing installer media modules. A live evaluation or service test may prove runtime behavior, but does not establish a durable production installation. Preserve existing SSH access throughout authorized testing.

## Verification

### Protocol and authoritative gameplay

- [x] Import the dedicated project cleanly with exact Godot 4.6.1 and load its native WebRTC extension; the Nix package's checked second import was clean.
- [x] Connect two clients using the original `890f83b` core scripts to the VPS authority through the unchanged Render endpoint, with actual SDP/ICE, WebRTC transport, and Godot RPC registration. The new smoke scene drove these clients; the existing Join UI was not exercised.
- [x] Confirm exactly two human seats, no authority seat, four face-down card data entries per human, 44 undealt cards, and progression after both initial-peek acknowledgements. Visual two-card selection remains untested.
- [x] Perform normal authoritative draw, discard/effect completion, and end-turn flow; both clients observe the first three turn starts and the total card count remains 52.
- [x] Reject forged registration IDs while retaining both legitimate human players and excluding peer `1` from the playable mapping.
- [x] Send pre-match draw, buy-ability, Jump-In, and unowned-refuel probes without executing gameplay or producing script/array errors.
- [x] Confirm a newer authoritative opening snapshot remains unchanged after an out-of-turn draw and unowned-refuel request: same actor/draw phase, deck 44, no pending draw, three beers, zero money, and empty ability cabinets.
- [x] Exercise a Jack discard, `TURN_SWAP_ABILITY`, and `complete_swap_ability` in an earlier external smoke run. This verifies logic/protocol flow, not visual blind-swap interaction.
- [x] Observe clean exit `0` when all players leave, then observe a fresh room code from a new invocation. Automatic systemd restart was not tested.
- [ ] Check Queen, valid/invalid Jump-In, Dutch final turns, and README point values with focused gameplay scenarios.
- [ ] Verify actual 15-second disconnect grace, reconnect recovery/elimination, play-again votes/quorum changes, and monotonic snapshot sequences across consecutive rounds.
- [ ] Verify three/four-human matches, the existing Join UI and visual two-card peeking, and the original player-hosted flow.
- [ ] Verify the source client's scores-applied flag reset permits later-round result handling; distinguish this from old exports' second-round overlay limitation.

### NixOS service and deployment

- [x] Build the final server package on the VPS with the pinned Godot 4.6.1 runtime and imported minimal project; root confirmed the successful build.
- [x] Evaluate the reusable NixOS module with the VPS Nixpkgs revision; root confirmed `failedAssertions = []`.
- [x] Run the package in a temporary hardened systemd unit under a non-root dynamic UID; verify the headless command, writable runtime state, native dependencies, room advertisement, and journald evidence.
- [x] Inspect the evaluated module's firewall rules and rendered `Restart=always` policy. The temporary test did not activate those firewall rules or exercise automatic restart.
- [x] Test real external baseline core-script clients against the VPS; the final temporary external smoke run completed successfully for both clients through the existing host firewall policy.
- [x] Record the RAM-backed live-installer constraint and installed-host integration instructions. The persistent installer configuration and disk partitions remain unchanged; the temporary service is inactive with `MainPID=0` after verification.
- [ ] Activate the module on a persistently installed host and verify its firewall rules, automatic restart policy, and reboot persistence. Disk installation remains outside this configuration slice.

Do not execute `run_experimental_qa.sh` on Linux without explicitly requesting and receiving Lead permission. Focused new verification commands are distinct from that opt-in pipeline. Record unverified visual or external-network scenarios honestly in `walkthrough.md`.

## Known compatibility limitations

Current snapshots disclose every hand's ranks/suits, the entire deck, and the pending draw to every peer. The hand-card `u=false` field only hides visual faces. Baseline compatibility therefore permits authoritative rules and decisions but does not protect hidden information from modified clients. Recipient-specific snapshots and server-authorized peeking require a coordinated client update outside this slice.

Reconnect currently identifies a disconnected player by display name rather than a secret token. Document this limitation; do not describe it as authenticated account ownership. Report unrelated gameplay defects with exact reproduction steps and scope them separately unless they prevent this slice from working.

Old exports retain `_mp_game_over_scores_applied` across Play Again. Monotonic snapshots let the server start and synchronize subsequent rounds, but an unchanged export does not display the second round's results overlay. The included `start_match` reset repairs newly built source clients; it cannot change an already exported binary. Keep this limitation explicit when reporting compatibility and rematch validation.

---

## Historical plan — superseded ENet proposal

The following is retained as project history only and must not drive this slice.

## Goal
Implement a robust multiplayer system for the Dutch card game using Godot 4's `ENetMultiplayerPeer`. The system will allow players to host a server, join via code (IP-based or LAN discovery), configure match settings, and play the game with synchronized FSM states.

## User Review Required

> [!WARNING]
> Multiplayer introduces a paradigm shift. Currently, `GameManager` assumes Player 0 is local and Players 1-3 are bots. We need to decouple this so any player ID can be a remote human player, a local human player, or a bot.

> [!IMPORTANT]
> The "Code" to connect: Without a dedicated matchmaking server, connecting via a "Code" usually means entering the Host's IP address. We can format the IP as a Base64 string or simple alphanumeric code to make it look like a "Room Code". Is this acceptable, or will we strictly play on LAN (where we can use UDP broadcast to auto-discover hosts)?

## Proposed Changes

---

### UI & Flow

#### [NEW] `lobby.tscn` / `lobby.gd`
- **Username Selection**: Input field for the player's name.
- **Host / Join Panel**: Buttons to Host a server or Join via Code.
- **Player List**: Displays connected players and their ready status.
- **Match Options (Host Only)**:
  - Toggle: Abilities Enabled / Disabled (Infinite Money)
  - Slider/Buttons: Starting Beers (e.g., 1 to 5)
  - Toggle: Cards Visibility (Normal / All Up / All Down)
- **Start Match Button**: Only visible to the Host when all players are connected.

#### [MODIFY] `main_menu.gd`
- Add a "Multiplayer" button that transitions to `lobby.tscn`.

---

### Networking Layer

#### [NEW] `network_manager.gd` (Autoload)
- Manages `ENetMultiplayerPeer`.
- Handles `peer_connected`, `peer_disconnected`, `server_disconnected` signals.
- Stores networked players' info (ID, Username).
- Broadcasts chat messages or system messages.
- Exposes methods to `Host` and `Join`.
- Handles RPCs for transferring match settings from Host to Clients before starting.

---

### Game Logic & FSM Adaptation

#### [MODIFY] `game_manager.gd`
- Needs to support Remote players. Currently, it initializes `bot_memory` for everyone except index 0.
- `initialize_game()` must be updated to accept player data from `NetworkManager`.
- Add `@rpc` methods for state synchronization. Since the game relies on a strict FSM, the easiest architectural pattern is **Host Authority**:
  - The Host runs the FSM and determines valid transitions.
  - Clients send input via `@rpc("any_peer", "call_local") func request_action(action_type, args)`.
  - Host validates the action and, if valid, executes it and broadcasts the new state/visuals via `@rpc("authority", "call_local") func sync_state(new_state)`.

#### [MODIFY] `game_board_3d.gd`
- Refactor the input handlers (clicking decks, cards, buttons) to route through `NetworkManager` or `GameManager` RPCs instead of directly calling local functions.
- E.g., `on_deck_clicked()` -> `GameManager.rpc_id(1, "request_draw_card")`.

## Verification Plan

### Automated Tests
- Test connection failure edge cases (invalid code).
- Test state synchronization by running two instances locally (using `Debug > Run Multiple Instances` in Godot).

### Manual Verification
- Start Host, check if lobby settings are synchronized to the connected client.
- Start match, verify both screens load `game_board_3d.tscn`.
- Ensure Player 1 (Host) can draw, and Player 2 (Client) sees the card draw animation and state change.

---

## Follow-up slice: reproducible setup instructions for a new VPS

This is a documentation-only follow-up to the completed server work. Current baseline is `ff451fa`; preserve its removal of QEMU guest enablement. Leave the unrelated texture-import change and untracked Jira reconstruction files untouched. The Lead's Jira waiver continues for these server documents even though Jira is now connected. Open GitHub issues were rechecked with none returned, and recent PRs showed no overlapping work.

The Executor added `nix/DEPLOYMENT.md` and linked it from the main `README.md` and `nix/README.md`. The game, service module, pinned Godot engine, runtime/report files, and existing QEMU-agent removal were not changed. No live VPS operations or opt-in experimental QA were performed for this slice.

### Guide contents and acceptance

- [x] Separate the operator/provider's persistent OS and hardware bootstrap from the reusable application setup. Require a supported persistent x86_64 NixOS host, recovery access, and a working key-only administrative login before applying host policy. Do not supply generic formatting commands, actual device/filesystem identifiers, credentials, or target access details.
- [x] Preserve the exact reviewed application Git commit through a locally created Git bundle transferred to a fresh VPS. Show how to verify the transferred bundle, clone/check out that exact commit, and confirm its identity. Do not assume the unmerged feature branch or its changes are publicly available. A bundle carries committed content; exclude unrelated working-tree changes and do not imply that a branch name alone preserves them.
- [x] Pin Nixpkgs to revision `dd3cfcafd3168dacca0c76edcb40f60247041ade` through the immutable official NixOS 26.11 archive. Show its use for standalone build/evaluation and a persistent `nix.nixPath` in the private installed-host configuration, so privileged rebuilds resolve the same reviewed package collection. Keep hardware, boot, network identity, and authorized-key configuration private; retain existing host settings rather than copying the isolated evaluation fixture.
- [x] Explain package build and module evaluation separately from host activation. Cover `nixos-rebuild build`, optional `test`, and the distinct `boot`/`switch` choices before a controlled reboot; explain which steps affect running matches. Include verification instructions for permanent SSH, disk boot, enabled non-root service, current room readiness, active firewall policy, and automatic failure/empty-room restart after activation/reboot.
- [x] Document deliberate two- and four-client smoke checks against the newly installed authority, using unchanged baseline core scripts and the test driver. Preserve the existing Join/code flow, protocol limits, and distinction between smoke assertions and visual/full-rule validation. These are instructions for a future deployment, not tests executed by this documentation slice.
- [x] Provide reviewed-source update and NixOS-generation rollback procedures, with maintenance-window and known-good-generation guidance. Explain that restart/update/rollback loses an in-memory match and changes its room code; rollback is not saved-game recovery.
- [x] State the reproducibility boundary plainly: the same committed application, pinned package collection, engine, and reviewed configuration reproduce the build/service inputs. They do not reproduce a random card seed, guarantee external signaling/ICE reachability, or clone another host's hardware and access configuration.

Latest Lead steering is reflected verbatim in the provider-neutral bootstrap guidance: "Change the boot order in whichever way your provider lets you, so the installed disk boots before installation or rescue media." The guide does not prescribe a provider-specific control panel or disk layout.

Root and independent Validator review checked the links, source/configuration paths, revision references, privacy, and update/rollback instructions. The actual immutable archive's SHA-256, revision, and version were verified. A local Git-bundle clone plus update fetch and detached exact-commit checkout passed in temporary storage. All 18 shell blocks passed Bash syntax checks. The two/four-process launcher bookkeeping accepted all-zero mock exits and rejected a mock process that printed PASS before exiting `139`; this checked the collector, not game behavior.

Review corrected fail-closed checksum/activation sequences, the classic-configuration guard for `-I`, configured SSH ports, concurrent client exit/PASS collection, and restoring source/package inputs during updates and rollback. The `nix.nixPath` file-path option was checked against the pinned NixOS 26.11 module. No local Nix CLI was available, so this slice does not claim full Nix execution, a fresh VPS installation, or another live multiplayer test. Public privacy/current-manifest checks and `git diff --check` passed. The Validator records this scoped evidence in `walkthrough.md`; commit/handoff is limited to the six guide/documentation files, leaving the branch unmerged and unrelated workspace changes untouched.

---

## Follow-up slice: simple reproducible deployment

Baseline: `964582d`. The Lead requested university-project simplicity. This replaces the earlier transaction-manager proposal with two small scripts and ordinary NixOS tools.

- [x] `deploy/deploy.py`: Python 3 + Git + OpenSSH upload a minimal archive from the selected committed revision to the SSH target; dirty/untracked files are excluded. There are no custom status or rollback commands.
- [x] `deploy/setup.sh`: check root access, installed classic x86_64 NixOS 26.11, and the required import; resolve the fixed Nix pin, run the normal NixOS build/switch, and print readiness from the current service invocation.
- [x] `nix/deployment.nix`: enable the pinned application only. The operator adds one import to the existing private host configuration once; scripts do not wrap/edit that configuration, manage release history, or change SSH/host-wide policy.
- [x] Keep one verified Nixpkgs pin shared by `nix/default.nix`, `nix/check.nix`, and setup. Replace the manual playbook with a short one-time-import/one-command guide; use `systemctl`, `journalctl`, and normal NixOS-generation rollback directly.

- [x] Verify a real temporary Git archive selects committed sources and excludes dirty/untracked files; check target/argument safety and Python/Bash syntax.
- [x] Verify the fixed NAR hash and real pinned default/check evaluation in an isolated temporary stage, without production activation. Distinguish those checks from a fresh VPS or live game deployment.
- [x] Obtain focused Validator review and record the scoped results and remaining limits in `task.md`/`walkthrough.md`.

Persistent OS, hardware, provider boot controls, and authorized SSH remain operator prerequisites. Reproducibility fixes source/package/configuration inputs, not card randomness, reachability, or hardware. Do not partition, reboot automatically, change gameplay, enable QEMU, or run experimental game QA. Preserve unrelated texture/Jira files; commit only scoped changes with the requested attribution, without pushing or merging.

## Corrective slice: stable model texture imports

Baseline: merged `develop` at `c1d9b95`; branch `codex/fix-model-texture-imports`. The existing waiver covers this cleanup. Scope: two asset repairs and this plan; no gameplay, server, broad texture-policy, or report changes.

- [x] Change the chicken GLB image URI from missing `skin.bmp` to existing `chicken.bmp`, preserving all mesh data and BIN chunk bytes; retain the board's existing material behavior.
- [x] Stabilize `assets/models/animatii/take_3DModel.jpg.import` using Godot's VRAM-compressed metadata consistent with the sibling generated textures.
- [x] Verify a fresh Godot import and a repeated import report no missing chicken texture, preserve the GLB geometry/BIN content, and produce no additional tracked asset mutations after the scoped metadata is accepted.
