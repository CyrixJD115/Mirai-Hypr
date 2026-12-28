"""Offline checks of the GLM plan reader. Never use a real account, keyring or network."""
import json
import os
from pathlib import Path
import runpy
import subprocess
import sys
import tempfile
import time
import unittest
from unittest.mock import patch

WORKER = Path(os.environ.get("SHELL_DIR", Path(__file__).resolve().parents[1] / "shell")) / "scripts/zcode"
sys.path.insert(0, str(WORKER))
import quota

PLAN = "account:zai-individual-coding-plan"
KEY = "example.account-only"
NOW = int(time.time())


def response():
    return dict(code=200, success=True, data=dict(account="private", limits=[
        dict(type="TIME_LIMIT", unit=5, number=1, percentage=15, nextResetTime=(NOW+86400)*1000),
        dict(type="TOKENS_LIMIT", unit=6, number=1, percentage=68, nextResetTime=NOW+35000),
        dict(type="TOKENS_LIMIT", unit=3, number=5, percentage=22, nextResetTime=(NOW+4500)*1000,
             private="do not display")]))


class PlanTest(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.home = Path(temp.name)
        env = patch.dict(os.environ, dict(HOME=temp.name, XDG_CONFIG_HOME=temp.name,
                                          XDG_RUNTIME_DIR=temp.name), clear=True)
        env.start()
        self.addCleanup(env.stop)
        transport = patch.object(quota.http.client, "HTTPSConnection")
        self.https = transport.start()
        self.addCleanup(transport.stop)
        self.conn = self.https.return_value
        self.reply = self.conn.getresponse.return_value
        self.reply.status = 200
        self.reply.read.return_value = json.dumps(response()).encode()
        commands = patch.object(quota, "command", side_effect=AssertionError("unexpected password request"))
        self.commands = commands.start()
        self.addCleanup(commands.stop)
        self.api = quota.Quota()

    def test_request(self):
        data = quota.fetch("zai", KEY)
        self.https.assert_called_once_with("api.z.ai", timeout=7)
        self.conn.request.assert_called_once_with("GET", "/api/monitor/usage/quota/limit",
                                                  headers={"Authorization": KEY, "Accept": "application/json"})
        self.conn.close.assert_called_once()
        self.assertNotIn("private", str(data))
        self.assertNotIn(KEY, str(data))
        quota.fetch("bigmodel", KEY)
        self.https.assert_called_with("open.bigmodel.cn", timeout=7)

    def test_failures_do_not_echo_the_response_or_follow_redirects(self):
        for status, payload in [(200, dict(code=1001, success=False, msg=KEY)),
                                (200, dict(code=200, data={"limits": []})),
                                (200, dict(response(), success=False)), (301, response()),
                                (401, response()), (429, response()), (500, response())]:
            self.reply.status = status
            self.reply.read.return_value = json.dumps(payload).encode()
            with self.assertRaises(quota.QuotaError) as failure:
                quota.fetch("zai", KEY)
            self.assertNotIn(KEY, str(failure.exception))
        self.assertEqual(self.https.call_count, 7)
        with self.assertRaises(quota.QuotaError):
            quota.fetch("zai", "invalid\r\nheader")
        self.assertEqual(self.https.call_count, 7)

    def test_environment_selection_and_cooldown(self):
        os.environ["ZAI_API_KEY"] = KEY
        self.api.update(PLAN, False, False)
        self.https.assert_not_called()
        self.api.update(PLAN, False, True)
        self.api.update(PLAN, False, True)
        self.assertTrue(self.api.raw)
        self.assertEqual(self.https.call_count, 1)
        self.api.update(PLAN, True, False)
        self.assertEqual(self.https.call_count, 2)
        for plan in ["account:bigmodel-individual-coding-plan", "account:zai-team-coding-plan",
                     "account:zai-start-plan"]:
            self.api.update(plan, True, True)
            self.assertFalse(self.api.raw)
        os.environ["FURARCHY_ZCODE_DIR"] = str(self.home)
        quota.Quota().update(PLAN, True, True)
        self.assertEqual(self.https.call_count, 2)

    def test_opt_in_keyring_and_removal(self):
        self.api.update(PLAN, True, True)
        self.commands.assert_not_called()
        success = subprocess.CompletedProcess([], 0, "")
        typed = subprocess.CompletedProcess([], 0, KEY + "\n")
        self.commands.side_effect = [typed, success, typed, success]
        self.api.manage(PLAN, "zai", "connect")
        marker = self.api.marker("zai")
        self.assertEqual(marker.read_bytes(), b"")
        self.assertNotIn(KEY, str(self.api.describe()))
        self.assertIn("--hide-text", self.commands.call_args_list[0].args[0])
        self.assertEqual(self.commands.call_args_list[1].kwargs["value"], KEY)
        self.assertTrue(self.api.raw)
        self.api.update(PLAN, True, True)
        self.api.manage(PLAN, "zai", "remove")
        self.assertFalse(self.api.raw or marker.exists())
        self.assertEqual(self.commands.call_args.args[0][:2], ["secret-tool", "clear"])
        for call in self.commands.call_args_list:
            self.assertNotIn(KEY, str(call.args))
        self.commands.side_effect = [typed]
        self.reply.status = 401
        with self.assertRaises(quota.QuotaError):
            self.api.manage(PLAN, "zai", "connect")
        self.assertFalse(marker.exists())

    def test_cancellation_and_failed_replacement_preserve_current_key(self):
        self.api.marker("zai").parent.mkdir()
        self.api.marker("zai").touch()
        self.api.update(PLAN, False, False)
        self.commands.side_effect = [subprocess.CompletedProcess([], 1, ""),
                                     subprocess.CompletedProcess([], 0, KEY)]
        self.api.manage(PLAN, "zai", "connect")
        self.https.assert_not_called()
        self.reply.read.return_value = b'{"code":1001,"success":false}'
        with self.assertRaises(quota.QuotaError):
            self.api.manage(PLAN, "zai", "connect")
        self.assertTrue(self.api.marker("zai").exists())
        self.assertEqual(self.api.select(PLAN), ("zai", "Keyring"))
        self.assertTrue(all(call.args[0][0] == "zenity" for call in self.commands.call_args_list))

    def test_desktop_and_api_are_separate(self):
        os.environ["ZAI_API_KEY"] = KEY
        config = self.home / ".zcode/v2"
        config.mkdir(parents=True)
        (config / "setting.json").write_text(json.dumps(dict(providerFamilyDomain="zai",
            providerFamilyConnectionSelections={"zai": {"kind": "individual-coding-plan"}})))
        reader = runpy.run_path(str(WORKER / "__main__.py"))["Reader"]()
        reader.api.update(PLAN, True, True)
        direct = reader.snapshot()
        self.assertNotIn(KEY, str(direct))
        self.assertTrue(direct["usage"]["viaApi"])
        self.assertIsNone(direct["resets"])
        self.assertEqual(direct["usage"]["percentRemaining"], 0.78)
        self.assertEqual(direct["usage"]["limits"][1]["resetAt"], NOW + 35000)
        elapsed = reader.api.read_at - (NOW + 4500 - 18000)
        self.assertAlmostEqual(direct["analytics"]["quotaPace"]["percentPerHour"], 22 * 3600 / elapsed)
        reader.last_plan = PLAN
        reader.raw = response()["data"]
        reader.raw["limits"][-1]["percentage"] = 100
        reader.raw["cards"] = {"fiveHour": [(NOW+3000)*1000], "weekly": []}
        reader.read_at = NOW
        connected = reader.snapshot()
        self.assertEqual(connected["usage"]["percentRemaining"], 0)
        self.assertEqual(connected["api"]["limits"][0]["percentRemaining"], 0.78)
        self.assertEqual(len(connected["resets"]["rows"]), 1)
        self.conn.request.side_effect = TimeoutError
        reader.api.update(PLAN, True, False)
        self.assertEqual(reader.snapshot()["usage"]["percentRemaining"], 0)
        self.assertTrue(reader.snapshot()["api"]["error"])
        self.assertNotIn("limits", reader.snapshot()["api"])


if __name__ == "__main__":
    unittest.main()
