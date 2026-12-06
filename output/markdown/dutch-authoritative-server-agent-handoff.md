> Historical WebRTC deployment record. This document and its companion PDF describe the previous protocol. For the current secure WebSocket architecture and migration, read [nix/README.md](../../nix/README.md), [nix/DEPLOYMENT.md](../../nix/DEPLOYMENT.md) and [walkthrough.md](../../walkthrough.md). Earlier runtime evidence does not verify the new service.

---
document_type: agent_handoff
report_date: 2026-12-05
repository: DinVin24/dutch
baseline_commit: 890f83beb1b37104bcca4a2099dfe19b02177501
engine: 4.6.1
server_platform: x86_64-linux
nixos_release: 26.11.937.dd3cfcafd316
state_version: "26.11"
implementation_state: public_manifest_identity_independent_of_commit_status
permanent_install_verified: true
reboot_verified: true
service_restart_verified: true
post_reboot_clients_verified: true
verified_post_reboot_client_counts: [2, 4]
public_source_manifest: output/pdf/source-manifest.json
---

# Dutch authoritative server: agent handoff

This is the public technical companion to the maintainer PDF. It explains the
application and the checked behavior, without host addresses, accounts, keys,
installation history, disk identifiers or private operations records.

**Installed and verified:** permanent NixOS 26.11 installation, disk boot,
automatic service startup, controlled recovery and original-client play with two
and four clients passed. This document describes the finished service rather than
an installation history. The public source manifest identifies this implementation
independently of Git commit status. Baseline 890f83b is a compatibility reference,
not the identifier for these implementation changes.

`GAME_SERVER` means the operator's authorized target. `SIGNALING_ENDPOINT` means
the signaling service agreed by the clients and authority. They are placeholders,
not published connection details. Obtain current access information through the
operator's private records.

## 1. Project refresher

Dutch is a Godot card game with two to four people. The usual goal is the lowest
score. README is the rules authority: four face-down cards each, two initial
peeks, Ace=1 through King=13 and King of Diamonds=0. Queen peeks, Jack swaps
blindly, matching-rank Jump-In removes a card, and Dutch controls the final turns
and scoring. Beer, money and ability hammers are also part of the game.

The dedicated Godot process owns the real match state. It takes no playable
seat. People keep using Join and the current room code. The Node signaling
service introduces the peers; it does not run the game rules.

```text
clients + authority -> SIGNALING_ENDPOINT -> room + connection information
clients <---------- WebRTC / Godot RPCs ----------> authority (peer 1)
```

## 2. Breviary: the words used here

| Term | Plain meaning in this project |
| --- | --- |
| Authority | The process that decides whether an action is allowed and owns the real game state. |
| Client | A person's game process. It displays the table and asks the authority to perform actions. |
| Peer ID / seat | A transport identity / a playable position. Peer 1 is the authority; it is not a human seat. |
| Lobby | The waiting room before the cards are dealt. Registration is not the same as starting a match. |
| Invalid lobby request | A gameplay command sent before the match starts. Tests send these deliberately. Earlier notes called this a “lobby attack”; no compromise is implied. |
| WebSocket / WSS | A lasting connection to the signaling service / its encrypted form. |
| Signaling | Creating/joining rooms and passing connection information between peers. |
| WebRTC | The connection carrying game requests and updates. |
| RPC | Remote procedure call: asking another Godot process to run a named method. |
| Snapshot | A server-owned update of the current match state. |
| FSM | Finite state machine: named phases with allowed transitions. |
| SDP | A description of a proposed connection. |
| ICE | Trying available network paths until peers can connect. |
| STUN | A service that helps discover a peer's public network address. |
| TURN | A relay when a direct connection fails. No TURN fallback is configured here. |
| Nix package | The built application, engine, extension and imported resources. |
| NixOS module | A declaration of service settings, rather than a running program. |
| Evaluate | Calculate settings and check assertions. It does not activate a system. |
| Isolated module evaluation | Check service and host-policy modules with dummy host settings instead of the real machine's configuration. It does not install an OS, start the service or boot a machine. |
| Build | Create the package or system output. It does not start that output. |
| Activate / switch | Make a built NixOS system configuration live. Services and firewall rules may change. |
| Derivation | A recipe describing inputs and steps for a Nix build. |
| Nix store | Read-only built outputs. Change source and rebuild instead of editing them. |
| Garbage collection / GC | Removing unused Nix outputs. |
| GC root | A reference that protects an output from cleanup. This is unrelated to the administrator account named root. |
| systemd | The service manager that starts the process, records logs and handles restarts. |
| DynamicUser | A service identity managed by systemd, without administrator rights. |
| StateDirectory | A managed writable place for settings, logs and caches. It is not a saved match. |
| Generation / rollback | A recorded NixOS configuration / selecting an earlier one. A rollback can still end a live match. |
| `system.stateVersion` | Compatibility defaults for an installed system. It is not a package pin or the current OS version; do not raise it automatically during an upgrade. |

Nix shorthand: `cfg` is `config.services.dutch-server`; `pkgs` supplies packages;
`lib` supplies helpers and types. `imports` combines modules. `callPackage` supplies
named recipe dependencies. `mkIf cfg.enable` installs this service configuration
only when it is enabled. `lib.getExe cfg.package` selects the built launcher.

## 3. File map and compatibility contract

| Source | Responsibility |
| --- | --- |
| `game_manager.gd` | Match FSM, actions and authoritative state. Adds online/pre-match identity checks, argument and hammer-ownership validation, and monotonic dedicated snapshot numbers. |
| `network_manager.gd` | Transport, signaling, canonical registrations, dedicated-seat policy, rematch quorum and new-source results-flag reset. |
| `server/dedicated_server.gd`, `.tscn` | Room lifecycle, unattended startup, headless dealing, snapshots and exits. |
| `server/project.godot` | Minimal runtime with SettingsManager, GameManager and NetworkManager autoloads. |
| `server/tests/smoke_client.gd`, `.tscn` | Real-client driver for lobby probes, invalid opening requests, normal turns and 52-card conservation. |
| `nix/godot.nix` | Official hash-pinned Godot 4.6.1 Linux binary and Nix runtime patching. |
| `nix/package.nix` | Minimal source selection, extension patching, fontconfig, checked imports and launcher. |
| `nix/module.nix`, `nix/example-vps.nix` | Service options and a small application-only enabled example. |
| `nix/host-policy.nix` | Public access, logging, memory, build and cleanup limits for the dedicated VM. Hardware, disk and key details remain private. |
| `nix/default.nix`, `nix/check.nix`, `nix/stage-source.py` | Pinned build defaults, isolated configuration checking and client/server test staging. |
| `nix/nixpkgs.nix`, `nix/deployment.nix` | Shared source pin and ready-to-import pinned game service. |
| `deploy/deploy.py`, `deploy/setup.sh`, `deploy/test_deploy.py` | Small source uploader, ordinary NixOS setup and focused upload checks. |

Preserve `/root/GameManager`, `/root/NetworkManager`, the nine baseline RPC
annotations/signatures and the version-1 snapshot shape unless shipping a
coordinated client/protocol update. The baseline was `890f83b`. Old exports keep
their current Render signaling endpoint; a server-only endpoint change cannot
redirect them.

The normal board/lobby UI and card/deck/ability-effect code were reused. Shared
networking changes also affect newly rebuilt player-hosted games, so that path
still needs a release regression check.

## 4. Decisions, settings and effects

### Keep the current transport and exact engine

- `signalingUrl` defaults to the existing Render service and becomes
  `DUTCH_SIGNALING_URL`. NetworkManager reads that override. This configures this
  process, not old exported clients.
- `nix/godot.nix` sets `version = "4.6.1"` and fetches the official archive with
  a verified SHA-512 hash. `autoPatchelfHook` and `stdenv.cc.cc.lib` adapt the
  binary for NixOS.
- `package.nix` uses `dutchGodot ? callPackage ./godot.nix { }`. Keep that distinct
  argument name: a generic `godot` argument can be auto-filled by the host's
  default engine before its function default is used.
- Dedicated snapshot numbers stay increasing across rounds. Old clients retain
  their previous number and would discard lower-numbered rematch updates.

### Build a small ready-to-run project

`lib.fileset.toSource` includes the shared rules, required audio preloads, the
server scene, native WebRTC extension and licenses. Client art/UI, repository
history and private files are not package inputs.

The package moves `server/project.godot` to the runtime project root, patches
the native extension before importing, supplies fontconfig and runs Godot's
editor import twice. The final pass rejects `SCRIPT ERROR:` and `ERROR:`. Both
passes matter because the first scan discovers the required audio imports.

`ExecStart = lib.getExe cfg.package` runs the pinned engine with `--headless
--audio-driver Dummy` and the dedicated scene. Imported resources and the class
cache are already in the read-only output. Rebuild to change the application;
do not make the Nix store writable.

### Start without an interactive host

```nix
services.dutch-server = {
  enable = true;
  minPlayers = 2;
  startDelay = 5;
  openFirewall = true;
};
```

| Actual option | Effect |
| --- | --- |
| `enable` | `mkIf` creates the service; `wantedBy = [ "multi-user.target" ]` makes it part of normal boot. |
| `package` | The output selected by ExecStart. Defaults to `package.nix`. |
| `minPlayers = 2` | Range 2..4; maps to `DUTCH_MIN_PLAYERS`. Counts registered humans and sets the rematch minimum. |
| `startDelay = 5` | Range 0..300 seconds; maps to `DUTCH_START_DELAY`. Allows more people to join the countdown. |
| `signalingUrl` | Maps to `DUTCH_SIGNALING_URL`; defaults to the endpoint needed by old exports. |
| `openFirewall = true` | Adds this module's compatible UDP rule. It is not an environment variable. |

The room lifecycle is `CONNECTING -> WAITING -> COUNTDOWN -> MATCH -> STOPPING`.
The match FSM remains separate. Four cards are dealt face down without loading
the 3D board; real humans then acknowledge their initial peeks. A rematch
reinitializes the game. A room stops when everyone leaves or when a completed
match has too few people for a rematch.

The bootstrap supports `DUTCH_MAX_PLAYERS` with a default of four, but the module
has no `maxPlayers` option. There is no bot-fill option. Defaults are three beers,
ordinary visibility and enabled abilities. No human-turn or initial-peek
inactivity deadline was added.

### Let systemd manage an unprivileged process

| Actual setting | Reason and effect |
| --- | --- |
| `DynamicUser = true; User = "dutch-server"` | Manages a service identity without administrator rights. |
| `StateDirectory = "dutch-server"` | Provides managed writable files; WorkingDirectory uses that location. |
| `HOME` and `XDG_*` in the state directory | Put Godot data outside the read-only package. |
| `ProtectSystem = "strict"; ProtectHome = true` | Read-only system view and hidden ordinary homes; managed state remains writable. |
| `PrivateTmp = true; UMask = "0077"` | Private temporary area and restricted new files. |
| `NoNewPrivileges = true; CapabilityBoundingSet = ""` | No added privileges or Linux capabilities. |
| `ProtectKernelTunables`, `ProtectKernelModules`, `ProtectControlGroups` | Prevent changes to these host controls. |
| `RestrictNamespaces`, `LockPersonality` | Restrict process features the game does not need. |
| Address families include `AF_INET`, `AF_INET6`, `AF_UNIX`, `AF_NETLINK` | Network/local sockets and ICE interface discovery. AF_NETLINK is intentional. |

The stable logical state path is `/var/lib/dutch-server`. systemd may manage
backing storage internally. Never copy a transient numeric UID into a host
configuration. State files can persist while the match remains in memory:
restart, stop and rollback all end the current round.

### Apply the public host policy without publishing private access details

`nix/host-policy.nix` imports the application module. It is separate from the
private host hardware, boot, disk, host-identity and authorized-key configuration.
The installed system uses the official NixOS 26.11 channel. Its verified release
is recorded in the front matter; Godot remains pinned separately to 4.6.1.

| Actual public setting | Reason and effect |
| --- | --- |
| `services.openssh.enable = true; openFirewall = true` | Provides SSH and its host firewall allowance. |
| `PermitRootLogin = "no"` | Disables direct root login; administration uses an authorized account and privilege elevation. |
| `PasswordAuthentication = false; KbdInteractiveAuthentication = false` | Uses authorized keys instead of password or interactive login. |
| `MaxAuthTries = 3; LoginGraceTime = 30` | Bounds authentication attempts per connection and the time allowed to authenticate. |
| `networking.firewall.enable = true` | Enables the host firewall; the game UDP allowance and provider firewall are separate controls. |
| `nix.settings.allowed-users = [ "root" "@wheel" ]` | Restricts the Nix daemon to administrator roles. No private login name is needed in this public policy. |
| `nix.settings.max-jobs = 1; cores = 1` | Runs one local build at a time and requests one core per build, reducing build-time memory/CPU pressure. |
| `MemoryHigh = "256M"` | Begins service memory-pressure/reclaim behavior above a soft level. This is not a hard kill threshold. |
| `MemoryMax = "768M"` | Sets the service's hard memory ceiling. Hitting it can kill the game; restart recovery can then create a fresh room. |
| `TasksMax = 256` | Bounds the service's processes and threads. |
| `zramSwap.enable = true; memoryPercent = 50; algorithm = "zstd"` | Adds compressed RAM swap sized to half of physical RAM. It is not extra physical memory or persistent saved state. |
| `services.fstrim.enable = true` | Enables periodic unused-block reclamation for supported storage. |
| `time.timeZone = "UTC"` | Gives host logs a consistent time zone. |
| `environment.systemPackages` includes `gitMinimal`, `curl`, `ripgrep`, `htop` | Supplies small operational tools. It does not turn a source copy into a full Git checkout. |

The QEMU guest-agent enablement was removed: no Dutch feature required it and
no provider workflow using it had been verified. This follow-up changes the
repository configuration only; it was not deployed from this side conversation.
The recorded installed-system checks predate this policy-only correction.

Memory/task caps are under
`systemd.services.dutch-server.serviceConfig` and apply to the game. Nix build
limits apply to builds. Zram supports the host. They serve different purposes.
Brief two- and four-client runs peaked at about 47.2 and 47.5 MiB for the
service; initial cold startup was recorded by systemd as 172.4M, below the
256M soft level. These are smoke-test observations, not a load test or a
capacity guarantee.

### Bound logs and routine cleanup

Dedicated `GameManager.debug_log` messages go to standard output and therefore
the system journal. `server/project.godot` sets
`run/flush_stdout_on_print=true` and disables both
`file_logging/enable_file_logging` and `file_logging/enable_file_logging.pc`.
The separate one-line match header still uses WRITE during initialization; it is
replaced on each match rather than appended without a bound.

The NixOS 26.11 journal syntax is
`services.journald.settings.Journal`, with these settings:

| Actual setting | Effect |
| --- | --- |
| `Storage = "persistent"` | Keeps journal files across boots. |
| `SystemMaxUse = "200M"` | Sets the on-disk journal retention budget. |
| `RuntimeMaxUse = "50M"` | Sets the volatile journal retention budget. |
| `SystemKeepFree = "1G"` | Asks journald to leave disk space free; other files can still use the disk. |
| `MaxRetentionSec = "14d"` | Expires old journal entries. Size pressure may remove them sooner, so this is not a guaranteed minimum history. |

Journald applies these budgets as files rotate; they are not exact filesystem
quotas.

`nix.gc.automatic=true`, `dates="weekly"` and
`options="--delete-older-than 14d"` schedule cleanup. Eligible old generations
can be removed before unreferenced store outputs are collected. The running
generation is protected. Review which older generations need to remain available
before cleanup; the fourteen-day setting does not guarantee a rollback window. `nix.settings.auto-optimise-store=true` shares
identical store files to reduce disk use. It is a different mechanism from GC.
`boot.tmp.cleanOnBoot=true` clears temporary files at boot; the managed state
directory is separate.

The newly installed host has `system.stateVersion="26.11"`. This selects
compatibility defaults, not a package revision. Do not bump it automatically
when upgrading NixOS. No automatic OS switch is scheduled: review changes, build
and activate in a maintenance window, since switching can interrupt matches.

### Declare compatible networking and recovery

```nix
networking.firewall.allowedUDPPortRanges =
  lib.mkIf cfg.openFirewall [ { from = 1024; to = 65535; } ];
```

The bundled native extension uses dynamic UDP sockets and lacks the newer
bounded-port options. The full unprivileged range is the declared compatibility
policy, not a proven minimum for every network. `openFirewall=false` suppresses
this module's rule; it does not change binding behavior or remove other rules.
Provider firewall/NAT is a separate layer. Outbound DNS, WSS and STUN are needed.
No inbound TCP game listener or TURN relay was added.

| Setting / timer | Effect |
| --- | --- |
| `wants` and `after` use `network-online.target` | Startup order, not proof of signaling health. |
| `Restart = "always"; RestartSec = 15` | Wait fifteen seconds after any exit, including a clean all-players-left exit. Each fresh process hosts a new room. |
| `startLimitIntervalSec = 0` | Keeps retrying; operators should inspect repeated failures. |
| `TimeoutStopSec = 15` | Bounds systemd's wait for shutdown. |
| Application WebSocket heartbeat: 15 seconds | Keeps the signaling connection active. |
| Room-creation deadline: 120 seconds | Ends an unsuccessful startup so it can be retried. |
| Match snapshots: 500 ms | Update clients even without a phase change. |
| Existing disconnect grace: 15 seconds | Holds a disconnected seat before resolving the absence. |

A manual `systemctl stop` stays stopped until a subsequent start, boot or
activation. The restart policy does not undo that operator action.

### Keep application validation in the application

Registrations derive identity from the sending transport. They cannot claim
peer 1, rewrite active names or enter an unavailable seat. Game requests require
an initialized mapped match; malformed arguments, unknown actors and unowned
hammers are rejected. Rematch votes are limited to connected mapped humans and
recomputed when a voter leaves.

These checks are part of the packaged scripts. Firewall and systemd settings
cannot replace them or make an over-sharing snapshot private.

## 5. Verified behavior and remaining checks

The post-boot compatibility checks used two and four real Godot 4.6.1 clients.
Six core files were compared byte-for-byte with the baseline: `game_manager.gd`,
`network_manager.gd`, `settings_manager.gd`, `card_data.gd`, `deck_manager.gd` and
`ability_manager.gd`. A separate new scene drove actions; it did not replace
those core implementations.

All clients used the unchanged signaling endpoint, actual WebRTC and Godot
RPCs against the installed Linux authority. The package built, its checked import passed,
and the isolated module check returned no failed assertions.

Observed checks:

- Exactly two or four human seats, no authority seat, four face-down cards each
  and 44 or 36 undealt cards.
- Initial-peek acknowledgments advanced the match.
- Before-match draw, buy, Jump-In and unowned-refuel requests were rejected
  without preventing startup.
- Forged registrations could not create peer 1 as a seat or replace the real
  people.
- After invalid opening requests, a newer snapshot retained the same actor,
  draw phase, the expected deck count, no pending card, three beers, zero money
  and empty cabinets before normal play continued.
- Every client completed a normal turn and exited successfully. Each run
  covered a full turn cycle and the next start: three starts for two clients,
  five for four. Hands, deck, discard and pending card still totaled 52.
- A prior run also reached Jack's swap-completion path. This was logic/protocol
  evidence, not visual UI verification.

Permanent installation, disk boot, SSH continuity and automatic game-service
startup are verified. The game runs under a non-root dynamic service identity.
The host firewall is active, scheduled cleanup/trim timers are present and
compressed swap is active. A controlled process-kill test confirmed automatic
restart after the configured fifteen-second delay and a fresh room. Post-boot
two- and four-client runs both passed. The service also exited normally after
everyone left and restarted with a fresh room. Private installation evidence
and connection details do not belong in this public document.

Known QA limit: one Mac test client exited 139 while quitting after its final
gameplay PASS. The cause was not established from stack evidence. The driver now defers connection closure outside
the snapshot/RPC callback and waits one second before quitting. The repeat
post-boot two- and four-client runs passed all assertions and every client exited
zero.
The six baseline core files remained byte-for-byte unchanged. This test-driver
correction does not prove that shutdown in the published client was repaired.
Native WebRTC and ObjectDB/resource cleanup messages were also observed at
shutdown; a passing action test is not a claim that runtime logs contain no
warnings.

Unexecuted release checks remain: the board UI and published binaries,
a three-human protocol run, exactly two visual peeks, full Queen/Jump-In/Dutch scenarios,
15-second grace boundaries, rematch quorum changes/consecutive results and
rebuilt player-hosted games. The separate opt-in Linux QA script was not run.

### Reproduce a compatibility check when a new change requires it

From a complete developer checkout, stage an empty test project and import it
twice. `COMPAT_PROJECT` means a new empty local test directory, not the deployed
minimal source copy. Use the same Godot 4.6.1 engine as the baseline.

```sh
python3 nix/stage-source.py --output COMPAT_PROJECT --revision 890f83b
godot --headless --path COMPAT_PROJECT --editor --import
godot --headless --path COMPAT_PROJECT --editor --import
godot --headless --path COMPAT_PROJECT \
  res://server/tests/smoke_client.tscn -- \
  --room=ROOM_CODE --name=Alice --players=2
```

Run a second process with a different name in the same fresh room. For a
four-client check, use `--players=4` in all four processes and unique names.
All requested people must register before the authority's countdown ends.
The flag tells the test driver what to expect; it does not change the service's
minimum-player setting. Do not repeat passing tests just to recreate history.

## 6. Small deployment helpers

Use an installed x86_64 NixOS 26.11 VPS with working SSH/sudo access. Add
`/srv/dutch/nix/deployment.nix` to the existing host imports once. Keep its actual
hardware, boot, network and administrator configuration. From a committed local
checkout, use the Python 3 executable appropriate to your workstation:

```text
python3 deploy/deploy.py SSH_TARGET
python3 deploy/deploy.py SSH_TARGET --revision COMMIT
```

The first command deploys HEAD; the second selects another committed revision.
The Python helper uses Git archive to transfer only required committed source,
then calls the small VPS `setup.sh`. Nix resolves the shared pin, builds before
switching, starts the service and the helper prints its current room code.
Uploaded directory trees under `/srv/dutch` are replaced so deleted source files
cannot linger. Keep private files elsewhere.
Use the same command for updates. No private configuration rewriting or custom
release/rollback manager is used. The short setup guide is `nix/DEPLOYMENT.md` in
the repository.

`nix/nixpkgs.nix` fixes Nixpkgs with a verified unpacked-tree hash. Standalone
`default.nix` and `check.nix` use it by default. `nix/deployment.nix` enables the
pinned game package; setup passes the pin to the full NixOS rebuild too.
`godot.nix` independently fixes the official engine archive. SSH policy stays
under the existing host configuration.

On the VPS use normal tools:

```sh
systemctl status dutch-server
sudo journalctl -u dutch-server -f
sudo nixos-rebuild switch --rollback
```

Every restart/rollback ends the in-memory match and changes its room. Rollback
selects a retained system generation, not old source files. Redeploy the prior
commit before a later rebuild if that is the version you want to retain.
A failed build leaves the running store-based application unchanged, although
the uploaded sources have already changed. Deleted generations cannot be used
for rollback.

Upload tests cover real committed-source selection, dirty/untracked exclusion
and SSH target validation. Pinned Nix evaluation was checked independently.
The new scripts have not been activated on the existing VPS or run through a
fresh-VPS installation; earlier runtime checks remain the game-hosting evidence.
The helpers leave OS installation, provider controls and full gameplay QA outside
this small deployment task. Actual access details stay in private records.

## 7. Limits that need a coordinated client update

1. **Card secrecy:** snapshots send all hand identities, the pending card and
   deck order. The authority controls decisions; modified clients can still
   inspect information hidden by the UI. Recipient-specific snapshots and
   authorized peek messages need coordinated client changes and tests.
2. **Reconnect ownership:** display names are not secret credentials. Stronger
   ownership needs reconnect tokens and matching client logic.
3. **Old results UI:** new source resets the results-applied flag. Old exports
   need rebuilding for their second-round results overlay. Continuing snapshot
   numbers cannot repair that old UI code.
4. **Hosting scope:** one room per process; no saved-match database, stable-room
   registry or multi-room scheduler. Render and public STUN remain dependencies;
   no TURN fallback is configured.

## 8. Returning-agent checklist

Read `AGENTS.md`, `README.md`, the active `implementation_plan.md`, `task.md`,
`walkthrough.md` and `nix/README.md`. The retained historical ENet proposal is
superseded by the real WebRTC implementation. Verify current source and service
state when a new task needs it; do not replay passing tests merely to recreate
history.

The Lead waived Jira synchronization for this slice. Do not generalize that to
unrelated work. `run_experimental_qa.sh` still requires its separate explicit
opt-in. Preserve Git identity and the normal commit/PR/squash workflow. Do not
close issues or infer permission for unrelated host work from this handoff.

The PDF and companion `source-manifest.json` identify only the explicit public
implementation files and `nix/host-policy.nix`. Baseline 890f83b is a compatibility
reference. The manifest identifies the implementation used by this report
independently of Git commit status. No private host configuration, access record,
installation cache, private attachment or credential is embedded. The sorted
path/hash identity distinguishes these source contents from later changes.
