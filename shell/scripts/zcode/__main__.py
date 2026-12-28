"""Mirai's ZCode worker. Keep desktop reset cards separate from API quota readings."""
import json
import math
import sys
import time

from activity import Activity
import desktop
from models import picker, provider, save
from quota import Quota, QuotaError

ROOT = desktop.ROOT
WINDOWS = [
    ("TOKENS_LIMIT", 3, 5, "5 hours", 18000),
    ("TOKENS_LIMIT", 6, None, "Weekly", 604800),
    ("TIME_LIMIT", 5, 1, "MCP · monthly", None),
]


def number(value):
    return type(value) in (float, int) and math.isfinite(value)


def epoch(value):
    if not number(value) or value <= 0:
        return 0
    return int(value / 1000 if value >= 10**12 else value)


def allowance(raw, now, read_at):
    usage = dict(source="ZCode · local GLM activity", limits=[], isStale=False)
    for kind, unit, count, name, duration in WINDOWS:
        for row in raw.get("limits", []):
            if row.get("type") != kind or row.get("unit") != unit:
                continue
            if count is not None and row.get("number") != count:
                continue
            reset = epoch(row.get("nextResetTime"))
            used = row.get("percentage")
            if not number(used) or used < 0 or (reset and reset <= now):
                continue
            left = max(0, 1 - used / 100)
            usage["limits"].append(dict(name=name, percentRemaining=left, resetAt=reset or None))
            if len(usage["limits"]) == 1 and duration:
                usage.update(percentRemaining=left, resetAt=reset or None)
                if reset and reset - duration <= now:
                    usage["windowStart"] = reset - duration
            break
    if usage["limits"]:
        usage.update(source="ZCode Desktop · Coding Plan", planType=raw.get("level") or "GLM",
                     lastUpdatedAt=read_at, live=True, isStale=now - read_at > 900)
    return usage


def inventory(raw, now):
    cards = raw.get("cards")
    if not isinstance(cards, dict) or not all(isinstance(cards.get(k), list) for k in ("fiveHour", "weekly")):
        return None
    rows = []
    for key, name in (("fiveHour", "5 hours"), ("weekly", "Weekly")):
        for value in cards[key]:
            expires = epoch(value)
            if expires > now:
                rows.append(dict(name=name, expires=expires))
    rows.sort(key=lambda row: row["expires"])
    n = len(rows)
    return dict(rows=rows, summary=f"{n} reset card{'s' if n != 1 else ''} available")


class Reader:
    def __init__(self):
        self.activity = Activity(ROOT)
        self.api = Quota()
        self.raw = {}
        self.read_at = self.next_read = 0
        self.last_plan = None
        self.linked = self.linking = False
        self.session_ids = set()

    def update(self, plan, force):
        if not desktop.SOCKET.is_socket():
            self.raw, self.linked, self.linking, self.next_read = {}, False, False, 0
            return
        if not force and time.monotonic() < self.next_read and self.last_plan == plan:
            return
        try:
            result = desktop.request("read")
            self.linked = isinstance(result, dict)
            self.linking = result is None
            self.raw = result if self.linked and plan and result.get("provider") == plan else {}
        except (OSError, ValueError):
            self.raw, self.linked, self.linking = {}, False, False
        self.last_plan = plan
        self.read_at = int(time.time())
        self.next_read = time.monotonic() + (120 if self.raw else 30 if self.linked else 4)

    def snapshot(self):
        plan = provider(ROOT)
        now = int(time.time())
        raw = self.raw if plan and plan == self.last_plan else {}
        usage = allowance(raw, now, self.read_at)
        cards = inventory(raw, now)
        api = self.api.describe()
        if api and self.api.raw and self.api.select(plan) == (self.api.family, self.api.source):
            direct = allowance(self.api.raw, now, self.api.read_at)
            api.update(checkedAt=self.api.read_at, limits=direct["limits"])
            if "percentRemaining" not in usage and "percentRemaining" in direct:
                usage = direct
                usage.update(source=f"{api['name']} · Coding Plan API", viaApi=True,
                             planType=f"{api['name']} API")
        try:
            options = picker(ROOT, plan, raw)
        except (ValueError, TypeError, KeyError, AttributeError, OSError):
            options = dict(availableModels=[], catalogSource="Unavailable")
        data = self.activity.snapshot(now, usage.get("windowStart"))
        self.session_ids = {row["id"] for row in data["sessions"]}
        data["usage"].update(usage)
        data.update(options, api=api, installed=bool(desktop.executable()) or self.linked, linked=self.linked,
                    linking=self.linking, resets=cards)
        stats, telemetry = data["analytics"], data["telemetry"]
        for model in options["availableModels"]:
            if model["id"] == telemetry.get("currentModel") and model["context"]:
                telemetry["latestContextWindow"] = model["context"]
                stats["contextPercent"] = min(1, telemetry["latestContextUsage"]["totalTokens"] / model["context"])
        if usage.get("windowStart") and usage["lastUpdatedAt"] > usage["windowStart"]:
            left = usage["percentRemaining"]
            rate = (1 - left) / (usage["lastUpdatedAt"] - usage["windowStart"])
            stats["quotaPace"] = dict(percentPerHour=rate * 360000,
                                      willLastToReset=rate * (usage["resetAt"] - now) <= left)
        stats["sourceStatuses"] = [
            dict(title="GLM models", state=options["catalogSource"],
                 detail=f"{len(options['availableModels'])} models on the selected ZCode connection. "
                        "Save changes for new chats only."),
            dict(title="Coding Plan", state="Live" if usage["limits"] else "Unavailable",
                 detail="R refreshes the current plan. Token totals come from the local index."
                 if usage["limits"] else "Connect a Coding Plan API key or sign in to ZCode for plan limits."),
            dict(title="Free resets", state="Available" if cards and cards["rows"] else "Checked" if cards else "Unknown",
                 detail="ZCode checks off-peak usage and the daily cap. Weekly cards can come from campaigns. "
                        "Confirming a reset in ZCode spends one card, oldest received first."),
            dict(title="Local activity", state="30 days",
                 detail="GLM request totals include cache reads and subagents. Turns count once across requests."),
        ]
        return data

    def open(self, request):
        mode = request["mode"]
        if mode in ("link", "new") and not self.linked:
            desktop.launch()
            self.next_read = 0
            return
        if (mode == "resume" and request.get("sessionId") in self.session_ids
                and desktop.SESSION.fullmatch(request["sessionId"])):
            action = request["sessionId"]
        elif mode in ("review", "new"):
            action = "review" if mode == "review" else "focus"
        else:
            raise ValueError("This session is no longer available.")
        if not self.linked or not desktop.request(action):
            if mode == "resume":
                raise ValueError("Open the chat's project in ZCode and expand its task list.")
            raise ValueError("In ZCode, open Settings → Usage Stats → Coding Plan.")
        self.next_read = 0


def emit(**reply):
    print(json.dumps(reply, allow_nan=False, separators=(",", ":")), flush=True)


def serve():
    reader = Reader()
    cold = True
    for line in sys.stdin:
        op = ""
        try:
            request = json.loads(line)
            op = request["op"]
            if op == "open":
                reader.open(request)
                emit(op=op, ok=True)
                continue
            if op == "save":
                if reader.linked:
                    fresh = desktop.request("models")
                    if not fresh or not fresh.get("models"):
                        raise ValueError("Cannot verify the current model list. Refresh in ZCode.")
                    save(ROOT, request, fresh)
                    reader.raw["models"] = fresh["models"]
                else:
                    save(ROOT, request, {})
            elif op == "api":
                reader.api.manage(provider(ROOT), request["family"], request["action"])
            elif op not in ("snapshot", "refresh"):
                raise ValueError("Unknown ZCode operation.")
            plan = provider(ROOT)
            if cold and (desktop.SOCKET.is_socket() or reader.api.select(plan)[1]):
                # Keep the local dashboard responsive while the first plan check runs.
                reader.linking = desktop.SOCKET.is_socket()
                emit(op="initial", data=reader.snapshot())
            cold = False
            reader.update(plan, op == "refresh")
            desktop_usage = allowance(reader.raw, int(time.time()), reader.read_at)
            reader.api.update(plan, force=op == "refresh", needed="percentRemaining" not in desktop_usage)
            emit(op=op, ok=True, data=reader.snapshot())
        except (OSError, TypeError, ValueError, KeyError, AttributeError, OverflowError) as error:
            message = str(error) if type(error) in (ValueError, QuotaError) else "Could not read or update ZCode. Check its settings."
            emit(op=op, ok=False, error=message)


if __name__ == "__main__":
    if sys.argv[1:] == ["desktop"]:
        desktop.serve()
    else:
        serve()
