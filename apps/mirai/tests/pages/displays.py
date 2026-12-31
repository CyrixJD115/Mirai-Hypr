"""Displays, used as a person would. Hyprland's stand-in keeps what it is told about its screens."""
import re
from pages._computer import Computer

MODES = ["2560x1440@165.00Hz", "2560x1440@143.97Hz", "2560x1440@59.95Hz", "1920x1080@165.00Hz", "1920x1080@60.00Hz", "1280x720@60.00Hz"]


class Screens:
    """What Hyprland does with hl.monitor: it adds to what it knew, and forgets all of it with a reload."""
    def __init__(self, d, all=None):
        self.d, self.told = d, []
        self.first = all or [("eDP-1", "HP", "Victus 16.1", 0, 1920, 1080, 144.0), ("DP-1", "Dell Inc.", "S2721DGF", 1920, 2560, 1440, 143.97), ("HDMI-A-1", "LG Electronics", "24MK430H", 4480, 1920, 1080, 60.0)]
        self.reload()
        d.answers["j/monitors"], d.answers["eval"], d.answers["reload"] = self.say, self.hear, self.reload
    def reload(self, *_):
        self.now = {n: {"name": n, "make": make, "model": model, "x": x, "y": 0, "width": w, "height": h, "refreshRate": r, "scale": 1, "transform": 0, "vrr": False, "disabled": False, "mirrorOf": "none",
                        "availableModes": [m for m in MODES if int(m.split("x")[0]) <= w] + ([f"{w}x{h}@{r:.2f}Hz"] if n == "eDP-1" else [])} for n, make, model, x, w, h, r in self.first}
        lua = self.d.at / "home/.config/hypr/den.lua"
        if lua.exists(): self.hear(lua.read_text(), quiet=True)
        return "ok"
    def say(self, _): return [m | {"id": i} for i, m in enumerate(self.now.values())]
    def hear(self, said, quiet=False):
        for one in re.findall(r"hl\.monitor\(\{(.*?)\}\)", said):
            v = dict(re.findall(r'(\w+) = ("[^"]*"|[\w.\-]+)', one)); text = lambda k: v[k].strip('"')
            if not quiet: self.told.append(one)
            m = self.now[text("output")]
            if "disabled" in v: m["disabled"] = v["disabled"] == "true"
            if "mode" in v:
                size, rate = text("mode").split("@"); m["width"], m["height"] = map(int, size.split("x")); m["refreshRate"] = float(rate)
                m["x"], m["y"] = map(int, text("position").split("x")); m["scale"], m["transform"], m["vrr"] = float(v["scale"]), int(v["transform"]), v["vrr"] == "1"
            if "mirror" in v: m["mirrorOf"] = str(list(self.now).index(text("mirror"))) if text("mirror") else "none"
        return "ok" if not quiet else None


SHOTS = {}


def prepare(d): Computer(d); d.monitors = Screens(d)


def test(t):
    pass
