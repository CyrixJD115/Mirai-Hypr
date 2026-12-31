"""A made-up desktop for one run: a home, screens that a stand-in for Hyprland
tells of, and nothing of the user's. `Desk(folder).run(...)`."""
import json, os, pathlib, shutil, socketserver, subprocess, threading, time

ROOT = pathlib.Path(__file__).resolve().parents[3]
SCREENS = [("DP-4", 0, 1920, 1080), ("DP-6", 1920, 2560, 1440), ("HDMI-A-1", 4480, 1920, 1080)]

class Answer(socketserver.BaseRequestHandler):
    def handle(self):
        said = self.request.recv(1 << 16).decode(errors="replace")
        mine = next((v for k, v in self.server.answers.items() if said.startswith(k)), None)
        if callable(mine): mine = mine(said)
        if mine is not None: out = mine if isinstance(mine, str) else json.dumps(mine)
        elif said.startswith("j/monitors"):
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
        # What Hyprland is to say, by how the question begins: {"j/clients": [...]}. What it was asked is in `heard`.
        self.server.answers = {}
        self.server.screens, self.server.heard, self.server.daemon_threads = screens, [], True
        threading.Thread(target=self.server.serve_forever, daemon=True).start()
        home = self.at / "home"
        # Stand-ins, which note what they were asked: a real pkill would reach the user's own programs.
        self.tools = self.at / "tools"
        shutil.rmtree(self.tools, ignore_errors=True); self.tools.mkdir()
        self.tool("pkill"); self.tool("slangc")
        # These would speak to the user's own network, sound, screen light, lights and phone. pages/_computer.py has ones that answer.
        for t in "nmcli bluetoothctl pactl powerprofilesctl brightnessctl busctl checkupdates yay flatpak openrgb voxtype kdeconnect-cli systemctl parec".split(): self.tool(t)
        self.tool("kitty", '[ "$1" = --version ] && echo "kitty 0.51.1 created by a fox"')
        # Of the user's session only what finds programs and fonts.
        self.env = {k: v for k, v in os.environ.items() if k in ("PATH", "LANG", "LD_LIBRARY_PATH")} | {
            "PATH": f"{self.tools}:{os.environ['PATH']}", "HOME": str(home), "XDG_CONFIG_HOME": str(home / ".config"), "XDG_STATE_HOME": str(home / ".local/state"), "XDG_DATA_HOME": str(home / ".local/share"),
            "XDG_CACHE_HOME": str(home / ".cache"), "XDG_RUNTIME_DIR": str(self.run_dir), "HYPRLAND_INSTANCE_SIGNATURE": "test", "FURARCHY_SHELL": str(ROOT / "shell"), "FURARCHY_QUIET": "1", "USER": "fox"}

    def tool(self, name, does=""):
        (self.tools / name).write_text(f'#!/bin/sh\necho "$@" >>{self.tools}/{name}.log\n{does}\nexit 0\n'); (self.tools / name).chmod(0o755)
    def asked(self, name): return (self.tools / f"{name}.log").read_text() if (self.tools / f"{name}.log").exists() else ""

    own = ()
    def __enter__(self): return self
    def __exit__(self, *_):
        for p in self.own: p.terminate(); p.wait()
        self.server.shutdown(); self.server.server_close()
        shutil.rmtree(self.run_dir, ignore_errors=True)

    def screen(self, w, h):
        """A private KWin that shows nothing. Closes with the desk; what runs in it takes `self.env`."""
        self.env |= {"KWIN_WAYLAND_NO_PERMISSION_CHECKS": "1", "KWIN_SCREENSHOT_NO_PERMISSION_CHECKS": "1"}
        # The chip that is awake, as on the desktop.
        mesa = "/usr/share/glvnd/egl_vendor.d/50_mesa.json"
        if any(pathlib.Path(p).read_text().strip() in ("0x8086", "0x1002") for p in pathlib.Path("/sys/class/drm").glob("card*/device/vendor")) and os.path.exists(mesa): self.env["__EGL_VENDOR_LIBRARY_FILENAMES"] = mesa
        quiet = {"stdout": subprocess.DEVNULL, "stderr": subprocess.DEVNULL}
        bus = subprocess.Popen(["dbus-daemon", "--session", "--print-address", "--nofork"], env=self.env, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True)
        self.env["DBUS_SESSION_BUS_ADDRESS"] = bus.stdout.readline().strip()
        self.own = [subprocess.Popen(["kwin_wayland", "--virtual", "--width", str(w), "--height", str(h), "--no-lockscreen", "--no-global-shortcuts", "--socket", "wl"], env=self.env, **quiet), bus]
        while not (self.run_dir / "wl").exists():
            if self.own[0].poll() is not None: raise RuntimeError("KWin did not start")
            time.sleep(.1)
        time.sleep(1)
        self.env |= {"WAYLAND_DISPLAY": "wl", "QT_QPA_PLATFORM": "wayland", "QT_WAYLAND_DISABLE_WINDOWDECORATION": "1"}

    @property
    def answers(self): return self.server.answers
    @property
    def heard(self): return self.server.heard
    def panels(self): return json.loads((self.config / "panels.json").read_text())
    def desktop(self): return json.loads((self.config / "hypr-shell.json").read_text())

    def run(self, program, steps, *words, shot=None, step=500, wait=1800, **env):
        """The window, what a person does in it, and what it said."""
        shot = str(shot or self.at / "last.png")
        e = self.env | {"QT_QPA_PLATFORM": "offscreen", "QT_QUICK_BACKEND": "software", "RT_SHOT": shot, "RT_SCRIPT": "\n".join(steps), "RT_STEP": str(step), "RT_WAIT": str(wait)} | env
        p = subprocess.run([str(program), *words], env={k: v for k, v in e.items() if v}, capture_output=True, text=True, timeout=120, cwd=self.at)
        return p.returncode, p.stderr
