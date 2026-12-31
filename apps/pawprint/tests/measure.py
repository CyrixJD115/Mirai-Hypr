#!/usr/bin/env python3
"""How long it takes until a mark that is dragged is seen, on a common picture and on one
of three 4K screens, in milliseconds. usage: tests/measure.py PROGRAM OUT
Take a release build and a quiet computer. How soon the overlay is there says tests/real.sh."""
import os, pathlib, statistics, sys
sys.path.insert(0, os.path.dirname(__file__))
from paper import desk
from PIL import Image, ImageDraw

program, out = pathlib.Path(sys.argv[1]).resolve(), pathlib.Path(sys.argv[2]).resolve(); out.mkdir(parents=True, exist_ok=True)
# What is drawn, as parts of the picture's width and height.
MARKS = {"arrow": (.1, .1, .6, .7), "box": (.1, .1, .6, .7), "pen": (.1, .1, .6, .7), "marker": (.1, .1, .6, .7), "text": (.3, .3, .3, .3), "blur": (.1, .1, .4, .5), "mosaic": (.1, .1, .4, .5), "lens": (.2, .2, .6, .6), "spot": (.1, .1, .6, .7)}
RUNS = 9
print(f"{'':10}" + "".join(f"{t:>9}" for t in MARKS) + f"{'copy':>9}")
for name, (w, h) in {"1920x1080": (1920, 1080), "three 4K": (11520, 2160)}.items():
    im = Image.new("RGB", (w, h), (24, 30, 44)); d = ImageDraw.Draw(im)
    for y in range(20, h, 26): d.text((20, y), "The quick brown fox jumps over the lazy dog. " * (w // 260), fill=(220, 225, 235))
    im.save(out / "paper.png")
    with desk(out / "desk") as d:
        # One after the other, each as soon as the last lies on the picture.
        steps = []
        for t, (x, y, x2, y2) in MARKS.items():
            at = f"[[{x * w}, {y * h}], [{x2 * w}, {y2 * h}]]"
            if t in ("pen", "marker"): at = f"Array.from({{ length: 200 }}, (_, i) => [{x * w} + i * {(x2 - x) * w / 200}, {(y + y2) / 2 * h} + Math.sin(i / 9) * {(y2 - y) * h / 3}])"
            steps.append(f"const all = [], m = i => {{ const m = studio.make('{t}', {at}); m.words = 'Look here ' + i; m.at = m.at.map(p => [p[0] + i, p[1]]); return m }}; const go = () => {{ if (all.length === {RUNS}) {{ console.warn('SAID {t} ' + all); studio.drop(); return }} const t = Date.now(); studio.draft = m(all.length); Rt.call('draft', studio.draft).then(r => {{ studio.shown = r; all.push(Date.now() - t); Qt.callLater(go) }}) }}; go()")
        steps.append("const t = Date.now(); Rt.call('out', { to: 'copy' }).then(() => console.warn('SAID copy ' + (Date.now() - t)))")
        code, log = d.run(program, [s for step in steps for s in (step, *["0"] * (3 if w > 5000 else 1))], "open", str(out / "paper.png"), step=900, wait=6000 if w > 5000 else 2500)
        got = {l.split("SAID ")[1].split()[0]: [int(n) for n in l.split("SAID ")[1].split()[1].split(",")] for l in log.splitlines() if "SAID " in l}
        print(f"{name:10}" + "".join(f"{statistics.median(got[t]):9.0f}" if t in got else f"{'-':>9}" for t in (*MARKS, "copy")) + ("" if len(got) == len(MARKS) + 1 else "\n" + log[-800:]))
