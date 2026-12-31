#!/usr/bin/env python3
"""Pictures of Pawprint's windows as the graphics card draws them, in a private KWin
without a screen. Look at them. usage: tests/look.py PROGRAM OUT [NAME…]
Each is (the desktop's settings, the words it starts with, steps)."""
import os, pathlib, sys
sys.path.insert(0, os.path.dirname(__file__))
from paper import desk

program, out = pathlib.Path(sys.argv[1]).resolve(), pathlib.Path(sys.argv[2]).resolve()
only = sys.argv[3:]
out.mkdir(parents=True, exist_ok=True)
def over(x, y): return f'hand.over("desk", {x}, {y})'
REGION = 'chooser.set({ x: 1010, y: 90, w: 640, h: 330 })'
SHOTS = {
    "start": ({}, [], ["0"]),
    "window": ({}, [], [over(420, 300), "0", "0"]),
    "beneath": ({}, [], [over(420, 300), 'hand.wheel("desk", -1)', "0", "0"]),
    "region": ({}, [], [over(1500, 300), REGION, "0", "0", "0"]),
    "tools": ({}, [], [over(1500, 300), REGION, "0", 'hand.tap("tool arrow")', "0", 'studio.press({x: 1100, y: 330}, 1, 0); studio.drag({x: 1300, y: 200}, 1, 0); studio.release({x: 1300, y: 200}, 1)', "0", "0"]),
}
for name, (desktop, words, steps) in SHOTS.items():
    if only and name not in only: continue
    with desk(out / "desk", desktop=desktop) as d:
        d.screen(2300, 900)
        code, log = d.run(program, steps, *words, shot=out / f"{name}.png", QT_QPA_PLATFORM="wayland", QT_QUICK_BACKEND="")
        print(name, "ok" if code == 0 and not log.strip() else f"BAD {code}\n{log}")
