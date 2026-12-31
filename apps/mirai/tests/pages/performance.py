"""Performance, used as a person would. What the processor does is made up."""
import json, os, threading, time

def told(d, load=62.0, held=55.0, **levels):
    """As if `den watch` had looked just now."""
    at = d.run_dir / "furarchy"; at.mkdir(exist_ok=True)
    all = {"Widgets": 75, "Panels": 75, "Wallpaper": 75, "Windows": 75, "Bars": 75, "Apps": 75} | levels
    for name, v in (("tuner.json", {"levels": all, "plain": False, "windows_plain": False, "app_fps": 60, "refresh": 144}), ("tuner-now.json", {"load": load, "held": held})):
        (at / "new").write_text(json.dumps(v)); os.replace(at / "new", at / name)

OPEN = 'root.go("Performance")', "0", "0", "0"
SHOTS = {
    "performance": ({"tuner": True}, [*OPEN, "0"], 1200, 820, told),
    "performance-synth": ({"tuner": True, "tunerBars": "own"}, [*OPEN, 'hand.tap("part 5")', "0", "0"], 1200, 1300, told),
    "performance-ember-fixed": ({"tuner": True, "theme": "furarchy-ember", "tunerPanels": "never"}, [*OPEN, 'hand.tap("part 2")', "0", "0"], 1200, 820, told),
    "performance-small": ({"tuner": True}, [*OPEN, "0"], 760, 1000, told),
    "performance-soft": ({"tuner": True, "hologram": False}, [*OPEN, "0"], 1200, 820, told),
    "performance-still": ({"tuner": True, "motion": False}, [*OPEN, "0"], 1200, 820, told),
}

def spot(x, y, button=""): return f'const c = hand.find("curve"); hand.tap(c, c.px({x}), c.py({y}){button})'
def said(log): return [l.split("SAID ", 1)[1] for l in log.splitlines() if "SAID " in l]
def quiet(log): return all("SAID" in l for l in log.strip().splitlines())
STATE = 'Rt.state.performance'

def test(t):
    say, P = t.say, t.P
    kept = lambda d, key="tunerCurve": d.desktop().get(key)
    with t.Desk(t.out / "desk-performance", desktop={"tuner": True}) as d:
        def run(*a, **k): told(d); return d.run(t.program, *a, **k)
        code, log = run(["0", say('hand.find("says").text'), say(f'{P}.load.tabs.map(t => t[0])'), say('Math.round(hand.find("load").shown)'),
            spot(55, 90), "0", say(f'{STATE}.points.length + " chosen " + {STATE}.chosen'), 'hand.drag("point 2", 60, 30)', "0", say(f'JSON.stringify({STATE}.points[2])')], "Performance")
        w = said(log)
        t.check("the reading, and what each part draws with it", w[:3] == ["Shared rate   75%", "75 %,22 fps,108 fps,18 fps,108 fps,18 fps,45 fps", "62"], log)
        t.check("a click adds a point, which is meant then", w[3] == "6 chosen 2", log)
        t.check("dragging moves it", kept(d) and len(kept(d)) == 6 and 58 <= kept(d)[2][0] <= 69 and kept(d)[2][1] < 85, str(kept(d)) + log)
        t.check("nothing is wrong in its words", quiet(log), log)

        code, log = run(["0", 'hand.drag("point 2", 900, 0)', "0", say(f'JSON.stringify({STATE}.points[2])'), 'const c = hand.find("curve"); const p = Rt.state.performance.points[2]; hand.tap(c, c.px(p[0]), c.py(p[1]), "right")', "0", say(f'{STATE}.points.length'),
            spot(70, 50), 'hand.key("Right")', "0", 'hand.key("Shift+Up")', "0", say(f'JSON.stringify({STATE}.points[2])'), 'hand.key("Ctrl+Right")', "0", 'hand.key("Delete")', "0", say(f'JSON.stringify({STATE}.points)'), 'hand.key("Ctrl+Z")', "0", say(f'{STATE}.points.length')], "Performance")
        w = said(log)
        t.check("it does not pass its neighbour", w[0].startswith("[69,"), log)
        t.check("the right button takes it away", w[1] == "5", log)
        t.check("the arrow keys, Ctrl and Delete", w[2:4] == ["[71,55]", "[[0,100],[40,100],[71,55],[100,10]]"], log)
        t.check("and it can be undone", w[4] == "5" and len(kept(d)) == 5 and quiet(log), log)

        code, log = run(["0", 'hand.tap("part 5")', "0", say(f'{STATE}.mode + " " + {STATE}.locked + " " + hand.find("locked").text'), spot(20, 20), "0", say(f'{STATE}.points.length'),
            f'{P}.editor; hand.find("copy")', 'root.ask("performance.mode", "own")', "0", 'hand.tap("preset 4")', "0", "0", say(f'JSON.stringify({STATE}.points) + {STATE}.preset'), say('JSON.stringify(hand.find("curve").shown)'),
            'hand.tap("copy")', "0", say(f'{STATE}.points.length'), 'root.ask("performance.mode", "never")', "0", say(f'{STATE}.locked + " " + {P}.load.tabs[5][0]'), 'hand.tap("part 0")', "0", say(f'{STATE}.points.length')], "Performance")
        w = said(log)
        t.check("a part follows the shared curve, which cannot be changed there", w[0].startswith("shared true Follows the shared curve.") and w[1] == "5", log)
        t.check("a curve of its own, from a preset, in one shape with its points", w[2] == "[[0,100],[100,0]]4" and w[3] == "[[0,100],[0,100],[100,0],[100,0]]", log)
        t.check("the shared one is copied", w[4] == "5" and len(kept(d, "tunerCurveBars")) == 5, log)
        t.check("or its rate is fixed", w[5] == "true 24 fps" and d.desktop()["tunerBars"] == "never" and len(kept(d)) == 5, log)

        code, log = run(["0", 'const l = hand.find("point y").bar; hand.tap(l, l.width - 9)', "0", say(f'JSON.stringify({STATE}.points[2])'), *t.reach("desktop:barsFps"), 'hand.tap("typed Sound bars")', 'hand.key("Ctrl+A")', 'hand.type("48")', 'hand.key("Return")', "0", say('hand.find("typed Sound bars").text')], "Performance")
        t.check("a slider moves the chosen point", said(log)[0] == "[71,100]" or said(log)[0] == "[70,100]", log)
        t.check("a frame rate can be typed", d.desktop().get("barsFps") == 48 and said(log)[-1] == "48" and quiet(log), log)

        code, log = run(['hand.key("Ctrl+K")', "0", 'hand.type("widgets: own curve")', "0", 'hand.key("Return")', "0", "0", "0", "0", say(f'here.name + " " + {STATE}.part')], "Windows")
        t.check("search leads to the curve of a part", said(log) == ["Performance 1"] and quiet(log), log)

        # The processor gets busy while somebody reads further down.
        later = threading.Timer(3.5, lambda: told(d, 95, 90, Bars=20)); later.start()
        code, log = run(["page.contentY = 200", 'hand.find("point 2")', say('"at " + page.contentY + " " + Rt.state.load.now'), *["0"] * 6, say('"at " + page.contentY + " " + Rt.state.load.now + " " + Math.round(hand.find("load").shown) + " " + hand.find("load").danger')], "Performance")
        later.join()
        w = said(log)
        t.check("a new reading leaves the page where it is", w == ["at 200 62,55", "at 200 95,90 95 true"], log)

        os.remove(d.run_dir / "furarchy/tuner-now.json")
        code, log = d.run(t.program, ["0", say('hand.find("says").text + Rt.state.load.now'), 'hand.tap("tuner")', "0", say('hand.find("says").text')], "Performance")
        t.check("without readings, and switched off", said(log) == ["Waiting for a readingnull", "Automatic tuning off"] and d.desktop()["tuner"] is False and quiet(log), log)
