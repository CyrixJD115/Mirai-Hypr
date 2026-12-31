"""Widgets, used as a person would."""
import json

def one(id, kind, **more): return {"id": id, "kind": kind} | more
def put(d, all=None):
    some = [one("clock", "clock", x=.15, y=.14, back="none"), one("weather", "weather", x=.16, y=.5, screen="DP-6", back="glass"), one("note", "note", x=.8, y=.3, back="glass", turn=-6.0, tone="amber"), one("meters", "meters", x=.82, y=.74, back="glass", locked=True, tone="#22D3EE"),
        one("perf", "perf", screen="gamebar", x=.86, y=.2, pin=True, back="glass"), one("mixer", "mixer", screen="gamebar", x=.3, y=.3, back="solid"), one("playtime", "playtime", screen="gamebar", x=.6, y=.7, back="glass", away=True)]
    (d.config / "widgets.json").write_text(json.dumps(some if all is None else all))
    d.tool("xdg-open"); d.tool("qs")
def kept(d): return {w["id"]: w for w in json.loads((d.config / "widgets.json").read_text())}

GO = ['root.go("Widgets")', "0", "0", "0", "0"]
SHOTS = {
    "widgets": ({}, GO, 1200, 1100, put),
    "widgets-open": ({}, [*GO, 'hand.tap("widget note")', "0", "0"], 1200, 1700, put),
    "widgets-shelf": ({"theme": "furarchy-aurora"}, [*GO, 'hand.tap("browse")', "0", "0"], 1200, 1300, put),
    "widgets-game": ({"theme": "furarchy-ember"}, [*GO, 'hand.tap("sides", 200, 15)', "0", "0", "0"], 1200, 1100, put),
    "widgets-small": ({}, GO, 760, 520, put),
    "widgets-soft": ({"hologram": False}, [*GO, 'hand.tap("spot note")', "0"], 1200, 1100, put),
    "widgets-still": ({"motion": False}, [*GO, 'hand.tap("widget clock")', "0"], 1200, 1100, put),
    "widgets-none": ({}, GO, 1200, 1100),
    "widgets-middle": ({"motionSpeed": 0.25}, [*GO, "0", "0", 'hand.tap("widget clock")'], 1200, 1100, put),
}


def test(t):
    say, P = t.say, t.P
    cards = "Array.from({length: Rt.lists.widgets.count}, (_, i) => Rt.lists.widgets.get(i).key)"
    with t.Desk(t.out / "desk") as d:
        put(d)
        code, log = d.run(t.program, ["root.height = 1500", "0", say(cards), say('Rt.lists.widgets.get(0).title + "/" + Rt.lists.widgets.get(3).place'), say('Rt.state.things.groups.map(g => g.name)'), say('Rt.state.things.broken.length'),
            'hand.tap("sides", 200, 15)', "0", "0", say(f'"game " + {cards}'), 'hand.tap("quick playtime")', "0", 'hand.tap("quick mixer")', "0", 'hand.tap("up mixer")', "0", "0", say(f'"order " + {cards}'), 'hand.tap("modes", 140, 15)', "0", 'hand.tap("arrange")', "0"], "Widgets")
        now = kept(d)
        t.check("the desktop from front to back", "SAID meters,note,weather,clock" in log and "SAID Meters/All desktops" in log and "SAID 0" in log and "Gaming" in log, log)
        t.check("the Game Bar from left to right", "SAID game perf,mixer,playtime" in log and "SAID order mixer,perf,playtime" in log, log)
        t.check("pinned, and shown again", now["mixer"]["pin"] and not now["playtime"]["away"] and list(now)[4:] == ["mixer", "perf", "playtime"], str(now))
        t.check("compact or spread, and the Game Bar opens", json.loads((d.config / "shell/config.json").read_text()).get("overlay", {}).get("compact") is False and any("overlayToggle" in h for h in d.heard), str([h for h in d.heard if "dispatch" in h]))
        t.check("nothing is wrong in its words", all("SAID" in l for l in log.strip().splitlines()), log)

        # The plan: dragging is one step to undo.
        put(d)
        code, log = d.run(t.program, ["root.height = 1500", "0", 'const p = hand.find("plan"); console.warn("SAID size " + p.scale_ * 1920)', 'hand.drag("spot weather", 60, -20)', "0", "0", "0", say("Rt.state.undo"), 'hand.drag("spot meters", -60, 0)', "0", say('body.item.picked'),
            'hand.tap("spot note")', 'hand.key("Right")', 'hand.key("Shift+Down")', "0", "0", say('body.item.picked'), 'hand.key("Return")', "0", "0", "0", say('body.item.o.open')], "Widgets")
        now = kept(d)
        t.check("dragged on the plan", now["weather"]["x"] > .2 and now["weather"]["y"] < .5 and "SAID Widget weather moved" in log, str(now["weather"]) + log)
        t.check("a locked one stays", now["meters"]["x"] == .82 and now["meters"]["y"] == .74, str(now["meters"]))
        t.check("and with the arrow keys", abs(now["note"]["x"] - .8 - 1 / 1920) < 2e-4 and abs(now["note"]["y"] - .3 - 10 / 1080) < 2e-4 and "SAID note" in log, str(now["note"]) + log)

        # All options of one, in place.
        put(d)
        R = 'body.item.find("note")'
        def line(key): return f'body.item.find("note").find("{key}")'
        code, log = d.run(t.program, ["root.height = 2300", "0", 'hand.tap("widget note")', "0", "0", say(f'{line("spot")}.visible + " " + {line("pin")}.visible'), f'const l = {line("scale")}.line; hand.tap(l, l.width - 18 - 94 - 210 + 202)', "0",
            f'const own = i => i.words === "Your own" ? i : Array.from(i.children ?? []).reduce((f, c) => f ?? own(c), null); hand.tap(own({line("tone")}.line))', "0", "0", say(f'"own " + {line("own tone")}.visible'), f'const l = {line("width")}.line; hand.tap(l, l.width - 18 - 94 - 210 + 202)', "0", "0", say(f'"set " + {line("width")}.s.set + " " + {line("width")}.s.v'), f'{line("width")}.line.reset()', "0", "0", say(f'"back " + {line("width")}.s.set'),
            f'const l = {line("screen")}.line; body.item.find("note").set("screen", "gamebar")', "0", "0", say(f'"moved " + body.item.o.game + {cards} + " " + {line("spot")}.visible + " " + {line("pin")}.visible')], "Widgets")
        now = kept(d)["note"]
        t.check("what does not count is not there", "SAID true false" in log and "SAID moved true" in log and "note" in log.split("moved true")[-1] and "false true" in log.split("moved true")[-1], log)
        t.check("style and options are set", now["scale"] == 4 and now["tone"].startswith("#") and "SAID own true" in log and "SAID set true" in log, str(now) + log)
        t.check("an option goes back to its default", now["set"] == {} and "SAID back false" in log, str(now) + log)

        code, log = d.run(t.program, ['root.go("Widgets")', *["0"] * 5, 'root.go("Home")', "0", "0", 'hand.key("Ctrl+K")', "0", 'hand.type("play time")', "0", "0", say("inside.item.hits.map(h => h.name + '/' + h.place)"), 'hand.key("Return")', *["0"] * 5, say('here.name + body.item.o.game')])
        t.check("the search finds one, also in the other place", "SAID Play time/Widgets › Hidden in spread view" in log and "SAID Widgetstrue" in log and log.count("\n") == 2, log)

        # Adding, copies, the shelf and searching.
        put(d)
        code, log = d.run(t.program, ["root.height = 1900", "0", 'hand.tap("filter")', 'hand.type("scoreboard")', "0", "0", say(f'"found " + {cards} + "|" + body.item.shelf + " " + Rt.state.things.groups.filter(g => g.all.some(k => k.fits)).map(g => g.name)'), 'hand.tap("add score")', "0", "0", "0", say(f'"added " + {cards} + " " + body.item.o.open + " " + body.item.shelf + "|" + hand.find("filter").input.text'),
            'hand.tap("duplicate")', "0", "0", 'hand.tap("widget score")', "0", "0", 'hand.tap("across")', "0", "0", say(f'"across " + body.item.o.game + " " + {cards}'), 'hand.tap("remove score-3")', "0", "0", say("text.text"), 'root.step(true)', "0", "0", say(f'"again " + {cards}')], "Widgets")
        now = kept(d)
        t.check("found on the shelf while typing", "SAID found |true Gaming" in log, log)
        t.check("a new one is there, unfolded", "SAID added score,meters,note,weather,clock score false|" in log, log)
        t.check("a copy beside it and one in the other place", now["score-2"]["x"] != now["score"]["x"] and now["score-2"]["screen"] == "" and now["score-3"]["screen"] == "gamebar" and "SAID across true perf,mixer,playtime,score-3" in log, str(now) + log)
        t.check("removed, and back again", "SAID Scoreboard removed." in log and "score-3" in log.split("again")[-1], log)

        # One's own.
        code, log = d.run(t.program, ["root.height = 2100", "0", 'hand.tap("sides", 40, 15)', 'hand.tap("widget clock")', "0", "0", 'hand.tap("fork")', "0", "0", 'hand.type("My clock")', 'hand.tap("fork it")', *["0"] * 9, say("text.text"), say("hand.find('filter').input.text"), 'hand.key("Escape")', 'hand.find("own name").input.forceActiveFocus()', 'hand.type("Den light")', 'hand.key("Return")', *["0"] * 9, 'hand.find("own name").input.forceActiveFocus()', 'hand.type("Den light")', 'hand.key("Return")', *["0"] * 7, say("text.text")], "Widgets")
        own = d.config / "widgets"
        t.check("made from another, and from the beginning", (own / "my-clock/Widget.qml").exists() and (own / "den-light/widget.json").exists() and "SAID my-clock" in log and "Its files are in" in log, log)
        t.check("its folder opens, and the shell looks for it", "my-clock" in d.asked("xdg-open") and "den-light" in d.asked("xdg-open") and "widgets refresh" in d.asked("qs"), d.asked("xdg-open") + d.asked("qs"))
        t.check("a name that is taken is said", "already a widget" in log, log)

        # Broken files are said, and can be reached.
        (own / "den-light/widget.json").write_text("{")
        put(d, [one("gone", "nowhere"), one("mine", "den-light")] )
        code, log = d.run(t.program, ["root.height = 1500", "0", say('Rt.state.things.broken.map(b => b.name + (b.why ? "!" : ""))'), say('Rt.lists.widgets.get(0).problem !== "" && Rt.lists.widgets.get(1).problem.startsWith("Its files are missing")'), 'hand.tap("browse")', "0", "0", 'hand.tap("broken den-light")', "0", 'hand.tap("widget gone")', "0", "0", say('hand.find("duplicate").enabled'), 'hand.tap("remove gone")', "0", "0"], "Widgets")
        t.check("broken ones say why, and can still be placed and removed", "SAID den-light!" in log and "SAID true" in log and "SAID false" in log and list(kept(d)) == ["mine"] and d.asked("xdg-open").rstrip().endswith("/den-light"), log + str(kept(d)))

    with t.Desk(t.out / "desk") as d:
        d.env["HYPRLAND_INSTANCE_SIGNATURE"] = ""
        code, log = d.run(t.program, ["root.height = 1300", "0", say('body.item.shelf + " " + body.item.o.real + " " + body.item.o.screens.length'), 'hand.tap("add clock")', "0", "0", 'hand.tap("spot clock")', "0"], "Widgets")
        t.check("without any and without Hyprland: the shelf is open, one can be added", "SAID true false 1" in log and list(kept(d)) == ["clock"] and log.count("\n") == 1, log)
