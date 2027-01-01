#!/usr/bin/env python3
"""Pictures of Pawprint's windows as the graphics card draws them, in a private KWin
without a screen. Look at them. usage: tests/look.py PROGRAM OUT [NAME…]
Each is (the desktop's settings, the words it starts with, steps) and perhaps a function
that prepares the desk."""
import os, pathlib, sys
sys.path.insert(0, os.path.dirname(__file__))
from paper import desk

program, out = pathlib.Path(sys.argv[1]).resolve(), pathlib.Path(sys.argv[2]).resolve()
only = sys.argv[3:]
out.mkdir(parents=True, exist_ok=True)
def over(x, y): return f'hand.over("desk", {x}, {y})'
REGION = 'chooser.set({ x: 1010, y: 90, w: 640, h: 330 })'
def marks():
    """One of each, as somebody would leave them."""
    out = []
    for tool, a, b, sets in [("arrow", (700, 560), (560, 180), {"width": 7}), ("box", (40, 60), (470, 120), {"ink": "#FF7A90"}), ("marker", (62, 122), (330, 122), {}), ("blur", (56, 146), (470, 178), {}), ("ellipse", (560, 90), (800, 210), {"fill": 0.2}),
                             ("lens", (120, 200), (1010, 420), {"size": 110}), ("cover", (56, 240), (380, 262), {}), ("spot", (20, 40), (880, 600), {"force": 0.1})]:
        for k, v in sets.items(): out.append(f"studio.pick('{tool}'); studio.set('{k}', {v if not isinstance(v, str) else chr(39) + v + chr(39)})")
        out += [f"studio.pick('{tool}'); studio.press({{x:{a[0]},y:{a[1]}}},1,0); studio.drag({{x:{b[0]},y:{b[1]}}},1,0); studio.release({{x:{b[0]},y:{b[1]}}},1)", "0"]
    for x in (600, 660): out += [f"studio.pick('number'); studio.press({{x:{x},y:480}},1,0); studio.release({{x:{x},y:480}},1)", "0"]
    return out + ["studio.pick('text'); studio.press({x:600,y:330},1,0)", "hand.type('Look here')", "0", "hand.key('Return')", "0"]
def size(w, h): return f"root.width = {w}; root.height = {h}"
PICTURE = ["open", "{screens}/DP-6.png"]
EDIT = [*marks(), "studio.pick('select'); studio.sel = 1", "0"]
def kept(d):
    """Some pictures and a film from before."""
    import shutil
    d.pictures.mkdir(parents=True); d.films.mkdir(parents=True)
    for i, n in enumerate(["DP-4", "DP-6", "DP-4", "DP-6"]): shutil.copy(d.at / f"screens/{n}.png", d.pictures / f"2026-12-3{i % 2}_12-0{i}-00.png")
    shutil.copy(out / "film.mp4", d.films / "2026-12-31_12-10-00.mp4")
def reads(d):
    rows = [(1, 1, "The"), (1, 2, "quick"), (1, 3, "brown"), (1, 4, "fox"), (2, 1, "See"), (2, 2, "https://example.org/fox"), (2, 3, "and"), (2, 4, "mail"), (2, 5, "fox@example.org")]
    (out / "table.tsv").write_text("level\tpage_num\tblock_num\tpar_num\tline_num\tword_num\tleft\ttop\twidth\theight\tconf\ttext\n" + "".join(f"5\t1\t1\t1\t{l}\t{w}\t{sum(len(t) + 1 for m, v, t in rows if m == l and v < w) * 20}\t{l * 40}\t{len(t) * 20}\t30\t95\t{t}\n" for l, w, t in rows))
    d.tool("tesseract", f'[ "$1" = --list-langs ] && printf "List of languages\\neng\\n" || cat {out}/table.tsv')
FILM = ["open", "{films}/2026-12-31_12-10-00.mp4"]
COUNT = ['chooser.set({ x: 100, y: 60, w: 600, h: 300 })', "0", 'hand.tap("film")']
SOFT, HALF, STILL = {"hologram": False}, {"holoStyle": 50}, {"motion": False}

SHOTS = {
    "start": ({}, [], ["0"]),
    "window": ({}, [], [over(420, 300), "0", "0"]),
    "beneath": ({}, [], [over(420, 300), 'hand.wheel("desk", -1)', "0", "0"]),
    "region": ({}, [], [over(1500, 300), REGION, "0", "0", "0"]),
    "region-soft": (SOFT, [], [over(1500, 300), REGION, "0", 'hand.tap("tool box")', "0", "0"]),
    "region-half": (HALF, [], [over(1500, 300), REGION, "0", 'hand.tap("tool text")', "0", "0"]),
    "region-all": ({"theme": "furarchy-synth"}, [], ['hand.tap("take desk")', "0", "0"]),
    "tools": ({}, [], [over(1500, 300), REGION, "0", 'hand.tap("tool arrow")', "0", 'studio.press({x: 1100, y: 330}, 1, 0); studio.drag({x: 1300, y: 200}, 1, 0); studio.release({x: 1300, y: 200}, 1)', "0", "0"]),
    "edit": ({}, PICTURE, [size(1500, 900), *EDIT]),
    "edit-soft": (SOFT, PICTURE, [size(1500, 900), *EDIT]),
    "edit-half": (HALF, PICTURE, [size(1500, 900), *EDIT]),
    "edit-ember": ({"theme": "furarchy-ember"}, PICTURE, [size(1500, 900), *EDIT, "here.replace; studio.sel = 0; hand.tap('frame')", "0", "0", "0"]),
    "edit-small": ({}, PICTURE, [size(760, 520), "0", "studio.pick('arrow')", "0", "0"]),
    "typing": ({}, PICTURE, [size(1200, 800), "studio.pick('text'); studio.press({x:600,y:330},1,0)", "hand.type('Look here')", "hand.key('Shift+Return')", "hand.type('twice')", "0", "0"]),
    "crop": ({}, PICTURE, [size(1200, 800), "studio.pick('crop')", "0", "hand.drag('crop se', -300, -160)", "0", "0"]),
    "asking": ({}, PICTURE, [size(1200, 800), *EDIT[:2], "root.close()", "0", "0"]),
    "words": ({"pawWords": "show"}, ["words"], ['chooser.set({ x: 1000, y: 80, w: 600, h: 200 })', "0", 'hand.tap("words")', *["0"] * 9], reads),
    "then": ({"pawAfter": "ask"}, [], ['hand.tap("desk", 1300, 300)', *["0"] * 4]),
    "count": ({}, ["record"], [*COUNT, "0"]),
    "filming": ({}, ["record"], [*COUNT, "0", 'hand.tap("skip")', *["0"] * 6]),
    "filming-soft": (SOFT, ["record"], [*COUNT, "0", 'hand.tap("skip")', *["0"] * 6]),
    "film": ({}, FILM, [*["0"] * 9, "hand.drag('begin', 160, 0)", "0"], kept),
    "film-soft": (SOFT, FILM, ["0"] * 9, kept),
    "home": ({}, ["home"], [size(1040, 1000), *["0"] * 5], kept),
    "home-soft": (SOFT, ["home"], [size(1040, 1000), *["0"] * 5], kept),
    "home-half": (HALF, ["home"], [size(1040, 1000), "0", "hand.tap('goal film')", *["0"] * 4], kept),
    "home-small": ({"theme": "furarchy-aurora"}, ["home"], [size(760, 520), *["0"] * 4], kept),
    "home-still": (STILL, ["home"], [size(1040, 760), *["0"] * 3]),
    "home-opening": ({"holoDuration": 1200, "motionSpeed": 0.5}, ["home"], [size(1040, 760), "0", "here.a = 0; here.a = 1", "0"]),
}
for name, (desktop, words, steps, *before) in SHOTS.items():
    if only and name not in only: continue
    with desk(out / "desk", desktop=desktop) as d:
        from PIL import Image
        for n in ("DP-4", "DP-6"): Image.open(d.at / f"screens/{n}.ppm").save(d.at / f"screens/{n}.png")
        for prepare in before: prepare(d)
        words = [w.format(screens=d.at / "screens", films=d.films) for w in words]
        d.screen(2300, 1100)
        code, log = d.run(program, steps, *words, shot=out / f"{name}.png", QT_QPA_PLATFORM="wayland", QT_QUICK_BACKEND="")
        print(name, "ok" if code == 0 and not any(k in log for k in (".qml", "RT_SCRIPT", "TypeError")) else f"BAD {code}\n{log}")
