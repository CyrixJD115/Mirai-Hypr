"""Network, used as a person would."""
from pages._computer import Computer, clean, inside, said

def prepare(d): Computer(d)


OPEN = ['root.go("Network")', *["0"] * 6]
SHOTS = {
    "network": ({}, OPEN, 1200, 820, prepare),
    "network-ember": ({"theme": "furarchy-ember"}, OPEN, 1200, 820, prepare),
    "network-small": ({}, OPEN, 760, 520, prepare),
    "network-soft": ({"hologram": False}, OPEN, 1200, 820, prepare),
    "network-still": ({"motion": False}, OPEN, 1200, 820, prepare),
    "network-password": ({}, [*OPEN, 'body.item.asked = "Vodafone-5G"', "0", 'hand.type("correct horse")', "0"], 1200, 820, prepare),
    "network-password-small": ({}, [*OPEN, 'body.item.asked = "Vodafone-5G"', "0", 'hand.type("correct horse")', "page.contentY = 260", "0"], 760, 520, prepare),
    "network-opening": ({"holoDuration": 1200, "motionSpeed": 0.5}, [*OPEN, "root.arrive()", "0"], 1200, 820, prepare),
    "network-none": ({}, OPEN, 1200, 820, lambda d: Computer(d, radio=False, tooth=False, wires=[])),
}


def test(t):
    V, F = "net Vodafone-5G", "net FRITZ!Box 7590 of the people upstairs who never sleep"
    names = "[...Array(Rt.lists.wifi.count).keys()].map(i => Rt.lists.wifi.get(i).key).join()"
    typed = lambda d: (d.tools / "typed.log").read_text() if (d.tools / "typed.log").exists() else ""
    def tap(outer, inner): return f"page.reveal(hand.find('{outer}'))", "0", f"hand.tap({inside(outer, inner)})"
    with t.Desk(t.out / "network") as d:
        c = Computer(d)
        code, log = d.run(t.program, ["0", "0", t.say(names), t.say("JSON.stringify([Rt.state.wifi.wires, Rt.lists.blue.get(0)])"), *tap(V, "join"), "0", "0", t.say(f'activeFocusItem === {inside(V, "password")}.input'), 'hand.type("short")', "hand.key('Return')", t.say(f'{inside(V, "send")}.enabled'), 'hand.type("wrong")', "hand.key('Return')", t.say(f'{inside(V, "password")}.input.text.length'), "0", "0", "0", t.say("text.text"), t.say(f'body.item.asked + {inside(V, "password")}.input.text.length')], "Network", step=450)
        s = said(log)
        t.check("lists the networks, the one in use first and each once", s and s[0].startswith("Foxhole,Grandma's Wi-Fi,") and s[0].count("Foxhole") == 1 and "Café: guests" in s[0] and ",," not in s[0], log)
        t.check("cables and Bluetooth with its battery", '["enp3s0","connected"]' in s[1] and '"battery":70' in s[1], log)
        t.check("a password has at least 8 letters, and is gone once it is sent", s[2:5] == ["true", "false", "0"] and typed(d) == "Vodafone-5G: shortwrong\n", log + typed(d))
        t.check("a wrong one is said and asked for again", s[5:] == ["Vodafone-5G did not let you in; is the password right?", "Vodafone-5G0"], log)
        t.check("and what refused is not known afterwards", "Vodafone-5G" not in c["known"] and "connection delete id Vodafone-5G" in d.asked("nmcli"), d.asked("nmcli"))
        code, log = d.run(t.program, ["0", "0", *tap(V, "join"), "0", "0", 'hand.type("correct horse")', f'hand.tap({inside(V, "send")})', "0", "0", "0", t.say(names + ' + "|" + body.item.asked + JSON.stringify(Rt.state)')], "Network")
        s = said(log)
        t.check("the right one joins, and moves to the top", s and s[0].startswith("Vodafone-5G,Foxhole") and c["on"] == "Vodafone-5G", log)
        everything = "".join(f.read_text(errors="replace") for f in d.at.rglob("*") if f.is_file() and f.suffix not in (".png",) and f.name not in ("typed.log", "computer.json"))
        t.check("the password is in no command line, file or state", "correct horse" not in everything + s[0] + log, "")
        t.check("nothing is wrong in its words", clean(log), log)

        code, log = d.run(t.program, ["0", "0", *tap("net Café: guests", "join"), "0", "0", t.say("Rt.lists.wifi.get(0).key"), f'hand.tap({inside("net Café: guests", "join")})', "0", "0", t.say("Rt.lists.wifi.get(0).on")], "Network")
        t.check("an open one needs none, and is left again", said(log) == ["Café: guests", "false"] and c["on"] == "", log)

        # One that is known, whose password was changed meanwhile.
        c["stale"] = ["Grandma's Wi-Fi"]
        G = "net Grandma's Wi-Fi"
        code, log = d.run(t.program, ["0", "0", f"hand.tap({inside(G, 'join')})", "0", "0", "0", t.say("body.item.asked + '|' + text.text")], "Network")
        t.check("a known one that refuses is asked for a new password", said(log) == ["Grandma's Wi-Fi|Grandma's Wi-Fi did not let you in; is the password right?"], log)

        c.slow("nmcli --ask", 1.5)
        code, log = d.run(t.program, ["0", "0", f'body.item.join("{V[4:]}", "not this one")', "0", 'root.go("Power")', *["0"] * 5, t.say("here.name + '|' + text.text")], "Network")
        t.check("how it went is said on another page as well", said(log) == ["Power|Vodafone-5G did not let you in; is the password right?"] and clean(log), log)

        c.slow("nmcli --ask", 30)
        code, log = d.run(t.program, ["0", "0", *tap(F, "join"), "0", "0", 'hand.type("correct horse")', "hand.key('Return')", "0", t.say("Rt.state.wifi.busy.slice(0, 5)"), f'hand.tap({inside(F, "stop")})', "0", "0", "0", t.say("Rt.state.wifi.busy + '|' + toast.shown")], "Network")
        t.check("what takes too long can be stopped, and nothing is said of it", said(log) == ["FRITZ", "|false"], log)
        c["slow"] = {}

        c.slow("nmcli -t -f IN-USE,SSID,SIGNAL,SECURITY device wifi list --rescan yes", 1.5)
        c["near"] = c["near"] + [["New here", 99, "WPA2"]]; c.slow("bluetoothctl --timeout 6", 1.2)
        code, log = d.run(t.program, ["0", "0", 'hand.tap("search wifi")', "0", t.say("Rt.state.wifi.searching"), 'hand.tap("search blue")', *["0"] * 6, t.say('Rt.state.wifi.searching + " " + Rt.state.blue.searching + " " + Rt.lists.blue.count')], "Network", step=600)
        t.check("searching finds new ones, each half by itself", said(log) == ["true", "false false 3"] and "--rescan yes" in d.asked("nmcli"), log)
        c["slow"] = {}
        code, log = d.run(t.program, ["0", "0", *tap("thing Keychron K3", "pair"), "0", "0", "0", t.say('hand.find("thing Keychron K3").on')], "Network")
        t.check("a new device is paired, trusted and connected", said(log) == ["true"] and all(w in d.asked("bluetoothctl") for w in ("pair 00:1A", "trust 00:1A", "connect 00:1A")), log)
        c["away"] = ["E4:17:D8:44:55:66"]
        code, log = d.run(t.program, ["0", "0", *tap("thing 8BitDo Pro 2", "pair"), "0", "0", "0", t.say("text.text")], "Network")
        t.check("one that is off is said in words", said(log) == ["8BitDo Pro 2 does not answer. Is it switched on, and near?"], log)
        code, log = d.run(t.program, ["0", "0", 'hand.tap("switch wifi")', "0", "0", t.say("Rt.state.wifi.on + ' ' + Rt.lists.wifi.count"), 'hand.tap("switch blue")', "0", "0", t.say("Rt.state.blue.on + ' ' + Rt.lists.blue.count")], "Network")
        t.check("both can be switched off", said(log) == ["false 0", "false 0"] and not c["wifi"] and not c["blue"] and clean(log), log)

    with t.Desk(t.out / "network-none") as d:
        Computer(d, radio=False, tooth=False)
        code, log = d.run(t.program, ["0", "0", "0", t.say('Rt.state.wifi.here + " " + Rt.state.blue.here + " " + hand.find("switch wifi")')], "Network")
        t.check("a computer without either", said(log) == ["false false null"] and clean(log), log)
        c = Computer(d); c.fail("nmcli", "Error: NetworkManager is not running.")
        code, log = d.run(t.program, ["0", "0", "0", t.say('Rt.state.wifi.problem + toast.shown')], "Network")
        t.check("without NetworkManager", said(log) == ["NetworkManager is not running.false"] and clean(log), log)
