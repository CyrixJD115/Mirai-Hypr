"""Install user files with a reversible, per-file atomic switch."""

from contextlib import ExitStack, contextmanager
from dataclasses import dataclass
from datetime import datetime, timezone
import fcntl
import hashlib
import json
import os
from pathlib import Path
import re
import stat
from tempfile import TemporaryDirectory


@dataclass(frozen=True)
class File:
    content: bytes
    mode: int = 0o644

    @property
    def signature(self):
        return f"{self.mode:o}-{hashlib.sha256(self.content).hexdigest()}"


def read(path, link=False):
    """The only symlink we manage is the relative current release pointer."""
    if path.is_symlink():
        if link and re.fullmatch(r"releases/[0-9a-f]{64}", os.readlink(path)):
            return File(os.fsencode(os.readlink(path)), 0)
        raise ValueError(f"Refusing to replace symlink {path}")
    if not path.exists():
        return None
    if link or not path.is_file():
        raise ValueError(f"Unexpected file at {path}")
    return File(path.read_bytes(), stat.S_IMODE(path.stat().st_mode) & 0o777)


def signature(item):
    return item.signature if item is not None else None


@contextmanager
def locked(state):
    state.mkdir(mode=0o700, parents=True, exist_ok=True)
    with (state / "install.lock").open("a") as lock:
        try:
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError:
            raise ValueError("Another Mirai installer is running.") from None
        yield


def snapshot(paths, keys):
    return {key: signature(read(paths[key], key == "current")) for key in keys}


def commit(paths, files, expected, finish):
    """Stage all writes on their destination filesystems before switching any."""
    with ExitStack() as stack:
        staged = {}
        for key, item in files.items():
            path = paths[key]
            path.parent.mkdir(parents=True, exist_ok=True)
            temp = Path(stack.enter_context(TemporaryDirectory(dir=path.parent)))
            if item is not None:
                if item.mode:
                    (temp / "new").write_bytes(item.content)
                    (temp / "new").chmod(item.mode)
                else:
                    (temp / "new").symlink_to(os.fsdecode(item.content))
                if read(temp / "new", key == "current") != item:
                    raise ValueError(f"Staging verification failed for {path}")
            staged[key] = temp

        done = []
        try:
            for key, temp in staged.items():
                path = paths[key]
                if signature(read(path, key == "current")) != expected[key]:
                    raise ValueError(f"File changed during installation. Check {path}")
                if expected[key] is not None:
                    os.link(path, temp / "old", follow_symlinks=False)
                if files[key] is None:
                    path.unlink()
                else:
                    os.replace(temp / "new", path)
                done.append(key)
            finish()
        except BaseException:
            for key in reversed(done):
                if expected[key] is None:
                    paths[key].unlink()
                else:
                    os.replace(staged[key] / "old", paths[key])
            raise


def install(paths, files, expected, backups):
    changed = {k: v for k, v in files.items() if v.signature != expected[k]}
    # Preserve a manually enabled capture capability on an unchanged helper.
    if "skulk-sniff" in changed and expected["skulk-sniff"] is not None:
        if expected["skulk-sniff"].split("-")[1] == changed["skulk-sniff"].signature.split("-")[1]:
            del changed["skulk-sniff"]
    if not changed:
        return None
    name = datetime.now(timezone.utc).strftime("%Y%m%dT%H%M%S.%fZ")
    directory = backups / name
    directory.mkdir(mode=0o700, parents=True)
    journal = {}
    for key, item in changed.items():
        path = paths[key]
        old = read(path, key == "current")
        if signature(old) != expected[key]:
            raise ValueError(f"Changed since review. Check {path}")
        if old is not None:
            (directory / key).write_bytes(old.content)
        journal[key] = dict(path=str(path), before=expected[key], after=item.signature)
    pending = directory / "pending.json"
    pending.write_text(json.dumps(journal, indent=2) + "\n")
    commit(paths, changed, expected, lambda: pending.rename(directory / "installed.json"))
    return name


def restore(paths, backups, name, apply=False):
    if name == "latest":
        found = sorted(backups.glob("*/installed.json"))
        if not found:
            raise ValueError("No unrestored Mirai backups found.")
        name = found[-1].parent.name
    if not re.fullmatch(r"\d{8}T\d{6}\.\d{6}Z", name):
        raise ValueError("Use a backup ID or 'latest'.")
    directory = backups / name
    manifest = directory / "installed.json"
    journal = json.loads(manifest.read_text())
    files, expected = {}, {}
    for key, record in journal.items():
        if key not in paths or str(paths[key]) != record["path"]:
            raise ValueError("This backup belongs to a different profile.")
        path = paths[key]
        expected[key] = record["after"]
        if signature(read(path, key == "current")) != expected[key]:
            raise ValueError(f"Edited since install. Resolve changes first in {path}")
        before = record["before"]
        files[key] = None
        if before is not None:
            mode = int(before.split("-")[0], 8)
            old = File((directory / key).read_bytes(), mode)
            if old.signature != before or not 0 <= mode <= 0o777 or (mode == 0) != (key == "current"):
                raise ValueError(f"Invalid backup for {path}")
            if key == "current":
                target = os.fsdecode(old.content)
                if not re.fullmatch(r"releases/[0-9a-f]{64}", target) or not (path.parent / target / "shell/shell.qml").is_file():
                    raise ValueError("Previous desktop release is unavailable.")
            files[key] = old
    if apply:
        commit(paths, files, expected, lambda: manifest.rename(directory / "restored.json"))
    return name, list(files)
