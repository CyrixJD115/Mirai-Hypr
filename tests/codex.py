"""Run the AI sidebar in a private desktop, backed by a synthetic Codex helper.

SHELL_DIR can point at a staged shell. Run python3 -I tests/codex.py build/t-codex.
Uses wl-paste to read the draft from the private desktop's clipboard.
The mock never contacts Codex, writes config, or launches user programs.
"""

import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import threading
import time
from http.server import BaseHTTPRequestHandler, HTTPServer

ROOT = Path(__file__).resolve().parents[1]
OUT = Path(sys.argv[1]).resolve()
fixture = json.loads((ROOT / "tests/codex-preview.json").read_text())
now = int(time.time())
fixture["generatedAt"] = now
fixture["usage"].update(lastUpdatedAt=now, resetAt=now + 7900)
fixture["usage"]["limits"].append(dict(name="Weekly", percentRemaining=.52, resetAt=now + 432000))
fixture["sessions"] = [dict(id="sample", projectName="Aurora", title="Test sidebar", modifiedAt=now - 300)]
fixture["analytics"].update(contextPercent=.64, peakContextPercent=.81)
fixture["telemetry"].update(latestContextWindow=250000, latestContextUsage=dict(totalTokens=160000))
posts = []
offline = False


class Helper(BaseHTTPRequestHandler):
    def reply(self, value, status=200):
        data = json.dumps(value).encode()
        self.send_response(status)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def do_GET(self):
        global offline
        if self.path != "/snapshot":
            self.reply({}, 404)
        elif not (OUT / "offline.png").exists():
            offline = True
            self.reply({}, 503)
        else:
            self.reply(fixture)

    def do_POST(self):
        args = json.loads(self.rfile.read(int(self.headers["Content-Length"])))
        posts.append((self.path, args))
        if self.path == "/model":
            model = fixture["modelSettings"]
            model.update(model=args["model"], shortModelName=args["model"], reasoningEffort=args["reasoning"],
                         reasoningLabel=args["reasoning"], serviceTier=args["serviceTier"])
            self.reply(dict(ok=True, modelSettings=model))
        elif self.path == "/open":
            self.reply(dict(ok=True))
        elif self.path == "/refresh":
            fixture["generatedAt"] += 1
            self.reply(dict(ok=True), 202)
        else:
            self.reply({}, 404)


subprocess.run(["cargo", "build", "--locked", "--release", "--manifest-path", "tests/mouse/Cargo.toml",
                "--target-dir", "build/mouse"], cwd=ROOT, check=True)
with HTTPServer(("127.0.0.1", 0), Helper) as server, tempfile.TemporaryDirectory() as tmp:
    desktop = Path(tmp) / "desktop.json"
    desktop.write_text(json.dumps({"startup": "none", "voice": "off", "theme": "furarchy-midnight"}))
    config = Path(tmp) / "config.json"
    config.write_text(json.dumps({"policies": {"ai": 1, "weeb": 1}, "sidebar": {"translator": {"enable": True}}}))
    translator = Path(tmp) / "trans"
    translator.write_text("#!/bin/sh\nexit 0\n")
    translator.chmod(0o700)
    # Usage must work without touching a keyring. Loading Chat should be the
    # first key lookup, and returning to Chat must preserve the unsent draft.
    keyring = Path(tmp) / "secret-tool"
    keyring.write_text("""#!/bin/sh
test "$1" = lookup || exit 1
test -e "$OUT/health.png" || touch "$OUT/unexpected-lookup"
echo '{}' | tee "$OUT/mock-keyring"
""")
    keyring.chmod(0o700)
    env = dict(os.environ, PART="run", RUN='source "$ROOT/tests/codex.sh"', SHELL_JSON=str(config), DESKTOP_JSON=str(desktop),
               FURARCHY_CODEX_PORT=str(server.server_port), FURARCHY_CODEX_PREVIEW="", PATH=f"{tmp}:{os.environ['PATH']}")
    threading.Thread(target=server.serve_forever, daemon=True).start()
    try:
        subprocess.run(["tests/shell.sh", str(OUT)], cwd=ROOT, check=True, env=env, timeout=120)
    finally:
        server.shutdown()

assert offline, "No offline request"
assert posts == [
    ("/refresh", {}),
    ("/model", dict(model="gpt-6.2-astra", reasoning="medium", serviceTier="fast")),
    ("/open", dict(sessionId="sample", mode="transcript")),
    ("/open", dict(sessionId="sample", mode="resume")),
    ("/open", dict(sessionId="", mode="new")),
    ("/open", dict(sessionId="sample", mode="transcript")),
    ("/refresh", {}),
], posts
assert not (OUT / "unexpected-lookup").exists(), "Usage opened the keyring"
assert (OUT / "mock-keyring").exists(), "Chat did not use the mock keyring"
assert (OUT / "draft.txt").read_text() == "draft", "Chat lost focus or the unsent draft"
for name in ("chat", "draft", "offline", "overview", "pending", "saved", "activity", "models",
             "health", "anime", "reopened", "layout", "translator", "returned", "toggled"):
    assert (OUT / (name + ".png")).stat().st_size > 0
for line in (OUT / "shell.log").read_text().splitlines():
    if "Codex" in line or "SidebarLeft" in line:
        assert "WARN" not in line and "ERROR" not in line, line
print("PASS: Codex navigation, draft, offline recovery, model defaults, transcript, resume, new chat and keyring isolation")
