"""What Hologram and Fyzen Explorer have beside their rows, used as a person would."""

SHOTS = {
    "speech": ({}, ['root.go("Hologram")', "0", "0", "0", "page.contentY = 1e5", "page.contentY = page.contentHeight - page.height", "0"], 1200, 820),
    "fyzen": ({}, ['root.go("Fyzen Explorer")', "0", "0", "0"], 1200, 820, lambda d: d.tool("fyzen-explorer", 'echo "Fyzen Explorer 0.6.0"')),
    "fyzen-small": ({}, ['root.go("Fyzen Explorer")', "0", "0", "0"], 760, 520, lambda d: d.tool("fyzen-explorer", 'echo "Fyzen Explorer 0.6.0"')),
}


def test(t):
    say = t.say
    asked = t.out / "den.log"
    with t.Desk(t.out / "desk") as d:
        d.tool("espeak-ng")
        asked.unlink(missing_ok=True)
        code, log = d.run(t.program, ["root.height = 2000", "0", 'page.reveal(hand.find("hear"))', "0", "0", 'hand.tap("hear")', "0", "0", 'hand.tap("startup")', "0", "0", 'set("desktop:voice", "off")', "0", "0", "0", say('hand.find("hear").enabled')], "Hologram")
        t.check("the voice and the startup can be heard", "voice say Good evening" in asked.read_text() and "startup" in asked.read_text().splitlines(), asked.read_text() + log)
        t.check("not when the voice is off", "SAID false" in log and log.count("\n") == 1, log)

        F = 'hand.find("fyzen").title + "|" + hand.find("fyzen open").enabled'
        d.env["PATH"] = str(d.tools)
        code, log = d.run(t.program, ["0", "0", say(F)], "Fyzen Explorer")
        t.check("Fyzen Explorer is missing", "SAID Fyzen Explorer is not installed|false" in log, log)
        d.tool("fyzen-explorer", '[ "$1" = --version ] && echo "Fyzen Explorer 0.6.0"')
        code, log = d.run(t.program, ["0", "0", say(F), 'hand.tap("fyzen settings")', "0", "0", 'hand.tap("fyzen open")', "0", "0"], "Fyzen Explorer")
        t.check("or says which it is, and opens", "SAID Fyzen Explorer 0.6.0|true" in log and "--settings" in d.asked("fyzen-explorer") and "\n\n" in d.asked("fyzen-explorer"), log + d.asked("fyzen-explorer"))
