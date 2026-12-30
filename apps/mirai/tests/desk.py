"""A made-up desktop for one run: a home, screens that a stand-in for Hyprland
tells of, and nothing of the user's. `Desk(folder).run(...)`."""
import json, os, pathlib, shutil, socketserver, subprocess, threading

ROOT = pathlib.Path(__file__).resolve().parents[3]
SCREENS = [("DP-4", 0, 1920, 1080), ("DP-6", 1920, 2560, 1440), ("HDMI-A-1", 4480, 1920, 1080)]

class Answer(socketserver.BaseRequestHandler):
    def handle(self):
        said = self.request.recv(1 << 16).decode(errors="replace")
        if said.startswith("j/monitors"):
            out = json.dumps([{"id": i, "name": n, "x": x, "y": 0, "width": w, "height": h, "refreshRate": 60, "scale": 1, "transform": 0, "make": "Fox", "model": n, "mirrorOf": "none", "availableModes": []} for i, (n, x, w, h) in enumerate(self.server.screens)])
        elif said.startswith("j/"): out = "[]"
        else: out = "ok"
        self.server.heard.append(said)
        self.request.sendall(out.encode())

class Desk:
    def __init__(self, folder, screens=SCREENS, desktop=None, shell=None):
        self.at = pathlib.Path(folder).resolve()
        shutil.rmtree(self.at / "home", ignore_errors=True)
        self.config = self.at / "home/.config/furarchy"
        (self.config / "shell").mkdir(parents=True)
        self.run_dir = pathlib.Path("/tmp") / f"mirai-{os.getpid()}"  # a socket's path must be short
        (self.run_dir / "hypr/test").mkdir(parents=True, exist_ok=True)
        self.run_dir.chmod(0o700)
        (self.config / "hypr-shell.json").write_text(json.dumps({"theme": "mirai", "tuner": False} | (desktop or {})))
        (self.config / "shell/config.json").write_text(json.dumps(shell or {"dock": {"enable": True}}))
        sock = self.run_dir / "hypr/test/.socket.sock"
        sock.unlink(missing_ok=True)
        self.server = socketserver.ThreadingUnixStreamServer(str(sock), Answer)
        self.server.screens, self.server.heard, self.server.daemon_threads = screens, [], True
        threading.Thread(target=self.server.serve_forever, daemon=True).start()
        home = self.at / "home"
        # Of the user's session only what finds programs and fonts.
        self.env = {k: v for k, v in os.environ.items() if k in ("PATH", "LANG", "LD_LIBRARY_PATH")} | {
            "HOME": str(home), "XDG_CONFIG_HOME": str(home / ".config"), "XDG_STATE_HOME": str(home / ".local/state"), "XDG_DATA_HOME": str(home / ".local/share"),
            "XDG_CACHE_HOME": str(home / ".cache"), "XDG_RUNTIME_DIR": str(self.run_dir), "HYPRLAND_INSTANCE_SIGNATURE": "test", "FURARCHY_SHELL": str(ROOT / "shell"), "FURARCHY_QUIET": "1"}

    def __enter__(self): return self
    def __exit__(self, *_):
        self.server.shutdown(); self.server.server_close()
        shutil.rmtree(self.run_dir, ignore_errors=True)

    def panels(self): return json.loads((self.config / "panels.json").read_text())
    def desktop(self): return json.loads((self.config / "hypr-shell.json").read_text())

    def run(self, program, steps, *words, shot=None, step=500, wait=1800, **env):
        """The window, what a person does in it, and what it said."""
        shot = str(shot or self.at / "last.png")
        e = self.env | {"QT_QPA_PLATFORM": "offscreen", "QT_QUICK_BACKEND": "software", "RT_SHOT": shot, "RT_SCRIPT": "\n".join(steps), "RT_STEP": str(step), "RT_WAIT": str(wait)} | env
        p = subprocess.run([str(program), *words], env={k: v for k, v in e.items() if v}, capture_output=True, text=True, timeout=120, cwd=self.at)
        return p.returncode, p.stderr
