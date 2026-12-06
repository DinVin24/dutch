#!/usr/bin/env python3
"""Stage a small standalone Godot project for server/protocol testing."""

import argparse
import pathlib
import shutil

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("--output", type=pathlib.Path, required=True)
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
    "server/dedicated_server.gd", "server/dedicated_server.tscn", "server/room_session.gd",
)
for relative in (*scripts, *resources):
    target = output / relative
    target.parent.mkdir(parents=True, exist_ok=True)
    shutil.copy2(root / relative, target)
shutil.copy2(root / "server/project.godot", output / "project.godot")
tests = root / "server/tests"
if tests.exists():
    shutil.copytree(tests, output / "server/tests", ignore=shutil.ignore_patterns("verify_unknown_render.*", "lobby_flow_client.*", "__pycache__"))
print(output)
