"""Sounds, used as a person would."""
import json

GO = ['root.go("Sounds")', "0", "0", "0"]
SHOTS = {
    "sounds": ({}, GO, 1200, 1300),
    "sounds-ember": ({"theme": "furarchy-ember"}, GO, 1200, 820),
    "sounds-small": ({}, [*GO, "page.contentY = 330", "0"], 760, 700),
    "sounds-soft": ({"hologram": False}, GO, 1200, 820),
}


def test(t):
    say = t.say
    asked = t.out / "den.log"
    with t.Desk(t.out / "desk") as d:
        d.tool("qs")
        asked.unlink(missing_ok=True)
        code, log = d.run(t.program, ["root.height = 1700", "0", 'hand.tap("play workspace")', 'hand.tap("play alarm")', "0", "0", say('hand.find("play hover").enabled + " " + body.item.children[0].text'), 'set("desktop:soundVolumeWindows", 0)', "0", "0", say('hand.find("play open").enabled + " " + hand.find("play panel-open").enabled'),
            'set("desktop:sounds", false)', "0", "0", say('hand.find("play panel-open").enabled + " " + body.item.children[0].text')], "Sounds")
        t.check("a sample of each group, also of one that is off", "sounds preview workspace" in d.asked("qs") and "sounds preview alarm" in d.asked("qs") and "SAID true Play a sample" in log, d.asked("qs") + log)
        t.check("what is silent cannot be heard, and that is said", "SAID false true" in log and "SAID false Turn on the sounds" in log, log)
        t.check("nothing is wrong in its words", all("SAID" in l for l in log.strip().splitlines()), log)

        # The plugin is built by `den`, which may refuse.
        SEE = 'hand.find("key sounds").on + " " + body.item.children[1].count + " " + body.item.children[3].count'
        code, log = d.run(t.program, ["root.height = 1900", "0", say(SEE), 'hand.tap("key sounds")', "0", "0", "0", say(f'"asked " + {SEE}')], "Sounds")
        t.check("the switch for key sounds has it built", "plugin on keysounds" in asked.read_text() and "SAID false 3 0" in log, asked.read_text() + log)
        (d.config / "hyprland.json").write_text(json.dumps({"plugins": {"keysounds": True}}))
        code, log = d.run(t.program, ["root.height = 1900", "0", say(SEE), 'hand.tap("key sounds")', "0", "0", "0", "0", say(f'"off " + {SEE}'), 'root.step(true)', "0", "0", "0", say(f'"undone " + {SEE}')], "Sounds")
        t.check("its settings come and go with it", "SAID true 3 1" in log and "SAID off false 3 0" in log and "SAID undone true 3 1" in log, log)
        bad = t.program.parent / "den"; good = bad.read_text()
        try:
            (d.config / "hyprland.json").write_text("{}")
            bad.write_text('#!/bin/sh\necho "den: there is no compiler" >&2\nexit 1\n')
            code, log = d.run(t.program, ["root.height = 1900", "0", 'hand.tap("key sounds")', "0", "0", "0", say("text.text"), say(SEE)], "Sounds")
            t.check("what goes wrong is said", "SAID there is no compiler" in log and "SAID false" in log, log)
        finally:
            bad.write_text(good)

        code, log = d.run(t.program, ['hand.key("Ctrl+K")', "0", 'hand.type("typewriter")', "0", 'hand.key("Return")', *["0"] * 5, say('here.name + ": " + text.text')])
        t.check("the search says when a plugin has to be on first", "SAID Sounds: “Sound” only counts with the key sounds on." in log, log)
