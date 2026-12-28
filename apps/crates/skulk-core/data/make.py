#!/usr/bin/env python3
"""Makes the map that Skulk ships with. Run: make.py FOLDER_WITH_SOURCES

Sources (put them in one folder):
  ne_50m_coastline, ne_50m_lakes, ne_50m_admin_0_boundary_lines_land,
  ne_50m_admin_1_states_provinces_lines, ne_10m_admin_0_countries (.json)
      Natural Earth, public domain
  night.jpg       NASA Black Marble 2016, 4096x2048 equirectangular, public domain
  cities5000.zip  GeoNames, CC BY 4.0

Writes, for the globe (shell/widgets/skulk/globe):
  base.png, base-small.png  red: land, green: number of the country, blue: lights at night
  lines.png                 coasts, borders and states as points, see line.vert
  countries.js              number -> code
and for the engine: cities.bin.gz, countries.json."""
import gzip, io, json, math, os, struct, sys, zipfile
import numpy as np
from PIL import Image, ImageDraw

Image.MAX_IMAGE_PIXELS = None
src, here = sys.argv[1], os.path.dirname(os.path.abspath(__file__))
globe = os.path.join(here, "../../../../shell/widgets/skulk/globe")
load = lambda n: json.load(open(os.path.join(src, n + ".json")))["features"]

def polys(g): return [g["coordinates"]] if g["type"] == "Polygon" else g["coordinates"]
def lines(g):
    t, c = g["type"], g["coordinates"]
    return [c] if t == "LineString" else c if t in ("MultiLineString", "Polygon") else [r for p in c for r in p]
def area(ring): return abs(sum(a[0] * b[1] - b[0] * a[1] for a, b in zip(ring, ring[1:]))) / 2

# --- the picture under everything -----------------------------------------
W, H = 8192, 4096
def px(ring): return [((x + 180) / 360 * W, (90 - y) / 180 * H) for x, y, *_ in ring]
land, ids = Image.new("L", (W, H), 0), Image.new("L", (W, H), 0)
dl, di = ImageDraw.Draw(land), ImageDraw.Draw(ids)
countries, shapes = [], []
for f in load("ne_10m_admin_0_countries"):
    p = f["properties"]
    code = p.get("ISO_A2_EH") or p.get("ISO_A2") or "-"
    if code in ("-99", "-", None): code = {"Kosovo": "XK", "Northern Cyprus": "CY", "Somaliland": "SO"}.get(p["ADMIN"], "")
    if code and code not in [c["code"] for c in countries]:
        countries.append({"code": code, "name": p["NAME_LONG"], "lat": round(p["LABEL_Y"], 2), "lon": round(p["LABEL_X"], 2)})
    n = [c["code"] for c in countries].index(code) + 1 if code else 0
    shapes += [(area(q[0]), q, n) for q in polys(f["geometry"])]
assert len(countries) < 255
for _, q, n in sorted(shapes, key=lambda s: -s[0]): # an enclave lies on top of what surrounds it
    dl.polygon(px(q[0]), fill=255); di.polygon(px(q[0]), fill=n)
for f in load("ne_50m_lakes"):
    if f["properties"].get("scalerank", 9) <= 2:
        for q in polys(f["geometry"]): dl.polygon(px(q[0]), fill=0)
night = np.asarray(Image.open(os.path.join(src, "night.jpg")).convert("RGB")).astype(float)
# City lights are yellow; the moonlit ground of the picture is blue.
glow = np.clip((night[..., 0] * 0.6 + night[..., 1] * 0.4 - 22) * 1.7, 0, 255).astype(np.uint8)
for w, name in ((4096, "base"), (2048, "base-small")):
    size = (w, w // 2)
    out = Image.merge("RGB", (land.resize(size, Image.BOX), ids.resize(size, Image.NEAREST), Image.fromarray(glow).resize(size, Image.BOX)))
    out.save(os.path.join(globe, name + ".png"), optimize=True)

# --- lines --------------------------------------------------------------
def thin(line, tol):
    """Douglas-Peucker without recursion."""
    keep, todo = {0, len(line) - 1}, [(0, len(line) - 1)]
    while todo:
        a, b = todo.pop()
        (x0, y0), (x1, y1) = line[a][:2], line[b][:2]
        dx, dy = x1 - x0, y1 - y0; d = math.hypot(dx, dy)
        best, at = 0, None
        for i in range(a + 1, b):
            x, y = line[i][:2]
            far = abs((x - x0) * dy - (y - y0) * dx) / d if d else math.hypot(x - x0, y - y0)
            if far > best: best, at = far, i
        if best > tol: keep.add(at); todo += [(a, at), (at, b)]
    return [line[i] for i in sorted(keep)]

def pack(groups, name, across=4096):
    """Three rows for each row of points: longitude, latitude, (end of a line?, kind).
    Both axes in 24 bits. One mesh holds at most 32000 points."""
    pts = []
    for kind, part in groups:
        for line in part:
            if len(line) == 2: # line.vert needs a point that is no end
                line = [line[0], [(line[0][k] + line[1][k]) / 2 for k in (0, 1)], line[1]]
            for i, (x, y, *_) in enumerate(line):
                pts.append((x, y, 255 if i in (0, len(line) - 1) else 0, kind))
    rows = math.ceil(len(pts) / across)
    out = np.zeros((rows * 3, across, 3), np.uint8)
    for i, (x, y, end, kind) in enumerate(pts):
        r, c = i // across * 3, i % across
        for k, v in enumerate(((x + 180) / 360, (y + 90) / 180)):
            n = min(0xffffff, max(0, round(v * 0xffffff)))
            out[r + k, c] = (n >> 16, n >> 8 & 255, n & 255)
        out[r + 2, c] = (end, kind, 0)
    Image.fromarray(out).save(os.path.join(globe, name), optimize=True)
    return len(pts)

def group(n, tol, keep=lambda p: True, least=0):
    out = [thin(l, tol) for f in load(n) if keep(f["properties"]) for l in lines(f["geometry"])]
    return [l for l in out if len(l) > 2 or least == 0]
groups = [(0, group("ne_50m_coastline", 0.022, least=3)),
          (0, group("ne_50m_lakes", 0.03, lambda p: p.get("scalerank", 9) <= 1, 3)),
          (1, group("ne_50m_admin_0_boundary_lines_land", 0.02)),
          (2, group("ne_50m_admin_1_states_provinces_lines", 0.03))]
print([(k, sum(map(len, g))) for k, g in groups], "points:", pack(groups, "lines.png"))
open(os.path.join(globe, "countries.js"), "w").write(".pragma library\n// Made by apps/crates/skulk-core/data/make.py. The number of a country in base.png is its place here, from 1.\nvar codes = " + json.dumps([c["code"] for c in countries]) + "\n")
json.dump(countries, open(os.path.join(here, "countries.json"), "w"), ensure_ascii=False, separators=(",", ":"))

# --- cities, the biggest first ---------------------------------------------
rows = []
with zipfile.ZipFile(os.path.join(src, "cities5000.zip")).open("cities5000.txt") as f:
    for line in io.TextIOWrapper(f, "utf-8"):
        c = line.rstrip("\n").split("\t")
        rows.append((int(c[14]), c[1], c[2], c[8], float(c[4]), float(c[5]), c[7]))
rows = [r for r in rows if r[6] != "PPLX"] # districts of a city
rows.sort(key=lambda r: -r[0])
out = bytearray()
for pop, name, plain, cc, lat, lon, code in rows:
    b, p = name.encode()[:120], (plain if plain != name else "").encode()[:120]
    out += struct.pack("<ffI2sBBB", lat, lon, pop, cc.encode(), code == "PPLC", len(b), len(p)) + b + p
gzip.GzipFile(os.path.join(here, "cities.bin.gz"), "wb", 9, mtime=0).write(bytes(out))
print(len(rows), "cities")
