"""Incrementally index local Claude Code turns without storing message text."""
from collections import Counter
from datetime import date, datetime, timedelta
import json
from pathlib import Path
import re

from models import CONFIG

PROJECTS = CONFIG / "projects"
SESSION = re.compile(r"[a-f0-9]{8}-(?:[a-f0-9]{4}-){3}[a-f0-9]{12}", re.I)
# Most bytes in a Claude transcript are request backups and tool output.
ROW = re.compile(rb'"(?:type|role)"\s*:\s*"(assistant|ai-title|custom-title)"')


def timestamp(value):
    try:
        return int(datetime.fromisoformat(value).timestamp())
    except (TypeError, ValueError, OverflowError):
        return 0


def number(value):
    return value if isinstance(value, int) and value >= 0 else 0


class Transcript:
    def __init__(self):
        self.offset = 0
        self.signature = None
        self.turns = {}
        self.cwd = ""
        self.title = ""

    def read(self, path):
        stat = path.stat()
        signature = (stat.st_ino, stat.st_size, stat.st_mtime_ns)
        if self.signature == signature:
            return
        if self.signature and (stat.st_ino != self.signature[0] or stat.st_size <= self.signature[1]):
            self.__init__()
        with path.open("rb") as stream:
            stream.seek(self.offset)
            for line in stream:
                # Revisit an unfinished last row after the next append.
                if line.endswith(b"\n"):
                    self.offset = stream.tell()
                if not ROW.search(line, 0, 1024) and (len(line) <= 1024 or not ROW.search(line, len(line) - 1024)):
                    continue
                try:
                    item = json.loads(line)
                except ValueError:
                    continue
                if not isinstance(item, dict):
                    continue
                if item.get("type") in ("ai-title", "custom-title"):
                    self.title = (item.get("customTitle") or item.get("aiTitle") or "")[:110]
                    continue
                if item.get("type") != "assistant":
                    continue
                msg = item.get("message") or {}
                usage = msg.get("usage")
                model = msg.get("model")
                when = timestamp(item.get("timestamp"))
                key = msg.get("id") or item.get("requestId") or item.get("uuid")
                if not (isinstance(key, str) and when and isinstance(usage, dict)
                        and isinstance(model, str) and model and not model.startswith("<")):
                    continue
                self.cwd = item.get("cwd") or self.cwd
                cached = number(usage.get("cache_read_input_tokens"))
                inputs = cached + number(usage.get("input_tokens")) + number(usage.get("cache_creation_input_tokens"))
                outputs = number(usage.get("output_tokens"))
                thinking = number((usage.get("output_tokens_details") or {}).get("thinking_tokens"))
                effort = item.get("perTurnEffort") or item.get("effort") or ""
                if not isinstance(effort, str):
                    effort = ""
                # A streamed answer has multiple blocks with the same message ID.
                self.turns[key] = (when, model, effort, inputs, cached, outputs, thinking)
        self.signature = signature


def session_paths():
    for path in PROJECTS.glob("*/*.jsonl"):
        if SESSION.fullmatch(path.stem) and not path.is_symlink() and not path.parent.is_symlink():
            yield path


class Activity:
    def __init__(self):
        self.files = {}
        self.cache_key = None

    def refresh(self):
        files = {}
        for path in (*session_paths(), *PROJECTS.glob("*/*/subagents/*.jsonl")):
            try:
                doc = self.files.get(path) or Transcript()
                if path.is_symlink():
                    continue
                doc.read(path)
                files[path] = doc
            except (OSError, TypeError, AttributeError):
                continue
        self.files = files

    def snapshot(self, now, choices, usage):
        # The bar may poll for settings and limits with no new CLI activity.
        # Avoid re-aggregating an entire month until a file or time bucket changes.
        key = (now // 60, [(path, doc.signature) for path, doc in self.files.items()],
               choices, usage.copy())
        if key != self.cache_key:
            self.cached = self.aggregate(now, choices, usage)
            self.tokens = {k: usage[k] for k in ("todayUsedTokens", "windowUsedTokens") if k in usage}
            self.cache_key = key
        usage.update(self.tokens)
        return self.cached.copy()

    def aggregate(self, now, choices, usage):
        today = date.fromtimestamp(now)
        days = {today - timedelta(days=i): Counter() for i in reversed(range(30))}
        windows = {1: (Counter(), Counter()), 7: (Counter(), Counter()), 30: (Counter(), Counter())}
        names = {m["id"]: m["displayName"] for m in choices}
        contexts = {m["id"]: m.get("context") for m in choices}
        models = Counter()
        totals = Counter()
        sessions = []
        seen = set()
        peak = latest = 0
        telemetry = {}
        for path, doc in self.files.items():
            if not doc.turns:
                continue
            project = Path(doc.cwd).name or path.parent.name
            if path.parent.parent == PROJECTS:
                sessions.append(dict(id=path.stem, projectName=project, title=doc.title or project,
                                     modifiedAt=max(row[0] for row in doc.turns.values())))
            for key, (at, model, effort, inputs, cached, outputs, thinking) in doc.turns.items():
                if key in seen:
                    continue
                seen.add(key)
                stamp = datetime.fromtimestamp(at)
                day = stamp.date()
                if day not in days:
                    continue
                total = inputs + outputs
                days[day].update(tokens=total, eventCount=1)
                totals.update(inputTokens=inputs, cachedInputTokens=cached, outputTokens=outputs,
                              reasoningOutputTokens=thinking, totalTokens=total, eventCount=1)
                if at > now - 3600:
                    totals["lastHour"] += total
                if usage.get("windowStart") and at >= usage["windowStart"]:
                    totals["window"] += total
                for length, (projects, hours) in windows.items():
                    if (today - day).days < length:
                        projects[project, "tokens"] += total
                        projects[project, "count"] += 1
                        hours[stamp.hour, "tokens"] += total
                        hours[stamp.hour, "count"] += 1
                label = names.get(model, model.removeprefix("claude-"))
                models[label, effort] += total
                if contexts.get(model) and path.parent.parent == PROJECTS:
                    peak = max(peak, min(1, total / contexts[model]))
                    if at >= latest:
                        latest = at
                        telemetry.update(currentModel=label, latestContextWindow=contexts[model],
                                         latestContextUsage=dict(totalTokens=total))
        daily = [dict(dayKey=d.isoformat(), tokens=c["tokens"], eventCount=c["eventCount"]) for d, c in days.items()]
        stats = dict(daily=daily, windows={}, models=[
            dict(model=m, reasoningEffort=e, tokens=n) for (m, e), n in models.most_common()],
            burnPerMinute=totals["lastHour"] / 60)
        for length, window, key in ((1, "today", "todayTokens"), (7, "sevenDays", "last7DaysTokens"),
                                    (30, "thirtyDays", "last30DaysTokens")):
            projects, hours = windows[length]
            stats[key] = sum(row["tokens"] for row in daily[-length:])
            stats["windows"][window] = dict(
                projects=[dict(name=name, tokens=n, eventCount=projects[name, "count"])
                          for (name, field), n in projects.most_common() if field == "tokens"][:8],
                hourly=[dict(hour=h, tokens=hours[h, "tokens"], eventCount=hours[h, "count"]) for h in range(24)])
        if daily[-2]["tokens"]:
            stats["todayVsPreviousDay"] = stats["todayTokens"] / daily[-2]["tokens"] - 1
        if latest:
            stats.update(contextPercent=min(1, telemetry["latestContextUsage"]["totalTokens"] /
                                            telemetry["latestContextWindow"]), peakContextPercent=peak)
        usage["todayUsedTokens"] = stats["todayTokens"]
        if usage.get("windowStart"):
            usage["windowUsedTokens"] = totals["window"]
            elapsed = usage["lastUpdatedAt"] - usage["windowStart"]
            if elapsed > 0 and not usage["isStale"]:
                rate = (1 - usage["percentRemaining"]) / elapsed
                stats["quotaPace"] = dict(percentPerHour=rate * 360000,
                                           willLastToReset=rate * (usage["resetAt"] - now) <= usage["percentRemaining"])
        telemetry.update(eventCount=totals["eventCount"], observedUsage=dict(totals))
        sessions.sort(key=lambda row: row["modifiedAt"], reverse=True)
        return dict(analytics=stats, telemetry=telemetry, sessions=sessions[:10],
                    counts=dict(chatCount=len(sessions), taskCount=totals["eventCount"]))
