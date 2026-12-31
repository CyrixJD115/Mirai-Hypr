#!/usr/bin/env python3
"""Records shortcuts with real key presses in a real Hyprland, which is on a German
keyboard and shows nothing, and presses them again: Hyprland must be silent
while they are recorded, and know them by the names they got.
usage: tests/recording.py PROGRAM OUT"""
import json, os, pathlib, struct, subprocess, sys, time
sys.path.insert(0, os.path.dirname(__file__))
from desk import Desk
from measure import Mouse

program, out = pathlib.Path(sys.argv[1]).resolve(), pathlib.Path(sys.argv[2]).resolve()
SHIFT, SUPER, CTRL = 42, 125, 29
# What is pressed, by place, and the name that it must get.
KEYS = [([SUPER, SHIFT], 43, "SUPER + SHIFT + numbersign"), ([SUPER], 21, "SUPER + Z"), ([SUPER, SHIFT], 2, "SUPER + SHIFT + 1"), ([CTRL], 79, "CTRL + KP_End"), ([], 99, "Print"), ([], 115, "XF86AudioRaiseVolume"), ([SUPER], 39, "SUPER + odiaeresis"), ([SUPER], 28, "SUPER + Return")]
bad = 0
def check(what, good, more=""):
    global bad
    bad += not good
    print("ok  " if good else "BAD ", what, "" if good else more)

with Desk(out) as d:
    ran = out / "ran"
    d.config.joinpath("hyprland.json").write_text(json.dumps({"binds": [{"keys": "SUPER + E", "name": "Files", "group": "Apps", "do": "run", "command": f"echo >>{ran}"}]}))
    lua = out / "hyprland.lua"
    lua.write_text('hl.monitor({ output = "", mode = "1280x800@60", position = "0x0", scale = 1 })\nhl.config({ misc = { disable_hyprland_logo = true }, input = { kb_layout = "de" } })\npcall(dofile, os.getenv("XDG_CONFIG_HOME") .. "/hypr/den.lua")\n')
    d.screen(1300, 900)
    (d.run_dir / "hypr/test/.socket.sock").unlink()
    hypr = subprocess.Popen(["Hyprland", "--config", str(lua)], env=d.env | {"HYPRLAND_INSTANCE_SIGNATURE": "", "HYPRLAND_NO_SD_VARS": "1"}, stdout=open(out / "hyprland.log", "w"), stderr=subprocess.STDOUT)
    d.own.insert(0, hypr)
    for _ in range(150):
        mine = [p.parent.name for p in (d.run_dir / "hypr").glob("*/.socket.sock")]
        shown = [p.name for p in d.run_dir.glob("wayland-*") if not p.name.endswith(".lock")]
        if mine and shown: break
        time.sleep(.1)
    env = d.env | {"HYPRLAND_INSTANCE_SIGNATURE": mine[0], "WAYLAND_DISPLAY": shown[0]}
    def ask(*words): return subprocess.run(["hyprctl", *words], env=env, capture_output=True, text=True).stdout
    keys = Mouse(d.run_dir / "wl")
    def press(mods, key):
        for c in [*mods, key]: keys.send(4, 10, struct.pack("<II", c, 1)); time.sleep(.03)
        for c in [key, *mods[::-1]]: keys.send(4, 10, struct.pack("<II", c, 0)); time.sleep(.03)
    def times(): return ran.read_text().count("\n") if ran.exists() else 0
    def now(): return json.loads((d.config / "hyprland.json").read_text())["binds"][0]["keys"]
    def until(f, s=8):
        for _ in range(int(s * 20)):
            if f(): return True
            time.sleep(.05)
        return False

    note = out / "say"; note.mkdir(exist_ok=True)
    def record(i, mods, key):
        """The window, new keys for the only shortcut, and the window is gone."""
        # Once it has the focus, and once something was heard. `charge` is not used on this page.
        steps = ['if (root.active && !root.charge) { root.charge = 1; hand.tap("change Files") } else if (hand.find("heard")) hand.find("keep keys").clicked()'] * 18
        p = subprocess.Popen([str(program), "Shortcuts"], env=env | {"RT_SCRIPT": "\n".join(steps), "RT_STEP": "500", "RT_WAIT": "1500", "RT_SHOT": str(note / f"{i}.png")}, stderr=open(note / f"{i}.log", "a"))
        silent = until(lambda: ask("submap").strip() == "den_record")
        time.sleep(.2)
        press(mods, key)
        back = until(lambda: ask("submap").strip() == "default", 2)
        p.wait()
        return silent and back
    # Until the first change there is no file for Hyprland.
    record("first", [SUPER], 33)
    last = [SUPER], 33
    for i, (mods, key, name) in enumerate(KEYS):
        before = times()
        silent = record(i, *last)         # what it has until now is heard, and does nothing
        quiet = times() == before
        silent = record(i, mods, key) and silent
        press(mods, key)
        works = until(lambda: times() == before + 1, 3)
        check(name, silent and quiet and now() == name and works, f"silent {silent}, quiet {quiet}, named {now()}, works {works} {(note / f'{i}.log').read_text()}")
        last = mods, key
    # Nobody presses anything, and the window loses the focus.
    p = subprocess.Popen([str(program), "Shortcuts"], env=env | {"RT_SCRIPT": "\n".join(['if (root.active && !root.charge) { root.charge = 1; hand.tap("change Files") }'] * 12), "RT_STEP": "500", "RT_WAIT": "1500", "RT_SHOT": str(note / "away.png")}, stderr=subprocess.DEVNULL)
    silent = until(lambda: ask("submap").strip() == "den_record")
    ask("eval", "hl.dispatch(hl.dsp.focus({ workspace = '2' }))")
    check("losing the focus ends it", silent and until(lambda: ask("submap").strip() == "default", 3), ask("submap"))
    p.wait()
    check("Hyprland has nothing to complain about", "no errors" in ask("configerrors") or not ask("configerrors").strip(), ask("configerrors"))
print("BAD:", bad)
sys.exit(bad > 0)
