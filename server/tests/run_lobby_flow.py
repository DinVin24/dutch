#!/usr/bin/env python3
"""Exercise the shipped lobby and game board with two local WebSocket clients."""
import argparse
import os
from pathlib import Path
import socket
import subprocess
import tempfile
import time


def run(godot: str, project: Path, server_project: Path, rendered: bool = False) -> None:
    logs = Path(tempfile.mkdtemp(prefix="dutch-lobby-flow-"))
    print(f"Lobby flow logs: {logs}", flush=True)
    with socket.socket() as listener:
        listener.bind(("127.0.0.1", 0))
        port = listener.getsockname()[1]
    processes = []
    streams = []

    def spawn(command, name, env=None):
        log = logs / f"{name}.log"
        stream = log.open("w")
        streams.append(stream)
        proc = subprocess.Popen(command, env=env, stdout=stream, stderr=subprocess.STDOUT)
        processes.append(proc)
        return proc, log

    def wait_for(condition, process, log, timeout=20):
        deadline = time.monotonic() + timeout
        while not condition():
            if process.poll() is not None or time.monotonic() > deadline:
                raise RuntimeError(f"Process failed or timed out: {log}\n{log.read_text()}")
            time.sleep(0.05)

    try:
        server, server_log = spawn(
            [godot, "--headless", "--path", str(server_project)], "server",
            dict(os.environ, DUTCH_PORT=str(port), DUTCH_MIN_PLAYERS="2", DUTCH_START_DELAY="5"),
        )
        wait_for(lambda: "DUTCH_WEBSOCKET_READY=" in server_log.read_text(), server, server_log)
        code_file = logs / "room.code"
        clients = []
        for index in range(2):
            name = f"Lobby{index}"
            command = [godot]
            if not rendered:
                command.append("--headless")
            command += ["--path", str(project), "--resolution", "1280x720" if index == 0 else "640x720",
                        "res://server/tests/lobby_flow_client.tscn", "--", f"--endpoint=ws://127.0.0.1:{port}",
                        f"--code-file={code_file}", f"--name={name}", f"--screenshot={logs / (name + '.png')}"]
            if index:
                command.append(f"--code={code_file.read_text().strip()}")
            client, log = spawn(command, name)
            clients.append((client, log))
            if not index:
                wait_for(lambda: code_file.exists() and bool(code_file.read_text().strip()), client, log)
        for client, log in clients:
            client.wait(timeout=100)
            content = log.read_text()
            if client.returncode or "PASS: actual lobby CREATE/JOIN" not in content or "SCRIPT ERROR:" in content:
                raise RuntimeError(f"Lobby/game flow failed: {log}\n{content}\nServer:\n{server_log.read_text()}")
        print("PASS: two real lobby scenes -> loading transition -> board -> private peeks -> full turns", flush=True)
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


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", required=True)
    parser.add_argument("--project", required=True, type=Path, help="Full game project for real UI scenes")
    parser.add_argument("--server-project", required=True, type=Path, help="Minimal staged dedicated server")
    parser.add_argument("--rendered", action="store_true", help="Open windows and save lobby screenshots")
    args = parser.parse_args()
    run(args.godot, args.project.resolve(), args.server_project.resolve(), args.rendered)
