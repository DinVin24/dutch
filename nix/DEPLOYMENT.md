# Deploy Dutch

Use an installed x86_64 NixOS 26.11 VPS with classic `configuration.nix`, working
SSH and passwordless `sudo`. The workstation needs Python 3, Git and OpenSSH.
This procedure activates a new system generation; review and authorize that
operation separately from implementation and evaluation.

## Prepare DNS, configuration and clients

Point the managed `maestriisigma.ro` hostname to the VPS. Allow TCP
80/443 and your existing SSH port in the provider firewall. Remove the former
WebRTC UDP 1024-65535 allowance if it was added for Dutch. Keep other host policies
and unrelated services intact. Godot binds to loopback; never forward its 9080
port publicly.

Add these settings to the VPS's existing private
`/etc/nixos/configuration.nix`, retaining hardware, boot, disk, network, users and
other imports:

```nix
imports = [
  # Existing imports stay here.
  /srv/dutch/nix/deployment.nix
];
services.dutch-server = {
  domain = "maestriisigma.ro";
  acmeEmail = "YOUR_CONTACT_EMAIL";
};
```

Replace the contact placeholder. The module requires them and configures NixOS Nginx
and ACME, including acceptance of the certificate provider's terms. Do not copy
the evaluation-only `example.invalid` configuration to production. Keep private
host configuration outside the repository and outside `/srv/dutch`.

Rebuild native, web and Android clients from the same protocol revision as the
server. Players use `CREATE_ROOM` / `JOIN_ROOM` with 6-character server room codes
against the fixed `wss://maestriisigma.ro` endpoint. Players cannot choose a server. Legacy Render/WebRTC clients
and player-hosted sessions do not work with this protocol. The new server does not
silently fall back to WebRTC.

## Matching revisions are mandatory

A healthy TLS/WebSocket upgrade alone does not establish protocol compatibility.
On 2026-12-06 the public endpoint accepted an HTTP 101 upgrade, but a client from
this consolidation received RPC checksum failures on `/root/NetworkManager` and
an argument mismatch (`start_match`: Dictionary instead of int). The probe requested only joining an unknown code, not room creation. The deployed service and restored clients
therefore do not share the same RPC contract. An ordinary HTTP HEAD returned 502;
the WebSocket and Godot observations are the relevant protocol evidence.

Deploy the exact final PR commit to the server and distribute client builds from
that same commit. Test CREATE_ROOM, copy code, JOIN_ROOM, two private initial peeks,
a turn, reconnection and play-again through the public hostname. Do not mix PR #78
server binaries with PR #79 or consolidation clients. Server restart ends existing
rooms. This PR prepares the matching source/builds; it does not activate production.

## Build and activate

First evaluate/build the reviewed source as described in [README.md](README.md).
Commit the exact source to deploy. When production activation is authorized:

```text
python3 deploy/deploy.py YOUR_SSH_TARGET
```

Replace `YOUR_SSH_TARGET` with your configured SSH alias or `user@host`. To select
a specific committed revision, add `--revision COMMIT`. The script uploads that
Git commit, excluding dirty/untracked files, private host configuration and large
client assets. It replaces uploaded directory trees under `/srv/dutch`, including
files removed between revisions. Do not store private files there.

The remote `deploy/setup.sh` resolves the shared Nixpkgs pin, builds and switches
the NixOS generation, then waits for Godot's loopback WebSocket readiness log.
Readiness proves the local listener started; it does not prove public TLS.
Check Nginx, certificate issuance and a real rebuilt client before sharing the
endpoint. DNS and ACME failure must be investigated through the relevant logs.

## Verify, update and roll back

On the VPS:

```sh
systemctl status dutch-server nginx
sudo journalctl -u dutch-server -u nginx -b
systemctl list-timers 'acme-*'
sudo ss -ltnp
```

Verify Godot listens only on `127.0.0.1`, Nginx listens on the intended public
HTTP/HTTPS ports, and SSH is still available. Inspect the hostname's ACME service
journal and certificate before claiming WSS success. Test two/four rebuilt
clients, private peeks, disconnect/reconnect and a rematch. Confirm renewal with
observed timer/service results rather than assuming it from configuration alone.

Run the upload command again after committing an update. For rollback:

```sh
sudo nixos-rebuild switch --rollback
```

A restart or rollback ends the in-memory match and invalidates tokens. A rollback
to the former WebRTC generation also needs matching old clients; protocol
versions are not interoperable. Rollback selects a retained NixOS generation,
not the uploaded source tree. Redeploy the desired old commit before a later
rebuild if that source should remain selected. Failed builds leave the running
store-based game unchanged, although uploaded source has already changed.

The shared [Nixpkgs pin](nixpkgs.nix) and [Godot pin](godot.nix) keep builds
reproducible. There is no custom release manager or private configuration rewrite.
OS installation, provider controls, real certificate issuance, client publishing
and visual gameplay validation remain separate steps with separate evidence.

## Observed final rollout — 2026-12-06

The Lead authorized deployment after PR #80's reviewed head `3a4c40c` passed CI.
That exact revision is now activated on the configured VPS. Public certificate
validation, live two/four-player protocol tests, rendered native lobby/gameplay,
and two manually operated exported Web clients passed. The former RPC mismatch
was absent with these matching final clients. See the latest walkthrough.md
section for deployment generation, backup, logs and limits.

Reproduce focused live checks only when authorized; they create fresh QA rooms:

```sh
python3 server/tests/run_websocket_smoke.py --godot /path/to/godot4 --project . --endpoint wss://maestriisigma.ro
python3 server/tests/run_lobby_flow.py --godot /path/to/godot4 --project . --endpoint wss://maestriisigma.ro --rendered
```

Live checks leave the server running and never restart or reconfigure it.
The default harness mode remains an isolated local authority. Client artifacts
from CI run 47669122705 match the deployed gameplay. Publishing them to players
and interactive Windows/Android device verification were not part of this rollout.
