"""Looks, used as a person would."""
import json, os

def some(d):
    at = d.config / "looks"; at.mkdir()
    for i, (name, theme, more) in enumerate([("Cosy evening", "furarchy-ember", {}), ("Work", "mirai", {"windows": 1}), ("Neon night with a name that goes on and on", "furarchy-synth", {}), ("From before", "lost", {})]):
        f = at / f"{name}.json"; f.write_text(json.dumps({"look": {"theme": theme}, "settings": {str(k): 1 for k in range(i * 7 + 1)}, "widgets": [{}] * i})); os.utime(f, (1.75e9 - i * 86400,) * 2)

GO = ['root.go("Looks")', *["0"] * 4]
SHOTS = {
    "looks": ({}, GO, 1200, 900, some),
    "looks-small": ({"theme": "furarchy-synth"}, GO, 760, 700, some),
    "looks-soft": ({"hologram": False}, GO, 1200, 820, some),
    "looks-still": ({"motion": False, "hologram": False}, GO, 1200, 820, some),
    "looks-none": ({}, GO, 1200, 820),
}


def test(t):
    say, check = t.say, t.check
    quiet = lambda log: all("SAID" in l or l.startswith("Rt: ") for l in log.strip().splitlines())
    def seen(log): return [l.split("SAID ")[1] for l in log.splitlines() if "SAID " in l]
    keys = "Rt.state.looks"
    with t.Desk(t.out / "desk") as d:
        d.tool("gio", f'mkdir -p {d.at}/home/trash && mv "$2" {d.at}/home/trash/')
        at = d.config / "looks"
        code, log = d.run(t.program, [say(f'[{keys}.length, hand.find("keep").enabled]'), 'hand.tap("name")', 'hand.type("Cosy evening")', 'hand.key("Return")', "0", say(f'[text.text, {keys}, hand.find("name").input.text]'),
            'root.wear("furarchy-ember")', "0", 'hand.tap("name")', 'hand.type("../evil")', 'hand.tap("keep")', "0", say("text.text"), 'hand.find("name").input.text = ""', 'hand.type("cosy EVENING")', 'hand.key("Return")', "0", say("root.question.title"), 'hand.tap("no")', "0", say(f'{keys}.length'),
            'hand.find("name").input.text = ""', 'hand.tap("name")', 'hand.type("Fire")', 'hand.tap("keep")', "0", "0", say(keys)], "Looks")
        s = seen(log)
        check("begins with none, and a name is needed", s[0] == "0,false", log)
        check("Enter saves the desktop under a name", s[1] == "Saved Cosy evening.,Cosy evening," and json.loads((at / "Cosy evening.json").read_text())["look"]["theme"] == "mirai", log)
        check("a name that is no file is refused with words", "cannot begin with a dot" in s[2] and sorted(f.name for f in at.iterdir()) == ["Cosy evening.json", "Fire.json"], log)
        check("nothing is replaced without a question", s[3] == "Replace Cosy evening?" and s[4] == "1", log)
        check("the newest first", s[5] == "Fire,Cosy evening" and quiet(log), log)

        code, log = d.run(t.program, ['hand.tap("wear Cosy evening")', "0", "0", say("[text.text, Look.o.theme, Rt.state.undo]"), 'hand.key("Ctrl+Z")', "0", say("Look.o.theme"), 'hand.over("look Fire", 60, 60)', 'hand.tap("remove Fire")', "0", "0", "0", say(f"[text.text, {keys}]"),
            'hand.find("look Cosy evening").forceActiveFocus(Qt.TabFocusReason)', 'hand.key("Return")', "0", "0", say("Look.o.theme")], "Looks")
        s = seen(log)
        check("one is put on, with a step back", s[0] == "Wearing Cosy evening.,Mirai,Look Cosy evening" and s[1] == "Ember", log)
        check("one goes into the trash", s[2] == "Fire is in the trash.,Cosy evening" and (d.at / "home/trash/Fire.json").exists(), log)
        check("with the keyboard alone", s[3] == "Mirai" and quiet(log), log)

    with t.Desk(t.out / "desk") as d:
        some(d); (d.config / "looks/broken.json").write_text("{"); d.tool("gio", "exit 1")
        code, log = d.run(t.program, [say(keys), say('[hand.find("wear From before").enabled, hand.find("look Work").model.about]'), 'hand.tap("remove Work")', "0", "0", say(f"[text.text, {keys}.length]")], "Looks")
        s = seen(log)
        check("broken ones are left out, and one without its theme cannot be worn", s[0].startswith("Cosy evening,Work,Neon") and "broken" not in s[0] and s[1] == "false,8 settings · 1 widget", log)
        check("when the trash refuses, it stays, and that is said", s[2] == "it could not be moved to the trash,4" and quiet(log), log)
