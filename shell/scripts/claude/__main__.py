"""One local, line-delimited JSON connection to the Mirai shell."""
import json
import math
import os
from pathlib import Path
import shutil
import signal
import subprocess
import sys
import time

from activity import Activity, SESSION, session_paths, timestamp
from models import PROFILE, choice, picker, read_object, save, settings
from refresh import refresh

WINDOWS = {
    "five_hour": ("5 hours", 5 * 3600),
    "seven_day": ("Weekly", 7 * 86400),
    "seven_day_opus": ("Weekly Opus", 7 * 86400),
    "seven_day_sonnet": ("Weekly Sonnet", 7 * 86400),
    "seven_day_oauth_apps": ("Weekly apps", 7 * 86400),
}


def allowance(profile, now):
    account = profile.get("oauthAccount") or {}
    result = dict(source="Claude Code local activity", limits=[], isStale=False)
    cache = profile.get("cachedUsageUtilization") or {}
    if cache.get("accountUuid") and cache["accountUuid"] != account.get("accountUuid"):
        return result
    plan = account.get("organizationType") or ""
    if plan.startswith("claude_"):
        result["planType"] = plan.removeprefix("claude_").replace("_", " ")
    at = int(cache.get("fetchedAtMs") or 0) // 1000
    if not at:
        return result
    data = cache.get("utilization") or {}
    result.update(lastUpdatedAt=at, source="Claude Code · cached /usage")
    idle = []
    for key, (name, duration) in WINDOWS.items():
        window = data.get(key) or {}
        percent = window.get("utilization_precise")
        if percent is None:
            percent = window.get("utilization")
        reset = timestamp(window.get("resets_at"))
        if key == "five_hour" and percent == 0 and not window.get("resets_at") and now - at <= 900:
            idle.append(dict(name="5 hours · idle", percentRemaining=1))
        if not isinstance(percent, (float, int)) or not math.isfinite(percent) or reset <= now:
            continue
        remaining = max(0, min(1, 1 - percent / 100))
        if not result["limits"]:
            result.update(percentRemaining=remaining, resetAt=reset, windowStart=reset - duration,
                          isStale=now - at > 900)
        result["limits"].append(dict(name=name, percentRemaining=remaining, resetAt=reset))
    result["limits"].extend(idle)
    return result


def snapshot(index):
    now = int(time.time())
    profile = read_object(PROFILE)
    usage = allowance(profile, now)
    try:
        prefs, _ = settings()
        models = picker(profile, prefs)
    except ValueError as error:
        models = dict(availableModels=[], catalogSource="Unavailable")
        usage["warning"] = str(error)
    data = index.snapshot(now, models["availableModels"], usage)
    data.update(models, usage=usage, installed=bool(shutil.which("claude")))
    data["analytics"]["sourceStatuses"] = [
        dict(title="Model picker", state=models["catalogSource"],
             detail=f"{len(models['availableModels'])} models from Claude Code. Refresh after using /model."),
        dict(title="Plan limits", state="Cached" if usage["limits"] else "Unavailable",
             detail="Press R to update limits with Claude Code. Expired windows are hidden."),
        dict(title="Local activity", state="Ready",
             detail="30 days of recorded responses, including cache reads, cache writes and subagents. "
                    "Branches and streamed blocks with the same message ID count once."),
    ]
    return data


def find_session(session_id):
    if SESSION.fullmatch(session_id):
        for path in session_paths():
            if path.stem == session_id:
                return path
    raise ValueError("This local Claude session is no longer available.")


def transcript(session_id):
    # Display only user and assistant text in a read-only pager. No tool
    # payloads, thinking blocks, terminal escapes or intermediate files.
    with find_session(session_id).open("rb") as stream, subprocess.Popen(
            ["less", "-I"], stdin=subprocess.PIPE, text=True,
            env={**os.environ, "LESSSECURE": "1", "LESS": ""}) as pager:
        for line in stream:
            try:
                row = json.loads(line)
            except ValueError:
                continue
            if row.get("type") not in ("user", "assistant") or row.get("isMeta"):
                continue
            content = (row.get("message") or {}).get("content")
            if isinstance(content, list):
                content = "\n".join(block.get("text", "") for block in content if block.get("type") == "text")
            if content:
                plain = "".join(c for c in content if c.isprintable() or c in "\n\t")
                pager.stdin.write(f"{row['type'].upper()}\n{plain}\n\n")


def launch(index, request):
    mode = request["mode"]
    cwd = Path.home()
    args = ["claude"]
    if mode == "max":
        model = choice(picker(read_object(PROFILE), settings()[0]), request)
        if not model["supportsMax"]:
            raise ValueError("This model does not support Max.")
        args += ["--model", request["model"] or model["id"], "--effort", "max"]
    elif mode == "usage":
        args.append("/usage")
    elif mode in ("resume", "transcript"):
        session = request["sessionId"]
        path = find_session(session)
        if mode == "transcript":
            args = [sys.executable, "-I", "-B", str(Path(__file__).parent), "read", session]
        else:
            doc = index.files.get(path)
            if not doc or not os.path.isabs(doc.cwd) or not Path(doc.cwd).is_dir():
                raise ValueError("This chat's working directory is unavailable.")
            cwd = Path(doc.cwd)
            args += ["--resume", session]
    elif mode != "new":
        raise ValueError("Unknown session action.")
    if not shutil.which(args[0]) or not shutil.which("konsole"):
        raise ValueError("Install Claude Code and Konsole to launch sessions.")
    subprocess.Popen(["konsole", "--workdir", str(cwd), "-e", *args], start_new_session=True,
                     stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


def emit(**reply):
    print(json.dumps(reply, allow_nan=False, separators=(",", ":")), flush=True)


def serve():
    index = Activity()
    cold = True
    for line in sys.stdin:
        op = ""
        try:
            request = json.loads(line)
            op = request["op"]
            if op == "open":
                launch(index, request)
                emit(op=op, ok=True)
                continue
            warning = ""
            if op == "save":
                save(request)
            elif op == "refresh":
                if not refresh():
                    warning = "No new reading. Open /usage to check your Claude sign-in."
            elif op != "snapshot":
                raise ValueError("Unknown request.")
            if cold:
                initial = snapshot(index)
                initial["indexing"] = True
                initial["usage"].pop("todayUsedTokens", None)
                initial["usage"].pop("windowUsedTokens", None)
                emit(op="initial", data=initial)
                cold = False
            index.refresh()
            emit(op=op, ok=not warning, error=warning, data=snapshot(index))
        except (OSError, ValueError, TypeError, KeyError, AttributeError, OverflowError) as error:
            message = str(error) if type(error) is ValueError else "Could not read or update Claude Code data."
            emit(op=op, ok=False, error=message)


if __name__ == "__main__":
    if len(sys.argv) == 3 and sys.argv[1] == "read":
        try:
            transcript(sys.argv[2])
        except BrokenPipeError:
            pass
    else:
        # Unwind an in-progress manual refresh if the shell closes or locks.
        signal.signal(signal.SIGTERM, lambda *_: sys.exit(0))
        serve()
