"""Read ZCode's local GLM accounting index without opening any chat transcripts."""
from collections import Counter
from contextlib import closing
from datetime import date, timedelta
from pathlib import Path
import sqlite3
import time


def _signature(path):
    info = path.stat()
    return info.st_ino, info.st_size, info.st_mtime_ns


def _summary(db, now):
    today = date.fromtimestamp(now)
    days = {today - timedelta(days=i): Counter() for i in reversed(range(30))}
    windows = {1: (Counter(), Counter()), 7: (Counter(), Counter()), 30: (Counter(), Counter())}
    first = int(time.mktime(min(days).timetuple())) * 1000
    end = now * 1000 + 999
    models, totals = Counter(), Counter()
    seen, sessions, telemetry = set(), [], {}
    chats = 0
    if db is not None:
        # The desktop task index uses these same IDs. Omit subagents and titles
        # copied verbatim from the user's first prompt.
        for ident, directory, title, modified, chats in db.execute("""
            SELECT s.id, s.directory,
                   CASE WHEN s.title_source IN ('generated', 'custom') THEN s.title END,
                   s.time_updated, count(*) OVER ()
            FROM session s
            WHERE s.task_type IN ('interactive', 'fork') AND s.time_archived IS NULL
              AND s.time_deleted IS NULL AND EXISTS (
                  SELECT 1 FROM model_usage m WHERE m.session_id = s.id AND m.model_id LIKE 'glm-%')
            ORDER BY s.time_updated DESC LIMIT 10
        """):
            project = Path(directory or "").name or "ZCode"
            sessions.append(dict(id=ident, projectName=project, title=(title or project)[:110],
                                 modifiedAt=modified // 1000))

        # Context reflects the most recent primary request. Background jobs
        # and subagents still contribute to the totals below.
        last = db.execute("""
            SELECT model_id, computed_total_tokens FROM model_usage
            WHERE query_source = 'main_turn' AND model_id LIKE 'glm-%'
              AND computed_total_tokens > 0 AND started_at <= ?
            ORDER BY started_at DESC LIMIT 1
        """, (end,)).fetchone()
        if last:
            telemetry.update(currentModel=last[0], latestContextUsage=dict(totalTokens=last[1]))

        # One turn can issue many requests across models or hours. Attribute a
        # turn once, keeping each request's tokens in its actual local hour.
        rows = db.execute("""
            SELECT strftime('%Y-%m-%dT%H', m.started_at / 1000, 'unixepoch', 'localtime') AS bucket,
                   m.session_id, m.turn_id, s.directory, m.model_id, m.variant,
                   sum(m.input_tokens), sum(m.cache_read_input_tokens), sum(m.output_tokens),
                   sum(m.reasoning_tokens), sum(m.computed_total_tokens)
            FROM model_usage m LEFT JOIN session s ON s.id = m.session_id
            WHERE m.started_at BETWEEN ? AND ? AND m.model_id LIKE 'glm-%'
              AND m.computed_total_tokens > 0
            GROUP BY bucket, m.session_id, m.turn_id, m.model_id, m.variant
            ORDER BY min(m.started_at)
        """, (first, end))
        for bucket, sid, turn, directory, model, effort, inputs, cached, outputs, reasoning, total in rows:
            day, hour = date.fromisoformat(bucket[:10]), int(bucket[11:])
            project = Path(directory or "").name or "ZCode"
            count = int(turn is not None and (sid, turn) not in seen)
            if count:
                seen.add((sid, turn))
            days[day].update(tokens=total, eventCount=count)
            # ZCode already includes cache reads in input and reasoning in output.
            totals.update(inputTokens=inputs or 0, cachedInputTokens=cached or 0,
                          outputTokens=outputs or 0, reasoningOutputTokens=reasoning or 0,
                          totalTokens=total, eventCount=count)
            models[model, effort or ""] += total
            for length, (projects, hours) in windows.items():
                if (today - day).days < length:
                    projects[project, "tokens"] += total
                    projects[project, "count"] += count
                    hours[hour, "tokens"] += total
                    hours[hour, "count"] += count

    daily = [dict(dayKey=d.isoformat(), tokens=c["tokens"], eventCount=c["eventCount"]) for d, c in days.items()]
    stats = dict(daily=daily, windows={}, burnPerMinute=0, models=[
        dict(model=m, reasoningEffort=e, tokens=n) for (m, e), n in models.most_common()])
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
    telemetry.update(eventCount=totals["eventCount"], observedUsage=dict(totals))
    return dict(analytics=stats, telemetry=telemetry, sessions=sessions,
                counts=dict(chatCount=chats, taskCount=len(seen)))


class Activity:
    def __init__(self, root: Path):
        self.path = root / "cli/db/db.sqlite"
        self.wal = self.path.with_name(self.path.name + "-wal")
        self.key = self.clock_key = None

    def snapshot(self, now: int, window_start=None):
        usage = {}
        try:
            wal = _signature(self.wal) if self.wal.exists() else None
            key = (_signature(self.path), wal, date.fromtimestamp(now))
            clock_key = (key, now // 60, window_start)
            if self.clock_key != clock_key:
                # Without a live WAL, SQLite can create sidecars even in read-only mode.
                uri = self.path.as_uri() + ("?mode=ro" if wal else "?mode=ro&immutable=1")
                with closing(sqlite3.connect(uri, uri=True, timeout=0.1)) as db:
                    db.execute("PRAGMA trusted_schema = OFF")
                    db.execute("BEGIN")
                    if key != self.key:
                        self.summary = _summary(db, now)
                        self.key = key
                    # Only this indexed range needs refreshing when time advances.
                    hour = now - 3600
                    self.hour_tokens, self.window_tokens = db.execute("""
                        SELECT coalesce(sum(CASE WHEN started_at >= ? THEN computed_total_tokens END), 0),
                               coalesce(sum(CASE WHEN started_at >= ? THEN computed_total_tokens END), 0)
                        FROM model_usage WHERE started_at BETWEEN ? AND ? AND model_id LIKE 'glm-%'
                    """, (hour * 1000, (window_start or now) * 1000,
                          min(hour, window_start or now) * 1000, now * 1000 + 999)).fetchone()
                    self.clock_key = clock_key
            result = self.summary.copy()
            result["analytics"] = dict(result["analytics"], burnPerMinute=self.hour_tokens / 60)
            if window_start:
                usage["windowUsedTokens"] = self.window_tokens
        except (OSError, sqlite3.Error, ValueError, TypeError):
            result = _summary(None, now)
        usage["todayUsedTokens"] = result["analytics"]["todayTokens"]
        result["usage"] = usage
        return result
