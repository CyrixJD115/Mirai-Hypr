"""Read Claude Code's own picker and edit only the user's new-session defaults."""
import json
import os
from pathlib import Path
import re
import tempfile

CONFIG = Path(os.environ.get("CLAUDE_CONFIG_DIR") or Path.home() / ".claude").expanduser()
PROFILE = CONFIG / ".claude.json" if os.environ.get("CLAUDE_CONFIG_DIR") else CONFIG.parent / ".claude.json"
SETTINGS = CONFIG / "settings.json"
LEVELS = ("low", "medium", "high", "xhigh", "max")


def read_object(path):
    try:
        value = json.loads(path.read_bytes())
        return value if isinstance(value, dict) else {}
    except (OSError, ValueError):
        return {}


def catalog(profile):
    # The account-specific CC surface already includes access restrictions.
    # Never pick another organization's catalog just because it is newer.
    folder = CONFIG / "cache" / "model-catalog"
    org = (profile.get("oauthAccount") or {}).get("organizationUuid")
    files = [p for p in folder.glob("*-cc.json") if not org or p.name.startswith(org + "-")]
    for path in sorted(files, key=lambda p: p.stat().st_mtime, reverse=True):
        data = read_object(path).get("catalog") or {}
        if data.get("config", {}).get("models"):
            return data["config"], data.get("state") or {}, "Account catalog"
    for path in sorted(folder.glob("published-*.json"), key=lambda p: p.stat().st_mtime, reverse=True):
        surface = read_object(path).get("document", {}).get("surfaces", {}).get("cc", {})
        for config in surface.get("model_selector_config", []):
            if config.get("models"):
                return config, {}, "Published catalog"
    return {}, {}, "Local settings"


def canonical(model):
    return re.sub(r"-\d{8}$", "", re.sub(r"\[(1m|200k)\]$", "", model))


def settings():
    try:
        raw = SETTINGS.read_bytes()
        value = json.loads(raw)
        if not isinstance(value, dict) or not isinstance(value.get("modelSettings", {}), dict):
            raise ValueError
        return value, raw
    except FileNotFoundError:
        return {}, None
    except (OSError, ValueError):
        raise ValueError("Cannot read Claude settings.json. Check the JSON and permissions.")


def permitted(model, family, policy, allow):
    if family in policy.get("deniedModels", []) or model in policy.get("deniedModels", []):
        return False
    if not isinstance(allow, list):
        return True
    # A pinned version of a family narrows a family-wide allowlist entry.
    pins = [x for x in allow if x.startswith(f"claude-{family}-")]
    if not pins and family in allow:
        return True
    if policy.get("availableModelsMatch") == "exact":
        return model in allow
    return any(model.startswith(value) for value in allow)


def picker(profile, prefs):
    config, state, source = catalog(profile)
    models = config.get("models", [])
    aliases = config.get("provider_alias_targets", {})
    saved = prefs.get("modelSettings", {})
    env = {**os.environ, **(prefs.get("env") or {})}
    provider = next((key for key in ("bedrock", "vertex", "foundry")
                     if env.get("CLAUDE_CODE_USE_" + key.upper()) == "1"), "firstParty")
    targets = {}
    for alias, info in aliases.items():
        target = info.get("per_provider", {}).get(provider, info.get("default"))
        targets[alias] = env.get("ANTHROPIC_DEFAULT_" + alias.upper() + "_MODEL", target)
    selected = prefs.get("model") or ""
    active = selected or state.get("model") or ""
    resolved = targets.get(canonical(active), active)
    policy = read_object(Path("/etc/claude-code/managed-settings.json"))
    allow = policy.get("availableModels", prefs.get("availableModels"))
    choices = []
    seen = set()
    for model in models:
        model_id = model.get("id")
        if not model_id or model_id in seen or model.get("disabled"):
            continue
        seen.add(model_id)
        runtime = model.get("runtime") or {}
        key = canonical(model_id)
        name = model.get("name") or model_id
        family = runtime.get("family") or model.get("short_name") or name.split()[0]
        alias = next((a for a, target in targets.items() if canonical(target or "") == key), "")
        if not permitted(model_id, family, policy, allow):
            continue
        per_model = saved.get(key) or {}
        levels = runtime.get("effort_levels")
        options = [o["id"] for o in (model.get("thinking") or {}).get("effort_options", [])]
        supported = [e for e in LEVELS if e in (levels if levels is not None else options)
                     and (not options or e in options)]
        managed = policy.get("modelSettings", {}).get(key, {})
        for cap in (per_model.get("maxEffortLevel") or prefs.get("maxEffortLevel"),
                    managed.get("maxEffortLevel") or policy.get("maxEffortLevel")):
            if cap in LEVELS:
                supported = [e for e in supported if LEVELS.index(e) <= LEVELS.index(cap)]
        efforts = [e for e in supported if e != "max"]
        default = runtime.get("default_effort") or ""
        if default and default not in efforts:
            default = efforts[-1] if efforts else ""
        choices.append(dict(id=model_id, key=key, displayName=name, family=family, alias=alias,
                            efforts=efforts, supportsMax="max" in supported,
                            defaultEffort=default,
                            savedEffort=per_model.get("effortLevel") or "",
                            context=runtime.get("max_input_tokens")))
    if not models:
        # No catalog yet. Never advertise guessed versions or efforts.
        for key in dict.fromkeys([active, *saved]):
            if not key or not isinstance(key, str) or not re.fullmatch(r"[\w.:-]+", key):
                continue
            family = key.split("-")[1] if key.startswith("claude-") else key
            if permitted(key, family, policy, allow):
                choices.append(dict(id=key, key=key, displayName=key, alias="", family=family,
                                    efforts=[], supportsMax=False,
                                    savedEffort=(saved.get(key) or {}).get("effortLevel", ""), defaultEffort=""))
    current = next((m for m in choices if m["key"] == canonical(resolved)), None)
    name = current["displayName"] if current else active or "Default"
    effort = current["savedEffort"] if current else ""
    effective = effort or (current or {}).get("defaultEffort", "")
    overrides = [key for key in ("ANTHROPIC_MODEL", "CLAUDE_CODE_EFFORT_LEVEL") if env.get(key)]
    return dict(availableModels=choices, catalogSource=source,
                modelSettings=dict(model=selected, resolvedModel=(current or {}).get("id", resolved),
                                   shortModelName=name, reasoningEffort=effort,
                                   reasoningLabel="Extra" if effective == "xhigh" else effective.capitalize(), overrides=overrides))


def choice(data, request):
    model = request["model"]
    entry = next((m for m in data["availableModels"] if m["id"] == request["id"]), None)
    if not entry or not (model == entry["id"] or (model and model == entry["alias"])
                         or (model == data["modelSettings"]["model"]
                             and entry["id"] == data["modelSettings"]["resolvedModel"])):
        raise ValueError("The Claude catalog changed. Refresh and choose a model again.")
    return entry


def save(request):
    prefs, original = settings()
    data = picker(read_object(PROFILE), prefs)
    entry = choice(data, request)
    level = request["effort"]
    if level and level not in entry["efforts"]:
        raise ValueError("This effort cannot be saved for that model.")
    if request["model"]:
        prefs["model"] = request["model"]
    else:
        prefs.pop("model", None)
    if entry["efforts"]:
        overrides = prefs.setdefault("modelSettings", {})
        fields = overrides.setdefault(entry["key"], {})
        if level:
            fields["effortLevel"] = level
        else:
            fields.pop("effortLevel", None)
            if not fields:
                del overrides[entry["key"]]
            if not overrides:
                del prefs["modelSettings"]
    CONFIG.mkdir(mode=0o700, parents=True, exist_ok=True)
    # Follow an existing settings symlink without replacing the link itself.
    target = SETTINGS.resolve()
    with tempfile.NamedTemporaryFile("w", prefix=".claude-", dir=target.parent, delete=False) as tmp:
        path = Path(tmp.name)
        try:
            json.dump(prefs, tmp, ensure_ascii=False, indent=2, allow_nan=False)
            tmp.write("\n")
            tmp.flush()
            os.fsync(tmp.fileno())
            if settings()[1] != original:
                raise ValueError("Settings changed during Save. Refresh and try again.")
            if original is not None:
                path.chmod(target.stat().st_mode & 0o777)
            os.replace(path, target)
        finally:
            path.unlink(missing_ok=True)
