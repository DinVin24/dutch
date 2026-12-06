#!/usr/bin/env python3
"""Bounded real-match disconnect, impersonation rejection and token recovery test."""
import argparse
import os
from pathlib import Path
import subprocess
import tempfile
import time


def run(godot: str, project: Path, endpoint: str | None = None) -> None:
    logs = Path(tempfile.mkdtemp(prefix="dutch-websocket-reconnect-"))
    print(f"Reconnect logs: {logs}", flush=True)
    port = 19086
    client_endpoint = endpoint or f"ws://127.0.0.1:{port}"
    processes = []
    streams = []

    def launch(name, scene=None, role=None, extra_args=None):
        output_path = logs / f"{name}.log"
        output = output_path.open("w")
        streams.append(output)
        command = [godot, "--headless", "--path", str(project)]
        if scene:
            command.extend([scene, "--", f"--room={client_endpoint}", f"--role={role}"])
            if extra_args:
                command.extend(extra_args)
        env = dict(os.environ, DUTCH_PORT=str(port), DUTCH_MIN_PLAYERS="2", DUTCH_START_DELAY="1")
        process = subprocess.Popen(command, env=env, stdout=output, stderr=subprocess.STDOUT)
        processes.append(process)
        return process, output_path

    try:
        server_log = logs / "server.log"
        server_log.write_text("Remote WSS test; no local authority started.\n")
        if not endpoint:
            server, server_log = launch("server")
            deadline = time.monotonic() + 10
            while "DUTCH_WEBSOCKET_READY=" not in server_log.read_text():
                if server.poll() is not None or time.monotonic() > deadline:
                    raise RuntimeError(f"Authority failed to start: {server_log.read_text()}")
                time.sleep(.05)
        code_file = logs / "reconnect.code"
        buddy, buddy_log = launch("buddy", "res://server/tests/reconnect_client.tscn", "buddy", [f"--code-file={code_file}"])
        code_deadline = time.monotonic() + 10
        while not code_file.exists() or not code_file.read_text().strip():
            if buddy.poll() is not None or time.monotonic() > code_deadline:
                raise RuntimeError(f"Buddy failed to create room: {buddy_log.read_text()}")
            time.sleep(.05)
        room_code = code_file.read_text().strip()
        owner, owner_log = launch("owner", "res://server/tests/reconnect_client.tscn", "owner", [f"--code={room_code}"])
        try:
            code = owner.wait(timeout=25)
        except subprocess.TimeoutExpired as error:
            raise RuntimeError(f"Reconnect timed out: {owner_log.read_text()}") from error
        content = owner_log.read_text()
        if code != 0 or "PASS: actual match reconnect" not in content:
            raise RuntimeError(f"Reconnect failed: {content}\nAuthority:\n{server_log.read_text()}")
        for path in (server_log, buddy_log, owner_log):
            if "SCRIPT ERROR:" in path.read_text():
                raise RuntimeError(f"Script error: {path.read_text()}")
        if buddy.poll() is not None:
            raise RuntimeError(f"Passive buddy exited early: {buddy_log.read_text()}")
        print("PASS: real-match name impersonation and wrong token rejected; valid token recovers original seat with private view", flush=True)
    finally:
        for process in processes:
            if process.poll() is None:
                process.terminate()
        for process in processes:
            try:
                process.wait(timeout=3)
            except subprocess.TimeoutExpired:
                process.kill()
                process.wait()
        for stream in streams:
            stream.close()


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", required=True)
    parser.add_argument("--project", required=True, type=Path)
    parser.add_argument("--endpoint", choices=["wss://maestriisigma.ro"], help="Test the managed production service")
    arguments = parser.parse_args()
    run(arguments.godot, arguments.project, arguments.endpoint)
