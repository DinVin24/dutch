#!/usr/bin/env bash
# Runs on an already installed NixOS VPS. Nix handles builds and activation.
set -euo pipefail
[[ $EUID == 0 ]] || { echo 'Run with sudo.' >&2; exit 1; }
[[ -e /etc/NIXOS && $(uname -m) == x86_64 ]] || {
  echo 'An installed x86_64 NixOS VPS is required.' >&2; exit 1;
}
[[ $(nixos-version) == 26.11* ]] || { echo 'This setup targets NixOS 26.11.' >&2; exit 1; }
case $(findmnt -n -o FSTYPE /) in
  tmpfs|overlay|squashfs) echo 'Boot the permanently installed system first.' >&2; exit 1 ;;
esac
[[ ! -e /etc/nixos/flake.nix ]] || {
  echo 'This helper uses configuration.nix; import the module in your flake instead.' >&2; exit 1;
}
if ! grep -Fq '/srv/dutch/nix/deployment.nix' /etc/nixos/configuration.nix; then
  echo 'Add /srv/dutch/nix/deployment.nix to imports in /etc/nixos/configuration.nix, then rerun.' >&2
  exit 1
fi
source_dir=$(cd -- "$(dirname -- "$0")/.." && pwd)
pin=$(nix --extra-experimental-features nix-command eval --raw --file "$source_dir/nix/nixpkgs.nix")
nixos-rebuild switch -I "nixpkgs=$pin" --max-jobs 1 --cores 1
echo 'Waiting for the loopback WebSocket listener...'
for _ in $(seq 1 60); do
  invocation=$(systemctl show dutch-server -p InvocationID --value)
  if [[ -n $invocation ]]; then
    listener=$(journalctl "_SYSTEMD_INVOCATION_ID=$invocation" --no-pager -o cat |
      sed -n 's/^DUTCH_WEBSOCKET_READY=//p' | tail -n 1)
    if systemctl is-active --quiet dutch-server && [[ -n $listener ]] &&
        [[ $(systemctl show dutch-server -p InvocationID --value) == "$invocation" ]]; then
      printf 'Godot is listening on %s. Verify Nginx/TLS before sharing the configured wss:// endpoint.\n' "$listener"
      exit 0
    fi
  fi
  sleep 2
done
echo 'No listener yet. Inspect: journalctl -u dutch-server -b' >&2
exit 1
