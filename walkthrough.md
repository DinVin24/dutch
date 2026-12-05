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
