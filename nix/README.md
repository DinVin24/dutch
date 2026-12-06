# Authoritative Dutch server on NixOS

Dutch uses one headless Godot 4.6.1 process on one VPS. Clients connect directly
with Godot's built-in `WebSocketMultiplayerPeer`; Nginx terminates TLS and forwards
the connection to `127.0.0.1:9080`. The NixOS ACME module issues and renews the
certificate and reloads Nginx. There is no Render signaling service, SDP/ICE,
STUN/TURN server, WebRTC extension, container or additional hosting platform.

## Connection and capacity

Clients always connect to `wss://maestriisigma.ro`. Players enter their name and
choose `CREATE_ROOM`, or enter a friend's 6-character code and choose `JOIN_ROOM`.
There is no server URL field or saved endpoint preference. Legacy saved URL values
are ignored. This is the managed game service, not a player hosting interface.
Native, web and Android clients must all be rebuilt with the server protocol;
old published exports cannot connect. Android requires the Internet export permission.
Only debug test scenes can set `NetworkManager._test_endpoint` to a literal
`ws://127.0.0.1:<port>` or `ws://[::1]:<port>` endpoint. Release builds ignore it.

Peer 1 runs the authority without occupying a player seat and hosts multiple isolated
rooms concurrently in one process (default up to 32 active rooms via `DUTCH_MAX_ROOMS`,
each running its own `ServerRoomSession` and `GameManager` instance). Within a room,
two humans start a five-second countdown and up to four can join before it expires.
Knowing a room code allows joining a waiting room before the match starts; once a
match is running, no new players can enter without that room's seat reconnect token.
Empty rooms are cleaned up automatically without restarting the server process, while
restarting the service ends all in-memory matches and invalidates reconnect credentials.

TLS protects traffic between clients and Nginx. Hidden-card privacy comes from
the game protocol: only the server has the full deck and hidden hands. Client
snapshots carry card backs/counts, public discards and rule-authorized private
reveals, scoped strictly per room and recipient. Sending every card over an encrypted
connection would still disclose those cards to that client. The local proxy hop and VPS
operator are trusted. Reconnect credentials are private bearer secrets bound to
server endpoint, room code, match generation and seat, not display names or accounts;
see the implementation and validation records for their tested lifetime.

## Operator configuration

Import `nix/deployment.nix` from the installed host's private
`/etc/nixos/configuration.nix`, retaining existing hardware, boot, disk, network,
users, SSH and state-version settings. Supply your own values there:

```nix
services.dutch-server = {
  domain = "YOUR_PUBLIC_DNS_HOSTNAME";
  acmeEmail = "YOUR_CONTACT_EMAIL";
};
```

The module rejects missing values. Enabling this deployment accepts the ACME
provider's terms through `security.acme.acceptTerms`. DNS A/AAAA records must
point to this VPS, and TCP 80/443 must reach it for HTTP challenges and WSS.
Do not publish an AAAA record unless IPv6 actually reaches the host. Keep your
SSH port allowed at both the host and provider firewall. Godot's private port
must not be exposed. The module adds no UDP ports or ranges; remove any former
WebRTC UDP opening from separately managed provider/host policies when migrating.

`domain` has no production default. `example-vps.nix` uses `example.invalid` and a
reserved email solely for evaluation, never as deployable DNS configuration.
Optional settings are `port` (9080), `minPlayers` (2), `startDelay` (5 seconds),
`package`, and `openFirewall` (true). The port is loopback-only even when changed.
Disabling `openFirewall` leaves public-port policy to the operator.

## Build and inspect before activation

On an x86_64 NixOS host, from the reviewed checkout:

```sh
nix-build ./nix -A server
nix-instantiate --eval --strict --json --expr 'import ./nix/check.nix {}'
```

The first builds the small server package; the second evaluates an isolated
example, reports failed assertions, service settings, firewall, proxy and ACME
renewal timer. Neither command activates a NixOS generation or requests a real
certificate. `check.nix` intentionally uses reserved example DNS values.
The pinned engine is patched for NixOS; the package imports only the rules,
network scripts and required audio resources. Native WebRTC libraries, 3D assets,
client UI, node_modules, Git history and credentials are excluded.

The systemd service uses a dynamic unprivileged user, a private state directory,
read-only system protections and automatic restart. `host-policy.nix` remains an
optional dedicated-VM policy with SSH hardening, bounded logs, resource limits,
zram and garbage collection. Import the application module alone when the host
already has its own policy. No disk layout, credentials or administrator account
are created by these modules.

For activation, logs and rollback, follow [DEPLOYMENT.md](DEPLOYMENT.md). Production
activation is a separate operator action. A successful evaluation or local
WebSocket test does not prove DNS, public TLS, certificate renewal, browser
exports or visual gameplay. Historical WebRTC deployment checks do not verify
this replacement protocol.

## Optional isolated runtime check

`sudo bash nix/tests/isolated-proxy.sh /absolute/path/to/checkout` builds the
package, pinned Nginx/tools and the actual generated NixOS proxy configuration.
It rewrites only test listeners/runtime paths to high loopback ports, uses a
one-day localhost test certificate, runs `nginx -t`, and verifies a trusted TLS
WebSocket upgrade. It never switches a NixOS generation or restarts services.
The script leaves a bounded four-minute window for clients and then cleans up
its test processes; logs and the certificate are in its printed temporary folder.

For real-client testing from another machine, forward local 29443 to the host's
loopback 29443 with SSH. Copy only the printed public `cert.pem` to a temporary
client project and set `network/tls/certificate_bundle_override` there. Run two
`server/tests/smoke_client.tscn` clients against `wss://localhost:29443`, with
different `--name` values and `--players=2`. This temporary CA trust preserves
hostname validation; do not copy it into production clients. Client PASS results
prove gameplay through the proxy, while the script's HTTP 101 alone proves only
TLS and the upgrade. Neither proves public ACME issuance or renewal.
