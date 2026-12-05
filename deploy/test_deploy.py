"""Small checks for the upload script; never connects to a server."""
import argparse
import importlib.util
import io
from pathlib import Path
import subprocess
import tarfile
import tempfile
import unittest

spec = importlib.util.spec_from_file_location("upload", Path(__file__).with_name("deploy.py"))
upload = importlib.util.module_from_spec(spec)
spec.loader.exec_module(upload)


class UploadTests(unittest.TestCase):
    def test_ssh_target_is_not_an_option_or_shell_command(self):
        self.assertEqual(upload.target("maintainer@game.example"), "maintainer@game.example")
        for value in ("-oProxyCommand=anything", "host; command", "host\ncommand", ""):
            with self.assertRaises(argparse.ArgumentTypeError):
                upload.target(value)

    def test_archive_uses_committed_source_only(self):
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            def git(*args, data=None):
                return subprocess.check_output(["git", "-C", str(root), *args], input=data).decode().strip()
            git("init", "--quiet")
            names = []
            for name in upload.SOURCES:
                if name == "nix":
                    names.extend(("nix/deployment.nix", "nix/nixpkgs.nix"))
                elif name == "server":
                    names.append("server/project.godot")
                else:
                    names.append(name.replace("*", "fixture"))
            for name in names:
                path = root / name
                path.parent.mkdir(parents=True, exist_ok=True)
                path.write_bytes(b"committed\n")
            git("add", ".")
            tree = git("write-tree")
            # Fixture object data; no real repository or Git identity is changed.
            commit_data = (f"tree {tree}\nauthor Fixture <fixture@example.invalid> 1 +0000\n"
                           "committer Fixture <fixture@example.invalid> 1 +0000\n\nfixture\n").encode()
            commit = git("hash-object", "-t", "commit", "-w", "--stdin", data=commit_data)
            git("update-ref", "HEAD", commit)
            (root / "game_manager.gd").write_bytes(b"dirty change\n")
            (root / "private.key").write_bytes(b"untracked fixture\n")
            packet = root / "upload.tar"
            self.assertEqual(upload.archive_release(root, "HEAD", packet), commit)
            with tarfile.open(fileobj=io.BytesIO(packet.read_bytes())) as archive:
                self.assertEqual(archive.extractfile("game_manager.gd").read(), b"committed\n")
                self.assertNotIn("private.key", archive.getnames())
                self.assertFalse(any(name.startswith(".git/") for name in archive.getnames()))


if __name__ == "__main__":
    unittest.main()
