#!/usr/bin/env python3
"""How heavy the window is: starting, at rest, scrolling and changing pages, for
any Den. A private KWin without a screen gets a made-up mouse, so that the old
and the new one are used in the same way; every frame a program hands over is
counted. usage: tests/measure.py OUT PROGRAM… [--rounds N] [--rest PAGE,PAGE]

Run it on a quiet computer, and compare only what was measured in one go."""
import json, os, pathlib, re, socket, statistics, struct, subprocess, sys, threading, time
sys.path.insert(0, os.path.dirname(__file__))
from desk import Desk

TICK = os.sysconf("SC_CLK_TCK")

class Mouse:
    """Just enough of Wayland to move a mouse: KWin's fake input."""
    def __init__(self, path):
        self.s = socket.socket(socket.AF_UNIX); self.s.connect(str(path))
        self.send(1, 1, struct.pack("<I", 2))               # get_registry
        self.send(1, 0, struct.pack("<I", 3))               # sync
        data, found = b"", None
        while True:
            data += self.s.recv(65536)
            done = False
            while len(data) >= 8:
                who, what = struct.unpack("<II", data[:8])
                size = what >> 16
                if len(data) < size: break
                body, data = data[8:size], data[size:]
                if who == 2 and what & 0xffff == 0:
                    name, n = struct.unpack("<II", body[:8])
                    if body[8:8 + n - 1] == b"org_kde_kwin_fake_input": found = name, struct.unpack("<I", body[-4:])[0]
                done |= who == 3
            if done: break
        if not found: sys.exit("this KWin has no fake input")
        self.send(2, 0, struct.pack("<I", found[0]) + self.text("org_kde_kwin_fake_input") + struct.pack("<II", min(found[1], 4), 4))
        self.send(4, 0, self.text("measure") + self.text("tests"))
        threading.Thread(target=self.listen, daemon=True).start()
    def listen(self):
        while self.s.recv(65536): pass
    @staticmethod
    def text(t):
        b = t.encode() + b"\0"
        return struct.pack("<I", len(b)) + b + b"\0" * (-len(b) % 4)
    def send(self, who, what, body=b""): self.s.sendall(struct.pack("<II", who, (8 + len(body)) << 16 | what) + body)
    def to(self, x, y): self.send(4, 9, struct.pack("<ii", int(x * 256), int(y * 256)))
    def click(self, x, y):
        self.to(x, y); time.sleep(.03)
        self.send(4, 2, struct.pack("<II", 272, 1)); time.sleep(.03); self.send(4, 2, struct.pack("<II", 272, 0))
    def wheel(self, by): self.send(4, 3, struct.pack("<Ii", 0, int(by * 256)))

def cpu(p):
    f = open(f"/proc/{p}/stat").read().rsplit(")", 1)[1].split()
    return (int(f[11]) + int(f[12])) / TICK
def memory(p): return sum(int(l.split()[1]) for l in open(f"/proc/{p}/smaps_rollup") if l.startswith("Pss:")) / 1024

class Program:
    """One run. libwayland itself writes down when a frame was handed over."""
    def __init__(self, cmd, env):
        self.frames, self.clicks, self.began = [], [], time.monotonic()
        self.p = subprocess.Popen(cmd, env=env | {"WAYLAND_DEBUG": "client"}, stdout=subprocess.DEVNULL, stderr=subprocess.PIPE, text=True, errors="replace")
        threading.Thread(target=self.read, daemon=True).start()
    def read(self):
        shown = set()
        for l in self.p.stderr or ():
            # Its first commits carry no picture yet.
            if m := re.search(r"-> (wl_surface[#@]\d+)\.(attach|commit)", l):
                if m[2] == "attach": shown.add(m[1])
                elif m[1] in shown: self.frames.append(time.monotonic())
    def during(self, act):
        a, c = time.monotonic(), cpu(self.p.pid)
        act()
        b = time.monotonic()
        at = [t for t in self.frames if a <= t <= b]
        # Longer than this it had nothing to draw, which is as it should be.
        # Nor does a rest count that a click ended.
        rested = lambda x, y: y - x > .3 or any(x + .02 < c < y for c in self.clicks)
        gaps = sorted(1000 * (y - x) for x, y in zip(at, at[1:]) if not rested(x, y))
        used = 1000 * (cpu(self.p.pid) - c)
        if len(gaps) < 5: return {"frames": len(at), "cpu %": round(used / (b - a) / 10, 1)}
        return {"frames": len(at), "median ms": round(statistics.median(gaps), 1), "95 % ms": round(gaps[int(len(gaps) * .95)], 1), "worst ms": round(gaps[-1], 1), "late": sum(g > 25 for g in gaps), "cpu %": round(used / (b - a) / 10, 1)}
    def end(self): self.p.terminate(); self.p.wait()

def round_(program, env, mouse, rest):
    old = program.name == "den"
    at = lambda page: [str(program), "legacy", page] if old else [str(program), page]
    out = {}
    for page in rest:
        run = Program(at(page), env); time.sleep(4)
        if page == rest[0]:
            out["start"] = {"cpu s": round(cpu(run.p.pid), 2), "first frame ms": round(1000 * (run.frames[0] - run.began)) if run.frames else None}
        mouse.to(1590, 990); time.sleep(.5)
        out[f"rest {page}"] = run.during(lambda: time.sleep(5)) | {"MB": round(memory(run.p.pid))}
        run.end(); time.sleep(.3)
    run = Program(at("Windows"), env); time.sleep(3)
    # The window is in the middle of the screen: 1200 × 820 of 1600 × 1000.
    x, y = 200, 90
    def scroll():
        for i in range(150):
            mouse.wheel(15 if i // 25 % 2 == 0 else -15); time.sleep(1 / 60)
    mouse.to(x + 700, y + 450); time.sleep(.3)
    out["scroll"] = run.during(scroll)
    def pages():
        for i in (1, 8, 3, 10, 5, 12): # rows in the list, as settings pages in both
            run.clicks.append(time.monotonic()); mouse.click(x + 90, y + 98 + 33 * i); time.sleep(.75)
    out["pages"] = run.during(pages)
    out["scroll"]["MB"] = round(memory(run.p.pid))
    run.end(); time.sleep(.3)
    return out

def main():
    args = sys.argv[1:]
    def option(name, or_):
        if name not in args: return or_
        i = args.index(name); v = args[i + 1]; del args[i:i + 2]; return v
    rounds, rest = int(option("--rounds", 3)), option("--rest", "Home,Hologram").split(",")
    out, programs = pathlib.Path(args[0]).resolve(), [pathlib.Path(p).resolve() for p in args[1:]]
    out.mkdir(parents=True, exist_ok=True)
    seen = {}
    with Desk(out / "desk") as d:
        d.screen(1600, 1000)
        mouse, env = Mouse(d.run_dir / "wl"), d.env
        for p in programs: # what is only done the first time is not what we ask
            run = Program([str(p), *(["legacy"] if p.name == "den" else [])], env); time.sleep(2.5); run.end()
        for _ in range(rounds):
            for p in programs:
                for what, v in round_(p, env, mouse, rest).items():
                    for k, n in v.items():
                        if n is not None: seen.setdefault(str(p), {}).setdefault(what, {}).setdefault(k, []).append(n)
    middle = {p: {w: {k: statistics.median(n) for k, n in v.items()} for w, v in all.items()} for p, all in seen.items()}
    (out / "measure.json").write_text(json.dumps({"rounds": rounds, "middle": middle, "all": seen}, indent=1))
    for what in next(iter(middle.values())):
        print(f"\n{what}")
        for p in middle: print(f"  {pathlib.Path(p).name:12}", "   ".join(f"{k} {n:g}" for k, n in middle[p][what].items()))

if __name__ == "__main__": main()
