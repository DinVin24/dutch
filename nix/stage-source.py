#!/usr/bin/env python3
"""Stage a small standalone Godot project for server/compatibility testing."""

import argparse
import pathlib
import shutil
import subprocess
import sys

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("--output", type=pathlib.Path, required=True)
parser.add_argument("--revision", help="Use these original gameplay/RPC scripts for a compatibility client")
parser.add_argument("--platform", choices=("macos", "linux"), default="macos" if sys.platform == "darwin" else "linux")
args = parser.parse_args()
root = pathlib.Path(__file__).resolve().parents[1]
output = args.output.resolve()
if output.exists() and any(output.iterdir()):
    parser.error("--output must be an empty directory")
output.mkdir(parents=True, exist_ok=True)

scripts = ("game_manager.gd", "network_manager.gd", "settings_manager.gd", "card_data.gd", "deck_manager.gd", "ability_manager.gd")
resources = (
    "assets/music/main_menu.mp3", "assets/music/game_music.wav",
    "assets/sfx/card_flip.mp3", "assets/sfx/beer_drink.mp3", "assets/sfx/chicken.mp3",
    "webrtc/webrtc.gdextension", "server/dedicated_server.gd", "server/dedicated_server.tscn",
)
for relative in (*scripts, *resources):
    target = output / relative
    target.parent.mkdir(parents=True, exist_ok=True)
    if args.revision and relative in scripts:
        target.write_bytes(subprocess.check_output(["git", "show", f"{args.revision}:{relative}"], cwd=root))
    else:
        shutil.copy2(root / relative, target)
shutil.copy2(root / "server/project.godot", output / "project.godot")
tests = root / "server/tests"
if tests.exists():
    shutil.copytree(tests, output / "server/tests")
if args.platform == "macos":
    name = "libwebrtc_native.macos.template_debug.universal.framework"
    shutil.copytree(root / "webrtc/lib" / name, output / "webrtc/lib" / name)
else:
    target = output / "webrtc/lib/libwebrtc_native.linux.template_debug.x86_64.so"
    target.parent.mkdir(parents=True, exist_ok=True)
    shutil.copy2(root / "webrtc/lib" / target.name, target)
print(output)
