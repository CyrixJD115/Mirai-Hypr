#!/usr/bin/env python3
"""Takes the sounds of an Opera GX mod for your own use: import-gx.py FOLDER
with manifest.json and the files it names (any format ffmpeg reads). They go to
~/.local/share/furarchy/sounds/NAME and show up in Den. They belong to whoever made
the mod: do not pass them on."""
import json, re, subprocess, sys
from pathlib import Path

at = Path(sys.argv[1]).resolve()
payload = json.loads((at / "manifest.json").read_text())["mod"]["payload"]
name = re.sub(r"[^a-z0-9]+", "-", (payload.get("browser_sounds") or payload["background_music"])[0]["name"].lower()).strip("-") or "gx"
to = Path.home() / ".local/share/furarchy/sounds" / name
to.mkdir(parents=True, exist_ok=True)
sounds = (payload.get("browser_sounds") or [{"sounds": {}}])[0]["sounds"]
OURS = {"open": "TAB_INSERT", "close": "TAB_CLOSE", "panel-open": "TAB_INSERT", "panel-close": "TAB_CLOSE", "menu-open": "TAB_SLASH", "menu-close": "FEATURE_SWITCH_OFF", "press": "CLICK", "on": "FEATURE_SWITCH_ON", "off": "FEATURE_SWITCH_OFF",
        "hover": "HOVER", "workspace": "HOVER_UP", "note": "LIMITER_ON", "alarm": "LIMITER_OFF", "plug": "LIMITER_ON", "unplug": "LIMITER_OFF", "lock": "TAB_CLOSE", "unlock": "TAB_INSERT", "start": "LEVEL_UPGRADE"}

def find(file):
    """The file, however the download named it."""
    want = file.rsplit(".", 1)[0]
    for f in at.rglob("*"):
        inside = str(f.relative_to(at)).rsplit(".", 1)[0]
        if f.is_file() and inside in (want, want.replace("/", "-")): return f

def loudest(source):
    said = subprocess.run(["ffmpeg", "-hide_banner", "-i", str(source), "-t", "4", "-af", "volumedetect", "-f", "null", "-"], capture_output=True, text=True).stderr
    return float(re.search(r"max_volume: (-?[\d.]+)", said)[1])

def convert(source, target, more=(), peak=None):
    """`peak`: as loud as this at its loudest, in dB; mods differ a lot."""
    if peak is not None: more = [*more, "-af", f"volume={peak - loudest(source):.1f}dB"]
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", str(source), *more, "-ar", "48000", "-ac", "2", "-c:a", "pcm_s16le", str(target)], check=True)

done = 0
for ours, theirs in OURS.items():
    source = find(sounds.get(theirs, [""])[0]) if sounds.get(theirs) else None
    if source: convert(source, to / f"{ours}.wav", ["-t", "4"], {"hover": -16, "press": -9, "menu-open": -7, "menu-close": -7, "workspace": -9}.get(ours, -4)); done += 1
for i, track in enumerate((payload.get("background_music") or [{"tracks": []}])[0]["tracks"][:3], 1):
    source = find(track)
    if source: convert(source, to / f"layer{i}.wav"); done += 1
print(f"{name}: {done} sounds in {to}")
