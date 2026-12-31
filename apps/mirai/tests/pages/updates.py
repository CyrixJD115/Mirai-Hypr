"""Updates, used as a person would."""
from pages._computer import Computer, clean, inside, said

def prepare(d): Computer(d)


OPEN = ['root.go("Updates")', *["0"] * 6]
SHOTS = {
    "updates": ({}, OPEN, 1200, 820, prepare),
    "updates-ember": ({"theme": "furarchy-ember"}, OPEN, 1200, 820, prepare),
    "updates-small": ({}, OPEN, 760, 520, prepare),
    "updates-soft": ({"hologram": False}, OPEN, 1200, 820, prepare),
    "updates-still": ({"motion": False}, OPEN, 1200, 820, prepare),
    "updates-asking": ({}, ['root.go("Updates")', "0", "0", "0"], 1200, 820, lambda d: Computer(d).slow("yay", 30)),
}


def test(t):
    O = "Rt.state.updates"
    with t.Desk(t.out / "updates") as d:
        c = Computer(d)
        # A terminal that is open until somebody closes it.
        d.tool("kitty", f'[ "$1" = --version ] && echo "kitty 0.51.1" && exit; while [ ! -e {d.at}/closed ]; do sleep .1; done')
        c.slow("yay", 1.6)
        code, log = d.run(t.program, ["0", t.say(f'{O}.sources.map(s => s.state + s.rows.length).join() + {O}.asking'), "0", "0", "0", "0", t.say(f'{O}.sources.map(s => s.state + s.rows.length).join() + {O}.asking'), t.say('hand.find("head").title'), t.say(f'JSON.stringify({O}.sources[0].rows[0])')], "Updates")
        s = said(log)
        t.check("each source shows as soon as it has answered", s and "asking0" in s[0] and s[0].endswith("true") and s[1] == "done4,done1,done2false", log)
        t.check("how many, and that the computer wants a restart", s[2] == "7 updates; restart the computer after them" and '"restart":true' in s[3], log)
        t.check("nothing is wrong in its words", clean(log), log)
        c["slow"] = {}

        c.later(4.5, lambda: ([c.__setitem__(k, []) for k in ("arch", "aur", "flat")], (d.at / "closed").touch()))
        code, log = d.run(t.program, ["0", "0", 'hand.tap("update")', "0", "0", t.say(f'{O}.working + " " + hand.find("update").enabled'), *["0"] * 9, t.say(f'{O}.working + hand.find("head").title'), 'root.go("Power")', "0", "0", 'root.go("Updates")', "0", "0"], "Updates")
        s, kitty = said(log), d.asked("kitty")
        kept = sorted(p.name for p in (d.at / "home/Backups/den").iterdir())
        t.check("updating backs up first, opens the terminal and waits for it", s and s[0] == "true false" and len(kept) == 1 and kept[0].endswith("before-update.tar.zst") and "bash -c" in kitty, log + kitty + str(kept))
        t.check("always all packages at once", "yay -Syu" in kitty and "pacman -Syu" in kitty and "-Sy " not in kitty and "pacman -S " not in kitty, kitty)
        t.check("then it looks again", s[1:] == ["falseEverything is up to date."], log)
        t.check("opening the page again soon asks nobody", d.asked("checkupdates").count("\n") == 3, d.asked("checkupdates"))

        c["arch"] = [f"package-{i} 1.0-1 -> 1.1-1" for i in range(40)]
        c.fail("flatpak", "error: Unable to load summary from remote flathub: Could not resolve hostname")
        code, log = d.run(t.program, ["0", "0", t.say(f'hand.find("from Arch").count'), 'const m = hand.find("more Arch"); page.reveal(m)', "0", 'hand.tap("more Arch")', "0", t.say(f'hand.find("from Arch").count + hand.find("more Arch").words'), 'page.reveal(hand.find("more Arch"))', "0", 'hand.tap("more Arch")', "0", "0", t.say(f'hand.find("from Arch").count + " " + hand.find("count Flatpak").text + " " + {O}.sources[2].words')], "Updates")
        s = said(log)
        t.check("a long list is folded", s[:2] == ["12", "40Less"] and s[2].startswith("12 "), log)
        t.check("who does not answer is not up to date", s[2].endswith("? Flatpak does not answer: error: Unable to load summary from remote flathub: Could not resolve hostname") and clean(log), log)

        c.heals(); c.slow("checkupdates", 30)
        n = d.asked("checkupdates").count("\n")
        code, log = d.run(t.program, ["0", "0", 'hand.tap("look")', "0", "0", t.say(f'{O}.asking + " " + hand.find("look").words')], "Updates")
        t.check("asking can be stopped", said(log) == ["false Look again"] and clean(log), log)
        c["slow"] = {}
        c["arch"] = c["aur"] = c["flat"] = []
        c.without("checkupdates", "yay")
        code, log = d.run(t.program, ["0", "0", t.say(f'hand.find("head").title + {O}.sources.map(s => s.state).join() + {O}.sources[0].words')], "Updates")
        t.check("without the programs it says what to install", said(log) == ["Nothing new from those that answered.failed,none,donecheckupdates is not installed. In a terminal: sudo pacman -Syu pacman-contrib"], log)
