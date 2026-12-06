#!/usr/bin/env python3
"""Verify concurrent rooms, isolation, error messages, capacity, rematch, and cleanup."""
import argparse
import os
from pathlib import Path
import subprocess
import tempfile
import time


def run(godot: str, project: Path, endpoint: str | None = None) -> None:
    logs = Path(tempfile.mkdtemp(prefix="dutch-multiroom-"))
    print(f"Multiroom logs: {logs}", flush=True)
    port = 19094
    client_endpoint = endpoint or f"ws://127.0.0.1:{port}"
    processes = []
    streams = []

    def spawn_client(tag: str, role: str, name: str, room_code: str = "", code_file: Path | None = None, done_file: Path | None = None, expect: str = ""):
        log_path = logs / f"{tag}.log"
        stream = log_path.open("w")
        streams.append(stream)
        cmd = [
            godot, "--headless", "--path", str(project),
            "res://server/tests/multiroom_client.tscn", "--",
            f"--room={client_endpoint}",
            f"--role={role}",
            f"--name={name}",
        ]
        if room_code:
            cmd.append(f"--code={room_code}")
        if code_file is not None:
            cmd.append(f"--code-file={code_file}")
        if done_file is not None:
            cmd.append(f"--done-file={done_file}")
        if expect:
            cmd.append(f"--expect={expect}")
        proc = subprocess.Popen(cmd, stdout=stream, stderr=subprocess.STDOUT)
        processes.append(proc)
        return proc, log_path

    def wait_code(proc, log_path: Path, code_file: Path) -> str:
        deadline = time.monotonic() + 15
        while not code_file.exists() or not code_file.read_text().strip():
            if proc.poll() is not None or time.monotonic() > deadline:
                raise RuntimeError(f"Failed waiting for room code ({log_path}): {log_path.read_text()}")
            time.sleep(0.05)
        return code_file.read_text().strip()

    try:
        server_log = logs / "server.log"
        server_log.write_text("Remote WSS test; no local authority started.\n")
        if not endpoint:
            server_log = logs / "server.log"
            srv_stream = server_log.open("w")
            streams.append(srv_stream)
            env = dict(os.environ, DUTCH_PORT=str(port), DUTCH_MIN_PLAYERS="2", DUTCH_START_DELAY="1")
            server = subprocess.Popen([godot, "--headless", "--path", str(project)], env=env, stdout=srv_stream, stderr=subprocess.STDOUT)
            processes.append(server)
            deadline = time.monotonic() + 10
            while "DUTCH_WEBSOCKET_READY=" not in server_log.read_text():
                if server.poll() is not None or time.monotonic() > deadline:
                    raise RuntimeError(f"Authority failed to start: {server_log.read_text()}")
                time.sleep(0.05)

        # 1. Start Room B (watchers) first so it stays active in MATCH across Room A's full lifecycle.
        code_b_file = logs / "room_b.code"
        room_a_done_file = logs / "room_a.done"
        b1, b1_log = spawn_client("b1", "room_b_leader", "B_Leader", code_file=code_b_file, done_file=room_a_done_file)
        code_b = wait_code(b1, b1_log, code_b_file)
        b2, b2_log = spawn_client("b2", "room_b_follower", "B_Follower", room_code=code_b, done_file=room_a_done_file)

        # 2. Start Room A concurrently and run game over + rematch + exit.
        code_a_file = logs / "room_a.code"
        a1, a1_log = spawn_client("a1", "room_a_leader", "A_Leader", code_file=code_a_file)
        code_a = wait_code(a1, a1_log, code_a_file)
        if code_a == code_b:
            raise RuntimeError(f"Rooms collided on same code: {code_a}")
        a2, a2_log = spawn_client("a2", "room_a_follower", "A_Follower", room_code=code_a)

        # Wait until Room B enters MATCH before probing active-match errors against Room B.
        match_deadline = time.monotonic() + 15
        while "DUTCH_TEST_MATCH_READY" not in b1_log.read_text():
            if time.monotonic() > match_deadline:
                raise RuntimeError(f"Room B did not enter MATCH: {b1_log.read_text()}")
            time.sleep(0.1)

        # 3. Probe unknown code, active match without token, and bogus token against Room B.
        p_unknown, p_unknown_log = spawn_client("probe_unknown", "probe_unknown", "Probe1", room_code="ZZZZZZ", expect="was not found")
        p_started, p_started_log = spawn_client("probe_started", "probe_started", "Probe2", room_code=code_b, expect="already started")
        p_bogus, p_bogus_log = spawn_client("probe_bogus", "probe_bogus_token", "Probe3", room_code=code_b, expect="invalid or expired")
        for proc, lp in ((p_unknown, p_unknown_log), (p_started, p_started_log), (p_bogus, p_bogus_log)):
            rc = proc.wait(timeout=15)
            content = lp.read_text()
            if rc != 0 or "PASS:" not in content or "SCRIPT ERROR:" in content:
                raise RuntimeError(f"Error probe failed ({lp}): {content}")

        # 4. Wait for Room A to complete game over + rematch + exit cleanly.
        for proc, lp in ((a1, a1_log), (a2, a2_log)):
            rc = proc.wait(timeout=30)
            content = lp.read_text()
            if rc != 0 or "PASS:" not in content or "SCRIPT ERROR:" in content:
                raise RuntimeError(f"Room A failed ({lp}): {content}\nServer:\n{server_log.read_text()}")

        # Signal Room B that Room A finished and check Room B stayed isolated & healthy.
        room_a_done_file.write_text("done")
        for proc, lp in ((b1, b1_log), (b2, b2_log)):
            rc = proc.wait(timeout=20)
            content = lp.read_text()
            if rc != 0 or "PASS:" not in content or "SCRIPT ERROR:" in content:
                raise RuntimeError(f"Room B failed ({lp}): {content}\nServer:\n{server_log.read_text()}")

        # 5. Full-room (4/4) check in a fresh waiting room; local authority uses a 15s countdown.
        port_full = 19095
        full_endpoint = endpoint or f"ws://127.0.0.1:{port_full}"
        if not endpoint:
            srv_full_log = logs / "server-full.log"
            srv_full_stream = srv_full_log.open("w")
            streams.append(srv_full_stream)
            srv_full = subprocess.Popen(
                [godot, "--headless", "--path", str(project)],
                env=dict(os.environ, DUTCH_PORT=str(port_full), DUTCH_MIN_PLAYERS="2", DUTCH_START_DELAY="15"),
                stdout=srv_full_stream, stderr=subprocess.STDOUT,
            )
            processes.append(srv_full)
            dl = time.monotonic() + 10
            while "DUTCH_WEBSOCKET_READY=" not in srv_full_log.read_text():
                if srv_full.poll() is not None or time.monotonic() > dl:
                    raise RuntimeError(f"Full-room server failed: {srv_full_log.read_text()}")
                time.sleep(0.05)

        def spawn_full(tag, role, name, room_code="", code_file=None, expect=""):
            lp = logs / f"{tag}.log"
            st = lp.open("w")
            streams.append(st)
            cmd = [godot, "--headless", "--path", str(project), "res://server/tests/multiroom_client.tscn", "--", f"--room={full_endpoint}", f"--role={role}", f"--name={name}"]
            if room_code:
                cmd.append(f"--code={room_code}")
            if code_file is not None:
                cmd.append(f"--code-file={code_file}")
            if expect:
                cmd.append(f"--expect={expect}")
            p = subprocess.Popen(cmd, stdout=st, stderr=subprocess.STDOUT)
            processes.append(p)
            return p, lp

        cf = logs / "full.code"
        f1, f1_log = spawn_full("f1", "room_c_leader", "F1", code_file=cf)
        full_code = wait_code(f1, f1_log, cf)
        f2, _ = spawn_full("f2", "room_c_member", "F2", room_code=full_code)
        f3, _ = spawn_full("f3", "room_c_member", "F3", room_code=full_code)
        f4, _ = spawn_full("f4", "room_c_member", "F4", room_code=full_code)
        # Wait until all 4 clients have joined before testing the 5th client.
        roster_deadline = time.monotonic() + 10
        while "DUTCH_TEST_ROSTER=4" not in f1_log.read_text():
            if f1.poll() is not None or time.monotonic() > roster_deadline:
                raise RuntimeError(f"Four clients did not join the waiting room: {f1_log.read_text()}")
            time.sleep(0.02)
        f5, f5_log = spawn_full("f5", "probe_full", "F5", room_code=full_code, expect="is full")
        rc5 = f5.wait(timeout=15)
        c5 = f5_log.read_text()
        if rc5 != 0 or "PASS:" not in c5 or "SCRIPT ERROR:" in c5:
            raise RuntimeError(f"Full-room probe failed: {c5}")

        print("PASS: concurrent rooms, strict isolation, unknown/full/started/bogus-token errors, rematch token rotation, and room cleanup", flush=True)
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
    parser.add_argument("--project", required=True, type=Path)
    parser.add_argument("--endpoint", choices=["wss://maestriisigma.ro"], help="Test the managed production service")
    arguments = parser.parse_args()
    run(arguments.godot, arguments.project, arguments.endpoint)
