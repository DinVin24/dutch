#!/usr/bin/env bash
# Bounded isolated check: builds store outputs; only listeners on high loopback ports.
set -euo pipefail
source_dir=${1:?Pass uploaded source checkout path}
work=$(mktemp -d /tmp/dutch-wss-runtime.XXXXXXXX)
printf 'DUTCH_TEST_WORK=%s\n' "$work"
build_expr="$(cd -- "$(dirname -- "$0")" && pwd)/isolated-proxy.nix"
server=$(nix-build "$build_expr" --arg source "$source_dir" -A server --no-out-link --max-jobs 1 --cores 1)
printf 'DUTCH_TEST_PACKAGE=%s\n' "$server"
tools=$(nix-build "$build_expr" --arg source "$source_dir" -A tools --no-out-link --max-jobs 1 --cores 1)
generated=$(nix-build "$build_expr" --arg source "$source_dir" -A nginxConfig --no-out-link --max-jobs 1 --cores 1)
printf 'DUTCH_TEST_GENERATED_CONFIG=%s\n' "$generated"
"$tools/bin/openssl" req -x509 -newkey rsa:2048 -nodes -days 1 \
  -subj '/CN=localhost' -addext 'subjectAltName=DNS:localhost,IP:127.0.0.1' \
  -keyout "$work/key.pem" -out "$work/cert.pem" > "$work/cert-generation.log" 2>&1
# The module's upstream, WebSocket and TLS policy are kept. Isolate only public
# listeners and runtime paths; use a test CA instead of public ACME files.
sed \
  -e "s|/run/nginx/nginx.pid|$work/nginx.pid|g" \
  -e "s|/var/log/nginx/access.log|$work/access.log|g" \
  -e "s|/var/log/nginx/error.log|$work/error.log|g" \
  -e "s|/var/spool/nginx|$work/spool|g" \
  -e "s|/var/cache/nginx|$work/cache|g" \
  -e "s|/var/lib/acme/localhost/fullchain.pem|$work/cert.pem|g" \
  -e "s|/var/lib/acme/localhost/key.pem|$work/key.pem|g" \
  -e "s|/var/lib/acme/localhost/chain.pem|$work/cert.pem|g" \
  -e 's|listen 0.0.0.0:443|listen 127.0.0.1:29443|g' \
  -e 's|listen \[::\]:443|listen [::1]:29443|g' \
  -e 's|listen \[::0\]:443|listen [::1]:29443|g' \
  -e 's|listen 0.0.0.0:80|listen 127.0.0.1:29081|g' \
  -e 's|listen \[::\]:80|listen [::1]:29081|g' \
  -e 's|listen \[::0\]:80|listen [::1]:29081|g' \
  -e "/http {/a\\    access_log $work/access.log;" \
  "$generated" > "$work/nginx.conf"
if grep -Eq 'listen .*:(80|443)[ ;]' "$work/nginx.conf"; then
  echo 'Refusing a test config with a public web port' >&2; exit 1
fi
mkdir -p "$work/spool" "$work/cache"
"$tools/bin/nginx" -t -e stderr -p "$work/" -c "$work/nginx.conf" > "$work/nginx-test.log" 2>&1 || { cat "$work/nginx-test.log"; exit 1; }
cat "$work/nginx-test.log"
XDG_DATA_HOME="$work/data" XDG_CONFIG_HOME="$work/config" XDG_CACHE_HOME="$work/cache" DUTCH_PORT=29080 DUTCH_MIN_PLAYERS=2 DUTCH_START_DELAY=2 "$server/bin/dutch-server" > "$work/server.log" 2>&1 &
server_pid=$!
"$tools/bin/nginx" -e stderr -p "$work/" -c "$work/nginx.conf" > "$work/nginx-runtime.log" 2>&1 &
nginx_pid=$!
cleanup() {
  kill "$nginx_pid" "$server_pid" 2>/dev/null || true
  wait "$nginx_pid" "$server_pid" 2>/dev/null || true
}
trap cleanup EXIT INT TERM
for _ in $(seq 1 50); do
  if grep -q '^DUTCH_WEBSOCKET_READY=' "$work/server.log"; then break; fi
  kill -0 "$server_pid"
  sleep 0.2
done
grep '^DUTCH_WEBSOCKET_READY=' "$work/server.log"
# TLS validation plus HTTP Upgrade handshake through the generated NixOS proxy.
set +e
"$tools/bin/curl" --cacert "$work/cert.pem" --max-time 3 --http1.1 -i \
  -H 'Connection: Upgrade' -H 'Upgrade: websocket' \
  -H 'Sec-WebSocket-Version: 13' -H 'Sec-WebSocket-Key: dGhlIHNhbXBsZSBub25jZQ==' \
  https://localhost:29443/ > "$work/upgrade.log" 2>&1
set -e
grep '101 Switching Protocols' "$work/upgrade.log"
printf 'DUTCH_ISOLATED_WSS_READY work=%s tls_port=29443 private_port=29080\n' "$work"
printf 'Use SSH forwarding to 29443 and trust only %s/cert.pem in temporary clients. Expires in 240 seconds.\n' "$work"
# Keep a bounded window for real client RPC smoke via an SSH tunnel.
for _ in $(seq 1 240); do
  if ! kill -0 "$server_pid" 2>/dev/null; then
    echo DUTCH_TEST_ROOM_FINISHED
    break
  fi
  kill -0 "$nginx_pid"
  sleep 1
done
