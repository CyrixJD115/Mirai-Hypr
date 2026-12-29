"""The sidebar chat with a stand-in model and a stand-in agent, in the test desktop.
usage: python3 -I tests/chat.py OUT"""
import http.server, json, os, pathlib, re, subprocess, sys, threading

ROOT = pathlib.Path(__file__).resolve().parent.parent
out = pathlib.Path(sys.argv[1]).resolve(); out.mkdir(parents=True)
asked, gemini, mistral = [], [], []

class Model(http.server.BaseHTTPRequestHandler):
    def log_message(self, *_): pass
    def do_POST(self):
        q = json.loads(self.rfile.read(int(self.headers["Content-Length"])))
        if "gemini" in self.path: return self.gemini(q)
        if "mistral" in self.path: return self.mistral(q)
        asked.append(q)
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
    def answer(self, status, text):
        self.send_response(status); self.send_header("Content-Type", "application/json"); self.end_headers(); self.wfile.write(text.encode())
    # One JSON list, over many lines. Of several calls only the first is signed, and wants that back.
    def gemini(self, q):
        gemini.append(q); (out / "gemini.json").write_text(json.dumps(gemini, indent=1))
        parts = [p for c in q["contents"] for p in c["parts"]]
        if any("functionCall" in p and p.get("thoughtSignature") != "signed" for p in parts): return self.answer(400, json.dumps([{"error": {"code": 400, "message": "Function call is missing a thought_signature"}}], indent=2))
        call = lambda words, **k: {"functionCall": {"name": "find_settings", "args": {"words": words}}} | k
        says = [[{"text": "All "}], [{"text": "done."}]] if "functionResponse" in parts[-1] else [[call("corner radius", thoughtSignature="signed")], [call("gaps")]]
        self.answer(200, "[" + "\n,\r\n".join(json.dumps({"candidates": [{"content": {"role": "model", "parts": p}} | ({"finishReason": "STOP"} if p is says[-1] else {})]}, indent=2) for p in says) + "\n]")
    # Like OpenAI, but strict about ids and order, with whole calls and errors of its own form.
    def mistral(self, q):
        mistral.append(q); (out / "mistral.json").write_text(json.dumps(mistral, indent=1)); m = q["messages"]
        no = lambda why: self.answer(400, json.dumps({"object": "error", "message": why, "type": "invalid_request_error", "code": "3280"}))
        ids = [c["id"] for x in m for c in x.get("tool_calls", [])]
        if not all(re.fullmatch("[a-zA-Z0-9]{9}", i) for i in ids) or ids != [x["tool_call_id"] for x in m if x["role"] == "tool"]: return no("Tool call id must have a length of 9")
        if any(a["role"] == "tool" and b["role"] == "user" for a, b in zip(m, m[1:])): return no("Unexpected role 'user' after role 'tool'")
        if "too much" in m[-1]["content"]: return no("Out of credit")
        d = {"content": "All done."} if m[-1]["role"] == "tool" or "corners" not in m[-1]["content"] else {"tool_calls": [{"id": "aB3dE6gH9", "index": 0, "function": {"name": "find_settings", "arguments": json.dumps({"words": "corner radius"})}}]}
        self.answer(200, f"data: {json.dumps({'choices': [{'index': 0, 'delta': d}]})}\n\ndata: [DONE]\n\n")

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
config.write_text(json.dumps({"policies": {"ai": 1}, "ai": {"tool": "functions", "agentTrust": "safe", "extraModels": [{"name": "Stand-in", "model": "stand-in", "icon": "spark-symbolic", "description": "", "endpoint": f"http://127.0.0.1:{server.server_port}/v1/chat/completions", "requires_key": False, "api_format": "openai"}] + [{"name": n, "model": n, "icon": "spark-symbolic", "description": "", "endpoint": f"http://127.0.0.1:{server.server_port}/{n}", "requires_key": False, "api_format": n} for n in ("gemini", "mistral")]}}))
call = {"id": "call-1766966400000", "name": "run_shell_command", "args": {"command": "true"}}
(out / "refused.json").write_text(json.dumps([{"role": "user", "rawContent": "run it", "functionName": "", "functionResponse": ""}, {"role": "assistant", "rawContent": "May I?", "functionName": call["name"], "functionCall": call, "functionResponse": ""}, {"role": "user", "rawContent": "no", "functionName": call["name"], "functionCall": call, "functionResponse": "Command rejected by user"}]))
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
expect("Gemini gets Den's tools", any(t["name"] == "change_settings" for t in gemini[0]["tools"][0]["functionDeclarations"]))
expect("and hears what the first one said", "rounding" in json.dumps(gemini[-1]["contents"][-1]["parts"][0].get("functionResponse", "")))
expect("Mistral hears what a tool said", any("rounding" in x["content"] for q in mistral for x in q["messages"] if x["role"] == "tool"))
log = (out / "shell.log").read_text()
errors = [l for l in log.splitlines() if any(w in l for w in ("TypeError", "ReferenceError", "[AI]", "is not a type")) or ("ERROR" in l and "services/" in l)]
expect("no errors in the shell", not errors); print("\n".join(errors[:12]))
server.shutdown(); sys.exit(bad)
