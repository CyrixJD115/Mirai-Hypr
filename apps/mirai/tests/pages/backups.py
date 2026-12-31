"""Backups, used as a person would, with real archives of a made-up desktop."""
import datetime, json, os

GO = 'root.go("Backups")', "0", "0", "0"


def prepare(d, many=9):
    at = d.at / "home/Backups/den"; at.mkdir(parents=True, exist_ok=True)
    now = datetime.datetime.now()
    for i in range(many):
        t = now - datetime.timedelta(days=i, hours=1)
        (at / f"{t:%Y-%m-%d-%H%M%S}-{'mine' if i == 2 else 'before-update' if i == 4 else 'before-restore' if i == 5 else 'daily'}.tar.zst").write_bytes(b"x" * (1_400_000 + i * 90_000 if i < 6 else 40_000))


SHOTS = {
    "backups": ({}, [*GO], 1200, 900, prepare),
    "backups-first": ({}, [*GO], 1200, 820),
    "backups-ember": ({"theme": "furarchy-ember"}, [*GO], 1200, 820, lambda d: prepare(d, 26)),
    "backups-asks": ({}, [*GO, 'hand.tap("put back " + Rt.lists.backups.get(1).name)', "0", "0"], 1200, 820, prepare),
    "backups-small": ({}, [*GO], 760, 520, prepare),
    "backups-soft": ({"hologram": False}, [*GO], 1200, 820, prepare),
    "backups-still": ({"motion": False}, [*GO], 1200, 820, prepare),
    "backups-opening": ({"holoDuration": 1200, "motionSpeed": 0.5}, [*GO, "root.arrive()", "0"], 1200, 820, prepare),
}


def test(t):
    say, check, P = t.say, t.check, t.P
    toast = say('"toast " + text.text')
    clean = lambda log: all("SAID" in l for l in log.strip().splitlines())
    with t.Desk(t.out / "desk") as d:
        at = d.at / "home/Backups/den"
        there = lambda: sorted(p.name for p in at.glob("*.tar.zst")) if at.exists() else []
        code, log = d.run(t.program, [say('Rt.lists.backups.rowCount() + " " + hand.find("folder").text'), 'hand.tap("back up")', "0", "0", "0", toast, say('hand.find("backups").count + " " + JSON.stringify(Rt.lists.backups.get(0))')], "Backups")
        check("backups: the first one", "SAID 0 ~/Backups/den" in log and len(there()) == 1 and there()[0].endswith("-mine.tar.zst") and "SAID toast Your desktop is saved as " in log, log)
        check("backups: it is in the list at once, in words", 'SAID 1 {' in log and '"why":"By you"' in log and '"when":"Today ' in log and "kB" in log, log)
        check("backups: nothing is wrong in its words", clean(log), log)

        # Another theme since; then back to what was, seen in the window itself.
        (d.config / "hypr-shell.json").write_text(json.dumps(d.desktop() | {"theme": "furarchy-ember"}))
        (d.config / "later.json").write_text("{}")
        mine = 'hand.tap("put back " + Rt.lists.backups.get(0).name)'
        code, log = d.run(t.program, [say("Look.o.theme"), mine, "0", say("root.question.title"), 'hand.key("Escape")', "0", say('"still " + Look.o.theme'), mine, "0", 'hand.tap("yes")', *["0"] * 5, say('"now " + Look.o.theme + " " + hand.find("backups").count'), toast], "Backups")
        check("backups: nothing comes back without a yes", "SAID Ember" in log and "SAID Go back to today " in log and "SAID still Ember" in log, log)
        check("backups: the settings are read again, and the window shows them", "SAID now Mirai 2" in log and d.desktop()["theme"] == "mirai" and not (d.config / "later.json").exists() and "SAID toast Your desktop is back" in log, log)
        check("backups: what was there a moment ago is kept, and the shell starts again", any(n.endswith("-before-restore.tar.zst") for n in there()) and "shell restart" in (t.out / "den.log").read_text() and "reload" in "\n".join(d.heard), log + str(there()))
        code, log = d.run(t.program, ['set("desktop:holoGlow", 0.5)', "0", "0", say("Look.o.theme")], "Backups")
        check("backups: what is changed afterwards is changed there", d.desktop()["theme"] == "mirai" and d.desktop()["holoGlow"] == 0.5, log)

        (at / "2026-01-02-101112-mine.tar.zst").write_bytes(b"no archive")
        code, log = d.run(t.program, ['hand.tap("put back 2026-01-02-101112-mine")', "0", 'hand.tap("yes")', *["0"] * 4, toast, say("Look.o.theme")], "Backups")
        check("backups: a broken one changes nothing", d.desktop()["theme"] == "mirai" and "SAID Mirai" in log and "SAID toast " in log and "is back" not in log, log)

        prepare(d, 60)
        code, log = d.run(t.program, [say('hand.find("backups").height + " " + hand.find("more").words'), 'page.reveal(hand.find("more"))', "0", 'hand.tap("more")', "0", "0", say('"then " + hand.find("backups").height'), *t.reach("desktop:dailyBackup"), f'const l = {P}.find("desktop:dailyBackup").line; hand.tap(l, l.width - 30)', "0"], "Backups")
        check("backups: many of them come bit by bit", "SAID 960 " in log and "SAID then 28" in log, log)
        check("backups: one every day", d.desktop().get("dailyBackup") is True, log)
