#!/usr/bin/env python3
"""Upload a committed Dutch revision and run its NixOS setup script."""
import argparse
from pathlib import Path
import re
import shlex
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
SOURCES = (
    "nix", "server", "deploy/setup.sh",
    "game_manager.gd", "network_manager.gd", "settings_manager.gd",
    "card_data.gd", "deck_manager.gd", "ability_manager.gd",
    "assets/music/main_menu.mp3", "assets/music/game_music.wav",
    "assets/sfx/card_flip.mp3", "assets/sfx/beer_drink.mp3", "assets/sfx/chicken.mp3",
    "webrtc/webrtc.gdextension",
    "webrtc/lib/libwebrtc_native.linux.template_debug.x86_64.so",
    "webrtc/LICENSE.*",
)


def target(value):
    if not re.fullmatch(r"[A-Za-z0-9_@.\[\]:%-]+", value) or value.startswith("-"):
        raise argparse.ArgumentTypeError("Use an SSH alias or user@host, without options or whitespace")
    return value


def archive_release(root, revision, output):
    commit = subprocess.check_output(
        ["git", "-C", str(root), "rev-parse", "--verify", "--end-of-options", revision + "^{commit}"],
        text=True,
    ).strip()
    for required in ("deploy/setup.sh", "nix/deployment.nix", "nix/nixpkgs.nix"):
        subprocess.run(["git", "-C", str(root), "cat-file", "-e", commit + ":" + required], check=True)
    subprocess.run(["git", "-C", str(root), "archive", "--format=tar", "--output=" + str(output),
                    commit, "--", *SOURCES], check=True)
    return commit


def remote_command(commit):
    # The source comes from git archive, not the working tree or private host files.
    script = (
        "set -eu; test ! -L /srv/dutch; mkdir -p /srv/dutch; "
        "tar --extract --recursive-unlink --file=- --no-same-owner --directory=/srv/dutch; "
        "printf '%s\\n' " + shlex.quote(commit) + " > /srv/dutch/REVISION; "
        "exec bash /srv/dutch/deploy/setup.sh"
    )
    return "sudo -n sh -c " + shlex.quote(script)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("target", type=target, help="Your configured SSH alias or user@host")
    parser.add_argument("--revision", default="HEAD", help="Committed revision to deploy (default: HEAD)")
    args = parser.parse_args()
    try:
        with tempfile.TemporaryDirectory(prefix="dutch-upload-") as temporary:
            packet = Path(temporary) / "source.tar"
            commit = archive_release(ROOT, args.revision, packet)
            print("Deploying " + commit, flush=True)
            with packet.open("rb") as stream:
                subprocess.run(["ssh", "-o", "BatchMode=yes", "--", args.target,
                                remote_command(commit)], stdin=stream, check=True)
    except (OSError, ValueError, subprocess.CalledProcessError) as error:
        parser.exit(1, "Deployment stopped: " + str(error) +
                    "\nCheck SSH/sudo access and that the selected commit contains the deployment scripts.\n")


if __name__ == "__main__":
    main()
