"""Dictation, used as a person would."""
from pages._computer import Computer, clean, inside, said

def prepare(d): Computer(d)


OPEN = ['root.go("Dictation")', *["0"] * 6]
SHOTS = {
    "dictation": ({}, OPEN, 1200, 820, prepare),
    "dictation-ember": ({"theme": "furarchy-ember"}, OPEN, 1200, 820, prepare),
    "dictation-small": ({}, OPEN, 760, 520, prepare),
    "dictation-soft": ({"hologram": False}, OPEN, 1200, 820, prepare),
    "dictation-still": ({"motion": False}, OPEN, 1200, 820, prepare),
    "dictation-coming": ({}, [*OPEN, 'root.ask("dictation.model", "large-v3-turbo")', "0", "0"], 1200, 820, lambda d: Computer(d, bytes=400)),
    "dictation-none": ({}, OPEN, 1200, 820, lambda d: Computer(d).without("voxtype")),
}


def test(t):
    O = "Rt.state.voice"
    with t.Desk(t.out / "dictation") as d:
        c = Computer(d)
        code, log = d.run(t.program, ["0", "0", t.say(f'{O}.models.filter(m => m.mine).map(m => m.name) + " " + {O}.on + {O}.ready'), 'hand.tap("listen")', "0", "0", t.say(f"{O}.on"), 'hand.tap("add keys")', "0", "0", t.say(f'{O}.keys + " " + hand.find("keys").words'), "root.step(true)", "0", "0", t.say(f'"undone:" + {O}.keys')], "Dictation")
        s = said(log)
        t.check("says which model listens, and is switched on", s[:2] == ["base.en falsetrue", "true"] and "--user enable --now voxtype" in d.asked("systemctl"), log)
        t.check("gets its shortcut, as one step to undo", s[2:] == ["SUPER + ALT + D SUPER + ALT + D", "undone:"], log)
        t.check("nothing is wrong in its words", clean(log), log)

        c["bytes"] = 80
        big = inside("model large-v3-turbo", "take")
        code, log = d.run(t.program, ["0", "0", "page.contentY = 500", "0", f"hand.tap({big})", "0", "0", t.say(f'{O}.busy + ({O}.part > 0 && {O}.part < 1)'), "0", t.say(inside("model large-v3-turbo", "part") + ".text"), *["0"] * 12, t.say(f'{O}.busy + {O}.models[4].mine + {O}.english + " " + text.text')], "Dictation")
        s = said(log)
        t.check("a model comes, and it says how much of it is here", s and s[0] == "large-v3-turbotrue" and s[1].endswith("% of 1.6 GB"), log)
        t.check("then it listens", s[2] == "truefalse large-v3-turbo listens now." and c["voice"]["whisper.model"] == "large-v3-turbo" and "try-restart voxtype" in d.asked("systemctl"), log)
        code, log = d.run(t.program, ["0", "0", "0", 'page.reveal(hand.find("language"))', "0", 'const l = hand.find("language"); hand.tap(l, l.width - 30, 15)', "0", "0", t.say(f"{O}.language"), f'page.reveal(hand.find("model tiny.en"))', "0", f'hand.tap({inside("model tiny.en", "take")})', "0", f'hand.tap({inside("model tiny.en", "stop")})', "0", "0", t.say(f'{O}.busy + "|" + {O}.models[0].here + toast.shown')], "Dictation")
        s = said(log)
        t.check("one for every language can be told to hear any", s and s[0] == "auto", log)
        t.check("a download can be stopped", s[-1] == "|falsefalse" and clean(log), log)

        c.fail("voxtype setup", "Error: curl failed with exit code 6")
        code, log = d.run(t.program, ["0", "0", "0", f'page.reveal(hand.find("model tiny.en"))', "0", f'hand.tap({inside("model tiny.en", "take")})', "0", "0", t.say("text.text")], "Dictation")
        t.check("without the network it says so", said(log) == ["tiny.en did not come: curl failed with exit code 6"], log)
        c.without("voxtype")
        code, log = d.run(t.program, ["0", "0", "0", t.say(f"{O}.here"), 'hand.tap("copy command")', "0", t.say("text.text")], "Dictation")
        t.check("without Voxtype it says how to get it", said(log) == ["false", "Copied. Paste it into a terminal."] and clean(log), log)
