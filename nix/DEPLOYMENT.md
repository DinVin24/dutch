# Deploy Dutch

Use an installed x86_64 NixOS 26.11 VPS with classic `configuration.nix`,
working SSH and passwordless `sudo`. Your workstation needs Python 3, Git and
OpenSSH; choose the installation and executable names appropriate to your device.
If your provider has a firewall, allow your SSH port and UDP 1024-65535.
Change the boot order in whichever way your provider lets you, so the installed
disk boots before installation or rescue media.

## First setup

Add this one import to the VPS's existing `/etc/nixos/configuration.nix`, keeping
its hardware, boot, network, users and other imports:

```nix
imports = [
  # Your existing imports stay here.
  /srv/dutch/nix/deployment.nix
];
```

The path is supplied by the next command. Do not rebuild before uploading it.
Then, from your local checkout:

```text
python3 deploy/deploy.py YOUR_SSH_TARGET
```

Replace `YOUR_SSH_TARGET` with your SSH alias or `user@host`. Commit the source
you want to deploy first: the script uploads the selected Git commit, excluding
dirty/untracked files, private host configuration and large client assets.
The uploaded directory trees under `/srv/dutch` are replaced; keep private files
elsewhere. This also removes files deleted between revisions.

The upload script runs `deploy/setup.sh` on the VPS. That script resolves the
shared Nixpkgs pin, runs `nixos-rebuild switch`, waits for the game and prints its
room code. Nix builds before activating. Players choose **Join** and enter that
code. The application module preserves the host's existing SSH/access policy.

## Updates, logs and rollback

Run the same upload command after committing an update. To select a particular
committed revision:

```text
python3 deploy/deploy.py YOUR_SSH_TARGET --revision COMMIT
```

On the VPS, use the normal NixOS tools:

```sh
systemctl status dutch-server
sudo journalctl -u dutch-server -f
sudo nixos-rebuild switch --rollback
```

A restart or rollback ends the in-memory match and produces a new room code.
Rollback selects a retained NixOS generation; it does not restore uploaded source
files. Redeploy the previous commit before a later rebuild if you want to keep
that source version. Failed builds leave the running store-based game unchanged,
although the uploaded source has already been updated.

The game dependencies are pinned in [`nixpkgs.nix`](nixpkgs.nix) and Godot 4.6.1
in [`godot.nix`](godot.nix). The scripts use these pins rather than a moving
channel. No release manager, custom rollback engine or private configuration
rewriting is involved. OS installation, provider controls and full gameplay QA
remain separate. See [the module notes](README.md) for signaling, WebRTC and
current protocol limits, and [the validation record](../walkthrough.md) for tests.
