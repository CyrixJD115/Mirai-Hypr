"""Gaming, used as a person would. The computer's own sensors are only read;
what else it asks are stand-ins."""
OPEN = 'root.go("Gaming")', "0", "0", "0"
SHOTS = {
    "gaming-small": ({}, [*OPEN, "0", "0", "0"], 760, 1000),
    "gaming-end": ({"gameHud": "fps", "gameCap": "half"}, [*OPEN, "page.contentY = page.contentHeight - page.height", "0", "0"], 1200, 1300),
    "gaming-ember": ({"theme": "furarchy-ember"}, [*OPEN, "0", "0", "0"], 1200, 820),
    "gaming-soft": ({"hologram": False}, [*OPEN, "0", "0", "0"], 1200, 820),
    "gaming": ({}, [*OPEN, "0", "0", "0"], 1200, 820), "gaming-heat": ({"gameThermal": True}, [*OPEN, "0", "page.contentY = 760", "0", "0"], 1200, 1300)}
def said(log): return [l.split("SAID ", 1)[1] for l in log.splitlines() if "SAID " in l]
def quiet(log): return all("SAID" in l for l in log.strip().splitlines())
POWER = '''{"type":"a{sv}","data":[{"ActiveProfile":{"type":"s","data":"balanced"},"Profiles":{"type":"aa{sv}","data":[{"Profile":{"type":"s","data":"power-saver"}},{"Profile":{"type":"s","data":"balanced"}}]}}]}'''

def test(t):
    say, P = t.say, t.P
    with t.Desk(t.out / "desk-gaming", desktop={"gameProfile": "performance", "gameCap": "half", "gameHud": "fps"}) as d:
        d.env["PATH"] = str(d.tools)  # nothing of this computer's
        d.tool("busctl", f"echo '{POWER}'")
        d.tool("pacman", '[ "$1" = -Q ] && printf "mesa 1:25-1\\nsteam 2-1\\nvim 9-1\\n"\n[ "$1" = -Qu ] && echo "mesa 1:25-1 -> 1:26-1"')
        wait = ["0"] * 3
        code, log = d.run(t.program, [*wait, say('["Display", "Target cap", "Power now"].map(n => hand.find("reading " + n).text)'), say('hand.find("warning 0").text'), say('!!hand.find("ring Processor") + " " + Rt.state.game.screens.length'),
            'root.set("desktop:gameMonitor", "DP-9")', "0", say('hand.find("warning 0").text'), "page.contentY = 90", "const n = Rt.state.game.n; Look.sparked = n", *["0"] * 6, say('"at " + page.contentY + " " + (Rt.state.game.n > Look.sparked)')], "Gaming")
        w = said(log)
        t.check("the display, the limit and the power plan", w[0] == "60.00 Hz,30 FPS,balanced", log)
        t.check("what the system does not offer is said", w[1].startswith("The system does not offer performance."), log)
        t.check("a ring for the processor, and the screens to choose from", w[2] == "true 4", log)
        t.check("a screen that is gone", w[3] == "DP-9 disconnected. Following the active display.", log)
        t.check("readings go on, and the page stays where it is", w[4] == "at 90 true" and quiet(log), log)

        show = lambda n: f'page.reveal(hand.find("{n}"))'
        code, log = d.run(t.program, [*wait, show("steam line"), "0", say('hand.find("missing").text'), say('hand.find("copy line").enabled'), say('hand.find("steam line").text'), show("check packages"), "0", 'hand.tap("check packages")', "0", "0", say('hand.find("packages").text'), 'hand.tap("open bar")', "0"], "Gaming")
        w = said(log)
        t.check("a line for Steam only when its tools are there", w[0] == "Missing from PATH: mangohud" and w[1] == "false" and w[2] == f"'{t.program}' game run -- %command%".replace("mirai-den", "den"), log)
        t.check("packages with their updates", w[3].startswith("2 installed") and "1 upgrades" in w[3], log)
        t.check("the game bar opens", any("overlayToggle" in h for h in d.heard) and quiet(log), log)

        d.tool("mangohud"); d.tool("coolercontrol")
        cooler = d.asked("coolercontrol")
        code, log = d.run(t.program, [*wait, show("cooler"), "0", 'hand.tap("cooler")', "0", show("copy line"), "0", say('!!hand.find("missing") + " " + hand.find("copy line").enabled'), 'hand.tap("copy line")', "0", say("text.text")], "Gaming")
        t.check("with the tools it can be copied", said(log) == ["false true", "Copied."], log)
        t.check("fans are left to CoolerControl", d.asked("coolercontrol") != cooler and quiet(log), log)

        C = "Rt.state.gaming"
        code, log = d.run(t.program, [*wait, say('!!hand.find("curve")'), 'root.set("desktop:gameThermal", true)', "0", "0", show("curve"), "0", 'const c = hand.find("curve"); hand.tap(c, c.px(65), c.py(80))', "0", say(f'JSON.stringify({C}.points)'), 'hand.key("Down")', "0", say(f'JSON.stringify({C}.points[1])'), 'hand.tap("reset curve")', "0", say(f'{C}.points.length')], "Gaming")
        w = said(log)
        t.check("the curve by heat comes with its switch", w[0] == "false" and w[1] == "[[55,100],[65,80],[75,100],[85,75],[95,50]]", log)
        t.check("it takes the same keys, and goes back to what it was", w[2:] == ["[65,79]", "4"] and quiet(log), log)

    # A computer that tells nothing.
    with t.Desk(t.out / "desk-gaming", screens=[]) as d:
        d.env["PATH"] = str(d.tools); d.env["HYPRLAND_INSTANCE_SIGNATURE"] = ""
        code, log = d.run(t.program, [*["0"] * 4, say('["Display", "Power now"].map(n => hand.find("reading " + n).text)'), 'hand.key("Ctrl+K")', "0", 'hand.type("fps by temperature")', "0", 'hand.key("Return")', "0", "0", say('!!hand.find("curve")')], "Gaming")
        t.check("without Hyprland and power plans", said(log)[0] == "\u2014,Unavailable" and quiet(log), log)
        t.check("search shows the curve though it is off", said(log)[1] == "true", log)
