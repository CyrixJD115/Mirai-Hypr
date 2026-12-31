"""Shortcuts, used as a person would."""
import json

def bind(keys, group, name, **act): return {"keys": keys, "name": name, "group": group} | act
def some():
    all = [bind("SUPER + Return", "Apps", "Terminal", do="run", command="kitty"), bind("SUPER + E", "Apps", "Files", do="run", command="fyzen-explorer"),
        bind("SUPER + Q", "Windows", "Close", do="close"), bind("SUPER + V", "Windows", "Float", do="float"), bind("super+q", "Windows", "Fullscreen", do="fullscreen"),
        bind("SUPER + mouse:272", "Windows", "Drag", do="drag_move")]
    for n in range(1, 11): all.append(bind(f"SUPER + {n % 10}", "Workspaces", f"Go to {n}", do="workspace", to=str(n)))
    all += [bind("XF86AudioRaiseVolume", "Media", "Louder", do="run", command="wpctl set-volume -l 1 @DEFAULT_AUDIO_SINK@ 5%+", locked=True, repeat=True), bind("", "Media", "A shortcut with a very long name that somebody once gave it and never thought of again", do="run", command="x")]
    return all
def put(d, binds=None): (d.config / "hyprland.json").write_text(json.dumps({"binds": some() if binds is None else binds}))
def desk(d): return json.loads((d.config / "hyprland.json").read_text())["binds"]

OPEN = ['root.go("Shortcuts")', "0", "0", "0"]
SHOTS = {
    "keys": ({}, OPEN, 1200, 820, put),
    "keys-recording": ({}, [*OPEN, 'hand.tap("change Files")', "0", "0"], 1200, 820, put),
    "keys-taken": ({}, [*OPEN, 'hand.tap("change Files")', "0", 'hand.key("Meta+V")', "0", "0"], 1200, 820, put),
    "keys-new": ({"theme": "furarchy-aurora"}, [*OPEN, 'hand.tap("new")', "0", 'body.item.kind("Windows")', "0", 'hand.tap("act Centre")', "0"], 1200, 820, put),
    "keys-ember": ({"theme": "furarchy-ember"}, OPEN, 1200, 820, put),
    "keys-small": ({}, OPEN, 760, 520, put),
    "keys-soft": ({"hologram": False}, [*OPEN, 'hand.tap("change Files")', "0", "0"], 1200, 820, put),
    "keys-still": ({"motion": False}, [*OPEN, 'hand.tap("new")', "0"], 1200, 820, put),
    "keys-none": ({}, OPEN, 1200, 820),
    "keys-opening": ({"holoDuration": 1200, "motionSpeed": 0.5}, [*OPEN, "0", 'root.arrive()'], 1200, 820, put),
    "keys-filtering": ({"motionSpeed": 0.25}, [*OPEN, "0", "0", 'hand.tap("filter")', 'hand.type("go")'], 1200, 820, put),
}


def test(t):
    say, P = t.say, t.P
    G = f"{P}.find"
    def row(name): return f'Rt.lists["keys " + "{name}"]'
    names = 'Array.from({length: Rt.lists.shortcuts.count}, (_, i) => Rt.lists.shortcuts.get(i).key + Rt.lists.shortcuts.get(i).n)'
    def there(what): return f'!!hand.find("{what}")'
    with t.Desk(t.out / "desk") as d:
        put(d)
        code, log = d.run(t.program, [say(names), say('hand.find("clash").text'), 'hand.tap("filter")', 'hand.type("kitty")', "0", "0", say(f'"kitty " + {names}'), 'hand.key("Escape")', "0", 'hand.type("super + 3")', "0", "0", say(f'"three " + {names}'),
            'hand.type("nothing at all")', "0", "0", say(f'"none " + {names} + Rt.state.binds.found')], "Shortcuts")
        t.check("groups, and those on the same keys", "SAID Apps2,Windows4,Workspaces10,Media2" in log and "SAID “Close” and “Fullscreen” are both on Super Q." in log, log)
        t.check("found by command and by keys while typing", "SAID kitty Apps1" in log and "SAID three Workspaces1" in log and "SAID none 0" in log, log)
        t.check("nothing is wrong in its words", all("SAID" in l for l in log.strip().splitlines()), log)

        # Other keys: Hyprland is silent meanwhile, and whoever had them loses them.
        d.heard.clear()
        code, log = d.run(t.program, ['hand.tap("change Files")', "0", say('hand.find("whose").text'), 'hand.key("Ctrl+K")', "0", say('"over:" + root.over + " " + hand.find("whose").text + " " + hand.find("heard").caps'), 'hand.tap("again")', "0", 'hand.key("Meta+Shift+V")', "0", say('"heard " + hand.find("heard").caps'),
            'hand.tap("again")', "0", 'hand.key("Meta+V")', "0", say('hand.find("whose").text'), 'hand.tap("keep keys")', "0", "0", say('Rt.state.undo'), say(there("ear"))], "Shortcuts")
        now = {b["name"]: b["keys"] for b in desk(d)}
        t.check("Hyprland is told to be silent, and to listen again", ["den_record" in h for h in d.heard if "submap" in h] == [True, False] * 3, str([h[:60] for h in d.heard if "submap" in h]))
        t.check("also shortcuts of this window can be recorded", "SAID over: Free to use. Ctrl,K" in log and "SAID heard Super,⇧,V" in log, log)
        t.check("it says whose keys they are, and that these are lost", "SAID Float has these keys now. It will lose them." in log, log)
        t.check("the keys go to one and leave the other", now["Files"] == "SUPER + V" and now["Float"] == "" and "SAID Files" in log and "SAID false" in log, str(now) + log)

        # Every way out gives Hyprland its keys back.
        d.heard.clear()
        ways = {"Escape": 'hand.key("Escape")', "leaving the page": 'root.go("Windows")', "its button": 'hand.tap("cancel keys")', "closing": "Qt.callLater(() => root.close())"}
        for way, how in ways.items():
            d.heard.clear()
            code, log = d.run(t.program, ['hand.tap("change Terminal")', "0", "0", how, "0", "0", "0"], "Shortcuts", **({"RT_SHOT": ""} if way == "closing" else {}))
            subs = ["den_record" in h for h in d.heard if "submap" in h]
            t.check(f"{way} ends it", subs == [True, False] and next(b for b in desk(d) if b["name"] == "Terminal")["keys"] == "SUPER + Return" and not log.strip(), str(subs) + log)
        d.heard.clear()
        code, log = d.run(t.program, ['hand.tap("change Terminal")', "0", "0", *["0"] * 9, say("body.item.open"), "0"], "Shortcuts", step=1100)
        t.check("so do ten seconds without a key", ["den_record" in h for h in d.heard if "submap" in h] == [True, False] and "SAID \n" in log + "\n", log)

        code, log = d.run(t.program, ['hand.key("Ctrl+K")', "0", 'hand.type("super+v")', "0", "0", say("inside.item.hits.map(h => h.name + '/' + h.place + '/' + h.value)"), 'hand.key("Return")', "0", "0", "0", "0", say('here.name + (page.contentY >= 0)')])
        t.check("the search finds them by name and keys", "SAID Files/Shortcuts › Apps/Super V" in log and "SAID Shortcutstrue" in log and log.count("\n") == 2, log)

        # Taking one away, with undo.
        code, log = d.run(t.program, ['hand.tap("remove Files")', "0", "0", say("text.text"), say(names), 'root.step(true)', "0", "0", say(f'"back " + {names}'), say('hand.find("change Drag").enabled')], "Shortcuts")
        t.check("one is removed and comes back", "SAID Removed “Files”." in log and "SAID Apps1,Windows4" in log and "SAID back Apps2,Windows4" in log, log)
        t.check("those of the mouse are only shown", "SAID false" in log, log)

        # A new one: what is missing is said, step by step.
        MISS = 'hand.find("missing").text'
        code, log = d.run(t.program, ['hand.tap("new")', "0", "0", say(MISS), 'hand.type("kitty btop")', "0", say(MISS), 'hand.tap("record")', "0", 'hand.key("Meta+B")', "0", "0", say(MISS + ' + "|" + hand.find("add").enabled'), 'hand.tap("add")', "0", "0", "0", say("text.text"), say(names)], "Shortcuts")
        new = desk(d)[-1]
        t.check("a new one says what it still needs", "SAID Type a command or program to run." in log and "SAID Record the keys first." in log and "SAID |true" in log, log)
        t.check("and is there", new == {"keys": "SUPER + B", "name": "kitty", "group": "Apps", "do": "run", "command": "kitty btop"} and "SAID “kitty” is there." in log and "Apps3" in log, str(new) + log)
        code, log = d.run(t.program, ["root.height = 1300", 'hand.tap("new")', "0", 'body.item.kind("Media")', "0", 'hand.tap("act Softer")', "0", 'hand.tap("record")', "0", 'hand.key("Meta+E")', "0", "0", 'hand.tap("name")', 'hand.type("Quiet")', "0", 'hand.key("Return")', "0", "0"], "Shortcuts")
        new = desk(d)[-1]
        t.check("a ready-made one, with a name of one's own", new["name"] == "Quiet" and new["group"] == "Media" and new.get("locked") and new.get("repeat") and new["keys"] == "SUPER + E" and not log.strip(), str(new) + log)

    # None yet: Den does not take over by itself.
    with t.Desk(t.out / "desk") as d:
        code, log = d.run(t.program, [say(there("usual")), 'hand.tap("usual")', "0", "0", say("Rt.state.binds.all"), 'root.step(true)', "0", "0", say('"again " + Rt.state.binds.all')], "Shortcuts")
        t.check("without any, the usual ones can be had", "SAID true" in log and "SAID 7" in log and "SAID again 0" in log, log)
        d.env["HYPRLAND_INSTANCE_SIGNATURE"] = ""
        put(d)
        code, log = d.run(t.program, ['hand.tap("change Files")', "0", "0", say('hand.find("whose").text'), 'hand.key("Meta+Y")', "0", 'hand.key("Return")', "0", "0", say("text.text")], "Shortcuts")
        t.check("without Hyprland nothing changes, and that is said", "SAID Hyprland does not answer." in log and "SAID Hyprland is not running" in log and next(b for b in desk(d) if b["name"] == "Files")["keys"] == "SUPER + E", log)
