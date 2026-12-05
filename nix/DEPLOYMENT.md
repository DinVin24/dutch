# Deploy Dutch to a new NixOS VPS

This guide starts with a **persistently installed x86_64 NixOS 26.11 host using
classic, non-flake configuration** and ends with the dedicated game starting
after reboot. It transfers a reviewed local
Git commit, so the feature branch does not have to be published or merged first.
It does not install an operating system by copying an application module.

The reproducible inputs are the selected application commit, the Nixpkgs archive
below, the hash-pinned Godot 4.6.1 binary and your reviewed host configuration.
They do not promise byte-identical Godot import outputs, identical random deals,
third-party signaling availability or another machine's hardware configuration.

## 1. Prepare the host, access and network

Use these labels throughout the guide:

| Label | Where commands run |
| --- | --- |
| Maintainer workstation | Your own device, with a full reviewed checkout and Git history. Arrange the local tools needed for source transfer and, optionally, client tests. |
| New VPS | The installed NixOS host, logged in as a normal administrative user with working `sudo`. |
| Provider console | Your private recovery and boot controls; not a shell command in this guide. |

Before proceeding:

- Install NixOS 26.11 on persistent disk using the provider's supported process
  or the [official manual installation guide](https://nixos.org/manual/nixos/stable/#sec-installation-manual).
  Review storage, backups, firmware and bootloader settings for that machine.
  This guide supplies no generic partitioning or formatting commands.
- Confirm recovery-console access and a way to select the installed disk if
  boot or SSH fails. Verify this is a real disk boot, not a RAM-backed installer.
  Change the boot order in whichever way your provider lets you, so the installed disk boots before installation or rescue media.
- If `/etc/nixos/flake.nix` exists, stop and adapt the deployment to that host's
  flake workflow separately. Do not delete it. The `-I`/`nix.nixPath` pin in this
  guide is for classic configuration, not an automatic pin for flake inputs.
- Create the intended normal administrative user, its `wheel` membership and
  your own authorized public key in the private host configuration. Test login
  and `sudo` before applying a policy that disables passwords and root SSH.
- Keep the private key in a durable private location outside temporary
  directories, the repository and Nix store. Do not copy it to the VPS or into a
  Nix expression.
- Arrange authenticated SSH access with your preferred client and key management.
  Verify the host identity through a trusted channel. Keep the actual address,
  account, key location and any nondefault SSH port in your private records.

**Maintainer workstation:** open an SSH session to the new VPS using the tools
and connection settings appropriate to your device. Installing tools, locating
executables, managing keys, choosing local paths and adapting commands to your
shell are the maintainer's responsibility. This guide specifies the required
actions and resulting files rather than a workstation-specific setup recipe.

**New VPS, in that login:**

```sh
id -un
sudo -v
uname -m
nixos-version
findmnt /
findmnt /boot
findmnt -T /nix/store
```

Expect `x86_64`, NixOS 26.11 and persistent disk-backed storage. The Nix store
can have a read-only mount view; that alone does not mean it is an installer.
Keep the existing hardware, boot, network and access configuration private.

Allow these flows in the provider firewall and the host policy:

| Direction | Required flow |
| --- | --- |
| Inbound | Your configured administrative SSH TCP port(s), default 22, restricted according to your access policy. |
| Inbound | UDP 1024-65535 for the bundled WebRTC extension's dynamic ICE sockets. |
| Outbound | DNS and HTTPS/WSS, including Nix releases/cache, GitHub engine downloads and the existing Render signaling service. |
| Outbound | STUN UDP 19302 and direct ICE/UDP traffic to peers. |

The game needs no fixed ENet port, inbound TCP 8915, local signaling listener or
TURN listener. Existing exports still need the Render broker; this VPS runs the
Godot authority, not a replacement broker. A NAT or restrictive client network
can still prevent ICE because the current build has no TURN fallback. Read the
[protocol and network limits](README.md#network-requirements).

Run the following sections in order and stop if a verification command fails.
A build or evaluation is different from activating or booting the host.
The executable shell blocks below are for Bash on the **New VPS**. Workstation
actions and command templates are platform-neutral; adapt their execution to
your environment. VPS setup/activation blocks use a subshell with `set -eu`:
failure stops that block without changing your login shell's settings.

## 2. Capture and transfer the committed application

**Maintainer workstation:** select the reviewed commit and inspect its contents.
It must contain `nix/module.nix`; baseline `890f83b` is only a client-compatibility
reference and has no dedicated server module. These Git operations are the same
regardless of your workstation, although executable names, paths and quoting may
differ:

```text
git status --short
git log -1 --oneline
git cat-file -e HEAD:nix/module.nix
git rev-parse HEAD
git bundle create LOCAL_BUNDLE_PATH HEAD
git bundle verify LOCAL_BUNDLE_PATH
```

Replace `LOCAL_BUNDLE_PATH` with your chosen path for `dutch-release.bundle`,
preferably outside the checkout. Use the path syntax and quoting required by
your environment. Stop on any failed operation.

Prepare these three files using your own tools:

| File | Required contents |
| --- | --- |
| `dutch-release.bundle` | A verified Git bundle of the selected `HEAD` and its reachable committed history. |
| `dutch-release.commit` | The full commit ID printed by `git rev-parse HEAD`, on one line. |
| `dutch-release.bundle.sha256` | The bundle's SHA-256 digest in the format shown below. |

Save the two text files as plain UTF-8 without a byte-order mark, using LF line
endings. Compute the checksum with a suitable local tool; replace the digest
placeholder with the actual 64 hexadecimal characters. Use this exact destination
filename in the checksum record:

```text
BUNDLE_SHA256_DIGEST  /tmp/dutch-release.bundle
```

There are two spaces between the digest and filename. `/tmp/dutch-release.bundle`
is the **VPS destination**, not a required workstation path.

Transfer all three files securely to `/tmp/` on the new VPS using the transfer
method appropriate to your environment. Keep the filenames above. Confirm the
transfer completed before continuing. Tool installation, checksum generation,
text-file creation and transfer-client setup are local maintainer responsibilities.

A bundle contains committed history, not staged, unstaged or untracked changes.
Do not silently include unrelated work. A branch name is not a substitute for
recording the commit. The resulting checkout can be detached; that is normal.
This full-history asset repository produced a bundle of about 310 MB during
validation. Allow space for it and subsequent Nix outputs. No Node installation,
Android tools or full client/UI export is required on the VPS.

**New VPS:**

```sh
(
  set -eu
  sha256sum --check /tmp/dutch-release.bundle.sha256
  cat /tmp/dutch-release.commit
)
```

Compare the displayed commit with the one recorded on your workstation. The
checksum verifies transfer integrity; host verification and your reviewed source
establish where the transfer came from. A normal clone of a published exact
revision is also possible, but this path does not assume the unmerged branch is
available on a remote server.

## 3. Pin Nixpkgs independently of channels

Use this exact official source collection for the package, isolated module check
and full system rebuild:

| Input | Exact value |
| --- | --- |
| Archive | `https://releases.nixos.org/nixos/26.11/nixos-26.11.937.dd3cfcafd316/nixexprs.tar.xz` |
| Raw archive SHA-256 | `35f7cd163f9f04655291e19ac9c4277a5143d0f4c7de387a890033fe9de3aacf` |
| Nixpkgs revision | `dd3cfcafd3168dacca0c76edcb40f60247041ade` |
| Persistent source directory | `/etc/nixos/nixpkgs-26.11.937` |

**New VPS:** `nix-prefetch-url` comes with Nix and avoids assuming curl or Git is
already installed. Do not add `--unpack`: the checksum below is for the raw
archive, not Nix's unpacked-tree hash.

```sh
(
  set -eu
  sudo nix-prefetch-url --type sha256 --print-path \
    https://releases.nixos.org/nixos/26.11/nixos-26.11.937.dd3cfcafd316/nixexprs.tar.xz \
    > /tmp/dutch-nixpkgs-fetch.txt
  DUTCH_NIXPKGS_ARCHIVE=$(tail -n 1 /tmp/dutch-nixpkgs-fetch.txt)
  printf '%s  %s\n' \
    35f7cd163f9f04655291e19ac9c4277a5143d0f4c7de387a890033fe9de3aacf \
    "$DUTCH_NIXPKGS_ARCHIVE" | sha256sum --check -
  sudo test ! -e /etc/nixos/nixpkgs-26.11.937
  sudo install -d -m 0755 /etc/nixos/nixpkgs-26.11.937
  sudo tar -xJf "$DUTCH_NIXPKGS_ARCHIVE" --strip-components=1 \
    --no-same-owner -C /etc/nixos/nixpkgs-26.11.937
  test "$(cat /etc/nixos/nixpkgs-26.11.937/.git-revision)" = dd3cfcafd3168dacca0c76edcb40f60247041ade
  test "$(cat /etc/nixos/nixpkgs-26.11.937/.version)" = 26.11
  test "$(cat /etc/nixos/nixpkgs-26.11.937/.version-suffix)" = .937.dd3cfcafd316
  printf '%s\n' 'Pinned Nixpkgs archive and metadata verified.'
)
```

Expect the revision above, `26.11`, and `.937.dd3cfcafd316`. The destination must
be new; if it already exists, verify it separately rather than mixing source
trees. Treat that versioned directory as read-only. Future upgrades get another
reviewed versioned directory and checksum, not edits under this old name.

Every build/evaluation/rebuild example below includes an explicit `-I` so sudo,
an old login environment or a different channel cannot select another Nixpkgs.
The private host configuration will also persist this path in section 5.

## 4. Clone and verify the source as its owning user

**New VPS:** the main path uses a fresh `/srv/dutch`. Git operations run as root
because the checkout is root-owned. The pinned temporary Git tool also works
before host policy has installed normal operator tools.

```sh
(
  set -eu
  sha256sum --check /tmp/dutch-release.bundle.sha256
  sudo nix-shell -I nixpkgs=/etc/nixos/nixpkgs-26.11.937 -p gitMinimal --run '
    set -eu
    test ! -e /srv/dutch
    git clone /tmp/dutch-release.bundle /srv/dutch
    git -C /srv/dutch bundle verify /tmp/dutch-release.bundle
    git -C /srv/dutch checkout --detach "$(cat /tmp/dutch-release.commit)"
    test "$(git -C /srv/dutch rev-parse HEAD)" = "$(cat /tmp/dutch-release.commit)"
    git -C /srv/dutch status --short --branch
  '
  sudo install -m 0600 /tmp/dutch-release.commit /etc/nixos/dutch-release.commit
)
```

Clone checks the bundle's pack; `bundle verify` then runs inside the new Git
repository and checks its completeness. The final equality checks the exact
commit, not just its branch label. A detached-HEAD message is expected.

Keep the full source checkout here. Copying only `nix/` would omit the scripts,
audio preloads and native extension selected by the package recipe. Private
hardware, keys and host configuration remain outside this checkout. Do not set
Git's global user/email or weaken ownership checks to work around root ownership.

## 5. Merge the application and the persistent pin into the host

**New VPS:** edit the existing private `/etc/nixos/configuration.nix`. The
following illustrates additions to that file; it is not a replacement for the
machine's real configuration.

For a dedicated game VM, use the public host policy:

```nix
{
  imports = [
    ./hardware-configuration.nix
    /srv/dutch/nix/host-policy.nix
    # Keep every other existing host import.
  ];

  nix.nixPath = [
    "nixpkgs=/etc/nixos/nixpkgs-26.11.937"
    "nixos-config=/etc/nixos/configuration.nix"
  ];

  services.dutch-server = {
    enable = true;
    minPlayers = 2;
    startDelay = 5;
    openFirewall = true;
  };

  # Keep the actual boot, storage, network, users, keys and stateVersion.
}
```

Choose one policy path:

- **Dedicated VM:** import `host-policy.nix` as above. It includes `module.nix`
  and changes SSH, logging, resources and maintenance. Your own working
  authorized-key administrative account must already exist. Review conflicts
  with any existing host definitions before activation.
- **Application only:** replace that import with `/srv/dutch/nix/module.nix`,
  retain your existing host access/resource/maintenance policy and set the game
  options once. `example-vps.nix` is another application-only example, not an OS
  installer. Do not combine examples with conflicting option definitions.

The dedicated policy disables direct root SSH and password/interactive login.
It provides a non-root dynamic game identity, journal retention budgets,
`MemoryHigh=256M`, `MemoryMax=768M`, `TasksMax=256`, one Nix job/core, weekly GC
and 50% zram. These settings are described in [the module guide](README.md#dedicated-vm-policy).
They do not take effect during the preceding package build merely because the
file exists; zram is not active until the host configuration is activated.
For initial builds on a small VM, use the explicit one-job/one-core flags below
and avoid concurrent builds. Obtain appropriately sized resources if a build
cannot complete; do not assume an unactivated zram setting has fixed memory.

Keep `system.stateVersion` at the installed host's existing compatibility
baseline. A new 26.11 installation normally starts at `26.11`; this is not a
package pin and should not be automatically raised during an OS upgrade.
`check.nix` uses a dummy value only for isolated evaluation.

After activation, `nix.nixPath` supplies the pin to new login sessions. Keep using
the explicit `-I` in administrative commands, including the first rebuild before
that setting is active. `nix-channel --update` does not advance this pinned
setup; upgrading the source collection is a deliberate operation in section 10.

## 6. Evaluate and build before changing the running system

**New VPS:**

```sh
(
  set -eu
  cd /srv/dutch
  sudo test ! -e /etc/nixos/flake.nix
  sudo nix-instantiate -I nixpkgs=/etc/nixos/nixpkgs-26.11.937 --find-file nixpkgs
  sudo nix-instantiate -I nixpkgs=/etc/nixos/nixpkgs-26.11.937 \
    --eval --strict --json \
    --expr 'let check = import ./nix/check.nix {}; in assert check.failedAssertions == []; check'
  sudo nix-build -I nixpkgs=/etc/nixos/nixpkgs-26.11.937 \
    --max-jobs 1 --cores 1 ./nix -A server
  sudo nixos-rebuild build -I nixpkgs=/etc/nixos/nixpkgs-26.11.937 \
    --max-jobs 1 --cores 1
)
```

The lookup should resolve to the pinned directory, and the isolated check should
return `failedAssertions = []`. Review its generated unit and UDP allowance.
The package build must finish with a clean checked second Godot import. The
full host build must succeed as well.

| Step | What it proves; what it does not do |
| --- | --- |
| Isolated module evaluation | Checks the application/host-policy modules with dummy container/root settings. It does not install, activate or boot the real machine. Never import `check.nix` as its hardware/OS configuration. |
| `nix-build ... -A server` | Builds the headless application, exact Godot 4.6.1 and native dependencies. It does not start the service. |
| `nixos-rebuild build` | Builds the real installed host configuration, including its private imports. It does not activate that result. |

The package imports its resources during the build and installs a store-based
launcher. Do not point the service at an administrator's `/tmp` result link or
make the Nix store writable. No GUI, Node server or exported game UI is needed
on the VPS.

## 7. Select activation deliberately and prove disk boot

**New VPS:** for this first deployment, use build, then `boot`, then a controlled
reboot. Keep provider recovery access available and retain the previous known-good
boot generation.

```sh
(
  set -eu
  sudo test ! -e /etc/nixos/flake.nix
  sudo nixos-rebuild boot -I nixpkgs=/etc/nixos/nixpkgs-26.11.937 \
    --max-jobs 1 --cores 1
  sudo reboot
)
```

`boot` selects the next boot configuration without applying its services now.
The reboot ends active matches. Reconnect from your maintainer workstation
using your normal SSH method after the machine has booted. Do not treat a
successful build or a disappearing SSH session as boot proof.

These are alternatives for planned maintenance, not additional steps required
after the preceding reboot:

**New VPS, optional temporary runtime activation without changing boot default:**

```sh
(
  set -eu
  sudo test ! -e /etc/nixos/flake.nix
  sudo nixos-rebuild test -I nixpkgs=/etc/nixos/nixpkgs-26.11.937 \
    --max-jobs 1 --cores 1
)
```

**New VPS, activate now and set the boot default instead:**

```sh
(
  set -eu
  sudo test ! -e /etc/nixos/flake.nix
  sudo nixos-rebuild switch -I nixpkgs=/etc/nixos/nixpkgs-26.11.937 \
    --max-jobs 1 --cores 1
)
```

Both `test` and `switch` can change SSH/firewall settings and start/restart the
game immediately. A temporary `test` still needs working recovery access; it
is not an isolated dry run. The [NixOS configuration guide](https://nixos.org/manual/nixos/stable/#sec-changing-config)
explains these different rebuild actions.

**New VPS, after a fresh SSH login:**

```sh
id -un
sudo -v
nixos-version
findmnt /
findmnt /boot
findmnt -T /nix/store
sudo nix-instantiate -I nixpkgs=/etc/nixos/nixpkgs-26.11.937 --find-file nixpkgs
systemctl is-enabled dutch-server
systemctl is-active dutch-server
systemctl show dutch-server -p DynamicUser -p User -p ExecStart -p MainPID -p Restart -p RestartUSec
systemctl --failed
sudo journalctl -u dutch-server -b --no-pager -n 80
```

Verify the installed-disk sources, normal administrative login, sudo, the pinned
Nixpkgs lookup, enabled/active service and non-root dynamic identity. Inspect the
running process if necessary; a configured `User=` alone is not runtime proof.
Confirm the active OS/provider firewall includes the intended SSH and UDP rules.
For a host using the standard iptables-backed NixOS firewall, inspect with
`sudo iptables -S` and `sudo ip6tables -S`; use the equivalent inspection for a
host managed with nftables.

Look for a new `DUTCH_ROOM_CODE` in this boot's journal. Initial signaling can
wait up to 120 seconds before failure/retry. Verify resource/logging settings and
maintenance timers for the policy you chose; do not publish account names, room
codes, host logs or private configuration in the public deployment record.

## 8. Check clients through the unchanged game flow

Players use **Join** and the current room code. The address of the VPS is not a
room code. Confirm two human clients can join and play without an authority seat,
then repeat with four in a fresh room. Use distinct names and register everyone
before the configured countdown ends.

For automated smoke checks, prepare a client project on a suitable maintainer
workstation. The local operating system, process launcher and executable paths
are your choice. Use these project requirements:

1. Use Godot 4.6.1 and a compatible native WebRTC extension for the test device.
2. Use a full checkout matching the deployed application revision, with Git
   history available. Keep the six core client scripts byte-for-byte identical
   to baseline `890f83b`; only the separate test scene drives the actions.
3. Prepare the minimal client project with the required autoloads, resources,
   extension and `server/tests/smoke_client.tscn`. The existing
   [staging helper](stage-source.py) documents the required inputs. Use it where
   supported, or provide equivalent staging for your environment. Check its
   supported platforms before using it; it does not support every device setup.
   When using the helper, select `--revision 890f83b`; its default copies the
   current core scripts instead of the compatibility baseline.
4. Import that client project twice with Godot's headless editor/import mode.
   The second import must finish without script/resource errors.
5. Launch one separate process per client, all joining the same current room
   under distinct names before the countdown ends. Save each process's output
   and collect its exit status using your own process-management tools.

The engine command template is:

```text
GODOT_EXECUTABLE --headless --path CLIENT_PROJECT res://server/tests/smoke_client.tscn -- --room=ROOM_CODE --name=CLIENT_NAME --players=PLAYER_COUNT
```

Resolve and quote the executable/project paths for your environment. Replace
all placeholders; no particular shell, temporary directory or local executable
name is assumed. The engine's user arguments follow the `--` separator.

| Input | Two-client check | Four-client check |
| --- | --- | --- |
| Room | Current room code, obtained privately | Fresh current room code |
| Process count | 2, launched concurrently | 4, launched concurrently |
| `--name` | Distinct name for each process | Distinct name for each process |
| `--players` | `2` in both processes | `4` in all four processes |
| Required result | Final PASS and exit status 0 from both | Final PASS and exit status 0 from all four |

`--players` changes the driver's expectations, not the authority's minimum.
Register everyone before the countdown; plan a reviewed countdown change if the
test setup needs it. A process printing PASS and then exiting unsuccessfully
must still fail the check. Review the server journal as well.

The harness asserts four face-down cards per human, 44/36 undealt cards for
two/four humans, no authority seat, initial-peek acknowledgments, rejected
lobby/forged/invalid actions, normal turns and conservation of all 52 cards.
This is a focused protocol test, not full UI, scoring or load verification. See
[the validation record](../walkthrough.md) for the prior real-host results, the
test-driver cleanup note and remaining checks. Those historical device-specific
results do not establish that every maintainer platform has been tested.

The separate `run_experimental_qa.sh` pipeline requires explicit Lead opt-in.
These deployment instructions do not grant that permission; do not run it here.

## 9. Verify recovery only in an empty disposable test session

**New VPS:** after all clients leave, verify clean service exit followed by its
automatic restart after approximately 15 seconds. The journal should advertise
a different room. This must happen without a manual start command.

For an optional controlled failure test, use an empty disposable room, keep the
provider console available and record the current room/process privately:

```sh
systemctl show dutch-server -p MainPID -p NRestarts
sudo systemctl kill --kill-whom=main --signal=SIGKILL dutch-server
```

Wait at least the 15-second restart delay plus any signaling setup time. Then:

```sh
systemctl is-active dutch-server
systemctl show dutch-server -p MainPID -p NRestarts -p ExecMainStatus
sudo journalctl -u dutch-server -b --no-pager -n 60
```

Require a new process and room, increased restart count and successful readiness.
Administrative `stop`/`start` is not a failure-recovery test: a manual stop stays
stopped. Every restart discards the in-memory match and changes the room code.
There is no saved-match recovery.

## 10. Update or roll back with the recorded inputs

Keep a private release record with the application commit, archive checksum and
Nixpkgs revision, reviewed private host configuration, relevant NixOS generation
and verification results. Keep needed rollback generations available. Garbage
collection can remove eligible old generations; fourteen days is not a guaranteed
rollback window.

For an application update, select and bundle another reviewed committed revision
on your maintainer workstation as in section 2, using the same three transfer filenames.
Preserve the previous release record before replacing the current source.

**New VPS, update the existing root-owned checkout:**

```sh
(
  set -eu
  sha256sum --check /tmp/dutch-release.bundle.sha256
  sudo nix-shell -I nixpkgs=/etc/nixos/nixpkgs-26.11.937 -p gitMinimal --run '
    set -eu
    git -C /srv/dutch diff --quiet
    git -C /srv/dutch diff --cached --quiet
    git -C /srv/dutch bundle verify /tmp/dutch-release.bundle
    git -C /srv/dutch fetch /tmp/dutch-release.bundle HEAD
    test "$(git -C /srv/dutch rev-parse FETCH_HEAD)" = "$(cat /tmp/dutch-release.commit)"
    git -C /srv/dutch checkout --detach "$(cat /tmp/dutch-release.commit)"
    test "$(git -C /srv/dutch rev-parse HEAD)" = "$(cat /tmp/dutch-release.commit)"
  '
  sudo install -m 0600 /tmp/dutch-release.commit /etc/nixos/dutch-release.commit
)
```

Do not clone over the existing checkout or assume a bundle-only origin supports
`git pull`. Stop and review local edits or checkout conflicts; do not discard
them automatically. Then repeat the pinned build/evaluation and deliberate
activation checks for the changed inputs.

For a NixOS update, review a new official archive, its checksum and revision;
unpack it into a new versioned directory. Update the private `nix.nixPath`, every
explicit `-I` and the private release record together. Keep the old source tree
for rollback. `nix-channel --update` does not move the explicit pin used here.
Keep `system.stateVersion` unchanged unless a separately reviewed compatibility
migration requires otherwise. Do not schedule automatic OS switches during play.

**New VPS, immediate rollback to the previous retained generation:**

```sh
(
  set -eu
  sudo test ! -e /etc/nixos/flake.nix
  sudo nixos-rebuild switch --rollback \
    -I nixpkgs=/etc/nixos/nixpkgs-26.11.937 --max-jobs 1 --cores 1
)
```

Use the recorded appropriate pin if it changed after this release. Rollback
activates a retained system generation and can end a match; a deleted generation
is not available. It does **not** check out the old application commit, restore
edited private configuration or change an extracted Nixpkgs directory. Restore
those recorded source/configuration inputs deliberately before a subsequent
rebuild, or that rebuild can reintroduce the newer state.

This guide is a documented procedure, not evidence that a fresh VPS was
provisioned during its documentation follow-up. The prior installation and
client results remain in [walkthrough.md](../walkthrough.md). The current build
still discloses hidden card identities in snapshots, reconnects by display name,
has the old-export second-round results UI limitation and lacks TURN fallback;
read [current-build limits](README.md#current-build-limits) before use.

Primary references: [manual OS installation](https://nixos.org/manual/nixos/stable/#sec-installation-manual),
[NixOS rebuild actions](https://nixos.org/manual/nixos/stable/#sec-changing-config),
[Nix prefetch](https://nix.dev/manual/nix/stable/command-ref/nix-prefetch-url.html),
[Nix build](https://nix.dev/manual/nix/stable/command-ref/nix-build.html), and
[Git bundles](https://git-scm.com/docs/git-bundle).
