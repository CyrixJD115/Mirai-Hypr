"""Phone, used as a person would."""
from pages._computer import Computer, clean, inside, said

def prepare(d): Computer(d)


OPEN = ['root.go("Phone")', *["0"] * 6]
SHOTS = {
    "phone": ({}, OPEN, 1200, 820, prepare),
    "phone-ember": ({"theme": "furarchy-ember"}, OPEN, 1200, 820, prepare),
    "phone-small": ({}, OPEN, 760, 520, prepare),
    "phone-soft": ({"hologram": False}, OPEN, 1200, 820, prepare),
    "phone-still": ({"motion": False}, OPEN, 1200, 820, prepare),
}


def test(t):
    P, G = "phone Pixel 9: Fox", "phone Galaxy Tab"
    with t.Desk(t.out / "phone") as d:
        c = Computer(d)
        code, log = d.run(t.program, ["0", "0", t.say('[0, 1, 2].map(i => { const p = Rt.lists.phones.get(i); return p.title + p.words + p.charge })'), f'hand.tap({inside(P, "ring")})', "0", "0", t.say("text.text"), f'hand.tap({inside(P, "clipboard")})', "0", "0", 'root.choose = q => Promise.resolve(["/tmp/a fox; rm -rf.png"])', f'hand.tap({inside(P, "file")})', "0", "0", "0", t.say("text.text"), f'hand.tap({inside(G, "pair")})', "0", "0", "0", t.say("text.text + Rt.lists.phones.get(1).words")], "Phone")
        s, asked = said(log), d.asked("kdeconnect-cli")
        t.check("shows the phones and how full they are", s and s[0] == "Pixel 9: Foxconnected68,Galaxy Tabfound; both have to agree-1,Old phone in the drawernot in reach-1", log)
        t.check("one rings, gets the clipboard and a file", s[1:3] == ["It rings.", "Sent."] and all(w in asked for w in ("1a2b3c4d5e6f --ring", "1a2b3c4d5e6f --send-clipboard", "1a2b3c4d5e6f --share /tmp/a fox; rm -rf.png")), log + asked)
        t.check("another is asked to pair", s[3] == "Say yes on the phone.say yes on the phone" and "99aa88bb77cc --pair" in asked, log)
        t.check("nothing is wrong in its words", clean(log), log)
        old = inside("phone Old phone in the drawer", "forget")
        code, log = d.run(t.program, ["0", "0", 'page.reveal(hand.find("phone Old phone in the drawer"))', "0", f'hand.tap({old})', "0", 'hand.key("Return")', "0", t.say("body.item.o.busy + root.over"), f'hand.tap({old})', "0", 'hand.tap("yes")', "0", "0", "0", t.say("text.text")], "Phone")
        t.check("forgetting asks first", said(log) == ["false", "Forgotten."] and d.asked("kdeconnect-cli").count("--unpair") == 1, log)

        c.later(4, lambda: c.__setitem__("phones", [c["phones"][0] | {"charge": 9, "charging": False}]))
        code, log = d.run(t.program, ["0", "0", f'{inside(P, "ring")}.forceActiveFocus()', *["0"] * 13, t.say(f'Rt.lists.phones.count + " " + Rt.lists.phones.get(0).charge + {inside(P, "ring")}.activeFocus')], "Phone", step=600)
        t.check("they come and go, and the focus stays", said(log) == ["1 9true"] and clean(log), log)
        c["phones"] = []
        code, log = d.run(t.program, ["0", "0", "0", t.say("Rt.state.phone.known + ' ' + Rt.state.phone.count")], "Phone")
        t.check("without a phone", said(log) == ["true 0"], log)
        c.fail("kdeconnect-cli", "error: could not start the daemon")
        code, log = d.run(t.program, ["0", "0", "0", t.say("Rt.state.phone.problem + toast.shown")], "Phone")
        t.check("when it does not answer", said(log) == ["error: could not start the daemonfalse"] and clean(log), log)
        c.without("kdeconnect-cli")
        code, log = d.run(t.program, ["0", "0", "0", t.say('hand.find("copy command").Accessible.name')], "Phone")
        t.check("without KDE Connect it says how to get it", said(log) == ["Copy: sudo pacman -Syu kdeconnect"] and clean(log), log)
