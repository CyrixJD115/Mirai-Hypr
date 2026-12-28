"""The installed provider registry is authoritative. Resolve the local copy when offline."""
import json
import os
from pathlib import Path
import re
import tempfile


def read(path):
    try:
        data = json.loads(path.read_bytes())
        if isinstance(data, dict):
            return data
    except (OSError, ValueError):
        pass
    return {}


def provider(root):
    prefs = read(root / "v2/setting.json")
    family = prefs.get("providerFamilyDomain")
    choices = prefs.get("providerFamilyConnectionSelections")
    if not isinstance(choices, dict) or family not in ("zai", "bigmodel"):
        return ""
    selected = choices.get(family)
    kind = selected.get("kind") if isinstance(selected, dict) else None
    if kind in ("individual-coding-plan", "team-coding-plan", "start-plan"):
        return f"account:{family}-{kind}"
    return ""


def builtin(root):
    folder = root / "v2/runtime/provider"

    def version(path):
        return tuple(map(int, re.findall(r'\d+', path.parents[1].name))), path.stat().st_mtime_ns

    for path in sorted(folder.glob("*/*/endpoint-*/zcode-builtin.json"), key=version, reverse=True):
        data = read(path).get("config")
        if isinstance(data, dict) and "providerConfigRules" in data:
            return data
    return {}


def model(name, efforts, context):
    if not isinstance(name, str) or not re.fullmatch(r"(?i)glm[-.\w]+", name):
        return None
    levels = [s for s in efforts or [] if isinstance(s, str) and re.fullmatch(r"[\w-]+", s)]
    return dict(id=name, efforts=levels, context=context if type(context) is int and context > 0 else None)


def cached_models(catalog, personal, plan):
    config = {}
    for data in (catalog, personal):
        for entry in data.get("providerConfigRules", {}).get("providerRules", []):
            if entry.get("providerId") == plan:
                config.update(entry.get("config", {}))
    if config.get("visibility") == "hidden" or config.get("enabled") is False:
        return []
    ids = list(dict.fromkeys(config.get("builtinModelIds", []) + config.get("personalModelIds", [])))
    rules = catalog.get("modelConfigRules", {})
    overrides = personal.get("modelConfigRules", {})
    exact = (rules.get("builtinProviderModelRules", []) + overrides.get("providerModelRules", [])
             + overrides.get("manualProviderModelRules", []))
    result = []
    for name in config.get("modelOrder", []) + [n for n in ids if n not in config.get("modelOrder", [])]:
        if name not in ids or not model(name, [], None):
            continue
        # The base GLM rules precede more specific context and effort overrides.
        matches = []
        for rule in rules.get("modelRules", []):
            try:
                if re.fullmatch(rule["modelMatch"], name, re.IGNORECASE):
                    matches.append(rule)
            except re.error:
                continue
        matches.extend(x for x in exact if x.get("providerId") == plan and x.get("modelId") == name)
        enabled, context, efforts = True, None, []
        for entry in matches:
            opts = entry.get("config", {})
            enabled = opts.get("enabled", enabled)
            context = opts.get("properties", {}).get("contextWindow", context)
            efforts = opts.get("optionSpecs", {}).get("reasoningLevel", {}).get("values", efforts)
        if enabled:
            result.append(model(name, efforts, context))
    return result


def picker(root, plan, live):
    personal = read(root / "v2/provider_config.json").get("config", {})
    if live.get("provider") == plan and isinstance(live.get("models"), list):
        choices = [model(row.get("id"), row.get("efforts"), row.get("context")) for row in live["models"]]
        choices = [m for m in choices if m]
        source = "ZCode"
    else:
        choices = cached_models(builtin(root), personal, plan) if plan else []
        source = "Local catalog"
    saved = personal.get("defaultModelSelection") or {}
    settings = None
    if choices:
        selected = next((m for m in choices if saved.get("providerId") == plan
                         and saved.get("modelId") == m["id"]), choices[0])
        effort = (saved.get("options") or {}).get("reasoningLevel")
        explicit = (saved.get("providerId") == plan and saved.get("modelId") == selected["id"]
                    and effort in selected["efforts"])
        if not explicit:
            selected = choices[0]
            effort = selected["efforts"][-1] if selected["efforts"] else ""
        settings = dict(model=selected["id"], shortModelName=selected["id"], reasoningEffort=effort,
                        reasoningLabel=effort.capitalize(), explicit=explicit)
    return dict(availableModels=choices, catalogSource=source, modelSettings=settings, providerId=plan)


def save(root, request, live):
    plan = provider(root)
    target = root / "v2/provider_config.json"
    if target.is_symlink():
        raise ValueError("Edit linked settings directly in ZCode.")
    before = target.read_bytes() if target.exists() else None
    data = json.loads(before) if before is not None else {
        "schemaVersion": 1, "config": {"providerConfigRules": {"providerRules": []},
                                     "modelConfigRules": {"providerModelRules": [], "manualProviderModelRules": []}}}
    if data.get("schemaVersion") != 1 or not isinstance(data.get("config"), dict):
        raise ValueError("Unsupported ZCode settings format. No changes made.")
    options = picker(root, plan, live)
    choice = next((m for m in options["availableModels"] if m["id"] == request["model"]), None)
    if (not plan or request.get("provider") != plan or (live and live.get("provider") != plan)
            or not choice or request["effort"] not in choice["efforts"]):
        raise ValueError("The plan, model or effort changed. Refresh and try again.")
    data["config"]["defaultModelSelection"] = dict(providerId=plan, modelId=choice["id"],
                                                   options=dict(reasoningLevel=request["effort"]))
    with tempfile.NamedTemporaryFile(mode="w", dir=target.parent, delete=False) as out:
        tmp = Path(out.name)
        try:
            json.dump(data, out, ensure_ascii=False, indent=2, allow_nan=False)
            out.write("\n")
            out.flush()
            os.fsync(out.fileno())
            if (target.is_symlink() or (target.read_bytes() if target.exists() else None) != before
                    or provider(root) != plan):
                raise ValueError("ZCode settings changed. Refresh and try again.")
            tmp.replace(target)
        finally:
            tmp.unlink(missing_ok=True)
