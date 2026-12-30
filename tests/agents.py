"""The agent runner against stand-ins: no desktop, no accounts and no network.
usage: python3 -I tests/agents.py DEN"""
import http.server, json, os, pathlib, signal, stat, subprocess, sys, tempfile, threading, time

DEN = os.path.abspath(sys.argv[1])
bad = 0
def expect(what, got, want=True):
    global bad
    ok = got == want
    bad += not ok
    print("ok  " if ok else "BAD ", what, "" if ok else f": {got!r} is not {want!r}", flush=True)

# A program that says what it was started with and plays a script.
STUB = r'''#!/usr/bin/python3 -I
import json, os, sys, time
name, args = os.path.basename(sys.argv[0]), sys.argv[1:]
if args[:1] == ["mcp"]:
    with open(os.environ["SEEN"] + "-mcp", "a") as f: f.write(name + " " + " ".join(args) + "\n")
    if name == "opencode":
        p = os.path.expanduser("~/.config/opencode"); os.makedirs(p, exist_ok=True)
        json.dump({"model": "a/b", "mcp": {"servers": {"den": {"command": args[-2:]}, "mine": {}}}}, open(p + "/opencode.json", "w"))
    sys.exit(args[1] == "get")
task = "" if name == "zcode" else sys.stdin.read()
with open(os.environ["SEEN"], "a") as f:
    f.write(json.dumps({"name": name, "args": args, "task": task, "agent": os.environ.get("DEN_AGENT"), "trust": os.environ.get("DEN_TRUST"), "rules": os.environ.get("OPENCODE_CONFIG_CONTENT"), "alone": os.environ.get("OPENCODE_DISABLE_PROJECT_CONFIG"), "cwd": os.getcwd()}) + "\n")
def say(v): print(json.dumps(v), flush=True)
if "hang" in task:
    say({"type": "system", "session_id": "s1"}); time.sleep(300)
if name == "zcode" and "no model" in args[-1]: print("Error: Select a model before sending a message (traceId: 1)", file=sys.stderr); sys.exit(1)
if "fail" in task: print("no account", file=sys.stderr); sys.exit(1)
if name == "claude":
    say({"type": "system", "subtype": "init", "session_id": "s1"})
    say({"type": "assistant", "session_id": "s1", "message": {"content": [{"type": "tool_use", "name": "mcp__den__list_themes"}]}})
    say({"type": "result", "subtype": "success", "is_error": False, "result": "claude did it", "session_id": "s1"})
elif name == "hermes":
    say({"type": "system", "subtype": "init", "session_id": ""}); say({"type": "text", "text": "hermes "}); say({"type": "text", "text": "did it"})
    say({"type": "result", "session_id": "local-1", "exit_code": 0, "text": "hermes did it"})
elif name == "opencode":
    say({"type": "tool_use", "sessionID": "ses_1", "part": {"tool": "den_list_themes"}})
    say({"type": "text", "sessionID": "ses_1", "part": {"text": "opencode did it"}})
elif name == "codex":
    say({"type": "thread.started", "thread_id": "t1"})
    say({"type": "item.completed", "item": {"type": "agent_message", "text": "codex did it"}}); say({"type": "turn.completed"})
else: print(json.dumps({"sessionId": "sess_1", "response": "zcode did it"}, indent=1))
'''

class Ollama(http.server.BaseHTTPRequestHandler):
    asked = []
    def log_message(self, *_): pass
    def out(self, *lines):
        self.send_response(200); self.end_headers()
        for l in lines: self.wfile.write(json.dumps(l).encode() + b"\n")
    def do_GET(self): self.out({"models": [{"name": "plain", "capabilities": ["completion"]}, {"name": "tiny", "capabilities": ["tools"]}]})
    def do_POST(self):
        q = json.loads(self.rfile.read(int(self.headers["Content-Length"]))); self.asked.append(q)
        last = q["messages"][-1]
        if last["role"] == "user" and "delete" in last["content"]:
            self.out({"message": {"content": "", "tool_calls": [{"function": {"name": "delete_theme", "arguments": {"name": "nothing"}}}]}, "done": True})
        elif last["role"] == "user" and "again" not in last["content"]:
            self.out({"message": {"content": "", "tool_calls": [{"function": {"name": "list_themes", "arguments": {}}}]}, "done": True})
        else: self.out({"message": {"content": "local "}, "done": False}, {"message": {"content": "did it"}, "done": True})

with tempfile.TemporaryDirectory(prefix="den-agents-") as tmp:
    tmp = pathlib.Path(tmp); bin = tmp / "bin"; bin.mkdir(); (tmp / "home").mkdir()
    def program(name, text):
        (bin / name).write_text(text); (bin / name).chmod(0o755)
    for n in ("claude", "codex", "zcode", "opencode", "hermes"): program(n, STUB)
    program("notify-send", f'#!/bin/sh\necho asked >> "{tmp}/notified"\necho "$ANSWER"\n')
    server = http.server.ThreadingHTTPServer(("127.0.0.1", 0), Ollama)
    threading.Thread(target=server.serve_forever, daemon=True).start()
    env = {"HOME": str(tmp / "home"), "PATH": f"{bin}:/usr/bin", "SEEN": str(tmp / "seen"), "DEN_OLLAMA": f"http://127.0.0.1:{server.server_port}", "XDG_RUNTIME_DIR": str(tmp), "ANSWER": "no", "LANG": "C.UTF-8"}
    def den(*a, more={}, **k): return subprocess.run([DEN, *a], env=env | more, capture_output=True, text=True, timeout=60, **k)
    def seen(): return [json.loads(l) for l in (tmp / "seen").read_text().splitlines()]

    r = den("agent", "run", "--with", "hermes", "x"); expect("Hermes needs to know the desktop first", (r.returncode, "den agent connect hermes" in r.stderr), (1, True))
    (tmp / "home/.hermes").mkdir(parents=True); (tmp / "home/.hermes/config.yaml").write_text("model:\n  default: x\nmcp_servers:\n  den:\n    command: den\n")
    r = den("agent", "run", "--with", "hermes", "--trust", "ask", "x"); expect("and does not promise to ask", (r.returncode, "cannot be told" in r.stderr), (1, True))
    for name in ("claude", "codex", "zcode", "opencode", "hermes"):
        r = den("agent", "run", "--with", name, "--as", "Tidy", "make it blue")
        expect(f"{name} answers", (r.returncode, r.stdout.strip()), (0, f"{name} did it"))
        s = seen()[-1]
        expect(f"{name} has a name and is careful", (s["agent"], s["trust"]), ("Tidy", "safe"))
        expect(f"{name} works in a place of its own", s["cwd"].endswith("furarchy/agent-work"))
        if name != "zcode": expect(f"{name} gets the task unseen", ("make it blue" in " ".join(s["args"]), s["task"]), (False, "make it blue"))
        r = den("agent", "run", "--with", name, "--trust", "trust", "--resume", "s1", "go on"); a = " ".join(seen()[-1]["args"])
        expect(f"{name} goes on", "s1" in a); expect(f"{name} is trusted when told", any(w in a for w in ("bypassPermissions", "danger-full-access", "yolo", "--auto")))
    den("agent", "run", "--with", "opencode", "--trust", "ask", "x"); s = seen()[-1]; rules = json.loads(s["rules"])
    expect("opencode takes no rules from a folder", s["alone"], "1"); expect("and has a server of its own", "--standalone" in s["args"])
    expect("and only Den's tools", ({"action": "tool.use", "resource": "*", "effect": "deny"} in rules["policies"], rules["mcp"]["servers"]["den"]["environment"]["DEN_TRUST"]), (True, "ask"))

    # Tools and the guide for good, for all that are here.
    home, guide = tmp / "home", pathlib.Path(__file__).resolve().parent.parent / "skills/mirai"
    here = {"FURARCHY_SHELL": str(guide.parent.parent / "shell")}; links = [home / d / "skills/mirai" for d in (".claude", ".agents", ".zcode")]
    (home / ".zcode/skills/mirai").mkdir(parents=True)
    r = den("agent", "connect", more=here); expect("all of them at once", (r.returncode, r.stderr), (0, ""))
    asked = (tmp / "seen-mcp").read_text(); expect("by their own commands", all(w in asked for w in (f"claude mcp add --scope user den -- {DEN} mcp", f"codex mcp add den -- {DEN} mcp", f"opencode mcp add --global den -- {DEN} mcp")))
    expect("the messenger is left to the user", "hermes mcp" in asked, False)
    expect("with the guide", [l.is_symlink() and l.readlink() == guide for l in links], [True, True, False]); expect("which it names", str(guide / "SKILL.md") in r.stdout)
    expect("what the user has there stays", (links[2].is_dir(), "something of your own" in r.stdout), (True, True))
    expect("again is no harm", den("agent", "connect", "claude", "opencode", more=here).returncode, 0)
    state = lambda: {a["id"]: a["connected"] for a in json.loads(den("agent", "list", "--json").stdout)}
    expect("opencode knows it", state()["opencode"]); r = den("agent", "disconnect", "opencode", more=here); expect("and forgets it", (r.returncode, state()["opencode"]), (0, False))
    expect("with the rest of its settings", json.loads((home / ".config/opencode/opencode.json").read_text()), {"model": "a/b", "mcp": {"servers": {"mine": {}}}})
    den("agent", "disconnect", "claude", more=here); expect("the guide goes, too", links[0].is_symlink(), False)
    expect("a wrong name connects nobody", den("agent", "connect", "claude", "nobody", more=here).returncode, 1); expect("not even the first", links[0].is_symlink(), False)

    r = den("agent", "run", "--json", "x"); told = [json.loads(l) for l in r.stdout.splitlines()]
    expect("tells each step", [t["is"] for t in told], ["start", "tool", "end"]); expect("names the tool", told[1]["name"], "list_themes")
    r = den("agent", "run", "fail"); expect("says why it failed", (r.returncode, "no account" in r.stderr), (1, True))
    r = den("agent", "run", "--with", "zcode", "no model"); expect("says how to give ZCode a model", (r.returncode, r.stderr.strip().endswith("zcode login")), (1, True))
    expect("does not take a wrong word for trust", den("agent", "run", "--trust", "everything", "x").returncode, 1)
    expect("does not take an option for a chat", den("agent", "run", "--resume", "--x", "x").returncode, 1)

    # Whoever calls it off ends the agent, too.
    p = subprocess.Popen([DEN, "agent", "run", "hang"], env=env, stdout=subprocess.PIPE, stderr=subprocess.PIPE)
    def hanging():
        out = []
        for d in pathlib.Path("/proc").glob("[0-9]*"):
            try:
                if str(bin / "claude").encode() in (d / "cmdline").read_bytes(): out.append(d.name)
            except OSError: pass
        return out
    end = time.time() + 10
    while not hanging() and time.time() < end: time.sleep(.05)
    expect("it hangs", len(hanging()), 1); p.send_signal(signal.SIGTERM); p.wait(5); time.sleep(.5); expect("and is gone", hanging(), [])

    # The board: who is at work, and a way to stop them.
    def board(): return json.loads(den("agent", "board").stdout)
    def until(what, seconds=10):
        end = time.time() + seconds
        while time.time() < end:
            if got := what(): return got
            time.sleep(.05)
    p = subprocess.Popen([DEN, "agent", "run", "--as", "Slow one", "hang"], env=env, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True)
    w = until(lambda: board()["working"])[0]; expect("it is on the board", (w["by"], w["with"], w["task"]), ("Slow one", "claude", "hang"))
    expect("only what is there can be stopped", (den("agent", "stop", "../../x").returncode, den("agent", "stop", w["id"]).returncode), (1, 0))
    p.wait(10); expect("stopped", "you stopped it" in p.stderr.read()); expect("with all it started", hanging(), []); expect("and off the board", board()["working"], [])
    expect("it is told among those done", (board()["runs"][0]["by"], board()["runs"][0]["words"]), ("Slow one", "you stopped it"))
    p = subprocess.Popen([DEN, "agent", "run", "hang"], env=env, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    until(lambda: board()["working"]); p.kill(); p.wait(); expect("one that was killed is not left there", board()["working"], [])

    # Plans.
    expect("no plan without a time", den("agent", "plan", "soon", "x").returncode, 1)
    expect("nor for a day that is over", den("agent", "plan", "2020-01-01 9:00", "x").returncode, 1)
    expect("nor what Hermes cannot do", den("agent", "plan", "9:00", "--with", "hermes", "--trust", "ask", "x").returncode, 1)
    expect("nor options that mean nothing here", den("agent", "plan", "9:00", "--resume", "s1", "x").returncode, 1)
    r = den("agent", "plan", "mon-fri  9:00", "--with", "codex", "--trust", "ask", "say good morning"); expect("a plan", (r.returncode, r.stdout.startswith("r1: ")), (0, True))
    pl = board()["plans"][0]; expect("is on the board", (pl["when"], pl["with"], pl["trust"], pl["task"], pl["next"].endswith("09:00")), ("mon-fri 9:00", "codex", "ask", "say good morning", True))
    r = den("agent", "now", "r1"); expect("may be done at once", (r.returncode, r.stdout.strip(), seen()[-1]["agent"], seen()[-1]["trust"]), (0, "codex did it", "say good morning", "ask"))
    den("agent", "off", "r1"); expect("may rest", json.loads(den("agent", "plans", "--json").stdout)[0]["off"])
    den("agent", "forget", "r1"); expect("and is forgotten", board()["plans"], []); den("undo"); expect("unless one thinks again", len(board()["plans"]), 1); den("undo"); den("undo")

    r = den("agent", "run", "--with", "ollama", "which themes?"); expect("a local model answers", (r.returncode, r.stdout.strip()), (0, "local did it"))
    q = Ollama.asked[-1]; expect("it takes one with tools", q["model"], "tiny"); expect("it gets Den's tools", any(t["function"]["name"] == "look_at_desktop" for t in q["tools"]))
    expect("and what they say", "mirai" in q["messages"][-1]["content"])
    chat = json.loads(den("agent", "runs", "--json").stdout)[-1]["session"]
    den("agent", "run", "--with", "ollama", "--resume", chat, "again"); expect("it remembers", len(Ollama.asked[-1]["messages"]) > 4)
    (tmp / "notified").unlink(); den("agent", "run", "--with", "ollama", "delete it"); expect("the user is asked", (tmp / "notified").read_text(), "asked\n"); expect("and refuses", "said no" in Ollama.asked[-1]["messages"][-1]["content"])
    den("agent", "run", "--with", "ollama", "--trust", "trust", "delete it"); expect("full trust does not ask", (tmp / "notified").read_text(), "asked\n"); expect("Den still checks", "said no" in Ollama.asked[-1]["messages"][-1]["content"], False)

    # An answer from the shell counts as one to the message.
    program("notify-send", f"#!/bin/sh\ntrap 'echo closed >> {tmp}/closed; exit 0' INT\nfor i in $(seq 200); do sleep .05; done\n")
    p = subprocess.Popen([DEN, "agent", "run", "--with", "ollama", "delete it"], env=env, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    a = until(lambda: board()["asks"])[0]; expect("a question is on the board", (a["agent"], a["act"], a["wants"]), ("ollama task", "delete", "Delete"))
    expect("answered from there", (den("agent", "answer", a["id"], "maybe").returncode, den("agent", "answer", a["id"], "yes").returncode), (1, 0)); p.wait(10)
    expect("yes is yes", "said no" in Ollama.asked[-1]["messages"][-1]["content"], False); expect("the message goes away", until(lambda: (tmp / "closed").exists()))
    expect("and the question", board()["asks"], [])

    # What an agent changed can be taken back, also when it was not the latest change.
    change = '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"clientInfo":{"name":"claude-code"}}}\n{"jsonrpc":"2.0","id":2,"method":"tools/call","params":{"name":"change_settings","arguments":{"changes":[{"id":"desktop:motionFps","value":50}]}}}\n'
    subprocess.run([DEN, "mcp"], input=change, env=env, text=True, capture_output=True, timeout=30)
    get = lambda i: den("get", i).stdout.strip()
    den("set", "desktop:parallax", "false"); c = [c for c in board()["changes"] if c["id"] == "desktop:motionFps"]; expect("its change is on the board", (len(c), get("desktop:motionFps")), (1, "50"))
    den("agent", "back", c[0]["id"], str(c[0]["at"])); expect("only that is taken back", (get("desktop:motionFps"), get("desktop:parallax")), ("30", "false"))
    expect("and only once", den("agent", "back", c[0]["id"], str(c[0]["at"])).returncode, 1); den("undo"); expect("which can be undone, too", get("desktop:motionFps"), "50")

    # The variables may only be in the program that started the server.
    ask = '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"clientInfo":{"name":"zcode"}}}\n{"jsonrpc":"2.0","id":2,"method":"tools/call","params":{"name":"delete_theme","arguments":{"name":"nothing"}}}\n'
    subprocess.run(["/usr/bin/python3", "-I", "-c", f"import subprocess,os,sys; subprocess.run([{DEN!r},'mcp'],env={{k:v for k,v in os.environ.items() if not k.startswith('DEN_')}})"], input=ask, env=env | {"DEN_AGENT": "Night watch", "DEN_TRUST": "nonsense"}, text=True, capture_output=True, timeout=30)
    log = [json.loads(l) for l in (tmp / "home/.local/state/furarchy/agents.jsonl").read_text().splitlines()]
    expect("finds its name in its parent, and unknown trust asks", (log[-1]["agent"], log[-1]["end"]), ("Night watch", "refused"))

    # A question that was called off does nothing when the answer is yes.
    program("notify-send", "#!/bin/sh\nsleep 1.5; echo yes\n")
    p = subprocess.Popen([DEN, "mcp"], env=env | {"DEN_AGENT": "Late"}, stdin=subprocess.PIPE, stdout=subprocess.PIPE, text=True)
    p.stdin.write(ask); p.stdin.flush(); time.sleep(.6)
    p.stdin.write('{"jsonrpc":"2.0","method":"notifications/cancelled","params":{"requestId":2}}\n'); p.stdin.close()
    out = p.stdout.read(); p.wait(10)
    log = [json.loads(l) for l in (tmp / "home/.local/state/furarchy/agents.jsonl").read_text().splitlines()]
    expect("called off", (log[-1]["end"], '"id":2' in out), ("failed: called off", False))
    server.shutdown()
print("BAD:", bad); sys.exit(bad > 0)
