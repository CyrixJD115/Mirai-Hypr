"""A made-up desk to take pictures of: two screens with windows, a bar and words on
them, and stand-ins for the programs that would look at the real one."""
import json, os, pathlib, subprocess, sys
sys.path.insert(0, os.path.join(os.path.dirname(__file__), "../../mirai/tests"))
from desk import Desk
from PIL import Image, ImageDraw, ImageFont

SCREENS = [("DP-4", 0, 960, 540), ("DP-6", 960, 1280, 720)]
LEFT = {"address": "0xa1", "class": "kitty", "title": "fox@den: ~/projects", "at": [40, 60], "size": [420, 300], "floating": False, "focusHistoryID": 1}
WIDE = {"address": "0xa2", "class": "firefox", "title": "The quick brown fox - a very long title of a page that goes on and on", "at": [1000, 80], "size": [900, 560], "floating": False, "focusHistoryID": 0}
OVER = {"address": "0xa3", "class": "org.mirai.Den", "title": "Mirai Den", "at": [300, 200], "size": [380, 260], "floating": True, "focusHistoryID": 2}
SECRET = "password hunter2 card 4111 1111 1111 1234"

def font(size, bold=False): return ImageFont.truetype(f"/usr/share/fonts/noto/NotoSans-{'Bold' if bold else 'Regular'}.ttf", size)

def screens(at):
    """What each screen shows, as files that grim's stand-in hands out."""
    at.mkdir(parents=True, exist_ok=True)
    for name, x, w, h in SCREENS:
        im = Image.new("RGB", (w, h), (18, 26, 44)); d = ImageDraw.Draw(im)
        for i in range(0, w, 8): d.line((i, h, i + h // 2, 0), fill=(20 + i * 30 // w, 34, 60 + i * 40 // w))
        d.rectangle((0, 0, w, 29), fill=(10, 14, 24)); d.text((12, 5), f"{name}   12:34   quiet", fill=(200, 230, 240), font=font(14))
        for c in (LEFT, WIDE, OVER):
            l, t = c["at"][0] - x, c["at"][1]; r, b = l + c["size"][0], t + c["size"][1]
            if r <= 0 or l >= w: continue
            light = c is WIDE
            d.rectangle((l, t, r - 1, b - 1), fill=(246, 247, 250) if light else (12, 18, 30), outline=(0, 224, 240))
            ink = (20, 24, 34) if light else (210, 230, 240)
            d.text((l + 16, t + 12), c["title"][:52], fill=ink, font=font(17, True))
            for i, line in enumerate(["The quick brown fox jumps over the lazy dog.", SECRET, "See https://example.org/fox and mail fox@example.org", "Pictures of the screen, words, marks and films."] * 5):
                if t + 48 + i * 24 > b - 28: break
                d.text((l + 16, t + 46 + i * 24), line, fill=ink, font=font(15))
        im.save(at / f"{name}.ppm")
    im = Image.new("RGB", (128, 128), (18, 26, 44)); ImageDraw.Draw(im).polygon([(64, 64), (64, 86), (70, 80), (80, 80)], fill=(255, 255, 255))
    im.save(at / "pointer.ppm")

def desk(folder, desktop=None, fine=1, **more):
    """`fine` is the scale of the right screen: it has as many pixels, and is that much smaller."""
    d = Desk(folder, screens=SCREENS, desktop=desktop, **more)
    pictures = pathlib.Path(folder).resolve() / "screens"; screens(pictures)
    at = lambda c: c | {"workspace": (lambda n: {"id": n, "name": str(n)})(1 if c["at"][0] < 960 else 2), "monitor": 0 if c["at"][0] < 960 else 1, "mapped": True, "hidden": False, "fullscreen": 0, "stableId": c["address"]}
    d.answers["j/clients"] = [at(c) for c in (LEFT, WIDE, OVER)]
    d.answers["j/activewindow"] = at(WIDE)
    d.answers["j/cursorpos"] = {"x": 200, "y": 150}
    d.answers["j/monitors"] = [{"id": i, "name": n, "x": x, "y": 0, "width": w, "height": h, "refreshRate": 60, "scale": fine if i else 1, "transform": 0, "focused": i == 0, "activeWorkspace": {"id": i + 1, "name": str(i + 1)}, "specialWorkspace": {"id": 0, "name": ""}} for i, (n, x, w, h) in enumerate(SCREENS)]
    bar = lambda i, x, w: {"address": f"0xb{i}", "x": x, "y": 0, "w": w, "h": 30, "namespace": "furarchy-panel:bar", "pid": 1}
    d.answers["j/layers"] = {"DP-4": {"levels": {"0": [], "1": [], "2": [bar(0, 0, 960)], "3": []}}, "DP-6": {"levels": {"0": [], "1": [], "2": [bar(1, 960, 1280)], "3": []}}}
    # The last word is the file; "-" is the way out.
    d.tool("grim", f'''for f; do :; done; o=; p=; while [ $# -gt 0 ]; do case $1 in -o) o=$2; shift;; -c) p=1;; -g) g=$2; shift;; esac; shift; done
[ -n "$o" ] && s={pictures}/$o.ppm || s={pictures}/pointer.ppm
[ "$f" = - ] && cat "$s" || cp "$s" "$f"''')
    keep = pathlib.Path(folder).resolve() / "clipboard"; keep.unlink(missing_ok=True)
    d.clipboard = keep
    d.tool("wl-copy", f"cat >{keep}")
    d.tool("wl-paste", f"cat {keep}")
    d.tool("notify-send"); d.tool("xdg-open"); d.tool("gio")
    d.env["PAWPRINT_INSIDE"] = "1"
    # Records a film that is there already, for as long as it is let.
    film = pathlib.Path(folder).resolve().parent / "film.mp4"
    if not film.exists(): subprocess.run(["ffmpeg", "-loglevel", "error", "-f", "lavfi", "-i", "testsrc2=size=640x360:rate=30:duration=4", "-pix_fmt", "yuv420p", str(film)], check=True)
    d.tool("wf-recorder", f"""while [ $# -gt 0 ]; do case $1 in -f) f=$2;; esac; shift; done
trap 'cp {film} "$f"; exit 0' INT TERM
: >"$f"; while :; do sleep .05; done""")
    d.tool("pactl", "echo out")
    d.films = pathlib.Path(d.env["HOME"]) / "Videos"
    d.pictures = pathlib.Path(d.env["HOME"]) / "Pictures/Screenshots"
    return d
