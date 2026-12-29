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
from unittest.mock import patch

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
            for name in den lupus-guard pawprint fyzen-explorer skulk skulkd skulk-sniff; do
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

        def menu(settings, rows=26, **extra):
            prefs.write_text(json.dumps(settings))
            master, slave = pty.openpty()
            try:
                termios.tcsetwinsize(slave, (rows, 80))
                with subprocess.Popen([ROOT / "install.sh"], stdin=slave, stdout=slave, stderr=slave,
                                      env=self.env | dict(TERM="xterm-256color") | extra) as process:
                    os.write(master, b"1\nn\nn\n")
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

        self.assertIn(b"\033[5A", menu({}))
        still = menu({"motion": False})
        self.assertIn(b"\033[38;2;", still)
        self.assertNotIn(b"\033[5A", still)
        self.assertNotIn(b"\033", menu({"hologram": False}))
        self.assertNotIn(b"\033", menu({}, NO_COLOR="1"))
        self.assertIn(b"1 Desktop", menu({}, rows=9))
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
