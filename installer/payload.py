"""Build the workspace once and assemble the desktop from tracked sources."""

import hashlib
import json
import os
from pathlib import Path
import re
import shlex
import subprocess
import time
from contextlib import nullcontext
from tempfile import TemporaryDirectory

from deploy import File, read

ROOT = Path(__file__).resolve().parents[1]
APPS = ROOT / "apps"
BINS = ("den", "mirai-den", "lupus-guard", "pawprint", "fyzen-explorer", "skulk", "skulkd", "skulk-sniff")
ENTRIES = {
    "den": ("Mirai Den Legacy", "The window from before Mirai Den", "Settings;", "settings;den;"),
    "lupus-guard": ("Lupus Guard", "Offline 2FA codes", "System;Security;", "2fa;totp;otp;code;authenticator;mfa;"),
    "pawprint": ("Pawprint", "Pictures and films of the screen, and the words in them", "Graphics;", "screenshot;capture;record;screencast;video;annotate;blur;ocr;text;qr;snip;"),
}
# What a launcher starts besides the program itself.
WORDS = {"den": " legacy", "pawprint": " home"}
# The window is there, but nobody has to see it in a menu.
QUIET = ("den",)
# From repositories of their own, as submodules here.
FYZEN, RT = "apps/fyzen-explorer", "apps/rt"
OTHERS = {FYZEN: "Fyzen Explorer", RT: "Rt"}
# Program, the id of its window, its folder and its icon.
NATIVE = {
    "mirai-den": ("org.mirai.Den", "apps/mirai", "shell/assets/mirai-mark.svg"),
    "fyzen-explorer": ("org.furarchy.FyzenExplorer", FYZEN, FYZEN + "/assets/org.furarchy.FyzenExplorer.svg"),
    "skulk": ("org.furarchy.Skulk", "apps/skulk", "apps/skulk/assets/org.furarchy.Skulk.svg"),
}
STARTER = b"-- Mirai starter for a new Hyprland profile."
START = b"""-- BEGIN Mirai-Hypr
hl.on("hyprland.start", function()
    hl.exec_cmd('"$HOME/.local/bin/mirai-hypr"')
end)
-- END Mirai-Hypr
"""


def xdg(key, fallback):
    value = Path(os.environ.get("XDG_" + key + "_HOME") or Path.home() / fallback)
    if not value.is_absolute() or any(ord(c) < 32 for c in str(value)):
        raise ValueError(f"Use an absolute path for XDG_{key}_HOME.")
    return value


def destinations():
    home = Path.home()
    if not home.is_absolute() or ":" in str(home) or any(ord(c) < 32 for c in str(home)):
        raise ValueError("HOME must be absolute and usable on PATH.")
    data, config = xdg("DATA", ".local/share"), xdg("CONFIG", ".config")
    paths = {name: home / ".local/bin" / name for name in BINS}
    for name in (*ENTRIES, *(app_id for app_id, _, _ in NATIVE.values())):
        paths[name + ".desktop"] = data / "applications" / (name + ".desktop")
        size, ext = ("256x256", ".png") if name in ENTRIES else ("scalable", ".svg")
        paths[name + ext] = data / "icons/hicolor" / size / "apps" / (name + ext)
    paths["skulkd.service"] = config / "systemd/user/skulkd.service"
    paths["mirai-hypr"] = home / ".local/bin/mirai-hypr"
    paths["current"] = data / "mirai-hypr/current"
    paths["hyprland.lua"] = config / "hypr/hyprland.lua"
    return paths


def startup(path):
    old = read(path)
    if old is None:
        legacy = path.with_suffix(".conf")
        if legacy.exists() or legacy.is_symlink():
            raise ValueError(f"Existing legacy config at {legacy}. Keep startup manual until you migrate to Lua.")
        return File((ROOT / "installer/hyprland.lua").read_bytes() + b"\n" + START)
    rest = old.content.replace(START, b"", 1)
    if re.search(rb"-- (?:BEGIN|END) Mirai-Hypr", rest):
        raise ValueError(f"Review the modified or repeated startup block in {path}")
    for line in rest.splitlines():
        # Quickshell shortcuts (quickshell:sessionToggle, etc.) are not processes.
        if not line.lstrip().startswith(b"--") and re.search(rb"\b(qs|quickshell|mirai-hypr)\b(?!:)", line, re.I):
            raise ValueError(f"Possible existing shell launch in {path}. Keep startup manual or replace that launch yourself.")
    if rest != old.content:
        return old
    return File(old.content + b"\n\n" + START, old.mode)


def wanted():
    """What the build still needs from other repositories."""
    return [path for path in OTHERS if outdated(path)]


def outdated(path):
    """One on a branch is being worked on and stays as it is."""
    here = ROOT / path
    if not (ROOT / ".git").exists():
        if (here / "Cargo.toml").is_file():
            return False
        raise ValueError(f"Use a git clone, so the installer can fetch {OTHERS[path]}.")
    if not (here / ".git").exists():
        return True
    git = lambda at, *words: subprocess.run(["git", "-C", str(at), *words], stdout=subprocess.PIPE, text=True)
    if git(here, "symbolic-ref", "-q", "HEAD").returncode == 0:
        return False
    recorded = git(ROOT, "ls-files", "-s", "--", path).stdout.split()
    return len(recorded) > 1 and git(here, "rev-parse", "HEAD").stdout.strip() != recorded[1]


def fetch(ui):
    for path in wanted():
        command = ["git", "-C", str(ROOT), "submodule", "update", "--quiet", "--init", "--depth", "1", "--", path]
        if subprocess.run(command).returncode:
            raise ValueError(f"Could not fetch {OTHERS[path]}. Try: {shlex.join(command)}")
        ui.row("Fetched", OTHERS[path])


def build(ui, state):
    """Cargo's own words when it is redirected or plain. Otherwise one line, and a log."""
    binaries = {}
    pretty = ui.color
    log = state / "build.log"
    count, seen, since = state / "build-steps", 0, time.monotonic()
    try:
        total = int(count.read_text())
    except (OSError, ValueError):
        total = (APPS / "Cargo.lock").read_text().count("[[package]]") * 5 // 4
    command = ["cargo", "build", "--release", "--locked", "--workspace",
               "--message-format=json-render-diagnostics"]
    with log.open("wb") if pretty else nullcontext() as errors, subprocess.Popen(command, cwd=APPS, stdout=subprocess.PIPE, stderr=errors) as process:
        for line in process.stdout:
            msg = json.loads(line)
            if pretty and "target" in msg:
                seen += 1
                ui.progress(min(0.99, seen / total), msg["target"]["name"], since)
            if msg["reason"] == "compiler-artifact" and msg["executable"] and "bin" in msg["target"]["kind"]:
                binaries[msg["target"]["name"]] = Path(msg["executable"])
        failed = process.wait()
    if pretty:
        ui.settled()
    if failed:
        if pretty:
            print("\n".join(log.read_text(errors="replace").splitlines()[-30:]))
        raise ValueError("Cargo failed. " + (f"All of it is in {log}" if pretty else "Check the build output above."))
    if pretty:
        count.write_text(str(seen))
        took = int(time.monotonic() - since)
        ui.row("Built", f"{len(BINS)} programs in {took // 60}:{took % 60:02}")
    for name in BINS:
        if name not in binaries or not binaries[name].is_file() or not os.access(binaries[name], os.X_OK):
            raise ValueError(f"Cargo did not produce an executable for {name}.")
    return {name: File(binaries[name].read_bytes(), 0o755) for name in BINS}


def desktop_exec(path):
    # xdg-utils looks up the first word literally. Quote only when required.
    s = str(path)
    if re.fullmatch(r"[a-zA-Z0-9_./+-]+", s):
        return s
    quoted = re.sub(r'["$`\\]', lambda m: "\\" + m[0], s)
    quoted = quoted.replace("\\", "\\\\").replace("%", "%%")
    return ("env -- " if "%" in s else "") + '"' + quoted + '"'


def skulkd():
    return File((APPS / "skulk/skulkd.service").read_bytes())


def launchers(paths):
    """Those of Fyzen come with its submodule, so fetch that first."""
    files = {"skulkd.service": skulkd()}
    for name, (title, description, categories, keywords) in ENTRIES.items():
        files[name + ".png"] = File((APPS / name / "icon.png").read_bytes())
        files[name + ".desktop"] = File((
            f"[Desktop Entry]\nType=Application\nName={title}\nComment={description}\n"
            f"Exec={desktop_exec(paths[name])}{WORDS.get(name, '')}\nIcon={name}\nCategories={categories}\n"
            f"Keywords={keywords}\nStartupWMClass={name}\n" + "NoDisplay=true\n" * (name in QUIET)
        ).encode())
    for name, (app_id, folder, icon) in NATIVE.items():
        files[app_id + ".svg"] = File((ROOT / icon).read_bytes())
        text = (ROOT / folder / (app_id + ".desktop")).read_text()
        files[app_id + ".desktop"] = File(text.replace("Exec=" + name, "Exec=" + desktop_exec(paths[name])).encode())
    return files


def launcher(current):
    return File(('#!/bin/sh\nexport PATH="$HOME/.local/bin:$PATH"\n'
                 f'export FURARCHY_SHELL={shlex.quote(str(current / "shell"))}\n'
                 'exec qs -p "$FURARCHY_SHELL" "$@"\n').encode(), 0o755)


def sources():
    # Never sweep local builds, credentials, custom packs or editor files into a release.
    if not (ROOT / ".git").exists():
        raise ValueError("Use a git clone so the installer can identify tracked desktop files.")
    raw = subprocess.check_output(["git", "ls-files", "-z", "--", "shell", "themes", "plugins", "skills"], cwd=ROOT)
    entries = {}
    for name in raw.decode().split("\0"):
        if not name:
            continue
        path = ROOT / name
        if not path.resolve(strict=True).is_relative_to(ROOT / Path(name).parts[0]) or not path.is_file():
            raise ValueError(f"Invalid desktop asset {name}")
        # Store shared icon aliases as ordinary assets.
        entries[name] = File(path.read_bytes(), 0o755 if path.stat().st_mode & 0o111 else 0o644)
    for required in ("shell/shell.qml", "themes/mirai/theme.json", "plugins/vortex/plugin.json", "skills/mirai/SKILL.md"):
        if required not in entries:
            raise ValueError(f"Missing tracked desktop file {required}")
    return entries


def publish_release(current, entries):
    digest = hashlib.sha256()
    for name, item in sorted(entries.items()):
        digest.update(name.encode() + b"\0" + item.signature.encode())
    target = "releases/" + digest.hexdigest()
    release = current.parent / target
    release.parent.mkdir(parents=True, exist_ok=True)
    if release.is_symlink():
        raise ValueError(f"Unexpected symlink {release}")
    if not release.exists():
        with TemporaryDirectory(dir=release.parent) as temp:
            for name, item in entries.items():
                path = Path(temp) / name
                path.parent.mkdir(parents=True, exist_ok=True)
                path.write_bytes(item.content)
                path.chmod(item.mode)
            os.rename(temp, release)
    for name, item in entries.items():
        if read(release / name) != item:
            raise ValueError(f"Modified release file {release / name}. Save your edits and move this release aside.")
    return File(target.encode(), 0)
