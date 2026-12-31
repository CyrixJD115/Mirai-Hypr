"""Displays, used as a person would. Hyprland's stand-in keeps what it is told about its screens."""
import json, re, subprocess, time
from pages._computer import Computer, clean, inside, said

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


def prepare(d): Computer(d); d.monitors = Screens(d)


OPEN = ['root.go("Displays")', *["0"] * 6]
SHOTS = {
    "displays": ({}, OPEN, 1200, 820, prepare),
    "displays-ember": ({"theme": "furarchy-ember"}, OPEN, 1200, 820, prepare),
    "displays-small": ({}, OPEN, 760, 520, prepare),
    "displays-soft": ({"hologram": False}, OPEN, 1200, 820, prepare),
    "displays-still": ({"motion": False}, OPEN, 1200, 820, prepare),
    "displays-large": ({}, OPEN, 1200, 1100, prepare),
    "displays-dragging": ({}, [*OPEN, 'hand.drag("screen HDMI-A-1", -300, -90)'], 1200, 820, prepare),
    "displays-trying": ({}, [*OPEN, 'Rt.call("displays.set", ["scale", 1.25])', "0", 'hand.tap("try")', "0", "0", "0"], 1200, 820, prepare),
    "displays-mirror": ({}, [*OPEN, 'Rt.call("displays.pick", "HDMI-A-1")', "0", 'Rt.call("displays.set", ["mirror", "DP-1"])', "0", "0"], 1200, 820, prepare),
    "displays-opening": ({"holoDuration": 1200, "motionSpeed": 0.5}, [*OPEN, "root.arrive()", "0"], 1200, 820, prepare),
}


def test(t):
    O = "Rt.state.displays"
    places = O + '.all.map(s => s.name + ":" + s.x + "," + s.y).join(" ")'
    saved = lambda d: json.loads((d.config / "hyprland.json").read_text()).get("screens", []) if (d.config / "hyprland.json").exists() else []
    at = lambda m: {n: (s["x"], s["y"]) for n, s in m.now.items() if not s["disabled"]}
    with t.Desk(t.out / "displays") as d:
        prepare(d); m = d.monitors; first = json.dumps(m.now)
        code, log = d.run(t.program, ["0", "0", t.say(places), t.say(f'{O}.picked + {O}.rows.map(r => r.s.key) + {O}.changed'), 'hand.drag("screen HDMI-A-1", -760, 10)', "0", "0", t.say(places + f' + {O}.picked + {O}.changed'),
            'hand.tap("reset")', "0", "0", t.say(places + f' + {O}.changed'), 'hand.find("screen DP-1").forceActiveFocus(); hand.key("Left")', "0", t.say(places)], "Displays")
        s = said(log)
        t.check("shows the screens as they stand, and what the first can do", s[:2] == ["eDP-1:0,0 DP-1:1920,0 HDMI-A-1:4480,0", "eDP-1on,size,rate,scale,turn,vrr,mirrorfalse"], log)
        t.check("one that is dragged lands beside the others, level with them", len(s) > 2 and s[2] == "eDP-1:1920,0 DP-1:3840,0 HDMI-A-1:0,0HDMI-A-1true", log)
        t.check("reset, and the arrow keys", s[3:] == ["eDP-1:0,0 DP-1:1920,0 HDMI-A-1:4480,0false", "eDP-1:2560,0 DP-1:0,0 HDMI-A-1:4480,0"], log)
        t.check("a plan alone changes nothing", m.told == [] and json.dumps(m.now) == first and not saved(d), str(m.told))
        t.check("nothing is wrong in its words", clean(log), log)

        def option(key, x): return f'page.reveal(hand.find("option {key}"))', "0", f'const l = hand.find("option {key}").line; hand.tap(l, l.width - {x})', "0"
        code, log = d.run(t.program, ["0", "0", 'hand.tap("screen DP-1")', "0", *option("on", 30), "0", "page.contentY = 0", "0", t.say(places + f' + {O}.rows.map(r => r.s.key)'), 'hand.tap("try")', "0", "0", t.say(f'hand.find("keep") !== null && activeFocusItem.objectName'), t.say(f'{O}.until - Date.now() > 12000'), 'hand.tap("screen eDP-1")', 'hand.tap("keep")', "0", "0", "0", t.say(f'{O}.until + " " + {O}.changed'), t.say("Rt.state.undo")], "Displays", wait=2600)
        s = said(log)
        t.check("without the middle one the others move together", s and s[0].startswith("eDP-1:0,0") and "HDMI-A-1:1920,0on" in s[0], log)
        t.check("a try asks whether it can be seen, and what is safe is chosen", s[1:3] == ["back", "true"], log)
        t.check("kept, it is a setting and one step to undo", s[3:] == ["null false", "Screens"] and at(m) == {"eDP-1": (0, 0), "HDMI-A-1": (1920, 0)} and [x["on"] for x in saved(d)] == [True, False, True], log + str(at(m)))
        code, log = d.run(t.program, ["0", 'hand.key("Ctrl+Z")', "0", "0", "0"], "Displays")
        t.check("which brings the old ones back", at(m) == {"eDP-1": (0, 0), "DP-1": (1920, 0), "HDMI-A-1": (4480, 0)}, str(at(m)))

        off = lambda name: ['page.contentY = 0', "0", f'hand.tap("screen {name}")', "0", *option("on", 30)]
        code, log = d.run(t.program, ["0", "0", *off("DP-1"), *off("HDMI-A-1"), "0", t.say(f'{O}.rows.map(r => r.s.key)'), t.say(f'{O}.picked'), 'Rt.call("displays.pick", "eDP-1")', "0", t.say(f'{O}.rows.map(r => r.s.key)'), 'root.ask("displays.set", ["on", false])', "0", t.say(f'{O}.all[0].on + text.text')], "Displays", step=400)
        t.check("the last one cannot be switched off", said(log) == ["on", "HDMI-A-1", "size,rate,scale,turn,vrr", "trueone screen must stay on"], log)

        # Nobody answers.
        m.told.clear()
        turn = ['Rt.call("displays.set", ["turn", 2])', "0", "0", 'hand.tap("try")', "0", "0", t.say(f'{O}.until !== null')]
        code, log = d.run(t.program, ["0", "0", *turn, *["0"] * 33, t.say(f'{O}.until + " " + {O}.changed + text.text')], "Displays")
        t.check("without an answer they go back by themselves", said(log) == ["true", "null falseNobody answered, so the screens are as they were."] and m.now["eDP-1"]["transform"] == 0 and any("transform = 2" in x for x in m.told), log + str(m.told))
        t.check("and nothing of it is kept", saved(d) == [] and clean(log), str(saved(d)))

        code, log = d.run(t.program, ["0", "0", *turn, 'hand.key("Return")', "0", "0", "0", t.say(f'{O}.until + " " + {O}.changed'), 'hand.tap("screen eDP-1")'], "Displays")
        t.check("Enter goes back at once", said(log) == ["true", "null false"] and m.now["eDP-1"]["transform"] == 0, log)

        # The window is lost in the middle of it.
        m.told.clear()
        env = d.env | {"QT_QPA_PLATFORM": "offscreen", "QT_QUICK_BACKEND": "software", "RT_SHOT": str(d.at / "lost.png"), "RT_STEP": "500", "RT_WAIT": "1800", "RT_SCRIPT": "\n".join(["0", "0", *turn, *["0"] * 60])}
        p = subprocess.Popen([t.program, "Displays"], env=env, stderr=subprocess.PIPE, text=True)
        for _ in range(100):
            if m.now["eDP-1"]["transform"] == 2: break
            time.sleep(.1)
        shown = m.now["eDP-1"]["transform"]; p.kill(); p.wait(); began = time.time()
        while m.now["eDP-1"]["transform"] != 0 and time.time() - began < 20: time.sleep(.1)
        t.check("also when the window is killed meanwhile", shown == 2 and m.now["eDP-1"]["transform"] == 0 and 12 < time.time() - began < 17, f"{shown} {time.time() - began} {p.stderr.read()}")

        d.answers["eval"] = "error: return x:1: no such monitor"
        code, log = d.run(t.program, ["0", "0", 'Rt.call("displays.set", ["scale", 1.5])', "0", "0", 'hand.tap("try")', "0", "0", t.say(f'{O}.until + " " + {O}.changed + text.text')], "Displays")
        t.check("what Hyprland refuses is said, and not left half done", said(log) == ["null falseno such monitor"] and d.heard[-2:] != [] and "reload" in d.heard, log)

    with t.Desk(t.out / "displays-one") as d:
        Computer(d); Screens(d, [("a-screen-with-a-very-long-name-1", "", "", 0, 5120, 1440, 119.98)])
        code, log = d.run(t.program, ["0", "0", t.say(places + f' + {O}.rows.map(r => r.s.key)'), 'hand.drag("screen a-screen-with-a-very-long-name-1", 90, 40)', "0", "0", t.say(places + f' + {O}.changed')], "Displays")
        t.check("a computer with one screen", said(log) == ["a-screen-with-a-very-long-name-1:0,0size,rate,scale,turn,vrr", "a-screen-with-a-very-long-name-1:0,0false"] and clean(log), log)
        code, log = d.run(t.program, ["0", "0", t.say(f'{O}.known + " " + {O}.all.length')], "Displays", HYPRLAND_INSTANCE_SIGNATURE="")
        t.check("without Hyprland", said(log) == ["true 0"] and clean(log), log)
