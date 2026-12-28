"""Claude usage protocol and optional nested desktop. No real Claude session or account.

python3 -I tests/claude.py                       # headless
python3 -I tests/claude.py build/t-claude        # also exercise the actual shell
"""
import json
import os
from datetime import datetime, timezone
from pathlib import Path
import subprocess
import sys
import tempfile
import time

ROOT = Path(__file__).resolve().parents[1]
SHELL = Path(os.environ.get("SHELL_DIR", ROOT / "shell"))
SESSION = "00000000-1234-1234-abcd-123456789abc"
NOW = int(time.time())


def stamp(offset):
    return datetime.fromtimestamp(NOW + offset, timezone.utc).isoformat()


def write(path, data):
    path.write_text(json.dumps(data))


def model(family, major, minor):
    return dict(id=f"claude-{family}-{major}-{minor}", name=f"{family.title()} {major}.{minor}",
                runtime=dict(family=family, max_input_tokens=1000000, default_effort="medium",
                             effort_levels=["low", "medium", "high", "xhigh", "max"]))


def fixture(root):
    directory = root / "claude"
    folder = directory / "cache/model-catalog"
    folder.mkdir(parents=True)
    entries = [model(family, 7, 8) for family in ("opus", "sonnet", "fable", "haiku")]
    targets = {m["runtime"]["family"]: {"default": m["id"]} for m in entries}
    entries += [model("opus", 7, i) for i in range(7, 2, -1)]
    entries += [model("sonnet", 7, 7), dict(model("haiku", 7, 7), disabled=True)]
    entries[-2]["runtime"]["effort_levels"] = ["low", "medium"]
    catalog = folder / "sample-cc.json"
    write(catalog, dict(catalog=dict(config=dict(models=entries, provider_alias_targets=targets))))
    write(directory / "settings.json", dict(model="opus", theme="dark", hooks={"keep": []},
          modelSettings={"claude-opus-7-8": dict(effortLevel="high", autoCompactWindow=160000)}))
    profile = dict(oauthAccount=dict(accountUuid="test", organizationUuid="sample", organizationType="claude_pro"),
                   cachedUsageUtilization=dict(accountUuid="test", fetchedAtMs=NOW * 1000, utilization=dict(
                       five_hour=dict(utilization=26, resets_at=stamp(9600)),
                       seven_day=dict(utilization_precise=33.5, resets_at=stamp(320500)))))
    write(directory / ".claude.json", profile)
    sessions = directory / "projects" / "sample"
    sessions.mkdir(parents=True)
    with (sessions / (SESSION + ".jsonl")).open("w") as stream:
        for i in range(10):
            record = dict(message=dict(model="claude-opus-7-8", role="assistant", id=str(i),
                          content=[dict(type="text", text="private message")],
                          usage=dict(input_tokens=2, cache_creation_input_tokens=3, cache_read_input_tokens=5,
                                     output_tokens=10)), type="assistant", timestamp=stamp(-3600 * i),
                          effort="high", cwd=str(root))
            print(json.dumps(record), file=stream)
            print(json.dumps(record), file=stream)
    return directory, catalog


def protocol(tmp):
    directory, catalog = fixture(tmp)
    prefs = directory / "settings.json"
    env = dict(os.environ, CLAUDE_CONFIG_DIR=str(directory))
    with subprocess.Popen([sys.executable, "-I", "-B", str(SHELL / "scripts/claude")],
                          env=env, stdin=subprocess.PIPE, stdout=subprocess.PIPE, text=True) as worker:
        def request(op="snapshot", **args):
            print(json.dumps(dict(op=op, **args)), file=worker.stdin, flush=True)
            response = json.loads(worker.stdout.readline())
            if response["op"] == "initial":
                response = json.loads(worker.stdout.readline())
            assert response["op"] == op
            assert "private message" not in json.dumps(response)
            return response

        try:
            initial = prefs.read_bytes()
            data = request()["data"]
            assert data["modelSettings"]["resolvedModel"] == "claude-opus-7-8"
            assert data["modelSettings"]["reasoningEffort"] == "high"
            assert data["usage"]["percentRemaining"] == .74
            assert abs(data["usage"]["limits"][1]["percentRemaining"] - .665) < .001
            assert data["analytics"]["last7DaysTokens"] == 200 and data["telemetry"]["eventCount"] == 10
            assert data["analytics"]["models"][0]["reasoningEffort"] == "high"
            assert len(data["availableModels"]) == 10
            assert not request("save", model="opus", id="claude-opus-7-8", effort="max")["ok"]
            assert not request("save", model="claude-sonnet-7-7", id="claude-sonnet-7-7", effort="high")["ok"]
            assert not request("save", model="claude-haiku-7-7", id="claude-haiku-7-7", effort="low")["ok"]
            assert not request("open", mode="resume", sessionId="../../settings")["ok"]
            assert prefs.read_bytes() == initial
            changed = json.loads(catalog.read_text())
            config = changed["catalog"]["config"]
            config["models"].append(model("opus", 8, 1))
            config["provider_alias_targets"]["opus"]["default"] = "claude-opus-8-1"
            write(catalog, changed)
            assert request()["data"]["modelSettings"]["resolvedModel"] == "claude-opus-8-1"
            assert not request("save", id="claude-opus-7-8", model="opus", effort="low")["ok"]
            assert request("save", id="claude-opus-8-1", model="opus", effort="xhigh")["ok"]
            updated = json.loads(prefs.read_text())
            assert updated["model"] == "opus" and updated["hooks"] == {"keep": []}
            assert updated["modelSettings"]["claude-opus-8-1"] == {"effortLevel": "xhigh"}
            assert request("save", model="claude-opus-7-8", id="claude-opus-7-8", effort="")["ok"]
            updated = json.loads(prefs.read_text())
            assert updated["model"] == "claude-opus-7-8"
            assert updated["modelSettings"]["claude-opus-7-8"] == {"autoCompactWindow": 160000}
            profile = json.loads((directory / ".claude.json").read_text())
            cache = profile["cachedUsageUtilization"]
            cache["utilization"]["five_hour"]["resets_at"] = stamp(-10)
            cache["fetchedAtMs"] -= 3600000
            write(directory / ".claude.json", profile)
            usage = request()["data"]["usage"]
            assert usage["isStale"] and usage["limits"][0]["name"] == "Weekly"
            cache["accountUuid"] = "other-account"
            write(directory / ".claude.json", profile)
            assert not request()["data"]["usage"]["limits"]
            prefs.write_text("{incomplete")
            assert not request("save", id="claude-opus-8-1", model="opus", effort="low")["ok"]
            assert prefs.read_text() == "{incomplete"
        finally:
            worker.stdin.close()
    assert worker.returncode == 0
    print("PASS Claude catalog updates, defaults, session isolation, token deduplication and account limits")


def desktop(out):
    directory, _ = fixture(out)
    tools = out / "bin"
    tools.mkdir()
    for executable in ("claude", "konsole", "secret-tool"):
        path = tools / executable
        path.write_text('#!/bin/sh\necho "$@" >> "$OUT/$(basename "$0").log"\n')
        path.chmod(0o700)
    (tools / "claude").write_text("""#!/bin/sh
echo "$@" >> "$OUT/claude.log"
test -t 0 && test "$*" = "--safe-mode --ax-screen-reader /usage" || exit 1
file=$CLAUDE_CONFIG_DIR/.claude.json
jq '.cachedUsageUtilization.fetchedAtMs += 1' "$file" > "$file.tmp" && mv "$file.tmp" "$file"
""")
    write(out / "settings.json", dict(policies=dict(ai=1, weeb=1), updates=dict(enableCheck=False)))
    write(out / "desktop.json", dict(startup="none", voice="off", theme="furarchy-midnight"))
    subprocess.run(["cargo", "build", "--locked", "--release", "--manifest-path", "tests/mouse/Cargo.toml",
                    "--target-dir", "build/mouse"], cwd=ROOT, check=True)
    env = dict(os.environ, PATH=f"{tools}:{os.environ['PATH']}", SHELL_DIR=str(SHELL),
               DESKTOP_JSON=str(out / "desktop.json"), SHELL_JSON=str(out / "settings.json"),
               FURARCHY_CODEX_PORT="0", FURARCHY_CODEX_PREVIEW=str(ROOT / "tests/codex-preview.json"),
               PART="run", RUN='(set -e; source "$ROOT/tests/claude.sh")')
    subprocess.run(["tests/shell.sh", str(out)], cwd=ROOT, check=True, env=env, timeout=120)
    assert (out / "claude.log").read_text().splitlines() == ["--safe-mode --ax-screen-reader /usage"]
    assert not (out / "secret-tool.log").exists()
    saved = json.loads((directory / "settings.json").read_text())
    assert saved["model"] == "sonnet" and saved["modelSettings"]["claude-sonnet-7-8"]["effortLevel"] == "xhigh"
    assert saved["modelSettings"]["claude-opus-7-8"]["effortLevel"] == "high"
    calls = (out / "konsole.log").read_text()
    for command in ("claude /usage", "claude --model sonnet --effort max", "read " + SESSION,
                    "claude --resume " + SESSION, "-e claude\n"):
        assert command in calls, calls
    log = (out / "shell.log").read_text()
    assert not any(e in log for e in ("TypeError:", "ReferenceError:", "Binding loop", "WARN scene:"))
    print("PASS Claude dashboard, model controls, CLI launches, bar and keyring isolation")


with tempfile.TemporaryDirectory() as tmp:
    protocol(Path(tmp))
if len(sys.argv) > 1:
    desktop(Path(sys.argv[1]).resolve())
