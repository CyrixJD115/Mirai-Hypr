"""Reactions, used as a person would."""
import json

GO = 'root.go("Reactions")', "0", "0", "0"
SOME = [
    {"id": "r1", "name": "It is this time mon-fri 7:30", "on": "time", "about": "mon-fri 7:30", "steps": [{"do": "notify", "words": "Time to stretch"}], "off": False},
    {"id": "r2", "name": "A window opens steam", "on": "window-open", "about": "steam", "steps": [{"do": "run", "command": "notify-send \"$DEN_WHAT\" " + "and a very long command " * 9}, {"do": "theme", "name": "furarchy-ember"}], "off": False},
    {"id": "r3", "name": "Quiet evening", "on": "time", "about": "20:00", "steps": [{"do": "set", "id": "desktop:holoGlow", "value": 0.4}], "off": False},
    {"id": "r4", "name": "The charger goes in or out out", "on": "power", "about": "out", "steps": [{"do": "agent", "task": "Say how long the battery lasts", "with": "codex", "trust": "ask"}], "off": True},
]


def some(d): (d.config / "reactions.json").write_text(json.dumps(SOME))


FILL = 'hand.tap("kind")', "0", 'hand.tap("tray kind")', "0"
SHOTS = {
    "reactions": ({}, [*GO], 1200, 900, some),
    "reactions-first": ({}, [*GO, 'hand.tap("kind")', "0"], 1200, 820),
    "reactions-ember": ({"theme": "furarchy-ember"}, [*GO, 'hand.tap("edit r4")', "0", 'hand.tap("trust")', "0"], 1200, 900, some),
    "reactions-small": ({}, [*GO, 'hand.tap("edit r4")', "0"], 760, 520, some),
    "reactions-soft": ({"hologram": False}, [*GO, 'hand.tap("verb")', "0"], 1200, 900, some),
    "reactions-still": ({"motion": False}, [*GO], 1200, 900, some),
    "reactions-opening": ({"holoDuration": 1200, "motionSpeed": 0.5}, [*GO, "root.arrive()", "0"], 1200, 820, some),
}


def kept(d): return json.loads((d.config / "reactions.json").read_text())


def test(t):
    say, check, P = t.say, t.check, t.P
    tray = lambda of, n: f'hand.tap(hand.find("tray {of}").children[{n}])'
    toast = say('"toast " + text.text')
    clean = lambda log: all("SAID" in l for l in log.strip().splitlines())
    with t.Desk(t.out / "desk") as d:
        code, log = d.run(t.program, [say(f'{P}.missing'), 'hand.tap("kind")', "0", tray("kind", 0), "0", 'hand.type("kitty")', 'hand.tap("what")', 'hand.type("notify-send \\"$DEN_WHAT\\"")', say(f'"ready " + {P}.ready'), 'hand.key("Return")', "0", "0", toast, say(f'"empty " + {P}.on + {P}.words')], "Reactions")
        check("reactions: a sentence filled in with the keyboard becomes one", "SAID Choose when." in log and "SAID ready true" in log and kept(d) == [{"id": "r1", "name": "A window opens kitty", "on": "window-open", "about": "kitty", "steps": [{"do": "run", "command": 'notify-send "$DEN_WHAT"'}], "off": False}], log + str(kept(d)))
        check("reactions: that is said, and the sentence is empty again", "SAID toast It is on from now." in log and "SAID empty \n" in log + "\n", log)
        check("reactions: nothing is wrong in its words", clean(log), log)

        code, log = d.run(t.program, ['hand.tap("kind")', "0", tray("kind", 9), "0", 'hand.type("noon")', "0", say('"bad " + hand.find("heard").text'), 'hand.find("about").input.selectAll()', 'hand.type("mon-fri 9:00")', 'hand.tap("verb")', "0", tray("verb", 1), "0", "0", say('hand.find("tray theme").children.length > 3'),
            f'{P}.words = "furarchy-ember"', "0", say('"heard " + hand.find("heard").text'), 'hand.tap("add")', "0", "0", say('"When " + Rt.lists.reactions.get(0).when + " then " + Rt.lists.reactions.get(0).does')], "Reactions")
        check("reactions: a time is understood while it is written", "SAID bad 'noon' is no time" in log and "SAID heard The next time is " in log, log)
        check("reactions: a theme by its name for people", "SAID When it is mon-fri 9:00 then put on Ember" in log and kept(d)[1]["steps"] == [{"do": "theme", "name": "furarchy-ember"}], log + str(kept(d)))

        d.tool("codex"); d.tool("claude")
        code, log = d.run(t.program, ['hand.tap("kind")', "0", tray("kind", 7), "0", 'hand.tap("which")', "0", tray("which", 2), "0", 'hand.tap("verb")', "0", tray("verb", 3), "0", 'hand.type("say how long it lasts")', 'hand.tap("engine")', "0", tray("engine", 1), "0", 'hand.tap("trust")', "0", tray("trust", 0), "0", say('hand.find("heard").text'), 'hand.tap("add")', "0"], "Reactions")
        check("reactions: a task for an agent, and how far it is trusted", kept(d)[-1]["on"] == "power" and kept(d)[-1]["about"] == "out" and kept(d)[-1]["steps"] == [{"do": "agent", "task": "say how long it lasts", "with": "codex", "trust": "ask"}] and "When nobody answers, the answer is no." in log, log + str(kept(d)))

        (d.config / "reactions.json").write_text(json.dumps(SOME))
        code, log = d.run(t.program, ['hand.tap("switch r4")', "0", 'hand.tap("edit r1")', "0", 'hand.find("what").input.selectAll(); hand.tap("what")', 'hand.key("Ctrl+A")', 'hand.type("Stand up")', 'hand.tap("add")', "0", "0", toast, 'hand.tap("remove r2")', "0", "0", say('"n" + hand.find("reactions").count'), 'hand.key("Ctrl+Z")', "0", "0", say('"n" + hand.find("reactions").count'), say('!!hand.find("edit r3") + "/" + !!hand.find("edit r1")')], "Reactions")
        now = kept(d)
        check("reactions: one is switched, one is changed", now[3]["off"] is False and now[0]["steps"] == [{"do": "notify", "words": "Stand up"}] and "SAID toast Changed." in log and now[2] == SOME[2], log + str(now))
        check("reactions: one is removed, and comes back", "SAID n3" in log and "SAID n4" in log and now[1] == SOME[1], log)
        check("reactions: what does not fit into the sentence is left alone", "SAID false/true" in log, log)
        code, log = d.run(t.program, [f'Rt.call("reactions.save", {{ on: "time", about: "2020-01-01 9:00", step: {{ "do": "run", command: "x" }} }}).catch(e => console.warn("SAID " + e.message))', "0", 'Rt.call("reactions.remove", "r9").catch(e => console.warn("SAID " + e.message))', "0"], "Reactions")
        check("reactions: what makes no sense is refused in words", "is over already" in log and "SAID that reaction is gone" in log, log)
