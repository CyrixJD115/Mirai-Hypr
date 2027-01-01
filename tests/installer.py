#!/usr/bin/env python3
"""Run as an ordinary Arch user. Only fake pacman, sudo and Cargo are on PATH."""

import json
import os
import pty
import select
from pathlib import Path
import subprocess
import sys
from tempfile import TemporaryDirectory
import termios
import unittest
from unittest.mock import MagicMock, patch

ROOT = Path(__file__).resolve().parents[1]
sys.dont_write_bytecode = True
sys.path.insert(0, str(ROOT / "installer"))
import deploy
import mirai
import payload


class Installer(unittest.TestCase):
    def setUp(self):
        (ROOT / "build").mkdir(exist_ok=True)
        temporary = TemporaryDirectory(dir=ROOT / "build")
        self.addCleanup(temporary.cleanup)
        self.base = Path(temporary.name)
        self.home = self.base / "Test Profile"
        self.tools = self.base / "tools"
        self.tools.mkdir()
        self.home.mkdir()
        self.bin = self.home / ".local/bin"
        self.data = self.home / "data"
        self.config = self.home / "config"
        self.state = self.home / "state/mirai-hypr"
        self.lua = self.config / "hypr/hyprland.lua"
        self.current = self.data / "mirai-hypr/current"
        self.env = dict(HOME=str(self.home), PATH=str(self.tools), XDG_CONFIG_HOME=str(self.config),
                        XDG_DATA_HOME=str(self.data), XDG_STATE_HOME=str(self.state.parent),
                        LANG="C.UTF-8", LOG=str(self.base / "commands"))
        for tool in ("bash", "dirname", "git", "python3"):
            (self.tools / tool).symlink_to("/usr/bin/" + tool)
        for name in ("Hyprland", "qs", "g++", "pkg-config", "qmake6"):
            (self.tools / name).symlink_to("/usr/bin/true")
        self.stub("rustc", "echo 'rustc 1.91.0'")
        self.stub("pacman", """
            echo "pacman $*" >> "$LOG"
            [ "$1" = -T ] || exit 9
            if [ -n "$MISSING" ] && [ ! -e "$LOG.upgraded" ]; then
                echo "$MISSING"
                exit 127
            fi
        """)
        self.stub("sudo", """
            echo "sudo $*" >> "$LOG"
            [ "$*" = "pacman -Syu --needed libvterm" ] || exit 8
            : > "$LOG.upgraded"
        """)
        self.stub("cargo", """
            if [ "$1" = --version ]; then echo 'cargo 1.91.0'; exit; fi
            echo "cargo $*" >> "$LOG"
            if [ -n "$FAIL" ]; then exit 3; fi
            for name in den mirai-den lupus-guard pawprint fyzen-explorer skulk skulkd skulk-sniff; do
                if [ "$name" = "$OMIT" ]; then continue; fi
                file="$LOG.$name"
                echo "$name $BUILD" > "$file"
                /usr/bin/chmod +x "$file"
                printf '{"reason":"compiler-artifact","target":{"kind":["bin"],"name":"%s"},"executable":"%s"}\\n' "$name" "$file"
            done
        """)

    def stub(self, name, script):
        target = self.tools / name
        target.write_text("#!/bin/sh\n" + script)
        target.chmod(0o755)

    def cli(self, *args, ok=True, wrapper="install.sh", **extra):
        result = subprocess.run([ROOT / wrapper, *args], env=self.env | extra, stdin=subprocess.DEVNULL,
                                stderr=subprocess.STDOUT, stdout=subprocess.PIPE, text=True, timeout=40)
        self.assertEqual(result.returncode == 0, ok, result.stdout)
        self.assertNotIn("Traceback", result.stdout)
        self.assertNotIn("\033", result.stdout)
        return result.stdout

    def log(self):
        return (self.base / "commands").read_text()

    def test_arch_alone(self):
        for system, release in (("Linux", {"ID": "other", "ID_LIKE": "arch"}), ("Darwin", {"ID": "arch"})):
            with patch("platform.system", return_value=system), patch("platform.freedesktop_os_release", return_value=release):
                self.assertRaisesRegex(ValueError, "Arch Linux", mirai.require_arch)
        with patch("os.geteuid", return_value=0):
            self.assertRaisesRegex(ValueError, "without sudo", mirai.require_arch)
        with patch("pathlib.Path.exists", return_value=True):
            self.assertRaisesRegex(ValueError, "Live media", mirai.require_arch)

    def test_preview_check_and_noninteractive(self):
        self.cli("--check")
        self.cli("--dry-run", "--autostart", "--packages", "--yes", MISSING="libvterm>=0.3")
        self.cli("--upgrade", "--yes", ok=False)
        self.cli("--apps-only", "--autostart", ok=False)
        self.cli("--desktop", ok=False)
        self.assertNotIn("sudo ", self.log())
        self.assertNotIn("cargo build", self.log())
        self.assertFalse(list(self.home.iterdir()))

    def test_guided_preview_and_accessibility(self):
        prefs = self.config / "furarchy/hypr-shell.json"
        prefs.parent.mkdir(parents=True)

        def menu(settings, rows=26, typed=b"1\nn\n\n", **extra):
            prefs.write_text(json.dumps(settings))
            master, slave = pty.openpty()
            try:
                termios.tcsetwinsize(slave, (rows, 80))
                with subprocess.Popen([ROOT / "install.sh"], stdin=slave, stdout=slave, stderr=slave,
                                      env=self.env | dict(TERM="xterm-256color") | extra) as process:
                    os.write(master, typed)
                    data = b""
                    while b"Cancelled." not in data:
                        if not select.select([master], [], [], 5)[0]:
                            process.kill()
                            self.fail(data[-500:])
                        data += os.read(master, 4096)
                    self.assertEqual(process.wait(timeout=5), 0)
                    return data
            finally:
                os.close(slave)
                os.close(master)

        # Keys act at once: choose, leave the startup out, go on, and say no.
        keys = b"11\nn\n"
        moved = menu({}, typed=keys)
        self.assertIn(b"\033[7A", moved)
        self.assertIn(b"Keep Hyprland settings", moved)
        still = menu({"motion": False}, typed=keys)
        self.assertIn(b"\033[38;2;", still)
        self.assertNotIn(b"\033[7A\033", still)
        self.assertIn(b"Cancelled", menu({"motion": False}, typed=b"\033[A\033[B\nq"))
        self.assertIn(b"Create starter at", menu({"motion": False}, typed=b"\n\033[B\nn\n"))
        self.assertNotIn(b"\033", menu({"hologram": False}))
        self.assertNotIn(b"\033", menu({}, NO_COLOR="1"))
        self.assertIn(b"1 Everything", menu({}, rows=9))
        self.assertFalse(self.state.exists())
        self.assertFalse(self.lua.exists())

    def test_packages_are_separate(self):
        missing = {"MISSING": "libvterm>=0.3"}
        self.cli("--check", ok=False, **missing)
        self.cli("--yes", ok=False, **missing)
        self.assertNotIn("sudo ", self.log())
        self.cli("--apps-only", "--packages", "--yes", **missing)
        self.assertEqual(self.log().count("sudo pacman -Syu --needed libvterm\n"), 1)
        self.assertEqual(self.log().count("cargo build --release --locked --workspace"), 1)

    def test_everything_at_once(self):
        self.stub("claude", "exit 0")
        plan = self.cli("--all", "--dry-run", MISSING="playerctl")
        self.assertIn("--needed playerctl", plan)
        self.assertNotIn("sudo ", self.log())
        # What is optional is mentioned, and stops nothing.
        self.assertIn("Ready. No changes made.", self.cli("--check", MISSING="playerctl"))
        self.assertIn("libappimage (--extras)", self.cli("--check", MISSING="libappimage"))
        self.cli("--desktop", "--yes", MISSING="playerctl", ok=True)
        self.assertNotIn("sudo ", self.log())
        self.cli("--apps-only", "--all", ok=False)
        told = self.cli("--all", "--agents", "--yes", MISSING="libvterm>=0.3")
        self.assertEqual(self.log().count("sudo pacman -Syu --needed libvterm\n"), 1)
        self.assertIn("Claude Code", told)
        self.assertEqual(self.lua.read_bytes().count(payload.START), 1)

    def test_one_line_from_the_net(self):
        origin, home = self.base / "origin", self.data / "mirai-hypr/source"
        git = lambda *a, at=origin: subprocess.run(["git", "-c", "user.name=t", "-c", "user.email=t@t", "-C", str(at), *a], check=True, stdout=subprocess.PIPE, text=True).stdout
        origin.mkdir()
        git("init", "-qb", "main")
        def release(words):
            (origin / "install.sh").write_text(f'#!/bin/sh\necho "{words} $*"\n')
            (origin / "install.sh").chmod(0o755)
            git("add", "-A")
            git("commit", "-qm", words)
        release("first")
        for tool in ("mkdir", "id"):
            (self.tools / tool).symlink_to("/usr/bin/" + tool)

        def get(ok=True, **extra):
            with open(ROOT / "get.sh") as script: # as from curl, with arguments
                done = subprocess.run(["bash", "-s", "--", "--check"], stdin=script, env=self.env | dict(MIRAI_REPO=str(origin)) | extra, text=True,
                                      stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=40, start_new_session=True)
            self.assertEqual(done.returncode == 0, ok, done.stdout)
            return done.stdout
        self.assertIn("first --check", get())
        release("second")
        self.assertIn("second --check", get())
        (home / "install.sh").write_text("# mine")
        self.assertIn("changes of your own", get(ok=False))
        self.assertEqual((home / "install.sh").read_text(), "# mine")
        git("checkout", "-q", ".", at=home)
        git("remote", "set-url", "origin", "https://example.org/other", at=home)
        self.assertIn("another", get(ok=False))
        self.assertIn("pacman -Syu --needed", get(ok=False, PATH=str(self.no_git())))
        self.assertNotIn("sudo ", self.log() if (self.base / "commands").exists() else "")

    def test_others_come_from_their_repositories(self):
        theirs, ours, home = (self.base / name for name in ("fyzen", "mirai", "clone"))
        env = {f"GIT_CONFIG_{k}": v for k, v in dict(COUNT="1", KEY_0="protocol.file.allow", VALUE_0="always").items()}
        env |= {f"GIT_{who}_{what}": "t@t" for who in ("AUTHOR", "COMMITTER") for what in ("NAME", "EMAIL")}
        git = lambda at, *a: subprocess.run(["git", "-C", str(at), *a], check=True, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True).stdout.strip()
        def release(words):
            (theirs / "Cargo.toml").write_text(words)
            git(theirs, "add", "-A")
            git(theirs, "commit", "-qm", words)
        with patch.dict(os.environ, env), patch.object(payload, "ROOT", home), patch.dict(payload.OTHERS, {payload.FYZEN: "Fyzen Explorer"}, clear=True):
            for at in (theirs, ours):
                at.mkdir()
                git(at, "init", "-qb", "main")
            release("first")
            git(ours, "submodule", "add", "-q", theirs.as_uri(), payload.FYZEN)
            git(ours, "commit", "-qm", "first")
            self.assertRaisesRegex(ValueError, "git clone", payload.wanted)
            git(self.base, "clone", "-q", ours.as_uri(), str(home))
            here, ui = home / payload.FYZEN, MagicMock()
            self.assertTrue(payload.wanted())
            payload.fetch(ui)
            self.assertFalse(payload.wanted())
            self.assertEqual((here / "Cargo.toml").read_text(), "first")
            release("second")
            git(ours / payload.FYZEN, "pull", "-q")
            git(ours, "commit", "-qam", "second")
            git(home, "pull", "-q", "--ff-only")
            self.assertTrue(payload.wanted())
            # Edits of the user stop it, and one who works on a branch is left alone.
            (here / "Cargo.toml").write_text("mine")
            self.assertRaisesRegex(ValueError, "Could not fetch", payload.fetch, ui)
            self.assertEqual((here / "Cargo.toml").read_text(), "mine")
            git(here, "checkout", "-q", ".")
            git(here, "checkout", "-qb", "work")
            self.assertFalse(payload.wanted())
            git(here, "checkout", "-q", "--detach")
            payload.fetch(ui)
            self.assertFalse(payload.wanted())
            self.assertEqual((here / "Cargo.toml").read_text(), "second")

    def test_plan_of_a_fresh_clone(self):
        # Nothing of Fyzen is there yet, and looking does not fetch it.
        clone = self.base / "clone"
        subprocess.run(["git", "clone", "-q", "--depth", "1", ROOT.as_uri(), str(clone)], check=True)
        for path in (ROOT / "installer").glob("*.py"):
            (clone / "installer" / path.name).write_bytes(path.read_bytes())
        for option in ("--check", "--dry-run"):
            done = subprocess.run([clone / "install.sh", "--desktop", option], env=self.env, stdin=subprocess.DEVNULL,
                                  stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, timeout=40)
            self.assertEqual(done.returncode, 0, done.stdout)
            self.assertIn("Fyzen Explorer and Rt, from their own repositories", done.stdout)
        for path in payload.OTHERS:
            self.assertEqual(list((clone / path).iterdir()), [])

    def no_git(self):
        bare = self.base / "bare"
        bare.mkdir()
        for tool in self.tools.iterdir():
            if tool.name != "git":
                (bare / tool.name).symlink_to(tool)
        return bare

    def test_apps_only_and_failed_build(self):
        self.cli("--apps-only", "--yes", ok=False, FAIL="yes")
        self.cli("--apps-only", "--yes", ok=False, OMIT="den")
        self.assertFalse(self.bin.exists())
        unit = self.config / "systemd/user/skulkd.service"
        unit.parent.mkdir(parents=True)
        unit.write_text("# custom service")
        self.cli(wrapper="apps/install.sh")
        self.assertEqual(unit.read_text(), "# custom service")
        self.assertNotIn("hyprland", self.log())
        self.assertFalse(self.current.exists())
        self.assertFalse(self.lua.exists())
        self.assertFalse((self.bin / "mirai-hypr").exists())
        self.assertEqual(set(f.name for f in self.bin.iterdir()), set(payload.BINS))
        fyzen = (self.data / "applications/org.furarchy.FyzenExplorer.desktop").read_text()
        self.assertIn(f'Exec="{self.bin}/fyzen-explorer" -- %U', fyzen)
        den = (self.data / "applications/org.mirai.Den.desktop").read_text()
        self.assertIn(f'Exec="{self.bin}/mirai-den"', den)
        self.assertTrue((self.data / "icons/hicolor/scalable/apps/org.mirai.Den.svg").is_file())
        # The window from before is there for whoever asks, not in the menu beside the new one.
        legacy = (self.data / "applications/den.desktop").read_text()
        self.assertIn(f'Exec="{self.bin}/den" legacy\n', legacy)
        self.assertIn("NoDisplay=true", legacy)
        pawprint = (self.data / "applications/pawprint.desktop").read_text()
        self.assertIn(f'Exec="{self.bin}/pawprint" home\n', pawprint)
        self.assertNotIn("NoDisplay", pawprint)

    def test_existing_config_upgrade_and_recovery(self):
        self.lua.parent.mkdir(parents=True)
        original = b"-- a personal file without a final newline"
        self.lua.write_bytes(original)
        mine = self.config / "furarchy/hypr-shell.json"
        mine.parent.mkdir()
        mine.write_text('{"theme":"my-pack","motion":false}')
        self.cli("--desktop", "--yes", "--autostart")
        self.assertTrue(self.lua.read_bytes().startswith(original))
        self.assertTrue((self.current / "shell/shell.qml").is_file())
        self.assertTrue((self.current / "plugins/vortex/plugin.json").is_file())
        self.assertTrue((self.current / "skills/mirai/SKILL.md").is_file())
        sniff = self.bin / "skulk-sniff"
        inode = sniff.stat().st_ino
        self.assertIn("ALREADY UP TO DATE", self.cli("--upgrade", "--autostart", "--yes"))
        self.assertEqual(sniff.stat().st_ino, inode)
        self.assertEqual(self.lua.read_bytes().count(payload.START), 1)
        self.assertEqual(len(list((self.state / "backups").iterdir())), 1)
        self.cli("--upgrade", "--yes", BUILD="second")
        self.assertEqual(sniff.read_text(), "skulk-sniff second\n")
        self.cli("--restore", "latest", "--dry-run")
        self.assertEqual(sniff.read_text(), "skulk-sniff second\n")
        self.cli("--restore", "latest", "--yes")
        self.assertEqual(sniff.read_text(), "skulk-sniff \n")
        installed = self.lua.read_bytes()
        self.lua.write_bytes(installed + b"-- user edit\n")
        self.cli("--restore", "latest", "--yes", ok=False)
        self.assertTrue(sniff.exists())
        self.lua.write_bytes(installed)
        self.cli("--restore", "latest", "--yes")
        self.assertEqual(self.lua.read_bytes(), original)
        self.assertFalse(self.current.is_symlink())
        self.assertFalse(sniff.exists())
        self.assertEqual(json.loads(mine.read_text())["theme"], "my-pack")

    def test_starter_profile_survives_upgrade(self):
        self.cli("--desktop", "--yes", "--autostart")
        initial = self.lua.read_bytes()
        self.assertIn(b"furarchy:themes", initial)
        self.assertEqual(initial.count(payload.START), 1)
        self.assertIn("ALREADY UP TO DATE", self.cli("--upgrade", "--yes", "--autostart"))
        self.assertEqual(self.lua.read_bytes(), initial)

    def test_conflicting_startup_and_symlinks(self):
        self.lua.parent.mkdir(parents=True)
        self.lua.write_text('hl.exec_cmd("qs -p /custom")\n')
        self.cli("--yes", "--autostart", ok=False)
        self.lua.rename(self.lua.with_suffix(".conf"))
        self.cli("--yes", "--autostart", ok=False)
        self.lua.symlink_to(self.lua.with_suffix(".conf"))
        self.cli("--yes", "--autostart", ok=False)
        self.cli("--desktop", "--yes")
        self.assertEqual(self.lua.read_text(), 'hl.exec_cmd("qs -p /custom")\n')

    def test_release_switch_and_restore(self):
        paths = {"current": self.current}
        for body in (b"first", b"second"):
            entries = {"shell/shell.qml": deploy.File(body)}
            link = payload.publish_release(self.current, entries)
            deploy.install(paths, {"current": link}, deploy.snapshot(paths, paths), self.state)
            self.assertEqual((self.current / "shell/shell.qml").read_bytes(), body)
        deploy.restore(paths, self.state, "latest", apply=True)
        self.assertEqual((self.current / "shell/shell.qml").read_bytes(), b"first")

    def test_partial_failure_rolls_back(self):
        paths = {"den": self.home / "den", "other": self.home / "other"}
        paths["den"].write_bytes(b"previous")
        before = deploy.snapshot(paths, paths)
        new = dict.fromkeys(paths, deploy.File(b"new"))
        replace = os.replace

        def interrupted(src, dst):
            if dst == paths["other"]:
                raise OSError("injected write failure")
            replace(src, dst)

        with patch("deploy.os.replace", interrupted):
            self.assertRaises(OSError, deploy.install, paths, new, before, self.state)
        self.assertEqual(before, deploy.snapshot(paths, paths))
        paths["den"].write_bytes(b"concurrent edit")
        self.assertRaises(ValueError, deploy.install, paths, new, before, self.state)
        self.assertEqual(paths["den"].read_bytes(), b"concurrent edit")


if __name__ == "__main__":
    unittest.main(verbosity=2)
