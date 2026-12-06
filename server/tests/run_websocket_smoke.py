#!/usr/bin/env python3
"""Run real headless WebSocket clients against a local authority or the managed WSS service.

This focused test is separate from the opt-in experimental Linux QA pipeline.
Logs remain in the printed temporary directory. Production requires --endpoint.
"""
import argparse
import os
from pathlib import Path
import subprocess
import tempfile
import time

from run_websocket_reconnect import run as run_reconnect
from run_multiroom_isolation import run as run_multiroom

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("--godot", required=True)
parser.add_argument("--project", required=True, type=Path, help="Minimal project from nix/stage-source.py")
parser.add_argument("--endpoint", choices=["wss://maestriisigma.ro"], help="Use the deployed managed service instead of launching a local authority")
args = parser.parse_args()
logs = Path(tempfile.mkdtemp(prefix="dutch-websocket-smoke-"))
print(f"Test logs: {logs}", flush=True)
for count in (2, 4):
    port = 19080 + count
    processes = []
    streams = []
    try:
        endpoint = args.endpoint or f"ws://127.0.0.1:{port}"
        if not args.endpoint:
            env = dict(os.environ, DUTCH_PORT=str(port), DUTCH_MIN_PLAYERS=str(count), DUTCH_START_DELAY="2")
            server_log = logs / f"server-{count}.log"
            output = server_log.open("w")
            streams.append(output)
            server = subprocess.Popen([args.godot, "--headless", "--path", str(args.project)], env=env, stdout=output, stderr=subprocess.STDOUT)
            processes.append(server)
            deadline = time.monotonic() + 15
            while "DUTCH_WEBSOCKET_READY=" not in server_log.read_text():
                if server.poll() is not None or time.monotonic() > deadline:
                    raise RuntimeError(f"Authority failed to start: {server_log.read_text()}")
                time.sleep(.1)
        clients = []
        code_file = logs / f"room-{count}.code"
        creator_log = logs / f"client-{count}-0.log"
        creator_output = creator_log.open("w")
        streams.append(creator_output)
        creator = subprocess.Popen(
            [
                args.godot, "--headless", "--path", str(args.project),
                "res://server/tests/smoke_client.tscn", "--",
                f"--room={endpoint}", "--create", f"--code-file={code_file}",
                "--name=Smoke0", f"--players={count}",
            ],
            stdout=creator_output, stderr=subprocess.STDOUT,
        )
        clients.append((creator, creator_log))
        processes.append(creator)
        code_deadline = time.monotonic() + 15
        while not code_file.exists() or not code_file.read_text().strip():
            if creator.poll() is not None or time.monotonic() > code_deadline:
                raise RuntimeError(f"Creator failed to obtain room code: {creator_log.read_text()}")
            time.sleep(0.05)
        room_code = code_file.read_text().strip()
        for seat in range(1, count):
            client_log = logs / f"client-{count}-{seat}.log"
            output = client_log.open("w")
            streams.append(output)
            client = subprocess.Popen(
                [
                    args.godot, "--headless", "--path", str(args.project),
                    "res://server/tests/smoke_client.tscn", "--",
                    f"--room={endpoint}", f"--code={room_code}",
                    f"--name=Smoke{seat}", f"--players={count}",
                ],
                stdout=output, stderr=subprocess.STDOUT,
            )
            clients.append((client, client_log))
            processes.append(client)
        for client, client_log in clients:
            try:
                code = client.wait(timeout=65)
            except subprocess.TimeoutExpired as error:
                raise RuntimeError(f"Timed out: {client_log.read_text()}") from error
            content = client_log.read_text()
            if code != 0 or "PASS: WebSocket client" not in content or "SCRIPT ERROR:" in content:
                raise RuntimeError(f"Client failed: {content}")
        print(f"PASS: {count} real clients; private views, forged registration/type/ownership/turn probes, full turn cycle", flush=True)
    finally:
        for process in processes:
            if process.poll() is None:
                process.terminate()
        for process in processes:
            try:
                process.wait(timeout=5)
            except subprocess.TimeoutExpired:
                process.kill()
                process.wait()
        for stream in streams:
            stream.close()

# Exercise recovery through the real match/registration path after turn-flow tests.
run_reconnect(args.godot, args.project, args.endpoint)
# Exercise concurrent rooms, room isolation, capacity/errors, and rematch on one server.
run_multiroom(args.godot, args.project, args.endpoint)
