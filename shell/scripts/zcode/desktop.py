"""Opt-in ZCode launcher. Keep Electron's anonymous pipe alive across shell reloads."""
import fcntl
import json
import os
from pathlib import Path
import re
import select
import shutil
import socket
import subprocess
import sys
import time
from urllib.parse import urlsplit


ROOT = Path(os.getenv("FURARCHY_ZCODE_DIR", Path.home() / ".zcode")).absolute()
RUNTIME = Path(os.getenv("XDG_RUNTIME_DIR", f"/run/user/{os.getuid()}"))
SOCKET = (ROOT if "FURARCHY_ZCODE_DIR" in os.environ else RUNTIME) / "furarchy-zcode.sock"
SESSION = re.compile(r"sess_[a-zA-Z0-9_-]{1,100}")
APP = Path.home() / ".local/bin/zcode.AppImage"


def executable():
    if "FURARCHY_ZCODE_DIR" in os.environ:
        return None  # An isolated index must never open the real account.
    return str(APP) if os.access(APP, os.X_OK) else shutil.which("zcode.AppImage")


def launch():
    if not executable():
        raise ValueError("Install ZCode Desktop as ~/.local/bin/zcode.AppImage.")
    if not RUNTIME.is_dir():
        raise ValueError("No desktop session available.")
    proc = subprocess.Popen([sys.executable, "-I", "-B", str(Path(__file__).parent), "desktop"],
                            start_new_session=True, cwd=Path.home(), stdin=subprocess.DEVNULL,
                            stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    for _ in range(50):
        if proc.poll() is not None:
            raise ValueError("Quit ZCode fully, then launch it from this card.")
        if SOCKET.is_socket():
            # A terminated app can leave a stale socket behind.
            with socket.socket(socket.AF_UNIX) as probe:
                if probe.connect_ex(str(SOCKET)) == 0:
                    return
        time.sleep(.05)
    raise ValueError("ZCode is starting. Wait a moment and refresh.")


def request(action):
    if not SOCKET.is_socket():
        return None
    with socket.socket(socket.AF_UNIX) as client:
        client.settimeout(22)
        client.connect(str(SOCKET))
        client.sendall(action.encode("ascii") + b"\n")
        with client.makefile("rb") as stream:
            return json.loads(stream.readline(262144))


class Window:
    """Only address the bundled ZCode renderer, never its webviews or other apps."""

    def __init__(self, path):
        self.script = Path(__file__).with_name("desktop.js").read_text()
        self.seq = 0
        self.pending = b""
        to_app, self.writer = os.pipe()
        self.reader, from_app = os.pipe()
        # Electron uses child descriptors 3 and 4. Keep all unrelated FDs closed.
        try:
            self.pid = os.posix_spawn(path, [path, "--remote-debugging-pipe", "--ozone-platform=wayland"], os.environ,
                                      file_actions=[(os.POSIX_SPAWN_DUP2, to_app, 3),
                                                    (os.POSIX_SPAWN_DUP2, from_app, 4)])
        finally:
            os.close(to_app)
            os.close(from_app)

    def call(self, method, session=None, **params):
        self.seq += 1
        msg = dict(id=self.seq, method=method, params=params)
        if session:
            msg["sessionId"] = session
        os.write(self.writer, json.dumps(msg).encode() + b"\0")
        deadline = time.monotonic() + 19
        while True:
            while b"\0" not in self.pending:
                if not select.select([self.reader], [], [], max(0, deadline - time.monotonic()))[0]:
                    raise TimeoutError
                chunk = os.read(self.reader, 65536)
                if not chunk or len(self.pending) > 1024 * 1024:
                    raise OSError
                self.pending += chunk
            message, self.pending = self.pending.split(b"\0", 1)
            reply = json.loads(message)
            if reply.get("id") == self.seq:
                return reply.get("result", {})

    def run(self, action):
        if action not in ("read", "models", "review", "focus") and not SESSION.fullmatch(action):
            return None
        targets = self.call("Target.getTargets").get("targetInfos", [])
        for target in targets:
            url = urlsplit(target["url"])
            if (target["type"] != "page" or url.scheme != "file" or url.netloc
                    or not url.path.endswith("/resources/app.asar/out/renderer/index.html")):
                continue
            attach = self.call("Target.attachToTarget", targetId=target["targetId"], flatten=True)
            session = attach.get("sessionId")
            if not session:
                continue
            try:
                if action not in ("read", "models"):
                    self.call("Page.bringToFront", session)
                if action == "focus":
                    return {"opened": True}
                result = self.call("Runtime.evaluate", session, awaitPromise=True, returnByValue=True,
                                   expression=f"({self.script})({json.dumps(action)})")
                value = result.get("result", {}).get("value")
                if isinstance(value, dict):
                    return value
            finally:
                self.call("Target.detachFromTarget", sessionId=session)
        return None


def serve():
    # A single launcher owns the window. No TCP port, cookies or login files.
    mask = os.umask(0o077)
    with (RUNTIME / "furarchy-zcode.lock").open("a") as lock, socket.socket(socket.AF_UNIX) as server:
        fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        SOCKET.unlink(missing_ok=True)
        server.bind(str(SOCKET))
        try:
            server.listen(3)
            server.settimeout(1)
            os.umask(mask)
            window = Window(executable())
            while not os.waitpid(window.pid, os.WNOHANG)[0]:
                try:
                    client, _ = server.accept()
                except TimeoutError:
                    continue
                with client:
                    client.settimeout(1)
                    try:
                        with client.makefile("rb") as stream:
                            action = stream.readline(128).strip().decode("ascii")
                        if not action:
                            continue
                        reply = window.run(action)
                        client.sendall(json.dumps(reply).encode() + b"\n")
                    except (ValueError, OSError, KeyError, TypeError):
                        continue
        finally:
            SOCKET.unlink(missing_ok=True)
