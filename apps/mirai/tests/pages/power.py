"""Power, used as a person would."""
from pages._computer import Computer, clean, inside, said

def prepare(d): Computer(d)


OPEN = ['root.go("Power")', *["0"] * 6]
SHOTS = {
    "power": ({}, OPEN, 1200, 820, prepare),
    "power-ember": ({"theme": "furarchy-ember"}, OPEN, 1200, 820, prepare),
    "power-small": ({}, OPEN, 760, 520, prepare),
    "power-soft": ({"hologram": False}, OPEN, 1200, 820, prepare),
    "power-still": ({"motion": False}, OPEN, 1200, 820, prepare),
}


def test(t):
    with t.Desk(t.out / "power") as d:
        c = Computer(d)
        code, log = d.run(t.program, ["0", "0", t.say("JSON.stringify(Rt.state.power)"), f'hand.tap({inside("profile", "")} ?? "profile", 20, 15)', "0", "0", 'hand.tap("light")', "0", "0", t.say("Rt.state.power.profile + Rt.state.power.light"), *["0"] * 9, t.say("Rt.state.power.profile + Rt.state.power.light + hand.find('light').held")], "Power")
        s = said(log)
        t.check("shows the profile, the light and the battery", s and all(w in s[0] for w in ('"profile":"balanced"', '"light":64', '"charge":47', '"1:58","left"', '"14.3 W","right now"', '"85%","of what', '"69","times')), log)
        t.check("both can be changed, and stay after a reading", s[1:] == ["power-saver51", "power-saver51false"] and c["profile"] == "power-saver" and c["light"] == 51, log)
        t.check("nothing is wrong in its words", clean(log), log)
        t.check("the service is asked, not Python", "list" not in d.asked("powerprofilesctl"), d.asked("powerprofilesctl"))

        c.later(3, lambda: (c.battery({"status": "Charging", "capacity": 12, "energy_now": 10, "energy_full": 20, "power_now": 5}), c.__setitem__("light", 20)))
        code, log = d.run(t.program, ["0", "0", *["0"] * 10, t.say("JSON.stringify(Rt.state.power.battery) + Rt.state.power.light"), "page.contentY = 400", 'hand.tap("to lock")', "0", "0", t.say("here.name")], "Power")
        s = said(log)
        t.check("a new reading shows what others changed", len(s) == 2 and '"low":false,"state":"charging"' in s[0] and "2:00" in s[0] and s[0].endswith("}20"), log)
        t.check("the way to Login & lock", s[-1] == "Login & lock", log)

        c.fail("powerprofilesctl set", "Failed to communicate with power-profiles-daemon")
        code, log = d.run(t.program, ["0", "0", 'hand.tap("profile", 200, 15)', "0", "0", t.say("Rt.state.power.profile + text.text")], "Power")
        t.check("what does not work is said, and shown as it is", said(log) == ["power-saverFailed to communicate with power-profiles-daemon"], log)

    with t.Desk(t.out / "power-none") as d:
        Computer(d, battery=None, profiles=[], light=None)
        code, log = d.run(t.program, ["0", "0", "0", t.say("JSON.stringify(Rt.state.power)")], "Power")
        t.check("a computer without battery, screen light and profiles", said(log) == ['{"battery":null,"known":true,"light":null,"profile":"","profiles":[]}'] and clean(log), log)
