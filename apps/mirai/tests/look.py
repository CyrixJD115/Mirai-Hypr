#!/usr/bin/env python3
"""Pictures of the window as the graphics card draws it, in a private KWin
without a screen. Look at them. usage: tests/look.py PROGRAM OUT [NAME…]
A page has its own in tests/pages, as `SHOTS`; its name there stands for all of them.
Each is (the desktop's settings, steps, width, height) and perhaps a function that
prepares the desk."""
import importlib, os, pathlib, sys
sys.path.insert(0, os.path.dirname(__file__))
from desk import Desk

program, out = pathlib.Path(sys.argv[1]).resolve(), pathlib.Path(sys.argv[2]).resolve()
only = sys.argv[3:]
out.mkdir(parents=True, exist_ok=True)
ADOPT = 'root.go("Panels")', "0", "0", 'hand.tap("adopt")'
def size(w, h): return f"root.width = {w}; root.height = {h}"
SHOTS = {
    "home": ({}, ["0"] * 6, 1200, 820),
    "home-aurora": ({"theme": "furarchy-aurora"}, ["0"] * 6, 1600, 1100),
    "home-small": ({}, ["0"] * 4, 760, 520),
    "home-middle": ({}, ["0"] * 4, 1000, 700),
    "home-soft": ({"hologram": False}, ["0"] * 4, 1200, 820),
    "home-still": ({"motion": False}, ["0"] * 6, 1200, 820),
    "home-soft-still": ({"hologram": False, "motion": False}, ["0"] * 6, 1200, 820),
    "asking": ({}, ['root.confirm({ title: "Delete Ember?", text: "It goes to the trash together with its wallpapers.", yes: "Delete", danger: true })', "0", "0"], 1200, 820),
    "wave": ({"motionSpeed": 0.5}, ["0", "0", 'Look.spark = Qt.point(700, 300); Look.sparked = Date.now(); root.wear("furarchy-ember")'], 1200, 820),
    "panels": ({}, [*ADOPT, "0"], 1200, 820),
    "part": ({}, [*ADOPT, 'hand.tap("chip clock")', "0"], 1200, 1500),
    "adding": ({}, [*ADOPT, 'hand.tap("add")', "0", "0"], 1200, 1300),
    "windows": ({}, ['root.go("Windows")', "0", "0"], 1200, 820),
    "color": ({}, ['root.go("Windows")', "0", "0", 'const l = body.item.find("hypr:general:col.active_border").line; l.open = true', "0"], 1200, 1500),
    "find": ({}, [*ADOPT, 'root.over = "find"', "0", 'hand.type("glow")', "0"], 1200, 820),
    "ember": ({"theme": "furarchy-ember"}, [*ADOPT, "0"], 1200, 820),
    "synth-hologram": ({"theme": "furarchy-synth", "holoFrame": "heavy"}, ['root.go("Hologram")', "0", "0"], 1200, 820),
    "soft": ({"hologram": False}, [*ADOPT, "0"], 1200, 820),
    "still": ({"motion": False}, [*ADOPT, 'hand.tap("chip clock")', "0"], 1200, 820),
    "small": ({"theme": "furarchy-aurora"}, [*ADOPT, "0"], 760, 520),
    "about": ({}, ['root.go("About")', "0", "0"], 1200, 1560),
    "about-furarchy": ({"theme": "furarchy-vortex", "hologram": False}, ['root.go("About")', "0", "0"], 1200, 1560),
    "about-small": ({}, ['root.go("About")', "0", "0"], 760, 900),
    "terminal": ({"kittyHolo": True}, ['root.go("Terminal")', *["0"] * 9], 1200, 1300),
    "terminal-opening": ({}, ['root.go("Terminal")', "0", "0", "0", 'hand.tap("replay")'], 1200, 820),
    "terminal-running": ({}, ['root.go("Terminal")', "0", 'hand.tap("replay")', "0", "0", "0"], 1200, 820),
    "terminal-writing": ({}, ['root.go("Terminal")', "0", 'hand.tap("replay")', "0", "0", "0", "0"], 1200, 820),
    "terminal-synth": ({"theme": "furarchy-synth", "kittyGlow": 2, "kittyDots": 2}, ['root.go("Terminal")', *["0"] * 9], 760, 520),
    "terminal-soft": ({"hologram": False}, ['root.go("Terminal")', "0", "0"], 1200, 820),
    "terminal-still": ({"motion": False}, ['root.go("Terminal")', "0", "0"], 1200, 820),
    "opening": ({"holoDuration": 1200, "motionSpeed": 0.5}, [*ADOPT, "0", 'root.arrive()'], 1200, 820),
}
SHOTS = {n: (s, "") for n, s in SHOTS.items()}
for f in sorted((pathlib.Path(__file__).parent / "pages").glob("[!_]*.py")):
    SHOTS |= {n: (s, f.stem) for n, s in getattr(importlib.import_module(f"pages.{f.stem}"), "SHOTS", {}).items()}
for name, ((desktop, steps, w, h, *before), page) in SHOTS.items():
    if only and name not in only and page not in only: continue
    with Desk(out / "desk", desktop=desktop) as d:
        for prepare in before: prepare(d)
        d.screen(2000, 1600)
        code, log = d.run(program, [size(w, h), size(w, h), *steps], shot=out / f"{name}.png", QT_QPA_PLATFORM="wayland", QT_QUICK_BACKEND="", QT_WAYLAND_DISABLE_WINDOWDECORATION="1")
        print(name, "ok" if code == 0 and not log.strip() else f"BAD {code}\n{log}")
