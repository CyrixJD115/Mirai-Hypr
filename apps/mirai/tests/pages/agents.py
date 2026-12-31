"""Agents, used as a person would."""
import json, os, time

GO = 'root.go("Agents")', "0", "0", "0"


def held(d, name, what):
    """A card as a program that is at work or asks keeps one. This test is that program."""
    now = d.at / "home/.local/state/furarchy/agents-now"
    now.mkdir(parents=True, exist_ok=True)
    born = open(f"/proc/{os.getpid()}/stat").read().rsplit(")", 1)[1].split()[19]
    (now / name).write_text(json.dumps({"pid": os.getpid(), "born": born} | what))


def claude(d, knows=False):
    d.tool("claude", 'case "$*" in "mcp get den") exit %d;; esac' % (0 if knows else 1))


def busy(d):
    """Somebody asks, somebody works, something is planned and a lot has happened."""
    claude(d, True)
    d.tool("codex", '[ "$2" = get ] && exit 1')
    now, state = int(time.time()), d.at / "home/.local/state/furarchy"
    held(d, "9-0-1.ask", {"at": now, "agent": "codex", "act": "delete", "what": "theme furarchy-ember, with its wallpapers"})
    held(d, "9-1-1.work", {"at": now - 134, "by": "claude task", "with": "claude", "trust": "safe", "task": "Make the corners a little rounder and tell me what else would fit this theme", "step": "find_settings", "steps": 4})
    acts = [("claude-code", "look", "find settings: round", "done"), ("codex", "run", "start program: steam", "refused"), ("claude-code", "change", "Corner radius to 12", "done"),
            ("a-very-long-name-of-an-agent-that-goes-on-and-on", "build", "widget meter: " + "long words " * 20, "failed: it does not load: Widget.qml:3 is not a type")] * 8
    (state / "agents.jsonl").write_text("".join(json.dumps({"at": now - 90 * (32 - i), "agent": a, "act": k, "what": w, "end": e}) + "\n" for i, (a, k, w, e) in enumerate(acts)))
    (state / "agent-runs.jsonl").write_text("".join(json.dumps({"at": now - 600 * (1 - i), "by": "claude task", "with": "claude", "trust": "safe", "task": t, "ok": ok, "words": w, "session": "s1", "seconds": 12}) + "\n" for i, (t, ok, w) in enumerate([("Sort my shortcuts", False, "Claude Code: the limit is reached"), ("Why is the fan loud?", True, "A build uses all cores. " * 20)])))
    (d.config / "agents.json").write_text(json.dumps({"mode": "safe", "acts": {"delete": "deny", "see": "allow"}, "each": {"codex": {"mode": "ask", "acts": {}}}}))
    (d.config / "reactions.json").write_text(json.dumps([
        {"id": "r1", "name": "What failed last night?", "on": "time", "about": "mon-fri 9:00", "steps": [{"do": "agent", "task": "What failed last night?", "with": "codex", "trust": "ask"}], "off": False},
        {"id": "r2", "name": "Tidy", "on": "time", "about": "every 2h", "steps": [{"do": "agent", "task": "Tidy my Downloads folder", "with": "claude", "trust": "safe"}], "off": True}]))


SHOTS = {
    "agents": ({}, [*GO], 1200, 1700, busy),
    "agents-first": ({}, [*GO], 1200, 820, claude),
    "agents-ember": ({"theme": "furarchy-ember"}, [*GO, 'hand.tap("trust")', 'hand.tap("later")', "0"], 1200, 1500, busy),
    "agents-small": ({}, [*GO], 760, 520, busy),
    "agents-small-trust": ({}, [*GO, "page.contentY = 900", "0"], 760, 1200, busy),
    "agents-soft": ({"hologram": False}, [*GO], 1200, 1500, busy),
    "agents-still": ({"motion": False}, [*GO], 1200, 1500, busy),
    "agents-opening": ({"holoDuration": 1200, "motionSpeed": 0.5}, [*GO, "root.arrive()"], 1200, 820, busy),
}


def policy(d): return json.loads((d.config / "agents.json").read_text()) if (d.config / "agents.json").exists() else {}
def den(t): return (t.out / "den.log").read_text() if (t.out / "den.log").exists() else ""
def clean(log): return all("SAID" in l for l in log.strip().splitlines())


def test(t):
    say, check, P = t.say, t.check, t.P
    tap = lambda what: (f'page.reveal(hand.find("{what}"))', "0", f'hand.tap("{what}")', "0")
    toast = say('"toast " + text.text')
    with t.Desk(t.out / "desk") as d:
        claude(d); d.tool("codex", '[ "$2" = get ] && exit 1')
        # Trust: at a glance, and nothing gets free by accident.
        code, log = d.run(t.program, ["0", say(f'{P}.o.acts.map(a => a.act + "=" + a.now)'), *tap("say delete Never"), toast, "0", "0", *tap("say close Allow"), toast,
            *tap("say close Auto"), say(f'"auto " + {P}.o.acts[4].chosen + " " + {P}.o.acts[4].bare'), 'hand.key("Ctrl+Z")', "0", say(f'"undone " + {P}.o.acts[4].chosen')], "Agents")
        check("agents: what is allowed is seen", "SAID look=allow,see=ask,change=allow,windows=allow,close=ask,run=ask,build=ask,delete=ask" in log, log)
        check("agents: one act, with what it means now", "SAID toast Delete: never for agents." in log and "Close windows: free now for agents." in log, log)
        check("agents: automatic is the fourth answer, and all of it can be undone", "SAID auto null ask" in log and "SAID undone allow" in log and policy(d)["acts"] == {"delete": "deny", "close": "allow"}, log + str(policy(d)))
        check("agents: nothing is wrong in its words", clean(log), log)

        code, log = d.run(t.program, ['page.reveal(hand.find("say build Auto")); hand.find("say build Auto").forceActiveFocus(Qt.TabFocusReason)', "0", 'hand.key("Right")', 'hand.key("Right")', 'hand.key("Right")', say(f'"looks " + {P}.o.acts[6].chosen + " " + activeFocusItem.objectName'), 'hand.key("Return")', "0", say(f'"then " + {P}.o.acts[6].chosen'), 'hand.key("Tab")', say("activeFocusItem.objectName")], "Agents")
        check("agents: the arrows only look, Enter chooses, Tab goes on", "SAID looks null say build Never" in log and "SAID then deny" in log and "SAID say delete Never" in log, log)
        (d.config / "agents.json").write_text('{"acts": {"delete": "deny", "close": "allow"}}')

        mode = lambda n: f'hand.tap(hand.find("modes").children[{n}])'
        code, log = d.run(t.program, ['page.reveal(hand.find("modes"))', "0", mode(0), "0", say(f'"careful " + {P}.o.mode + " " + root.over'), mode(1), "0", say('root.question.text'), 'hand.key("Return")', "0", say(f'"kept " + {P}.o.mode'),
            mode(2), "0", say('root.question.text'), 'hand.tap("yes")', "0", "0", say(f'"free " + {P}.o.mode + " " + {P}.o.acts.map(a => a.now)')], "Agents")
        check("agents: less trust is done at once", "SAID careful ask " in log.replace("ask \n", "ask  \n"), log)
        check("agents: more of it asks first, and Enter changes nothing", "This then happens without asking you first: change settings, move windows." in log and "SAID kept ask" in log, log)
        check("agents: never stays never with full trust", "see private things, change settings, move windows, run and type, build." in log and "SAID free trust allow,allow,allow,allow,allow,allow,allow,deny" in log and policy(d)["mode"] == "trust", log)

        # Rules for one of them.
        (d.config / "agents.json").write_text("{}")
        busy(d); (d.config / "agents.json").write_text(json.dumps({"mode": "safe", "acts": {"delete": "deny"}, "each": {}}))
        code, log = d.run(t.program, [*tap("who codex"), say(f'{P}.o.who + " " + {P}.o.mode'), mode(1), "0", say(f'"careful " + {P}.o.mode'), *tap("say change Never"), say(f'JSON.stringify({P}.o.names.find(n => n.name === "codex"))'),
            mode(0), "0", say('"asks " + (root.over === "ask") + " " + (root.question?.title ?? "")'), 'hand.tap("yes")', "0", *tap("who"), say(f'{P}.o.acts[2].now')], "Agents")
        check("agents: one may have rules of its own", "SAID codex null" in log and "SAID careful ask" in log and '"own":true' in log and policy(d)["each"] == {"codex": {"mode": None, "acts": {"change": "deny"}}}, log + str(policy(d)))
        check("agents: back to what holds for all is a question where that is more", "SAID asks true Trust codex further?" in log and "SAID allow" in log, log)

        # What goes on: a question, a task, a plan.
        now = d.at / "home/.local/state/furarchy/agents-now"
        code, log = d.run(t.program, [say('hand.find("ask").text + " | " + hand.find("work").text'), 'hand.tap("allow")', "0", *tap("stop"), 'Rt.call("agents.stop", "nobody").catch(e => console.warn("SAID " + e.message))', "0"], "Agents")
        word = lambda n: (now / n).read_text() if (now / n).exists() else ""
        check("agents: who asks and who works", "SAID theme furarchy-ember, with its wallpapers | Make the corners" in log, log)
        check("agents: an answer and a stop reach them", word("9-0-1.word") == "yes" and word("9-1-1.word") == "stop" and "SAID that is over already" in log, log + str(list(now.iterdir())))
        for f in now.iterdir(): f.unlink()
        # They come and go while the page is open.
        import subprocess, threading
        held(d, "9-0-1.ask", {"at": 1, "agent": "codex", "act": "run", "what": "one"})
        later = [threading.Timer(2.6, held, (d, "9-9-1.ask", {"at": 2, "agent": "codex", "act": "delete", "what": "two"})), threading.Timer(5, lambda: (now / "9-0-1.ask").unlink())]
        for x in later: x.start()
        code, log = d.run(t.program, ["page.contentY = 30", say('"n" + Rt.lists["agent-asks"].rowCount()'), "0", "0", say('"n" + Rt.lists["agent-asks"].rowCount() + " at " + page.contentY'), "0", "0", say('"n" + Rt.lists["agent-asks"].rowCount() + " " + hand.find("ask").text')], "Agents", step=900)
        check("agents: a question comes and goes while one looks, and the page stays", "SAID n1" in log and "SAID n2 at 30" in log and "SAID n1 two" in log, log)
        for f in now.iterdir(): f.unlink()

        (t.out / "den.log").unlink(missing_ok=True)
        code, log = d.run(t.program, ['hand.tap("task")', 'hand.type("Why is the fan loud? $(reboot)")', 'hand.tap("trust")', "0", 'hand.tap(hand.find("trusts").children[0])', "0", 'hand.tap("give")', "0", toast,
            'hand.tap("engine")', "0", 'hand.tap(hand.find("engines").children[1])', "0", 'hand.tap("later")', "0", 'hand.tap(hand.find("times").children[1])', "0", 'hand.type("noon")', 'hand.tap("task")', 'hand.type("Tell me what is new")', 'hand.tap("give")', "0", "0", toast,
            'hand.find("time").input.text = ""; hand.tap("time")', 'hand.type("mon-fri 9:00")', 'hand.key("Return")', "0", "0", say('hand.find("plans").count')], "Agents")
        check("agents: a task is given in the words it was written in", "agent run --tell --with claude --trust ask -- Why is the fan loud? $(reboot)\n" in den(t) and "SAID toast It is at work." in log, den(t) + log)
        plans = json.loads((d.config / "reactions.json").read_text())
        check("agents: a wrong time is said, a right one is planned", "'noon' is no time" in log and plans[-1]["about"] == "mon-fri 9:00" and plans[-1]["steps"] == [{"do": "agent", "task": "Tell me what is new", "with": "codex", "trust": "ask"}] and "SAID 3" in log, log + str(plans))
        code, log = d.run(t.program, [*tap("do it now"), 'hand.tap("plan on")', "0", 'hand.tap("forget")', "0", "0", toast], "Agents")
        after = json.loads((d.config / "reactions.json").read_text())
        check("agents: a plan now, off and forgotten", "agent now " in den(t) and len(after) == 2 and "SAID toast The plan is gone." in log, den(t) + log + str(after))

        # Who has the tools.
        code, log = d.run(t.program, ["0", "0", say(f'{P}.o.engines.filter(e => e.installed).map(e => e.id + e.connected).join().includes("claudetrue,codexfalse")'), *tap("connect codex"), "0", toast, *tap("connect claude"), "0"], "Agents")
        check("agents: who knows the desktop, connected and taken away", "SAID true" in log and "agent connect codex\n" in den(t) and "agent disconnect claude\n" in den(t) and "from its next start" in log, den(t) + log)

        # What they did.
        code, log = d.run(t.program, [say('hand.find("did").count + " " + hand.find("did").itemAtIndex(0).why'), 'page.reveal(hand.find("sorts"))', "0", 'hand.tap(hand.find("sorts").children[1])', "0", "0", say('hand.find("answer").text.slice(0, 8)')], "Agents")
        check("agents: the last 25 steps with what went wrong, and the answers", "SAID 25 it does not load" in log and "SAID A build " in log, log)
    # Nobody here, and a broken file means asking for everything.
    with t.Desk(t.out / "desk") as d:
        d.env["PATH"] = f"{d.tools}:/nowhere"
        (d.config / "agents.json").write_text("{ broken")
        code, log = d.run(t.program, ["0", "0", say('hand.find("give")?.visible ?? false'), say(f'{P}.o.mode + {P}.o.engines.filter(e => e.installed).length')], "Agents")
        check("agents: without any, that is said", "SAID false" in log and "SAID ask0" in log, log)
