#!/usr/bin/env python3
"""Writes the drawn figures: fox.png, laptop.png, pyramid.png.

Each column is one line of the figure: start and end point as 16 bits per
axis (rows 0 to 3: start high, start low, end high, end low), and the number
of its part in row 4. shaders/wire.vert reads them. Edit and run it again to
change a figure; the number of columns goes into parts/Wire.qml."""
import math, os
from PIL import Image

PARTS = ["all", "frame", "keys", "cpu", "gpu", "memory", "disk", "battery", "fan", "light", "heat"]
cos, sin, TAU = math.cos, math.sin, 2 * math.pi

def fox():
    at, e = {}, []
    def put(n, *p): at[n] = p
    def both(n, x, y, z): put(n + "r", x, y, z); put(n + "l", -x, y, z)
    put("nose", 0, -.56, 1.0); put("tip", 0, -.44, .98); put("lip", 0, -.66, .84); put("chin", 0, -.76, .56)
    put("bridge", 0, -.08, .56); put("brow", 0, .24, .44); put("top", 0, .5, .2); put("back", 0, .34, -.45); put("chest", 0, -1.12, .22)
    both("eyein", .14, -.02, .49); both("eyeout", .42, .16, .28); both("eyelow", .29, -.03, .38)
    both("muz", .13, -.46, .74); both("cheek", .44, -.24, .30); both("tuft", .98, -.40, -.06); both("jaw", .38, -.60, .26)
    both("side", .66, .08, .06); both("earin", .15, .50, .16); both("earout", .70, .30, -.02); both("ear", .72, 1.20, -.04); both("fold", .44, .56, .12); both("earback", .47, .5, -.22)
    both("neck", .48, -.76, -.22); both("nape", .46, .0, -.45); both("ruff", .42, -1.0, .02)
    mid = "nose-tip nose-lip lip-chin tip-bridge bridge-brow brow-top top-back chin-chest"
    half = "nose-muz tip-muz lip-muz muz-chin muz-eyein muz-cheek muz-jaw bridge-eyein eyein-eyeout eyein-eyelow eyelow-eyeout eyelow-cheek brow-eyein brow-eyeout brow-earin top-earin earin-ear ear-earout earin-fold fold-earout fold-ear eyeout-side eyeout-earout eyeout-fold side-earout side-cheek side-tuft cheek-tuft cheek-jaw tuft-jaw jaw-chin jaw-neck tuft-neck neck-ruff ruff-chest jaw-ruff chin-ruff ear-earback earback-earin earback-earout earback-nape earback-back nape-neck side-nape tuft-nape top-earback"
    for l in mid.split(): e.append((*[at[n] for n in l.split("-")], "all"))
    for l in half.split():
        for k in "rl": e.append((*[at.get(n) or at[n + k] for n in l.split("-")], "all"))
    return e

def box(e, x0, y0, z0, x1, y1, z1, part):
    c = [[(x0, y, z0), (x1, y, z0), (x1, y, z1), (x0, y, z1)] for y in (y0, y1)]
    for i in range(4):
        e += [(c[0][i], c[0][(i + 1) % 4], part), (c[1][i], c[1][(i + 1) % 4], part), (c[0][i], c[1][i], part)]

def ring(e, x, y, z, r, part):
    p = [(x + r * cos(i / 14 * TAU), y, z + r * sin(i / 14 * TAU)) for i in range(14)]
    e += [(p[i], p[(i + 1) % 14], part) for i in range(14)] + [((x, y, z), p[i], part) for i in range(0, 14, 2)]

def laptop():
    e = []
    box(e, -1, -.5, -.68, 1, -.4, .68, "frame")
    outer = [(-1, -.4, -.68), (1, -.4, -.68), (1, .75, -.98), (-1, .75, -.98)]
    inner = [(-.93, -.32, -.69), (.93, -.32, -.69), (.93, .69, -.955), (-.93, .69, -.955)]
    for i in range(4): e += [(outer[i], outer[(i + 1) % 4], "frame"), (inner[i], inner[(i + 1) % 4], "light")]
    for i in range(1, 6): y, z = -.32 + i * 1.01 / 6, -.69 - i * .265 / 6; e.append(((-.93, y, z), (.93, y, z), "light"))
    for i in range(5): e.append(((-.85, -.4, -.36 + i * .11), (.85, -.4, -.36 + i * .11), "keys"))
    for i in range(13): e.append(((-.85 + i * 1.7 / 12, -.4, -.36), (-.85 + i * 1.7 / 12, -.4, .08), "keys"))
    box(e, -.3, -.4, .2, .3, -.4, .58, "keys")
    # What is inside hangs below, taken apart as in a drawing.
    box(e, -.28, -.98, -.45, .0, -.92, -.17, "cpu"); box(e, -.22, -.92, -.39, -.06, -.88, -.23, "cpu")
    box(e, .16, -.98, -.45, .46, -.92, -.15, "gpu"); box(e, .23, -.92, -.38, .39, -.88, -.22, "gpu")
    ring(e, -.7, -.94, -.38, .22, "fan"); ring(e, .78, -.94, -.38, .19, "fan")
    for z in (-.02, .08): box(e, -.3, -.98, z, .3, -.94, z + .05, "memory")
    box(e, .5, -.98, .02, .92, -.95, .14, "disk")
    for i in range(4): box(e, -.9 + i * .46, -1.0, .3, -.9 + i * .46 + .4, -.92, .62, "battery")
    for a, b in (((-.48, -.95, -.38), (-.28, -.95, -.32)), ((0, -.95, -.32), (.16, -.95, -.32)), ((.46, -.95, -.32), (.6, -.95, -.38))): e.append((a, b, "heat"))
    return e

def pyramid():
    e = []
    for k, part in ((1, "cpu"), (.62, "memory"), (.32, "gpu")):
        c = [(k * cos(i * TAU / 4), -.62 * k, k * sin(i * TAU / 4)) for i in range(4)]
        e += [((0, k, 0), c[i], part) for i in range(4)] + [(c[i], c[(i + 1) % 4], part) for i in range(4)]
    for f in range(4):
        a, b = f * TAU / 4, (f + 1) * TAU / 4
        for i in range(1, 5):
            q, y = i / 5, 1 - 1.62 * i / 5
            e.append(((q * cos(a), y, q * sin(a)), (q * cos(b), y, q * sin(b)), "cpu"))
            e.append(((0, 1, 0), (cos(a) + (cos(b) - cos(a)) * q, -.62, sin(a) + (sin(b) - sin(a)) * q), "cpu"))
    return e

for make in (fox, laptop, pyramid):
    e = make()
    im = Image.new("RGB", (len(e), 5))
    for i, (a, b, part) in enumerate(e):
        for row, p in ((0, a), (2, b)):
            n = [round((v + 1.5) / 3 * 65535) for v in p]
            im.putpixel((i, row), tuple(v >> 8 for v in n)); im.putpixel((i, row + 1), tuple(v & 255 for v in n))
        im.putpixel((i, 4), (PARTS.index(part), 0, 0))
    im.save(os.path.join(os.path.dirname(os.path.abspath(__file__)), make.__name__ + ".png"))
    print(make.__name__, len(e))
