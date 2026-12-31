"""Lights, used as a person would."""
from pages._computer import Computer, clean, inside, said

def prepare(d): Computer(d)


OPEN = ['root.go("Lights")', *["0"] * 6]
SHOTS = {
    "lights": ({}, OPEN, 1200, 820, prepare),
    "lights-ember": ({"theme": "furarchy-ember"}, OPEN, 1200, 820, prepare),
    "lights-small": ({}, OPEN, 760, 520, prepare),
    "lights-soft": ({"hologram": False}, OPEN, 1200, 820, prepare),
    "lights-still": ({"motion": False}, OPEN, 1200, 820, prepare),
    "lights-found": ({}, [*OPEN, 'hand.tap("look")', "0", "0", "0"], 1200, 820, prepare),
}


def test(t):
    O = "Rt.state.lights"
    with t.Desk(t.out / "lights") as d:
        c = Computer(d)
        code, log = d.run(t.program, ["0", "0", t.say('hand.find("glow").enabled'), 'hand.tap("look")', "0", "0", "0", t.say(f"{O}.found.join()"), 'hand.tap("glow")', "0", "0", t.say(f"{O}.busy + Look.accent")], "Lights")
        s = said(log)
        t.check("finds what can glow, but only when asked", s[:2] == ["false", "ASUS Aura Motherboard,Logitech G502 HERO,Corsair Vengeance RGB"], log)
        t.check("and lets it glow in the theme's colour", c["colour"] and s[2].lower() == "#" + c["colour"].lower(), log + c["colour"])
        t.check("nothing is wrong in its words", clean(log), log)
        code, log = d.run(t.program, ["0", "0", 'const l = body.item.find("desktop:lights").line; hand.tap(l, l.width - 30)', "0", "0"], "Lights")
        t.check("its setting is here too", d.desktop().get("lights") is True and clean(log), log)
        c.slow("openrgb", 30)
        code, log = d.run(t.program, ["0", "0", 'hand.tap("look")', "0", t.say(f"{O}.busy"), 'hand.tap("stop")', "0", "0", t.say(f'{O}.busy + "|" + toast.shown')], "Lights")
        t.check("looking can be stopped", said(log) == ["look", "|false"], log)
        c["slow"] = {}; c["openrgb"] = []
        code, log = d.run(t.program, ["0", "0", 'hand.tap("look")', "0", "0", t.say(f'{O}.known + " " + {O}.found.length + hand.find("glow").enabled')], "Lights")
        t.check("nothing that glows", said(log) == ["true 0false"], log)
        c.without("openrgb")
        code, log = d.run(t.program, ["0", "0", t.say(f'{O}.here + " " + hand.find("copy command").Accessible.name')], "Lights")
        t.check("without OpenRGB it says how to get it", said(log) == ["false Copy: sudo pacman -Syu openrgb"] and clean(log), log)
