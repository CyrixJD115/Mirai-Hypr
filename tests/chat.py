"""The sidebar chat with a stand-in model and a stand-in agent, in the test desktop.
usage: python3 -I tests/chat.py OUT"""
import http.server, json, os, pathlib, subprocess, sys, threading

ROOT = pathlib.Path(__file__).resolve().parent.parent
out = pathlib.Path(sys.argv[1]).resolve(); out.mkdir(parents=True)
asked = []

class Model(http.server.BaseHTTPRequestHandler):
    def log_message(self, *_): pass
    def do_POST(self):
        q = json.loads(self.rfile.read(int(self.headers["Content-Length"]))); asked.append(q)
        (out / "asked.json").write_text(json.dumps(asked, indent=1))
        self.send_response(200); self.send_header("Content-Type", "text/event-stream"); self.end_headers()
        def say(**delta): self.wfile.write(f"data: {json.dumps({'choices': [{'index': 0, 'delta': delta}]})}\n\n".encode()); self.wfile.flush()
        def tool(name, args):
            text = json.dumps(args); cut = len(text) // 2 # real ones come in pieces, too
            say(tool_calls=[{"index": 0, "id": f"c{len(asked)}", "type": "function", "function": {"name": name, "arguments": ""}}])
            for piece in (text[:cut], text[cut:]): say(tool_calls=[{"index": 0, "function": {"arguments": piece}}])
        last = q["messages"][-1]
        if last["role"] == "user" and "command" in last["content"]: tool("run_shell_command", {"command": f"touch {out}/ran"})
        elif last["role"] == "user" and "corners" in last["content"]: tool("find_settings", {"words": "corner radius"})
        elif last["role"] == "tool" and "limits" not in str(q["messages"][-2]) and "find_settings" in str(q["messages"][-2]):
            tool("change_settings", {"changes": [{"id": "hypr:decoration:rounding", "value": 7}]})
        else: say(content="All "); say(content="done.")
        self.wfile.write(b"data: [DONE]\n\n")

server = http.server.ThreadingHTTPServer(("127.0.0.1", 0), Model)
threading.Thread(target=server.serve_forever, daemon=True).start()
bin = out / "bin"; bin.mkdir()
(bin / "claude").write_text(f'''#!/usr/bin/python3 -I
import json, sys, time
task = sys.stdin.read(); open("{out}/claude.jsonl", "a").write(json.dumps({{"args": sys.argv[1:], "task": task}}) + "\\n")
def say(v): print(json.dumps(v), flush=True)
say({{"type": "system", "session_id": "chat-1"}})
if "hang" in task: time.sleep(100)
say({{"type": "assistant", "message": {{"content": [{{"type": "tool_use", "name": "mcp__den__list_themes"}}]}}}})
say({{"type": "assistant", "message": {{"content": [{{"type": "text", "text": "Hello from **Claude**."}}]}}}})
say({{"type": "result", "subtype": "success", "result": "Hello from **Claude**.", "session_id": "chat-1"}})
'''); (bin / "claude").chmod(0o755)
(bin / "secret-tool").write_text("#!/bin/sh\nexit 1\n"); (bin / "secret-tool").chmod(0o755) # not the user's keyring
config = out / "shell.json"
config.write_text(json.dumps({"policies": {"ai": 1}, "ai": {"tool": "functions", "agentTrust": "safe", "extraModels": [{"name": "Stand-in", "model": "stand-in", "icon": "spark-symbolic", "description": "", "endpoint": f"http://127.0.0.1:{server.server_port}/v1/chat/completions", "requires_key": False, "api_format": "openai"}]}}))
env = os.environ | {"PART": "run", "RUN": f"source {ROOT}/tests/chat.sh", "SHELL_JSON": str(config), "PATH": f"{bin}:{os.environ['PATH']}"}
r = subprocess.run([ROOT / "tests/shell.sh", out], env=env, cwd=ROOT, timeout=170)
bad = r.returncode != 0
def expect(what, ok):
    global bad
    bad |= not ok; print("ok  " if ok else "BAD ", what)
roles = [m["role"] for m in asked[2]["messages"]] if len(asked) > 2 else []
expect("the model hears what each tool said", roles == ["system", "user", "assistant", "tool", "assistant", "tool"])
expect("it gets Den's tools", any(t["function"]["name"] == "change_settings" for t in asked[0].get("tools", [])))
expect("without tools it gets no empty list", "tools" not in asked[-1])
claude = [json.loads(l) for l in (out / "claude.jsonl").read_text().splitlines()]
expect("a cleared chat stays cleared", claude[0]["task"] == "hello")
expect("an old chat of the agent goes on", "--resume" in claude[-1]["args"] and claude[-1]["task"] == "your turn")
expect("its chat goes on", "--resume" in claude[1]["args"] and claude[1]["task"] == "and again")
expect("it is not trusted unless told", "--restricted" in claude[0]["args"])
log = (out / "shell.log").read_text()
errors = [l for l in log.splitlines() if any(w in l for w in ("TypeError", "ReferenceError", "[AI]", "is not a type")) or ("ERROR" in l and "services/" in l)]
expect("no errors in the shell", not errors); print("\n".join(errors[:12]))
server.shutdown(); sys.exit(bad)
