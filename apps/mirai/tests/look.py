#!/usr/bin/env python3
"""Pictures of the window as the graphics card draws it, in a private KWin
without a screen. Look at them. usage: tests/look.py PROGRAM OUT [NAME…]"""
import os, pathlib, signal, subprocess, sys, time
sys.path.insert(0, os.path.dirname(__file__))
from desk import Desk

program, out = pathlib.Path(sys.argv[1]).resolve(), pathlib.Path(sys.argv[2]).resolve()
only = sys.argv[3:]
out.mkdir(parents=True, exist_ok=True)
ADOPT = 'hand.tap("adopt")'
def size(w, h): return f"root.width = {w}; root.height = {h}"
SHOTS = {
    "panels": ({}, [ADOPT, "0"], 1200, 820),
    "part": ({}, [ADOPT, 'hand.tap("chip clock")', "0"], 1200, 1500),
    "adding": ({}, [ADOPT, 'hand.tap("add")', "0", "0"], 1200, 1300),
    "windows": ({}, ['root.go("Windows")', "0", "0"], 1200, 820),
    "color": ({}, ['root.go("Windows")', "0", "0", 'const l = body.item.find("hypr:general:col.active_border").line; l.open = true', "0"], 1200, 1500),
    "old": ({}, ['root.go("Shortcuts")', "0", "0"], 1200, 820),
    "find": ({}, [ADOPT, 'root.over = "find"', "0", 'hand.type("glow")', "0"], 1200, 820),
    "ember": ({"theme": "furarchy-ember"}, [ADOPT, "0"], 1200, 820),
    "synth-hologram": ({"theme": "furarchy-synth", "holoFrame": "heavy"}, ['root.go("Hologram")', "0", "0"], 1200, 820),
    "soft": ({"hologram": False}, [ADOPT, "0"], 1200, 820),
    "still": ({"motion": False}, [ADOPT, 'hand.tap("chip clock")', "0"], 1200, 820),
    "small": ({"theme": "furarchy-aurora"}, [ADOPT, "0"], 760, 520),
    "about": ({}, ['root.go("About")', "0", "0"], 1200, 1560),
    "about-furarchy": ({"theme": "furarchy-vortex", "hologram": False}, ['root.go("About")', "0", "0"], 1200, 1560),
    "about-small": ({}, ['root.go("About")', "0", "0"], 760, 900),
    "opening": ({"holoDuration": 1200, "motionSpeed": 0.5}, [ADOPT, "0", 'root.arrive()'], 1200, 820),
}
for name, (desktop, steps, w, h) in SHOTS.items():
    if only and name not in only: continue
    with Desk(out / "desk", desktop=desktop) as d:
        kwin = subprocess.Popen(["dbus-run-session", "kwin_wayland", "--virtual", "--width", "2000", "--height", "1600", "--no-lockscreen", "--no-global-shortcuts", "--socket", "wl"], env=d.env, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True)
        try:
            for _ in range(100):
                if (d.run_dir / "wl").exists(): break
                time.sleep(.1)
            code, log = d.run(program, [size(w, h), *steps], shot=out / f"{name}.png", QT_QPA_PLATFORM="wayland", QT_QUICK_BACKEND="", WAYLAND_DISPLAY="wl", QT_WAYLAND_DISABLE_WINDOWDECORATION="1")
            print(name, "ok" if code == 0 and not log.strip() else f"BAD {code}\n{log}")
        finally:
            # The session's bus does not take the compositor with it.
            os.killpg(kwin.pid, signal.SIGTERM); kwin.wait()
