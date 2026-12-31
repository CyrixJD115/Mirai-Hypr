"""A made-up computer for the pages about the computer itself: one stand-in for nmcli, pactl and all
the others, which answers as they do and remembers what it was told. `c = Computer(d)`, then `c["light"]`.
`c.slow("nmcli --ask", 3)` and `c.fail("pactl", "Connection refused")` go by how the command begins."""
import fcntl, json, os, sys, threading

BUDS, PAD, NEW = "AC:80:0A:11:22:33", "E4:17:D8:44:55:66", "00:1A:7D:DA:71:13"
STATE = {
    "slow": {}, "fail": {},
    "sink": "alsa_output.usb-Fox_DAC-00.analog-stereo", "source": "alsa_input.pci-0000_00_1f.3.mic",
    "sinks": [
        {"name": "alsa_output.usb-Fox_DAC-00.analog-stereo", "description": "Fox DAC Analog Stereo", "volume": 56, "mute": False, "port": "Headphones"},
        {"name": "alsa_output.pci-0000_01_00.1.hdmi-stereo", "description": "AD107 High Definition Audio Controller Digital Stereo (HDMI 2)", "volume": 40, "mute": True, "port": "HDMI / DisplayPort 2"}],
    "sources": [
        {"name": "alsa_input.pci-0000_00_1f.3.mic", "description": "Built-in Microphone", "volume": 85, "mute": False, "port": "Digital Microphone"},
        {"name": "alsa_output.usb-Fox_DAC-00.analog-stereo.monitor", "description": "Monitor of Fox DAC", "volume": 100, "mute": False, "port": ""}],
    "inputs": [
        {"index": 91, "app": "Firefox", "media": "Night drive through Osaka, four hours of rain and city lights", "volume": 100, "mute": False},
        {"index": 104, "app": "Spotify", "media": "Spotify", "volume": 72, "mute": False}],
    "radio": True, "wifi": True, "wires": [["enp3s0", "ethernet", "connected", "Wired connection 1"], ["wlan0", "wifi", "connected", "Foxhole"], ["lo", "loopback", "connected (externally)", "lo"]],
    "known": ["Foxhole", "Grandma's Wi-Fi"], "near": [
        ["Foxhole", 82, "WPA2 WPA3"], ["Foxhole", 41, "WPA2 WPA3"], ["Grandma's Wi-Fi", 58, "WPA2"], ["Café: guests", 71, ""], ["FRITZ!Box 7590 of the people upstairs who never sleep", 64, "WPA2"],
        ["Vodafone-5G", 47, "WPA3"], ["eduroam", 33, "WPA2 802.1X"], ["", 60, "WPA2"], ["DIRECT-7F-Printer", 12, "WPA2"]],
    "on": "Foxhole", "passwords": {"Vodafone-5G": "correct horse", "FRITZ!Box 7590 of the people upstairs who never sleep": "correct horse"},
    "tooth": True, "blue": True, "things": [
        {"id": BUDS, "name": "WH-1000XM5", "on": True, "paired": True, "battery": 70}, {"id": PAD, "name": "8BitDo Pro 2", "on": False, "paired": True, "battery": None}], "found": [{"id": NEW, "name": "Keychron K3", "on": False, "paired": False, "battery": None}],
    "profile": "balanced", "profiles": ["power-saver", "balanced", "performance"], "light": 64,
    "arch": ["linux 7.3.11.arch1-2 -> 7.3.12.arch1-1", "mesa 1:26.3.2-1 -> 1:26.3.3-1", "firefox 146.0-1 -> 146.0.1-1", "python-setuptools 1:80.9.0-1 -> 1:80.10.1-1"], "aur": ["voxtype-bin 1.1.0-1 -> 1.1.1-1"], "flat": ["Bottles\t61.2", "Freedesktop Platform\t25.08.14"],
    "openrgb": ["ASUS Aura Motherboard", "Logitech G502 HERO", "Corsair Vengeance RGB"], "colour": "",
    "voice": {"on": False, "whisper.model": "base.en", "whisper.language": "en", "engine": "whisper"}, "bytes": 40,
    "phones": [
        {"id": "1a2b3c4d5e6f", "name": "Pixel 9: Fox", "paired": True, "near": True, "charge": 68, "charging": True},
        {"id": "99aa88bb77cc", "name": "Galaxy Tab", "paired": False, "near": True, "charge": -1, "charging": False},
        {"id": "0f0e0d0c0b0a", "name": "Old phone in the drawer", "paired": True, "near": False, "charge": -1, "charging": False}],
}
NAMES = "nmcli bluetoothctl pactl powerprofilesctl brightnessctl busctl checkupdates yay flatpak openrgb voxtype kdeconnect-cli systemctl parec".split()


def inside(outer, inner):
    """What has a name within something else that has one, for `hand` and `say`."""
    return f'(i => {{ const f = i => {{ if (i.objectName === "{inner}") return i; for (const c of i.children) {{ const h = f(c); if (h) return h }} return null }}; return f(i) }})(hand.find("{outer}"))'
def clean(log): return all("SAID" in l for l in log.strip().splitlines())
def said(log): return [l.split("SAID ", 1)[1] for l in log.splitlines() if "SAID " in l]


class Computer:
    def __init__(self, desk, battery={"status": "Discharging", "capacity": 47, "energy_now": 28200000, "energy_full": 59900000, "energy_full_design": 70070000, "power_now": 14300000, "cycle_count": 69}, models=("base.en",), **state):
        self.at, self.desk = desk.tools / "computer.json", desk
        self.write(json.loads(json.dumps(STATE)) | state)
        for name in NAMES:
            (desk.tools / name).write_text(f"#!/bin/sh\nexec {sys.executable} -I {os.path.abspath(__file__)} {desk.tools} {name} \"$@\"\n"); (desk.tools / name).chmod(0o755)
        self.supply = desk.at / "supply"; self.battery(battery)
        desk.env["FURARCHY_POWER_SUPPLY"] = str(self.supply)
        self.models = desk.at / "home/.local/share/voxtype/models"; self.models.mkdir(parents=True, exist_ok=True)
        for m in models: (self.models / f"ggml-{m}.bin").touch()
    def battery(self, about):
        (self.supply / "BAT0").mkdir(parents=True, exist_ok=True)
        for f in (self.supply / "BAT0").iterdir(): f.unlink()
        for k, v in (about or {}).items(): (self.supply / "BAT0" / k).write_text(str(v))
        if not about: (self.supply / "BAT0").rmdir()
    def read(self): return json.loads(self.at.read_text())
    def write(self, state):
        new = self.at.with_suffix(".new"); new.write_text(json.dumps(state)); os.replace(new, self.at)
    def __getitem__(self, k): return self.read()[k]
    def __setitem__(self, k, v): self.write(self.read() | {k: v})
    def later(self, seconds, act): threading.Timer(seconds, act).start()
    def slow(self, what, seconds): self["slow"] = self["slow"] | {what: seconds}
    def fail(self, what, words): self["fail"] = self["fail"] | {what: words}
    def heals(self): self["fail"] = {}
    def without(self, *names):
        """Programs that are not installed. Then nothing of this computer's own is in PATH either, but for what a script needs."""
        for n in names: (self.desk.tools / n).unlink()
        for n in "sh env timeout date tar zstd sleep cat bash dbus-daemon kwin_wayland".split():
            at = self.desk.tools / n
            if not at.exists(): at.symlink_to(f"/usr/bin/{n}")
        self.desk.env["PATH"] = str(self.desk.tools)


# ---- the stand-in itself: python3 _computer.py TOOLS NAME ARGS… ----

def main(tools, name, *a):
    import pathlib, time
    said, at = " ".join([name, *a]), pathlib.Path(tools) / "computer.json"
    with open(pathlib.Path(tools) / f"{name}.log", "a") as log: log.write(" ".join(a) + "\n")
    s = json.loads(at.read_text())
    def pick(of): return next((v for k, v in s[of].items() if said.startswith(k)), None)
    if pick("slow"): time.sleep(pick("slow"))
    if pick("fail") is not None: print(pick("fail"), file=sys.stderr); return 1
    if name == "parec": return hum()
    if (name, *a[:1]) == ("voxtype", "setup"): return fetch(s, a[a.index("--model") + 1]) # takes long, and changes nothing here
    # stdin before the lock: a person may be slow.
    typed = sys.stdin.readline().rstrip("\n") if "--ask" in a else ""
    lock = open(pathlib.Path(tools) / "computer.lock", "w"); fcntl.flock(lock, fcntl.LOCK_EX)
    s = json.loads(at.read_text())
    code = globals()[name.replace("-", "_")](s, a, typed, pathlib.Path(tools))
    new = at.with_suffix(f".{os.getpid()}"); new.write_text(json.dumps(s)); os.replace(new, at)
    return code or 0

def wrong(words, code=1): print(words, file=sys.stderr); return code

def pactl(s, a, *_):
    if a[:2] == ("-f", "json"):
        if a[2] == "info": print(json.dumps({"server_name": "PulseAudio (on PipeWire 1.6.12)", "default_sink_name": s["sink"], "default_source_name": s["source"]})); return
        loud = lambda v: {c: {"value": v * 655, "value_percent": f"{v}%", "db": "0.00 dB"} for c in ("front-left", "front-right")}
        if a[3] == "sink-inputs": print(json.dumps([{"index": i["index"], "corked": i.get("paused", False), "mute": i["mute"], "volume": loud(i["volume"]), "properties": {"application.name": i["app"], "media.name": i["media"]}} for i in s["inputs"]])); return
        print(json.dumps([{"index": n, "name": d["name"], "description": d["description"], "mute": d["mute"], "volume": loud(d["volume"]), "ports": [{"name": "p", "description": d["port"]}], "active_port": "p", "properties": {}} for n, d in enumerate(s[a[3]])])); return
    what, id = a[0], a[1]
    if what.startswith("set-default"): s[what.rsplit("-", 1)[1]] = id; return
    of = "inputs" if "input" in what else "sources" if "source" in what else "sinks"
    one = next((d for d in s[of] if str(d.get("index", d.get("name"))) == id), None)
    if not one: return wrong("Failure: No such entity")
    if what.endswith("volume"): one["volume"] = int(a[2].rstrip("%"))
    else: one["mute"] = a[2] == "1"

def hum():
    """Half as loud as it can be, until nobody listens."""
    import time
    try:
        while True: sys.stdout.buffer.write(b"\x00\x40" * 320); sys.stdout.flush(); time.sleep(.04)
    except BrokenPipeError: os._exit(0)

def nmcli(s, a, typed, tools):
    esc = lambda t: str(t).replace("\\", "\\\\").replace(":", "\\:")
    row = lambda *c: print(":".join(map(esc, c)))
    def leave():
        s["on"] = ""
        for w in s["wires"]:
            if w[1] == "wifi": w[2:] = ["disconnected", ""]
    def enter(name):
        s["on"] = name
        for w in s["wires"]:
            if w[1] == "wifi": w[2:] = ["connected", name]
    if a[-2:] == ("connection", "show"):
        for k in s["known"]: row(k, "802-11-wireless")
        row("Wired connection 1", "802-3-ethernet")
    elif a[-1] == "device":
        for w in s["wires"]:
            if s["radio"] or w[1] != "wifi": row(*w)
    elif a[0] == "radio":
        if len(a) == 2: print("enabled" if s["wifi"] else "disabled")
        else:
            s["wifi"] = a[2] == "on"; (enter(s["known"][0]) if s["wifi"] else leave())
    elif "list" in a:
        for name, signal, lock in s["near"]: row("*" if name and name == s["on"] else " ", name, signal, lock)
    elif a[0] == "connection":
        name = a[3]
        if name not in s["known"]: return wrong(f"Error: unknown connection '{name}'.", 10)
        if a[1] == "up":
            if name in s.get("stale", []): return wrong("Error: Connection activation failed: Secrets were required, but not provided.", 4)
            enter(name)
        if a[1] == "down": leave()
        if a[1] == "delete": s["known"].remove(name)
    elif a[0] == "--ask":
        name = a[-1]
        with open(tools / "typed.log", "a") as f: f.write(f"{name}: {typed}\n")
        near = next((n for n in s["near"] if n[0] == name), None)
        if not near: return wrong(f"Error: No network with SSID '{name}' found.", 10)
        if name not in s["known"]: s["known"].append(name)
        if near[2] and typed != s["passwords"].get(name): return wrong("Error: Connection activation failed: Secrets were required, but not provided.", 4)
        enter(name); s["stale"] = [x for x in s.get("stale", []) if x != name]

def bluetoothctl(s, a, *_):
    if a[0] == "--timeout": a = a[2:]
    one = next((t for t in s["things"] if a[-1] == t["id"]), None)
    if a[0] == "show":
        if not s["tooth"]: return wrong("No default controller available")
        print(f"Controller 8C:B8:7E:00:00:01 (public)\n\tName: foxhole\n\tPowered: {'yes' if s['blue'] else 'no'}\n\tDiscoverable: no")
    elif a[0] == "devices":
        for t in s["things"]: print("Device", t["id"], t["name"])
    elif a[0] == "scan": s["things"] += [t for t in s["found"] if t["id"] not in [x["id"] for x in s["things"]]]
    elif a[0] == "power": s["blue"] = a[1] == "on"; [t.update(on=False) for t in s["things"] if not s["blue"]]
    elif not one: return wrong(f"Device {a[-1]} not available")
    elif a[0] == "info":
        yes = lambda b: "yes" if b else "no"
        print(f"Device {one['id']} (public)\n\tName: {one['name']}\n\tPaired: {yes(one['paired'])}\n\tTrusted: {yes(one['paired'])}\n\tConnected: {yes(one['on'])}")
        if one["on"] and one["battery"] is not None: print(f"\tBattery Percentage: 0x{one['battery']:02x} ({one['battery']})")
    elif a[0] == "pair": one["paired"] = True
    elif a[0] == "connect":
        if one["id"] in s.get("away", []): print("Attempting to connect to", one["id"]); return wrong("Failed to connect: org.bluez.Error.Failed br-connection-page-timeout")
        one["on"] = True
    elif a[0] == "disconnect": one["on"] = False

def busctl(s, a, *_):
    one = lambda t, v: print(json.dumps({"type": t, "data": v}, separators=(",", ":")))
    if "ActiveProfile" in a:
        if not s["profiles"]: return wrong("Failed to get property ActiveProfile: The name org.freedesktop.UPower.PowerProfiles was not provided by any .service files")
        one("s", s["profile"]); one("aa{sv}", [{"Profile": {"type": "s", "data": p}} for p in s["profiles"]]); return
    p = next((p for p in s["phones"] if f"/{p['id']}/" in " ".join(a)), None)
    if not p: return wrong("Failed to get property: Unknown object")
    one("b", p["charging"]) if a[-1] == "isCharging" else one("i", p["charge"])

def powerprofilesctl(s, a, *_):
    if a[0] == "set": s["profile"] = a[1]
    elif not s["profiles"]: return wrong("Failed to communicate with power-profiles-daemon")
    else: print("\n\n".join(f"{'*' if p == s['profile'] else ' '} {p}:\n    CpuDriver:\tintel_pstate" for p in reversed(s["profiles"])))

def brightnessctl(s, a, *_):
    if s["light"] is None: return wrong("Failed to read any devices of class 'backlight'.")
    if "set" in a: s["light"] = int(a[-1].rstrip("%"))
    else: print(f"intel_backlight,backlight,{s['light'] * 960},{s['light']}%,96000")

def checkupdates(s, *_): print("\n".join(s["arch"])); return 0 if s["arch"] else 2
def yay(s, *_): print("\n".join(s["aur"])); return 0 if s["aur"] else 1
def flatpak(s, *_): print("\n".join(s["flat"]))

def openrgb(s, a, *_):
    if "--list-devices" in a: print("\n".join(f"{i}: {n}\n  Type:           Motherboard\n  Zones: Main" for i, n in enumerate(s["openrgb"])))
    else: s["colour"] = a[-1]

def voxtype(s, a, *_):
    if a[1] == "get": print(s["voice"].get(a[2], ""))
    else: s["voice"][a[2]] = a[3]

def fetch(s, model):
    import pathlib, time
    for i in range(s["bytes"] + 1):
        print(json.dumps({"event": "progress", "model": model, "file": f"ggml-{model}.bin", "bytes": i * 1000000, "total": s["bytes"] * 1000000}), flush=True); time.sleep(.05)
    (pathlib.Path(os.environ["XDG_DATA_HOME"]) / f"voxtype/models/ggml-{model}.bin").touch()

def systemctl(s, a, *_):
    if "is-active" in a: print("active" if s["voice"]["on"] else "inactive"); return 0 if s["voice"]["on"] else 3
    if "--now" in a: s["voice"]["on"] = "enable" in a

def kdeconnect_cli(s, a, *_):
    if a[0] == "--list-devices":
        for p in s["phones"]: print(f"- {p['name']}: {p['id']} ({'paired' if p['paired'] else 'unpaired'} and {'reachable' if p['near'] else 'unreachable'})".replace("unpaired and reachable", "reachable"))
        print(len(s["phones"]), "devices found"); return
    p = next(p for p in s["phones"] if p["id"] == a[1])
    if a[2] == "--unpair": p["paired"] = False
    if a[2] == "--pair": p["asked"] = True

if __name__ == "__main__": sys.exit(main(*sys.argv[1:]))
