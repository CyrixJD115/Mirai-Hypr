"""Read-only GLM Coding Plan quota. Never forward the key to redirects or model servers."""
import http.client
import json
import math
import os
from pathlib import Path
import shutil
import subprocess
import time

# Z.AI's official glm-plan-usage plugin uses the raw Coding Plan key for this GET.
HOSTS = {
    "zai": ("api.z.ai", "ZAI_API_KEY", "Z.AI"),
    "bigmodel": ("open.bigmodel.cn", "ZHIPUAI_API_KEY", "BigModel"),
}
PATH = "/api/monitor/usage/quota/limit"
MAX_RESPONSE = 256 * 1024
INVALID = "The Coding Plan API rejected the key. Check the key and region."


class QuotaError(ValueError):
    """Safe for display. Never include server bodies or command output."""


def fetch(family, key):
    if not key or not key.isascii() or not key.isprintable() or " " in key or len(key) > 4096:
        raise QuotaError(INVALID)
    host = HOSTS[family][0]
    connection = http.client.HTTPSConnection(host, timeout=7)
    try:
        connection.request("GET", PATH, headers={"Authorization": key, "Accept": "application/json"})
        response = connection.getresponse()
        if response.status in (401, 403):
            raise QuotaError(INVALID)
        if response.status == 429:
            raise QuotaError("Quota checks are rate limited. Try again later.")
        if response.status != 200:
            raise QuotaError("The Coding Plan API is unavailable. Try again later.")
        payload = response.read(MAX_RESPONSE + 1)
        if len(payload) > MAX_RESPONSE:
            raise QuotaError("The Coding Plan API returned an oversized response.")
        result = json.loads(payload)
    except (OSError, http.client.HTTPException) as error:
        raise QuotaError("Could not reach the Coding Plan API.") from error
    except (json.JSONDecodeError, UnicodeError, RecursionError) as error:
        raise QuotaError("The Coding Plan API returned an unreadable response.") from error
    finally:
        connection.close()
    # The API can return HTTP 200 even for an authentication failure.
    if not isinstance(result, dict):
        raise QuotaError("Unexpected Coding Plan API response.")
    if result.get("code") in (401, 403, 1000, 1001, 1002, 1003, 1004):
        raise QuotaError(INVALID)
    data = result.get("data")
    if (result.get("code") != 200 or result.get("success") is False or not isinstance(data, dict)
            or not isinstance(data.get("limits"), list)):
        raise QuotaError("No quota returned. Use a GLM Coding Plan key.")
    limits = [row for row in data["limits"] if isinstance(row, dict)
              and type(row.get("percentage")) in (int, float) and math.isfinite(row["percentage"])
              and row["percentage"] >= 0]
    if not any(row.get("type") == "TOKENS_LIMIT" for row in limits):
        raise QuotaError("This key has no GLM Coding Plan quota.")
    # Do not pass arbitrary API fields (including identifiers) into the shell.
    return {"limits": [{k: v for k, v in row.items()
                        if k in ("type", "unit", "number", "percentage", "nextResetTime")} for row in limits]}


def command(args, *, value=None, timeout=10):
    try:
        return subprocess.run(args, input=value, stdin=subprocess.DEVNULL if value is None else None,
                              stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True, timeout=timeout)
    except (OSError, subprocess.TimeoutExpired, UnicodeError) as error:
        raise QuotaError("Could not open the password dialog or desktop keyring.") from error


def attributes(family):
    return ["application", "furarchy", "purpose", "coding-plan", "provider", family]


class Quota:
    def __init__(self):
        self.config = Path(os.environ.get("XDG_CONFIG_HOME") or (Path.home() / ".config")) / "furarchy"
        self.isolated = "FURARCHY_ZCODE_DIR" in os.environ
        self.family = self.source = self.error = ""
        self.raw = {}
        self.read_at = self.next_read = 0

    def marker(self, family):
        # A non-secret opt-in flag. Never query another app's keyring or trigger
        # a keyring prompt on a machine where the user has not connected a key.
        return self.config / f"{family}-quota.enabled"

    def select(self, plan):
        if self.isolated or plan not in ("", "account:zai-individual-coding-plan",
                                        "account:bigmodel-individual-coding-plan"):
            return "", ""
        family = "bigmodel" if plan.startswith("account:bigmodel-") else "zai"
        if not plan and not os.getenv("ZAI_API_KEY") and not self.marker("zai").is_file():
            if os.getenv("ZHIPUAI_API_KEY") or self.marker("bigmodel").is_file():
                family = "bigmodel"
        source = "Environment" if os.getenv(HOSTS[family][1]) else "Keyring" if self.marker(family).is_file() else ""
        return family, source

    def describe(self):
        if not self.family:
            return None
        _, env, name = HOSTS[self.family]
        return dict(family=self.family, name=name, source=self.source, variable=env, error=self.error,
                    canEdit=self.source != "Environment" and bool(shutil.which("secret-tool") and shutil.which("zenity")))

    def update(self, plan, force, needed):
        family, source = self.select(plan)
        if (family, source) != (self.family, self.source):
            self.family, self.source = family, source
            self.raw, self.error, self.next_read = {}, "", 0
        if not source or (not force and (not needed or time.monotonic() < self.next_read)):
            return
        try:
            if source == "Environment":
                key = os.getenv(HOSTS[family][1], "").strip()
            else:
                lookup = command(["secret-tool", "lookup", *attributes(family)])
                if lookup.returncode or not lookup.stdout.strip():
                    raise QuotaError("Unlock your keyring or reconnect the Coding Plan key.")
                key = lookup.stdout.strip()
            self.record(fetch(family, key))
        except QuotaError as error:
            self.raw, self.error = {}, str(error)
            self.next_read = time.monotonic() + 300

    def record(self, raw):
        self.raw, self.error = raw, ""
        self.read_at = int(time.time())
        self.next_read = time.monotonic() + 120

    def manage(self, plan, family, action):
        if not family or self.select(plan) != (family, self.source) or self.source == "Environment":
            raise QuotaError("Refresh to check the active Coding Plan connection.")
        host, _, name = HOSTS[family]
        marker = self.marker(family)
        if action == "remove" and self.source == "Keyring":
            if command(["secret-tool", "clear", *attributes(family)]).returncode:
                raise QuotaError("Could not remove the key from the desktop keyring.")
            marker.unlink(missing_ok=True)
            self.raw, self.source, self.error = {}, "", ""
            return
        if action != "connect":
            raise QuotaError("Unknown Coding Plan action.")
        prompt = command(["zenity", "--entry", "--hide-text", "--title", f"Connect {name} to Mirai",
                          "--text", f"Enter your {name} Coding Plan API key.\n"
                          f"Mirai will verify it with {host} and save it in your desktop keyring.",
                          "--ok-label", "Verify and save"], timeout=180)
        if prompt.returncode:
            return
        key = prompt.stdout.strip()
        data = fetch(family, key)
        self.config.mkdir(parents=True, exist_ok=True)
        if command(["secret-tool", "store", f"--label=FurArchy {name} Coding Plan", *attributes(family)],
                   value=key, timeout=45).returncode:
            raise QuotaError("Key verified, but the desktop keyring could not save it.")
        marker.touch(mode=0o600)
        self.family, self.source = family, "Keyring"
        self.record(data)
