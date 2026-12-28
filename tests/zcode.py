"""Exercise ZCode without any live account, app launch, network access or reset.

python3 -I tests/zcode.py                       # local datasets and fake desktop
python3 -I tests/zcode.py build/t-zcode         # plus the nested desktop
"""
from contextlib import contextmanager
import json
import os
from pathlib import Path
import socket
import socketserver
import sqlite3
import subprocess
import sys
import tempfile
from threading import Thread
import time

ROOT = Path(__file__).resolve().parents[1]
SHELL = Path(os.environ.get("SHELL_DIR", ROOT / "shell"))
WORKER = SHELL / "scripts/zcode"
PLAN = "account:zai-individual-coding-plan"
NOW = int(time.time())


def write(path, data):
    path.write_text(json.dumps(data))


def fixture(root):
    path = root / "zcode"
    registry = path / "v2/runtime/provider/linux/4.2.1/endpoint-test"
    registry.mkdir(parents=True)
    write(path / "v2/setting.json", dict(providerFamilyDomain="zai", providerFamilyConnectionSelections={
        "zai": dict(kind="individual-coding-plan")}))
    write(path / "v2/provider_config.json", dict(schemaVersion=1, config=dict(
        providerOrder=["local"], providerConfigRules=dict(providerRules=[]),
        modelConfigRules=dict(providerModelRules=[dict(providerId=PLAN, modelId="GLM-Old",
                                                     config=dict(enabled=False))]))))
    registry_file = registry / "zcode-builtin.json"
    cfg = dict(providerConfigRules=dict(providerRules=[
        dict(providerId="account:zai-start-plan", config=dict(builtinModelIds=["GLM-Other"])),
        dict(providerId=PLAN, config=dict(builtinModelIds=["GLM-5.4", "GLM-5.3-Flash", "GLM-Old"]))]),
        modelConfigRules=dict(modelRules=[
            dict(modelMatch="glm.*", config=dict(properties=dict(contextWindow=1000000),
                 optionSpecs=dict(reasoningLevel=dict(values=["low", "high", "max"])))),
            dict(modelMatch=r"glm-5\.4", config=dict(properties=dict(contextWindow=500000))),
            dict(modelMatch=r"glm-future", config=dict(optionSpecs=dict(reasoningLevel=dict(values=["enabled"]))))]))
    write(registry_file, dict(config=cfg))
    db = path / "cli/db/db.sqlite"
    db.parent.mkdir(parents=True)
    with sqlite3.connect(db) as c:
        c.executescript("""
            CREATE TABLE session(id, directory, title, title_source, time_updated,
                                 task_type, time_archived, time_deleted);
            CREATE TABLE model_usage(session_id, turn_id, provider_id, model_id, variant, started_at,
                                     query_source, input_tokens, cache_read_input_tokens, output_tokens,
                                     reasoning_tokens, computed_total_tokens);
        """)
        for j, (title, project) in enumerate([("Add usage cards", "FurArchy"), ("Polish the sidebar", "Desktop")]):
            c.execute("INSERT INTO session VALUES(?,?,?,'generated',?,'interactive',NULL,NULL)",
                      (f"sess_{j}", f"/test/{project}", title, (NOW - j * 3600)*1000))
        for i in range(64):
            total = 108000 - (i % 7) * 11000
            c.execute("INSERT INTO model_usage VALUES (?,?,?,?,?,?,'main_turn',?,3000,1100,100,?)",
                      (f"sess_{i%2}", i, PLAN, "GLM-5.4" if i % 3 else "GLM-5.3-Flash",
                       "max" if i % 5 else "high", (NOW - i * 9300) * 1000, total - 1100, total))
    c.close()
    return path, registry_file


def reading():
    return dict(provider=PLAN, level="Pro",
                models=[dict(id=name, efforts=["low", "high", "max"], context=context) for name, context in
                        [("GLM-5.4", 500000), ("GLM-5.3", 500000), ("GLM-5.3-Flash", 1000000)]],
                limits=[dict(type=kind, unit=unit, number=count, percentage=used, nextResetTime=(NOW+delta)*1000)
                        for kind, unit, count, used, delta in [
                            ("TIME_LIMIT", 5, 1, 6, 999999), ("TOKENS_LIMIT", 6, 1, 29, 365400),
                            ("TOKENS_LIMIT", 3, 5, 57, 8035)]],
                cards=dict(fiveHour=[(NOW+i)*1000 for i in (82000, -1, 3500)], weekly=[(NOW+199800)*1000]))


@contextmanager
def connected(path, data):
    calls = []

    class ZCode(socketserver.StreamRequestHandler):
        def handle(self):
            action = self.rfile.readline().strip().decode()
            calls.append(action)
            payload = data if action in ("read", "models") else {"opened": action in ("review", "focus", "sess_0")}
            self.wfile.write(json.dumps(payload).encode() + b"\n")

    address = path / "furarchy-zcode.sock"
    with socketserver.UnixStreamServer(str(address), ZCode) as desktop:
        thread = Thread(target=desktop.serve_forever, daemon=True)
        thread.start()
        try:
            yield calls
        finally:
            desktop.shutdown()
            thread.join()
            address.unlink()


def protocol(root):
    directory, registry = fixture(root)
    prefs = directory / "v2/provider_config.json"
    env = dict(os.environ, FURARCHY_ZCODE_DIR=str(directory))
    with subprocess.Popen([sys.executable, "-I", "-B", str(WORKER)], text=True, env=env,
                          stdin=subprocess.PIPE, stdout=subprocess.PIPE) as worker:
        def request(op="snapshot", **args):
            print(json.dumps(dict(op=op, **args)), file=worker.stdin, flush=True)
            response = json.loads(worker.stdout.readline())
            if response["op"] == "initial":
                response = json.loads(worker.stdout.readline())
            assert response["op"] == op
            return response

        data = request()["data"]
        assert not data["linked"] and data["resets"] is None and not data["usage"]["limits"]
        assert [row["context"] for row in data["availableModels"]] == [500000, 1000000]
        assert data["counts"] == dict(chatCount=2, taskCount=64)
        assert data["telemetry"]["observedUsage"]["totalTokens"] == data["analytics"]["last30DaysTokens"]
        # Check for updates in a live WAL and avoid titles copied from prompts.
        with sqlite3.connect(directory / "cli/db/db.sqlite") as db:
            db.execute("PRAGMA journal_mode=WAL")
            db.execute("UPDATE session SET title='private message', title_source='first_input'")
            db.execute("INSERT INTO model_usage SELECT * FROM model_usage WHERE turn_id=0")
            db.commit()
            updated = request()["data"]
            assert "private message" not in str(updated)
            assert updated["counts"]["taskCount"] == 64
            assert updated["analytics"]["last30DaysTokens"] == data["analytics"]["last30DaysTokens"] + 108000
        db.close()
        cfg = json.loads(registry.read_text())
        cfg["config"]["providerConfigRules"]["providerRules"][1]["config"]["builtinModelIds"].append("GLM-Future")
        write(registry, cfg)
        assert request()["data"]["availableModels"][-1]["efforts"] == ["enabled"]
        original = prefs.read_bytes()
        assert not request("save", provider=PLAN, model="GLM-Future", effort="max")["ok"]
        assert not request("save", provider=PLAN, model="GLM-Other", effort="max")["ok"]
        assert not request("save", provider="other", model="GLM-5.4", effort="low")["ok"]
        assert prefs.read_bytes() == original
        assert request("save", provider=PLAN, model="GLM-5.3-Flash", effort="high")["ok"]
        saved = json.loads(prefs.read_bytes())["config"]
        assert saved.pop("defaultModelSelection") == dict(providerId=PLAN, modelId="GLM-5.3-Flash",
                                                           options=dict(reasoningLevel="high"))
        assert saved == json.loads(original)["config"]
        raw = reading()
        with connected(directory, raw) as calls:
            data = request("refresh")["data"]
            assert data["linked"] and data["catalogSource"] == "ZCode"
            assert data["modelSettings"]["reasoningEffort"] == "high"
            assert [row["name"] for row in data["usage"]["limits"]] == ["5 hours", "Weekly", "MCP · monthly"]
            assert round(data["usage"]["percentRemaining"], 2) == 0.43
            assert [r["expires"]-NOW for r in data["resets"]["rows"]] == [3500,82000,199800]
            assert request()["data"]["usage"]["windowUsedTokens"] > 0
            assert not request("use")["ok"] and not request("open", mode="use")["ok"]
            assert not request("open", mode="resume", sessionId="sess_fake")["ok"]
            assert calls == ["read"]
            assert request("open", mode="review")["ok"]
            assert calls == ["read", "review"]
            raw["cards"] = dict(fiveHour=[], weekly=[])
            assert request()["data"]["resets"]["rows"] == []
            raw.pop("cards")
            raw["limits"][-1]["nextResetTime"] = (NOW-5)*1000
            expired = request("refresh")["data"]
            assert expired["resets"] is None and expired["usage"]["limits"][0]["name"] == "Weekly"
            raw["provider"] = "other"
            before = prefs.read_bytes()
            assert not request("save", model="GLM-5.4", provider=PLAN, effort="high")["ok"]
            assert prefs.read_bytes() == before
            assert not request("refresh")["data"]["usage"]["limits"]
        assert not request()["data"]["linked"]
        with socket.socket(socket.AF_UNIX) as dead:
            dead.bind(str(directory / "furarchy-zcode.sock"))
        stale = request("refresh")["data"]
        assert not stale["linked"] and not stale["linking"] and stale["resets"] is None
        prefs.write_text("{bad")
        assert not request("save", provider=PLAN, model="GLM-5.4", effort="low")["ok"]
        assert prefs.read_text() == "{bad"
        worker.stdin.close()
    print("PASS ZCode catalog, model validation, activity, plan isolation, quota and reset inventory")


def desktop_test(out):
    directory, _ = fixture(out)
    write(out/"settings.json", dict(policies=dict(ai=1, weeb=1), updates=dict(enableCheck=False)))
    write(out/"desktop.json", dict(startup="none", voice="off", theme="furarchy-midnight"))
    subprocess.run(["cargo", "build", "--locked", "--release", "--manifest-path", "tests/mouse/Cargo.toml",
                    "--target-dir", "build/mouse"], cwd=ROOT, check=True)
    env = dict(os.environ, SHELL_DIR=str(SHELL), SHELL_JSON=str(out/"settings.json"),
               DESKTOP_JSON=str(out/"desktop.json"), FURARCHY_CODEX_PREVIEW=str(ROOT/"tests/codex-preview.json"),
               PART="run", RUN='(set -e; source "$ROOT/tests/zcode.sh")')
    with connected(directory, reading()) as calls:
        subprocess.run(["tests/shell.sh", str(out)], cwd=ROOT, check=True, env=env, timeout=120)
        assert [x for x in calls if x != "read"] == ["models", "review", "sess_0"], calls
        settings = json.loads((directory / "v2/provider_config.json").read_text())
        assert settings["config"]["defaultModelSelection"] == dict(
            providerId=PLAN, modelId="GLM-5.3-Flash", options=dict(reasoningLevel="high"))
    log = (out/"shell.log").read_text()
    assert not any(e in log for e in ("TypeError:", "ReferenceError:", "Binding loop", "WARN scene:"))
    print("PASS ZCode on nested desktop")


with tempfile.TemporaryDirectory() as tmp:
    protocol(Path(tmp))
if len(sys.argv) > 1:
    desktop_test(Path(sys.argv[1]).resolve())
