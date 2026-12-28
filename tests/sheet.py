"""Contact sheet of dumped frames: tests/sheet.py <output dir>"""
import glob, re, sys
from PIL import Image
o = sys.argv[1]
info = [(f, *map(float, re.findall(r'_(\d+)x(\d+)_([\d.]+)\.rgba', f)[0])) for f in sorted(glob.glob(o + '/frames/*.rgba'))]
runs, cur = [], [info[0]]
for a, b in zip(info, info[1:]):
    if b[1:3] == a[1:3] and b[3] >= a[3]: cur.append(b)
    else: runs.append(cur); cur = [b]
runs.append(cur)
closing = max((r for r in runs if r[-1][3] > .8), key=len, default=[])
print('frames', len(info), 'closing run', len(closing))
def cell(i):
    f, w, h, _ = i; w, h = int(w), int(h)
    im = Image.frombytes('RGBa', (w, h), open(f, 'rb').read()).convert('RGBA'); im.thumbnail((470, 300))
    bg = Image.new('RGBA', (480, 310), (18, 35, 62, 255)); bg.alpha_composite(im, ((480-im.width)//2, (310-im.height)//2)); return bg
pick = lambda r, n: [r[round(k*(len(r)-1)/(n-1))] for k in range(n)] if r else []
sheet = Image.new('RGBA', (1920, 1240))
for k, i in enumerate(pick(info[:18], 8) + pick(closing, 8)): sheet.paste(cell(i), ((k % 4)*480, (k//4)*310))
sheet.convert('RGB').save(o + '/sheet.png')
