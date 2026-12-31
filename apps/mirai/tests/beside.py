#!/usr/bin/env python3
"""The same page in the old Den and in this one, for the eye: a picture of each
from the same private KWin, and several of the way there.
usage: tests/beside.py OLD NEW OUT PAGE… [--from PAGE] [--set '{"hologram": false}']"""
import importlib, json, os, pathlib, subprocess, sys, time
sys.path.insert(0, os.path.dirname(__file__))
from desk import Desk

args = sys.argv[1:]
def option(name, or_):
    if name not in args: return or_
    i = args.index(name); v = args[i + 1]; del args[i:i + 2]; return v
start, desktop = option("--from", ""), json.loads(option("--set", "{}"))
old, new, out = pathlib.Path(args[0]).resolve(), pathlib.Path(args[1]).resolve(), pathlib.Path(args[2]).resolve()
out.mkdir(parents=True, exist_ok=True)
# KWin hands its picture over in a pipe, of the whole made-up screen.
SHOT = r'''
import os, sys, gi, threading
from gi.repository import Gio, GLib
from PIL import Image
bus = Gio.bus_get_sync(Gio.BusType.SESSION)
r, w = os.pipe(); data = bytearray()
def read():
    while b := os.read(r, 1 << 20): data.extend(b)
t = threading.Thread(target=read); t.start()
fds = Gio.UnixFDList.new_from_array([w])
v, _ = bus.call_with_unix_fd_list_sync("org.kde.KWin", "/org/kde/KWin/ScreenShot2", "org.kde.KWin.ScreenShot2", "CaptureWorkspace", GLib.Variant("(a{sv}h)", ({"native-resolution": GLib.Variant("b", True)}, 0)), None, 0, -1, fds, None)
fds = None
i = v.unpack()[0]
t.join()
# QImage's name for the order of the colours: from 16 on red comes first.
Image.frombuffer("RGBA", (i["width"], i["height"]), bytes(data), "raw", "RGBA" if i["format"] in (16, 17, 18) else "BGRA", i["stride"], 1).convert("RGB").crop((200, 90, 1400, 910)).save(sys.argv[1])
'''
with Desk(out / "desk", desktop=desktop) as d:
    d.screen(1600, 1000)
    env = d.env
    shot = lambda name: subprocess.run([sys.executable, "-c", SHOT, str(out / name)], env=env, check=True)
    for page in args[3:]:
        # A page whose test makes something up for it, such as a computer, has a `prepare(desk)`.
        try: importlib.import_module(f"pages.{page.lower()}").prepare(d)
        except (ImportError, AttributeError): pass
        for name, program in (("old", old), ("new", new)):
            p = subprocess.Popen([str(program), *(["legacy"] if name == "old" else []), start or page], env=env, stdout=subprocess.DEVNULL, stderr=open(out / f"{name}.log", "w"))
            if not start:
                for i in range(3): time.sleep(.12); shot(f"{page}-{name}-{i}.png")
            time.sleep(4); shot(f"{page}-{name}.png")
            p.terminate(); p.wait()
