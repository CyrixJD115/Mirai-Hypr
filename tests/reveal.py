"""Test the pixel bounds of the actual shell reveal and game bar under Hyprland,
at the modern end, half way and at the futuristic one.

Run python3 -I tests/reveal.py build/test-reveal. Requires Pillow and NumPy.
"""
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile
import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
OUT = Path(sys.argv[1]).resolve()
SOURCE = os.environ.get("SHELL_DIR", ROOT / "shell")
run = """
hyprctl eval 'hl.config({debug={suppress_errors=true}})'
ui test sounds
for place in 0 100 50; do ui test place $place; sleep 1.2; ui test glided; done
for place in 100 50 0; do
    # It glides there, and from 50 on another font may come.
    ui test show $place unfold 1; sleep .6
    for style in unfold scan sweep fade; do
        for at in 0 0.35 0.6 1; do
            ui test show $place "$style" "$at" || break 3
            sleep .15
            grim -g "200,200 1100x540" "$OUT/$place-$style-$at.png"
        done
    done
done
"""
with tempfile.TemporaryDirectory() as tmp:
    work = Path(tmp)
    folder = work / "shell"
    shutil.copytree(SOURCE, folder)
    shutil.copyfile(ROOT / "tests/reveal.qml", folder / "shell.qml")
    desktop = work / "desktop.json"
    desktop.write_text('{"voice":"off","startup":"none","theme":"furarchy-midnight"}')
    config = work / "shell.json"
    config.write_text('{"policies":{"ai":0,"weeb":0},"overlay":{"compact":true}}')
    env = dict(os.environ, SHELL_DIR=str(folder), DESKTOP_JSON=str(desktop),
               SHELL_JSON=str(config), PART="run", RUN=run, FURARCHY_CODEX_PORT="0")
    subprocess.run(["tests/shell.sh", str(OUT)], cwd=ROOT, env=env, check=True, timeout=180)


def pixels(place, style, at):
    return np.asarray(Image.open(OUT / f"{place}-{style}-{at}.png").convert("RGB"))


def bounds(image):
    r, g, b = image[40:280, 40:440].astype(int).transpose(2, 0, 1)
    y, x = np.where(r > g + 12)
    if not x.size:
        return None
    return [x.min(), y.min(), x.max() + 1, y.max() + 1]


for place in (100, 50, 0):
    for style, expected in [("unfold", [113, 10, 287, 230]), ("sweep", [10, 10, 218, 230]),
                            ("scan", [10, 10, 390, 131]), ("fade", [10, 10, 390, 230])]:
        closed, mid, full = (pixels(place, style, at) for at in (0, 0.6, 1))
        assert bounds(closed) is None and closed[:, 580:].max() < 16, f"{style} leaked at zero"
        assert bounds(full) == [10, 10, 390, 230], style
        actual = bounds(mid)
        assert actual and np.allclose(actual, expected, atol=3), (style, actual, expected)
        # CompactBar has a different extent, but must obey the same moving edge.
        assert full[55:105, 610:1030].max() > 80
        if style == "unfold":
            early = pixels(place, style, 0.35)
            assert bounds(early) is None and early[:, 600:800].max() < 16
            assert early[:, 810:830].max() > 100, "initial spark missing"
            assert mid[:, 600:690].max() < 16 and mid[:, 950:1040].max() < 16
        elif style == "sweep":
            assert mid[:, 880:1040].max() < 16
        elif style == "scan":
            # The fixture starts 40 px into the crop. At open=0.6 the edge
            # follows smoothstep(0.15, 1, open), plus the frame's 14 px glow margin.
            t = (0.6 - 0.15) / (1.0 - 0.15)
            edge = round(40 + 440 * t * t * (3 - 2 * t))
            assert mid[edge - 3:edge + 3, 600:1040].max() > 80, "scan head missing"
            assert mid[edge + 14:, 600:1040].max() < 16, "content escaped the shutter"
        print("pass", style, "at", place)

log = (OUT / "shell.log").read_text()
glides = [(float(r), int(n), int(folds)) for r, n, folds in re.findall(r"glided to (\S+) in (\d+) steps, folds (\d+)", log)]
assert [g[0] for g in glides] == [24, 0, 8], glides
assert all(n > 2 and folds == 0 for _, n, folds in glides), glides
print("pass a new place: glides there, and folds nothing")
for name, count in {"hover": 1, "open": 1, "alarm": 0, "note": 0}.items():
    assert log.count("sound: " + name + "\n") == count, name
assert log.count("sound: panel-open\n") == 2  # startup + one burst
assert not any(key in log for key in ("TypeError:", "ReferenceError:", "Binding loop"))
print("pass sound burst, preview, group volume, game quiet and master mute")
