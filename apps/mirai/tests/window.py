#!/usr/bin/env python3
"""Uses the real window as a person would, on a made-up desktop without a
screen. usage: tests/window.py PROGRAM OUT [PAGE…]
Without a page: the window itself and all pages. `window` is the window alone;
the others are the files in tests/pages, each with a `test(t)`."""
import importlib, json, os, pathlib, re, shutil, subprocess, sys, time
from types import SimpleNamespace
sys.path.insert(0, os.path.dirname(__file__))
from desk import Desk

out = pathlib.Path(sys.argv[2]).resolve(); out.mkdir(parents=True, exist_ok=True)
bin_ = out / "bin"; shutil.rmtree(bin_, ignore_errors=True); bin_.mkdir()
program = bin_ / "mirai-den"; shutil.copy(sys.argv[1], program)
# `den`, which only notes what it was asked.
(bin_ / "den").write_text(f'#!/bin/sh\necho "$*" >>{out}/den.log\n[ "$1" = panel ] && {{ echo "den: the shell does not run" >&2; exit 1; }}\nexit 0\n'); (bin_ / "den").chmod(0o755)
bad = 0
def check(what, good, more=""):
    global bad
    bad += not good
    print("ok  " if good else "BAD ", what, "" if good else more)
def say(x): return f'console.warn("SAID " + ({x}))'
ADOPT = 'hand.tap("adopt")'
P = "body.item"
def part(d, id): return next(q for p in d.panels()["panels"] for q in p["parts"] if q["id"] == id)
def panel(d, id): return next(p for p in d.panels()["panels"] if p["id"] == id)
def reach(key, inside=0): return f'page.reveal({P}.find("{key}"))', "0"

# Every name in the list on the left.
PAGES = re.findall(r'\be\("([^"]+)"', (pathlib.Path(__file__).parents[1] / "src/nav.rs").read_text())

def window():
    H = "body.item"
    with Desk(out / "desk") as d:
        code, log = d.run(program, [say('here.name + " " + Rt.state.live.rings.map(r => r.name)'), "0", "0", "0", say('Rt.state.facts.user + " " + Rt.state.facts.lines.map(l => l[0])'), say('Rt.state.live.rings.slice(1).every((r, i) => Math.round(' + H + '.shown(i + 1) * 100) === Math.round(r.value * 100))'),
            "page.contentY = 60", say('"n" + Rt.state.live.n'), "0", "0", "0", "0", "0", say('"n" + Rt.state.live.n + " at " + page.contentY')])
        seen = [int(l.split("SAID n")[1].split()[0]) for l in log.splitlines() if "SAID n" in l]
        check("begins at Home, with what is known", "SAID Home Processor,Memory,Disk" in log and "SAID fox " in log and "Kernel" in log and "Screens" in log, log)
        check("rings arrive at the reading", "SAID true" in log, log)
        check("readings go on, and the page stays where it is", len(seen) == 2 and seen[1] > seen[0] and " at 60" in log, log)
        check("nothing is wrong in its words", all("SAID" in l for l in log.strip().splitlines()), log)

        code, log = d.run(program, ["0", 'root.go("Windows"); root.go("Alerts"); root.go("Sounds")', "0", "0", say('here.name + " " + nav.here'), say('"n" + Rt.state.live.n'), "0", "0", "0", "0", "0", say('"n" + Rt.state.live.n'),
            'root.go("Windows"); root.go("Sounds")', "0", "0", say('"back " + here.name + part(9)'), 'Rt.said("to", "bar")', "0", "0", say("here.name"), 'hand.key("Ctrl+1")', "0", "0", say('"key " + here.name')])
        n = [l.split("SAID n")[1] for l in log.splitlines() if "SAID n" in l]
        check("of pages asked for quickly only the last comes", "SAID Sounds Sounds" in log, log)
        check("nothing is read once Home is left", len(n) == 2 and n[0] == n[1], log)
        check("turning back halfway keeps the page", "SAID back Sounds1" in log, log)
        check("another start leads to its page", "SAID Panels" in log and "SAID key Home" in log, log)

        ask = 'root.confirm({ title: "Delete it?", text: "Gone.", yes: "Delete", danger: true }).then(a => console.warn("SAID answer " + a))'
        code, log = d.run(program, ['nav.children[1].forceActiveFocus()', 'hand.key("Tab")', ask, "0", 'hand.key("Return")', "0", say('"over:" + root.over'), ask, "0", 'hand.key("Tab")', 'hand.key("Return")', "0", ask, "0", 'hand.key("Tab")', 'hand.key("Tab")', 'hand.key("Tab")', say('activeFocusItem.objectName'), 'hand.key("Escape")', "0", ask, "0", 'hand.tap("yes")', "0"])
        check("a question: what is safe is chosen, Tab stays within, Escape is no", [l.split("answer ")[1] for l in log.splitlines() if "answer" in l] == ["false", "true", "false", "true"] and "SAID over:" in log and ("SAID yes" in log or "SAID no" in log), log)

        code, log = d.run(program, ['root.say("One.")', "0", 'root.say("Two.", true); ' + say('"first " + text.text'), "0", "0", say('"then " + text.text')])
        check("one message goes before the next comes", "SAID first One." in log and "SAID then Two." in log, log)

        code, log = d.run(program, ["0", "0", say(H + '.facts.lines.map(l => l[0])'), say('hand.find("user").width <= body.width')], USER="somebody-with-a-very-long-name-that-goes-on-and-on-and-on", HYPRLAND_INSTANCE_SIGNATURE="")
        check("without Hyprland and with a very long name", "SAID Machine,System" in log and "Screens" not in log and "SAID true" in log and all("SAID" in l for l in log.strip().splitlines()), log)

    with Desk(out / "desk") as d:
        code, log = d.run(program, [say(f'{P}.o.all.length + " " + here.name'), ADOPT, "0", say(f'{P}.o.all.map(p => p.name) + " " + {P}.o.main')], "Panels")
        check("begins without panels, and makes them of the bar and dock", code == 0 and "SAID 0 Panels" in log and "SAID Bar,Small bar,Dock DP-6" in log, log)
        check("nothing is wrong in its own words", all("SAID" in l for l in log.strip().splitlines()), log)
        old = (d.config / "panels.json").read_text()

        code, log = d.run(program, ['hand.tap("panel dock")', "0", 'hand.tap("chip apps")', "0", say(f'{P}.sort.title + "/" + {P}.names'), *reach("mark"),
            f'hand.tap({P}.find("mark").line, {P}.find("mark").line.width - 60)', "0", say("Rt.state.undo"), 'hand.key("Ctrl+Z")', "0", say('text.text'), 'hand.key("Ctrl+Shift+Z")', "0", say(f'JSON.stringify({P}.part.set)')], "Panels")
        check("a part has its own options and those of all parts", "SAID Apps/Apps,Look,Behaviour" in log, log)
        check("a choice, undone and done again", "SAID Undone: Apps in Dock: Open marks" in log or "SAID Undone:" in log, log)
        check("and it is saved", part(d, "apps")["set"].get("mark") == "none", json.dumps(part(d, "apps")) + log)

        code, log = d.run(program, ['hand.tap("panel dock")', "0", *reach("thick"), f'const l = {P}.find("thick").line; hand.tap(l, l.width - 18 - 94 - 210 + 202)', "0", "0", *reach("fit"), say(f'{P}.find("length").visible'),
            f'const l = {P}.find("fit").line; hand.tap(l, l.width - 60)', "0", say(f'{P}.find("length").visible'), *reach("where"), f'const l = {P}.find("where").line; hand.tap(l, l.width - 60)', "0", say(f'JSON.stringify({P}.home.v.where)')], "Panels")
        v = panel(d, "dock")["set"]
        check("a slider, to its end", v.get("thick") == 128, str(v) + log)
        check("what depends on another option comes and goes", "SAID false" in log and "SAID true" in log and v.get("fit") == "custom", str(v) + log)
        check("screens can be chosen", v.get("where") == "chosen", str(v) + log)

        code, log = d.run(program, ["root.height = 1700", 'hand.tap("add")', "0", 'hand.type("weath")', 'hand.tap("add weather")', "0", say(f'{P}.home.parts.length + " " + {P}.o.picked'), 'hand.tap("remove part")', "0", say("text.text"), 'hand.tap("chip clock")', 'hand.drag("chip clock", 0, -84)', "0", "0",
            say(f'{P}.home.parts.map(q => q.key)'), 'hand.tap("chip left")', 'hand.key("Alt+Right")', "0", say(f'{P}.home.parts.slice(0, 3).map(q => q.key)'),
            'hand.tap("remove part")', "0", 'hand.tap("panel small-bar")', "0", 'hand.tap("chip left-2")', "0", 'hand.tap("remove part")', "0", say("text.text")], "Panels")
        check("a part is added and goes again", "SAID 17 weather" in log and "SAID Weather removed." in log, log)
        check("dragging moves it", "SAID clock,left,codex" in log, log)
        check("so do the arrow keys", "SAID clock,codex,left" in log, log)
        check("the last button of a sidebar stays", [q["id"] for p in d.panels()["panels"] for q in p["parts"] if q["kind"] == "left"] == ["left-2"] and "last button" in log, log)

        code, log = d.run(program, ['hand.tap("screen DP-4")', "0", say(f'{P}.o.main'), 'hand.tap("new")', "0", say(f'{P}.home.name + " " + {P}.home.parts.length'), 'hand.tap("copy panel")', "0", 'hand.tap("remove panel")', "0", say("text.text"), 'hand.tap("edit")', "0", say("text.text")], "Panels")
        check("another main screen", "SAID DP-4" in log and d.panels()["main"] == "DP-4", log)
        check("a new panel, a copy and one less", "SAID Panel 0" in log and [p["name"] for p in d.panels()["panels"]].count("Panel") == 1, log)
        check("what the shell refuses is said", "SAID the shell does not run" in log, log)

        # Another program changes the panels while the window is open.
        d.env["RT_STEP"] = "900"
        env = d.env | {"QT_QPA_PLATFORM": "offscreen", "QT_QUICK_BACKEND": "software", "RT_SHOT": str(out / "outside.png"), "RT_STEP": "900", "RT_WAIT": "1800",
            "RT_SCRIPT": "\n".join(['page.contentY = 400', f'{P}.children[0].forceActiveFocus()', say(f'{P}.o.all.length + " " + page.contentY'), "0", "0", say(f'{P}.o.all.length + " " + page.contentY + " " + Look.accent')])}
        p = subprocess.Popen([program, "Panels"], env=env, stderr=subprocess.PIPE, text=True)
        time.sleep(3.2)
        (d.config / "new.json").write_text(old); os.replace(d.config / "new.json", d.config / "panels.json")
        (d.config / "hypr-shell.json").write_text(json.dumps(d.desktop() | {"theme": "furarchy-ember"}))
        log = p.communicate(timeout=60)[1]
        check("changes from outside show, and the page stays where it is", "SAID 4 400" in log and "SAID 3 400" in log, log)
        check("so does another theme", "#ff" in log.lower().rsplit("said", 1)[-1], log)

    with Desk(out / "desk") as d:
        code, log = d.run(program, [say("here.name"), *(f'page.reveal({P}.find("desktop:holoGlow"))', "0"), f'const l = {P}.find("desktop:holoGlow").line; hand.tap(l, l.width - 18 - 94 - 210 + 202)', "0", say("Look.o.glow"), 'hand.key("Ctrl+K")', "0", 'hand.type("corner radius")', "0", 'hand.key("Return")', "0", "0", "0", say('here.name + " " + (page.contentY >= 0) + " " + root.over')], "hologram")
        check("opens at a page by its name", "SAID Hologram" in log, log)
        check("a setting changes the window itself", "SAID 2" in log and d.desktop().get("holoGlow") == 2, log)
        check("search leads to the page", "SAID Windows true " in log, log)
        code, log = d.run(program, ['hand.key("Ctrl+H")', "0", say('inside.item.all[0].name + " " + inside.item.all[0].was + " " + inside.item.all[0].now'), 'hand.key("Escape")', "0", say('"over:" + root.over'), *(s for page in PAGES for s in (f'root.go("{page}")', "0", "0", say(f'"page {page} " + (here.name === "{page}" && here.kind !== "" && !!body.item)')))], "Windows")
        check("the history says what was and what is", "SAID Glow (The look) as usual 2.0" in log, log)
        check("every page is here", all(f"SAID page {page} true" in log for page in PAGES) and len(PAGES) > 35, log)
        code, log = d.run(program, ["0"], "nowhere")
        code, log2 = d.run(program, [say('root.here.name'), 'hand.tap("filter")', 'hand.type("blur")', "0", say("here.kind + Rt.state.values")], "everything")
        check("a page that is not there is no reason to stop", code == 0 and "SAID Everything" in log2, log + log2)

        # Closing at once must not lose what was just changed.
        code, log = d.run(program, ['set("desktop:holoGlow", 0.5); Qt.callLater(() => root.close())'], "Hologram", shot="", RT_SHOT="")
        check("closing at once keeps the last change", d.desktop().get("holoGlow") == 0.5, str(d.desktop().get("holoGlow")) + log)

        code, log = d.run(program, [say(f'{P}.o.themes.map(t => t.title) + " " + {P}.o.story.length + " " + Look.o.theme'), 'hand.tap("wear Furarchy")', "0", say("Look.o.theme")], "About")
        check("About tells the story, and its themes can be worn", "SAID Furarchy,Mirai 5 Mirai" in log and "SAID Furarchy" in log.splitlines()[-1] and d.desktop()["theme"] == "furarchy-vortex", log)

        # The hologram in kitty: its page, the switch, and kitty's own file as it was after it.
        kitty = d.config.parent / "kitty"; kitty.mkdir(); (kitty / "kitty.conf").write_text("custom_shaders cursor-warp")
        S = 'hand.find("kitty says").text'
        def there(): return (kitty / "den-holo.conf").read_text() if (kitty / "den-holo.conf").exists() else ""
        code, log = d.run(program, [say(S), *reach("desktop:kittyHolo"), f'const l = {P}.find("desktop:kittyHolo").line; hand.tap(l, l.width - 30)', "0", "0", say(S), *reach("desktop:kittyGlow"),
            f'const l = {P}.find("desktop:kittyGlow").line; hand.tap(l, l.width - 18 - 94 - 210 + 202)', "0", 'page.contentY = 0', "0", 'hand.tap("open kitty")', "0"], "terminal")
        def worn(): return (kitty / "shaders" / (there().split("custom_shaders ")[1].split()[0] + ".pipeline")).read_text()
        shader = worn()
        check("the terminal's page says how it stands", "SAID A sample. Kitty 0.51.1 stays" in log and "SAID On in every window of Kitty 0.51.1, together with cursor-warp." in log, log)
        check("kitty gets the shader, built before it is told", "var float GLOW 2.000" in shader and "cursor-warp\n" in there() and (kitty / "kitty.conf").read_text().endswith("include den-holo.conf\n") and "+runpy" in d.asked("kitty") and "-USR1 -x kitty" in d.asked("pkill"), shader + there())
        check("nothing is wrong in its words", all("SAID" in l for l in log.strip().splitlines()), log)
        check("a kitty to try", d.asked("kitty").endswith("\n\n"), d.asked("kitty"))
        code, log = d.run(program, ['root.wear("furarchy-ember")', "0", "0", 'set("desktop:kittyStyle", "cipher"); set("desktop:kittyBack", "hexagons"); set("desktop:kittyErase", 0.5)', "0", 'set("desktop:kittyOpen", 0.3); Qt.callLater(() => root.close())'], "Terminal", shot="", RT_SHOT="")
        now = worn()
        check("another theme and closing at once reach kitty", "UNFOLD 0.300" in now and "ACCENT float3(1.000" in now, now[:900] + log)
        check("a way of writing and a pattern can be chosen", all(l in now for l in ("var int STYLE 3\n", "var int BACK 2\n", "var float ERASE 0.500\n")) and not log.strip(), now[:900] + log)
        code, log = d.run(program, [*reach("desktop:kittyHolo"), 'hand.key("Ctrl+K")', "0", 'hand.type("glitch")', "0", 'hand.key("Return")', "0", "0", "0", say("here.name"), 'set("desktop:kittyHolo", false)', "0", "0"], "Terminal")
        check("search finds it, and off gives back what was there", "SAID Terminal" in log and (kitty / "kitty.conf").read_text() == "custom_shaders cursor-warp" and not there() and not list((kitty / "shaders").iterdir()), log + (kitty / "kitty.conf").read_text())
        d.tool("kitty", "exit 127")
        code, log = d.run(program, ['set("desktop:kittyHolo", true)', "0", say(S), say('hand.find("open kitty").enabled')], "Terminal")
        check("without kitty nothing is written, and that is said", "SAID Kitty is not installed." in log and "SAID false" in log and not there(), log)

        for how in ({"hologram": False}, {"motion": False}):
            (d.config / "hypr-shell.json").write_text(json.dumps({"theme": "mirai", "tuner": False} | how))
            code, log = d.run(program, [say("[Look.hologram, Look.motion, Look.opening]"), 'hand.tap("nav Alerts")', "0", "0", say("here.name + part(9)")])
            check(f"with {how}", ("SAID false,true,180" if "hologram" in how else "SAID true,false,0") in log and "SAID Alerts1" in log and log.count("\n") == 2, log)

only = sys.argv[3:]
if not only or "window" in only: window()
for f in sorted((pathlib.Path(__file__).parent / "pages").glob("[!_]*.py")):
    if only and f.stem not in only: continue
    # What a test of a page needs: a desk of its own, the program, and a way to say how it went.
    importlib.import_module(f"pages.{f.stem}").test(SimpleNamespace(Desk=Desk, out=out, program=program, check=check, say=say, reach=reach, P=P))
print("BAD:", bad)
sys.exit(bad > 0)
