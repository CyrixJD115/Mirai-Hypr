"""The style, from modern to futuristic: its place on the page Hologram, used as a
person would, and what every place on the scale looks like."""
import re

PLACES = (0, 12, 25, 38, 50, 62, 75, 88, 100)
HOLO = ['root.go("Hologram")', *["0"] * 5]
SHOTS = {
    **{f"style-{p}": ({"holoStyle": p}, HOLO, 1200, 1180) for p in PLACES},
    **{f"style-windows-{p}": ({"holoStyle": p}, ['root.go("Windows")', *["0"] * 4], 1200, 820) for p in PLACES},
    **{f"style-home-{p}": ({"holoStyle": p}, ["0"] * 6, 1200, 820) for p in PLACES},
    "style-gliding": ({"holoStyle": 0, "motionSpeed": 0.25}, [*HOLO, "0", "0", 'root.set("desktop:holoStyle", 100)'], 1200, 1180),
    "style-parts": ({"holoStyle": 25, "styleShape": 100, "styleType": 100, "holoFrame": "ticks"}, HOLO, 1200, 1180),
    "style-still": ({"holoStyle": 38, "motion": False}, HOLO, 1200, 1180),
    "style-small": ({"holoStyle": 12, "theme": "furarchy-ember"}, HOLO, 760, 520),
    "style-small-parts": ({"holoStyle": 50, "styleLight": 0, "theme": "furarchy-synth"}, HOLO, 760, 1500),
}


def test(t):
    B, NAME = 'hand.find("style")', 'hand.find("style name").text'
    def line(key): return f'{t.P}.find("desktop:{key}").line'
    with t.Desk(t.out / "desk", desktop={"hologram": True, "holoReveal": "unfold"}) as d:
        code, log = d.run(t.program, [t.say(f'{NAME} + " " + {B}.shown + " " + Rt.state.undo'), f'hand.tap("stop 50")', "0", t.say(f'{NAME} + " " + Look.hologram + " " + Look.reveal + " " + Look.radius + " " + Look.cut'),
            'hand.key("Right")', 'hand.key("Right")', "0", t.say(f'"keys " + {B}.shown + " " + {NAME}'), 'hand.key("PgUp")', "0", t.say(f'"next " + {B}.shown'), 'hand.key("PgDown")', "0", t.say(f'"back " + {B}.shown'), 'hand.key("Home")', "0", "0",
            t.say(f'"start " + {B}.shown + " " + {NAME} + " " + Look.hologram + " " + Look.reveal + " " + Look.font + " " + Look.caps + " " + Look.round(12) + " " + Look.o.fonts.mono')], "Hologram")
        t.check("an old profile stands at the end where it was", "SAID Futuristic 100 " in log, log)
        t.check("a mark leads to its place", "SAID Half future, half modern true sweep 8 12" in log, log)
        t.check("arrows by one, Page keys to the next name", "SAID keys 52 Half" in log and "SAID next 62" in log and "SAID back 50" in log, log)
        t.check("modern is round, soft and to be read", "SAID start 0 Modern false fade Space Grotesk false 12 JetBrainsMono Nerd Font" in log, log)
        now = d.desktop()
        t.check("on, off and the reveal agree in the file", (now["holoStyle"], now["hologram"], now["holoReveal"]) == (0, False, "auto"), str(now))
        t.check("nothing is wrong in its words", all("SAID" in l for l in log.strip().splitlines()), log)

        # The hand: near a name it comes to rest there, and all of the way is one step.
        x = f"8 + {B}.room * "
        code, log = d.run(t.program, [f'hand.tap("style", {x} 0.31)', t.say(f'"at " + {B}.shown'), "0", "0", "0", f'hand.tap("style", {x} 0.7532)', "0", t.say(f'"near " + {B}.shown'), f'hand.drag("style", -{B}.room * 0.1, 0)', "0", t.say(f'"dragged " + {B}.shown'),
            'hand.key("Ctrl+Z")', "0", "0", t.say(f'"undone " + {B}.shown + " " + text.text'), 'hand.key("Ctrl+Z")', "0", "0", 'hand.key("Ctrl+Z")', "0", "0", t.say(f'"first " + {B}.shown'), 'root.over = "past"', "0", t.say('"past " + inside.item.all[0].name + " " + inside.item.all[0].was + " " + inside.item.all[0].now')], "Hologram")
        t.check("every place can be had, and names are easy to meet", "SAID at 31" in log and "SAID near 75" in log, log)
        t.check("dragged, and undone", "SAID dragged" in log and "Modern to futuristic" in log and "SAID first 0" in log, log)
        t.check("the history says from where to where", re.search(r"SAID past Modern to futuristic \d+ 0\n", log), log)

    with t.Desk(t.out / "desk", desktop={"holoStyle": 25}) as d:
        code, log = d.run(t.program, [t.say(f'{line("styleType")}.says(0, false) + " " + {t.P}.find("desktop:styleType").own'), f'page.reveal({t.P}.find("desktop:styleType"))', "0", f'hand.tap({line("styleType")}, {line("styleType")}.width - 18 - 94 - 210 + 202)', "0", "0", t.say('"letters " + Look.font + " " + Look.caps + " " + Look.radius'),
            f'page.reveal({t.P}.find("desktop:styleShape"))', "0", f'hand.tap({line("styleShape")}, {line("styleShape")}.width - 18 - 94 - 210 + 202)', "0", "0", t.say('"corners " + Look.radius + " " + Look.cut'), 'page.reveal(hand.find("follow"))', "0", t.say(f'"apart " + {t.P}.children[0].item.apart'), 'hand.tap("follow")', "0", "0", t.say(f'"all " + Look.font + " " + Look.radius + " " + {t.P}.children[0].item.apart'),
            'hand.key("Ctrl+Z")', "0", "0", t.say('"again " + Look.font + " " + Look.cut')], "Hologram")
        t.check("a part has a place of its own", "SAID follows -1" in log and "SAID letters JetBrainsMono Nerd Font true 13" in log and "SAID corners 0 14" in log and "SAID apart 2" in log, log)
        t.check("one press lets all follow, one step brings it back", "SAID all Space Grotesk 13 0" in log and "SAID again JetBrainsMono Nerd Font 14" in log, log)
        t.check("nothing is wrong in its words", all("SAID" in l for l in log.strip().splitlines()), log)
        steps = []
        for words, row in (("modern", "holoStyle"), ("futuristic", "holoStyle"), ("corners", "styleShape"), ("letters", "styleType"), ("font", "holoStyle"), ("hologram", "hologram")):
            steps += [f'Rt.call("search", "{words}").then(all => console.warn("SAID {words} " + all.some(h => h.go === "Hologram" && h.row === "desktop:{row}")))', "0", t.say(f'"{words} there " + !!{line(row)}.light')]
        code, log = d.run(t.program, [*steps, 'hand.key("Ctrl+K")', "0", 'hand.type("modern")', "0", 'hand.key("Return")', "0", "0", t.say(f'"lit " + {t.P}.find("desktop:holoStyle").lit')], "Hologram")
        t.check("search finds it by many words", all(f"SAID {w} true" in log and f"SAID {w} there true" in log for w in ("modern", "futuristic", "corners", "letters", "font", "hologram")), log)
        t.check("and lights it", any("SAID lit " in l and float(l.split("lit ")[1]) > 0 for l in log.splitlines()), log)

    for how in ({"holoStyle": 0, "motion": False}, {"holoStyle": 50, "motion": False}):
        with t.Desk(t.out / "desk", desktop=how) as d:
            code, log = d.run(t.program, ["root.width = 760; root.height = 520", "0", t.say(f'"wide " + ({t.P}.children[0].item.width <= page.width)'), f'{B}.put(88)', t.say(f'"now " + Look.radius.toFixed(3) + " " + {B}.shown'), t.say('"replay " + hand.find("replay").enabled')], "Hologram", shot=t.out / f"style-{how['holoStyle']}-small.png")
            t.check(f"small and still, from {how['holoStyle']}", "SAID wide true" in log and "SAID now 1.200 88" in log and "SAID replay false" in log and all("SAID" in l for l in log.strip().splitlines()), log)
