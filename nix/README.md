# Authoritative Dutch server on NixOS

This module runs the current game's rules engine in a headless Godot **4.6.1**
process. It uses the repository's existing Linux WebRTC GDExtension and the same
RPC paths, signatures and snapshot format as client revision `890f83b`.

For a new VPS, start with the [complete deployment guide](DEPLOYMENT.md). It
transfers an exact local committed revision without requiring a published branch,
verifies an immutable NixOS 26.11 source archive, and uses the same explicit
Nixpkgs pin for package checks and host rebuilds. It also covers private host
configuration, first disk boot, client checks, updates and rollback.

The short build examples below describe the module. Unqualified commands use
the invoking environment's Nixpkgs; use the explicit pinned commands in the
deployment guide when reproducing a deployment.

## Protocol and client connection

The Node service in `signaling_server/` only relays SDP and ICE candidates.
It does not execute game rules. Godot peer **1** is the authority: clients send
`GameManager.request_action` to it and receive `sync_match_state` snapshots.

Existing Windows, Web and Android exports hardcode
`wss://dutch-signaling.onrender.com`. The dedicated process registers a room on
that endpoint too. Players choose **Join**, then enter the room code printed as
`DUTCH_ROOM_CODE=ABCD` in the server journal. Players do not enter the VPS IP and
do not press Host. Installing a different signaling server cannot redirect
already-exported clients.

The authority has no playable seat. By default, two registered humans start a
five-second countdown; up to four can join before it expires. The service deals
four face-down cards per human and waits for each client's initial-peek
completion. All seats are human; this deployment does not add bot seats.
Match options use the current defaults: three beers, normal card visibility,
and abilities enabled. No changes were made to card scoring or the match FSM.

## Build and inspect before activation

From a checkout containing these changes on an **x86_64 NixOS** host:

```bash
nix-build ./nix -A server
nix-instantiate --eval --strict --json --expr 'import ./nix/check.nix {}'
```

The second command evaluates an isolated example configuration, including its
assertions and generated systemd unit. It does not activate or install a system.
The package downloads the official 4.6.1 engine with a pinned SHA-512 hash,
patches the engine and WebRTC library for NixOS, and imports the minimal project
during the build. The immutable package contains rules scripts and their audio
preloads, without the 3D assets, client UI, node_modules or Git history.

## Installed host configuration

Keep the checkout at a persistent location, such as `/srv/dutch`. Import the
reviewed host policy from the host's existing `/etc/nixos/configuration.nix`
(NixOS 26.11):

```nix
{
  imports = [
    ./hardware-configuration.nix
    /srv/dutch/nix/host-policy.nix
  ];

  services.dutch-server.enable = true;
  # Retain this host's existing boot, storage, network, SSH and stateVersion settings.
}
```

`host-policy.nix` imports `module.nix` and adds the dedicated VM policy below.
It does not contain a bootloader, disk layout, administrator account or public
key. Those belong in the private host configuration. To use only the application
module on an existing differently managed host, import `module.nix` or
`example-vps.nix` instead. Configure the service with:

```nix
services.dutch-server = {
  enable = true;
  minPlayers = 2;  # 2..4
  startDelay = 5;  # seconds, 0..300
  openFirewall = true;
  signalingUrl = "wss://dutch-signaling.onrender.com";
};
```

The verified deployment currently has a minimal persistent source copy, not a
complete Git checkout. It contains the package inputs and Nix files. To update
it, supply reviewed source there or replace it with a complete reviewed checkout;
do not assume `git pull` works in the existing minimal copy. Keep the private
host configuration separate. Baseline staging with `--revision` needs a complete
developer checkout with Git history.

Build the host configuration before activating it:

```bash
sudo nixos-rebuild build
sudo nixos-rebuild switch
systemctl status dutch-server
journalctl -u dutch-server -f
```

The service uses a dynamic unprivileged user, writable state under
`/var/lib/dutch-server`, a read-only system view, no capabilities, and journald.
It waits 15 seconds before restarting after signaling loss, startup failure, or the last player's
departure. Each restart creates a **new room code**. One process owns one room;
this module is not a multi-room matchmaking service. Restarting loses the active
match; matches are not persisted.

## Network requirements

The service needs outbound DNS, HTTPS/WSS to Render, and STUN/UDP (the existing
client configuration uses `stun:stun.l.google.com:19302`). A public IP directly
on the server's interface is suitable. A host behind NAT also needs working ICE
reachability; the existing build has no configured TURN relay.

`openFirewall = true` opens inbound **UDP 1024–65535**. The bundled extension
allocates dynamic ports and does not implement the newer extension's port-range
settings. Opening only a conventional Godot/ENet port, or inventing a fixed
WebRTC port setting, will not support this build. Apply the same range in any
provider firewall. There is no inbound TCP game listener and this configuration
does not expose a signaling TCP port. With `openFirewall = false`, provision
equivalent UDP access yourself.

## Current-build limits

The server validates transport identity, turn ownership and gameplay actions.
The unchanged snapshot protocol still sends clients every hand's rank/suit,
the pending draw, and the complete deck. Face-down rendering is not network
secrecy, and initial peeks occur locally. Protecting unknown card identities and
enforcing which cards a client can inspect require a coordinated client update.

Reconnect uses a display name during the existing 15-second grace period, with
no secret reconnect token. Use this compatibility server for trusted players.
Old exports also retain their "scores applied" flag across Play Again: the
server keeps snapshot sequences monotonic so a rematch can run, but displaying
the second round's results requires rebuilding clients with the included
`start_match` reset. The first round's results use the existing behavior.

## Dedicated VM policy

`host-policy.nix` declares these settings separately from the reusable game
module so importing the game into another NixOS machine does not silently
change that machine's SSH or maintenance policy:

| Setting | Effect |
| --- | --- |
| OpenSSH: no root login, no password or keyboard-interactive authentication | Administrators use the public keys declared in their private host configuration. |
| Firewall enabled; OpenSSH firewall allowance | Preserve key-based administrative access alongside the game's UDP rule. |
| `MemoryHigh = "256M"`, `MemoryMax = "768M"`, `TasksMax = 256` | Reclaim game memory above the soft threshold; impose a hard memory and task limit. A killed process is restarted by the service policy. |
| Persistent journal: 200M disk, 50M runtime, 1G free target, 14 days | Bound normal log retention. Existing files are rotated according to journald's rules; these are not an exact filesystem quota. |
| Dedicated debug messages on stdout; Godot file logging disabled, including `.pc`; stdout flushed | Keep service messages in the journal instead of a separate growing debug file. |
| One Nix build job and one core | Limit competing build work on the small VM. |
| Weekly Nix GC, `--delete-older-than 14d` | Remove eligible old generations and unreferenced outputs. The current system remains rooted; preserve rollback generations needed for longer. |
| zram, zstd, 50% of RAM | Provide compressed swap capacity up to half RAM; this does not add physical memory. |
| Periodic trim | Discard unused disk blocks where supported. |
| UTC; clean `/tmp` at boot | Give logs one time basis and remove stale temporary files on reboot. |

The QEMU guest-agent setting was removed because it had no demonstrated need
for Dutch or a verified provider workflow. This repository correction was not
deployed to the VPS from this side conversation; earlier runtime checks predate it.

Do not import `nix/check.nix` into the host. Its fake container/root settings
exist only to evaluate the modules without a particular machine. Evaluation
is a configuration check, not an installation or a boot test.

The [new-VPS procedure](DEPLOYMENT.md#3-pin-nixpkgs-independently-of-channels)
persists a versioned Nixpkgs source path instead of following a mutable channel.
For that procedure, `nix-channel --update` does not advance the pin; review and
change the archive/source pin deliberately. Existing channel-managed hosts
still need their own reviewed update policy. The engine archive remains
independently pinned to 4.6.1. `sudo nixos-rebuild switch --rollback` activates the previous retained
generation and can interrupt a running match. A deleted generation is no longer
a rollback option. Use the [pinned update and rollback commands](DEPLOYMENT.md#10-update-or-roll-back-with-the-recorded-inputs)
for the new deployment path.

## Focused verification

`nix/stage-source.py` stages a small project for headless tests. `--revision
890f83b` copies the original RPC/gameplay scripts for compatibility clients.
Import a fresh stage twice with `godot --headless --editor --import`: Godot's
first scan can report audio-preload errors before importing those resources;
the second pass must be clean. The test scene is
`res://server/tests/smoke_client.tscn` and takes `DUTCH_TEST_ROOM` and
`DUTCH_TEST_NAME` environment variables, or command-line arguments:

```bash
godot --headless --path /tmp/dutch-compat-client \
  res://server/tests/smoke_client.tscn -- --room=ABCD --name=Alice --players=2
```

Run the matching number of clients with different names; `--players` supports
2, 3 or 4 and defaults to 2. Start them together before the lobby countdown
ends. The driver sends invalid lobby and
opening-turn requests before completing normal turns. See `walkthrough.md` for
actual results and manual gameplay checks.

The separately gated `run_experimental_qa.sh` pipeline was not run.

The installed system, real disk boot, active firewall, controlled process
recovery and empty-room recovery were verified. Two and four original-core
clients passed their full-cycle checks after boot and exited cleanly. See
`walkthrough.md` for observations, the test-driver cleanup repair and remaining
release checks. Human and agent handoffs are in `output/pdf/` and
`output/markdown/` respectively.

References: [Godot dedicated servers](https://docs.godotengine.org/en/4.6/tutorials/export/exporting_for_dedicated_servers.html)
and [WebRTC](https://docs.godotengine.org/en/4.6/tutorials/networking/webrtc.html).
