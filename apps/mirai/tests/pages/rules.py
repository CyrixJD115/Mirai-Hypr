"""App rules, used as a person would."""
import json

OPEN_ = [("firefox", "Mozilla Firefox"), ("kitty", "btop"), ("kitty", "~"), ("org.kde.dolphin", "Downloads"), ("org.kde.dolphin", "Pictures")]
def rule(app, title="", **effects): return {"app": app, "effects": effects} | ({"title": title} if title else {})
def put(d, rules=None):
    d.answers["j/clients"] = [{"class": c, "title": n} for c, n in OPEN_]
    some = [rule("org.kde.dolphin", float=True, opacity="0.90", size=[1000, 700]), rule("kitty", "btop", workspace="3", no_blur=True, rounding=12), rule("a.program.with.a.very.long.class.that.somebody.gave.it.without.thinking", "and a long part of a title as well", fullscreen=True, pin=True, stay_focused=True, no_anim=True, no_dim=True, size=[800, 612], workspace="name:music")]
    (d.config / "hyprland.json").write_text(json.dumps({"rules": some if rules is None else rules}))
def kept(d): return json.loads((d.config / "hyprland.json").read_text())["rules"]

GO = ['root.go("App rules")', "0", "0", "0"]
SHOTS = {
    "rules": ({}, [*GO, 'hand.tap("rule kitty")', "0", "0"], 1200, 1000, put),
    "rules-aurora": ({"theme": "furarchy-aurora"}, [*GO, 'hand.tap("rule org.kde.dolphin")', "0", "0"], 1200, 1000, put),
    "rules-small": ({}, [*GO, 'hand.tap("rule kitty")', "0", 'page.contentY = 260', "0"], 760, 520, put),
    "rules-soft": ({"hologram": False}, [*GO, 'hand.tap("rule kitty")', "0", "0"], 1200, 1000, put),
    "rules-still": ({"motion": False}, [*GO, 'hand.tap("rule kitty")', "0"], 1200, 1000, put),
    "rules-none": ({}, GO, 1200, 820),
    "rules-middle": ({"motionSpeed": 0.25}, [*GO, "0", "0", 'hand.tap("rule kitty")'], 1200, 1000, put),
}


def test(t):
    say, P = t.say, t.P
    cards = "Array.from({length: Rt.lists.rules.count}, (_, i) => Rt.lists.rules.get(i).app)"
    with t.Desk(t.out / "desk") as d:
        put(d)
        code, log = d.run(t.program, ["root.height = 1100", say(cards), say("Rt.state.apps.free"), say('hand.find("met kitty").text + "|" + hand.find("met org.kde.dolphin").text'), say("Rt.lists.rules.get(1).says"),
            'hand.tap("for firefox")', "0", "0", say("text.text"), say(f'"now " + {cards} + " " + Rt.state.apps.free.length'), 'hand.tap("class")', 'hand.type("Spotify")', 'hand.key("Return")', "0", "0"], "App rules")
        t.check("the newest first, and what is open without a rule", "SAID a.program" in log and "kitty,org.kde.dolphin" in log and "SAID firefox" in log, log)
        t.check("how many windows each is for", "SAID 1 window open|2 windows open" in log, log)
        t.check("what one does, in a few words", "SAID No blur,Opens on 3,Corners 12 px" in log, log)
        t.check("a rule for something open, and for something typed", "SAID now firefox,a.program" in log and "org.kde.dolphin 0" in log and kept(d)[-2:] == [rule("firefox", float=True), rule("Spotify", float=True)], log + str(kept(d)))
        t.check("nothing is wrong in its words", all("SAID" in l for l in log.strip().splitlines()), log)

        put(d)
        code, log = d.run(t.program, ["root.height = 1300", 'hand.tap("rule kitty")', "0", "0", say('hand.find("title").value'), 'hand.tap("effect no_blur")', 'hand.tap("effect float")', "0", 'hand.tap("title")', 'hand.key("Ctrl+A")', 'hand.type("top")', 'hand.key("Return")', "0",
            'const s = hand.find("opacity"); hand.tap(s, s.width / 2 + 4)', "0", 'const s = hand.find("corners"); hand.tap(s, 3)', "0", 'const w = hand.find("where"); hand.tap(w.children[0])', "0", "0", say('!!hand.find("title")'), say('Rt.lists.rules.get(1).says')], "App rules")
        now = kept(d)[1]
        t.check("all of a rule is set in place", now == rule("kitty", "top", float=True, opacity="0.61") or now["title"] == "top" and set(now["effects"]) == {"float", "opacity"} and 0.55 < float(now["effects"]["opacity"]) < 0.65, json.dumps(now) + log)
        t.check("and its card stays open meanwhile", "SAID btop" in log and "SAID true" in log and "SAID Float,Opacity 0.6" in log, log)

        put(d)
        code, log = d.run(t.program, ["root.height = 1300", 'hand.tap("rule org.kde.dolphin")', "0", "0", 'hand.tap("remove kitty")', "0", "0", say("text.text"), say(cards), say('hand.find("title").value + "|open " + body.item.open.length'), 'root.step(true)', "0", "0", say(f'"back " + {cards}')], "App rules")
        t.check("one is removed, the others stay as they are", "SAID The rule for kitty is gone." in log and "SAID |open 1" in log and "SAID back a.program.with.a.very.long.class.that.somebody.gave.it.without.thinking,kitty,org.kde.dolphin" in log, log)

        code, log = d.run(t.program, ["0", 'hand.tap("rule kitty")', "0", "0", say('Array.from(hand.find("where").children).filter(c => c.tone === "main").map(c => c.words)'), 'hand.tap("rule kitty")', "0", 'hand.tap("rule a.program.with.a.very.long.class.that.somebody.gave.it.without.thinking")', "0", "0", say('"other " + Array.from(hand.find("where").children).filter(c => c.tone === "main").map(c => c.words)')], "App rules")
        t.check("a workspace from elsewhere is shown as it is", "SAID 3" in log and "SAID other name:music" in log, log)

    with t.Desk(t.out / "desk") as d:
        d.env["HYPRLAND_INSTANCE_SIGNATURE"] = ""
        code, log = d.run(t.program, ["0", say("Rt.state.apps.seen + ' ' + Rt.state.apps.open"), 'hand.tap("class")', 'hand.type("x y")', 'hand.tap("add")', "0", "0"], "App rules")
        t.check("without Hyprland a class can still be typed", "SAID true 0" in log and kept(d) == [rule("x y", float=True)] and log.count("\n") == 1, log)
