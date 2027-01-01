"""Screenshots, used as a person would."""
import json, os, pathlib, struct, time, zlib

def png(path, w, h, color, age=0):
    """A picture with a lighter field in it, `age` seconds old."""
    path.parent.mkdir(parents=True, exist_ok=True)
    light = bytes(min(255, c + 70) for c in color)
    raw = b"".join(b"\0" + b"".join(light if w // 6 < x < w // 2 and h // 5 < y < h // 2 else color for x in range(w)) for y in range(h))
    def part(k, d): return struct.pack(">I", len(d)) + k + d + struct.pack(">I", zlib.crc32(k + d))
    path.write_bytes(b"\x89PNG\r\n\x1a\n" + part(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0)) + part(b"IDAT", zlib.compress(raw)) + part(b"IEND", b""))
    os.utime(path, (time.time() - age,) * 2)

def fill(d, many=11):
    home = d.at / "home"
    for i in range(many):
        png(home / f"Pictures/Screenshots/2026-12-{30 - i:02}_14-02-{i:02}.png", 320, 200 - i * 9, bytes([20 + i * 12, 40, 90 - i * 5]), 90 + i * 40000)
    # Stands in for a film; its small picture is made by a stand-in for ffmpeg.
    png(home / "small.png", 320, 200, bytes([90, 30, 60]))
    (home / "Videos").mkdir(exist_ok=True)
    (home / "Videos/2026-12-31_09-30-00.mp4").write_bytes(b"film" * 900000)
    d.tool("ffmpeg", f'for f; do last=$f; done; cp {home}/small.png "$last"')
    tools(d)

def tools(d, langs="eng\\npor\\nosd"):
    d.tool("tesseract", f'printf "List of available languages in x (3):\\n{langs}\\n"')
    for name in ("pawprint", "xdg-open", "gdbus", "notify-send"): d.tool(name)
    d.tool("wl-copy", f"cat > {d.tools}/clipboard")
    d.tool("gio", '[ "$1" = trash ] && rm -- "$3"')

def older(d):
    """Shortcuts from before Pawprint made films."""
    (d.config / "hyprland.json").write_text(json.dumps({"binds": [
        {"keys": "SUPER + SHIFT + R", "name": "Restart the shell", "group": "Session", "do": "run", "command": "den shell restart"},
        {"keys": "SUPER + Print", "name": "Choose", "group": "Tools", "do": "run", "command": "pawprint"}, {"keys": "ALT + Print", "name": "Something of mine", "group": "Tools", "do": "run", "command": "mine"}]}))

class Filming:
    """A film that is being made: its note, and someone who holds the lock."""
    def __init__(self, d, **more):
        import fcntl
        at = d.run_dir / "pawprint"; at.mkdir(exist_ok=True)
        self.note, self.lock = at / "film.json", open(at / "film.lock", "w")
        fcntl.flock(self.lock, fcntl.LOCK_EX)
        self.write(d, **more)
    def write(self, d, **more):
        self.note.write_text(json.dumps({"file": str(d.at / "home/Videos/2026-12-31_18-00-00.mp4"), "since": int(time.time() * 1000) - 75000, "what": {"what": "everything"}, "paused": False, "held": 0, "at": 0, "keeper": os.getpid(), "work": "/nowhere"} | more))

def filled(d): fill(d); older(d); d.env["LANGUAGE"] = "de:en"
def filming(d): filled(d); d.film = Filming(d)
def held(d): filled(d); now = int(time.time() * 1000); d.film = Filming(d, paused=True, at=now, since=now - 3723000)
def empty(d): d.tool("tesseract", "exit 1")
def bare(d): d.tool("tesseract", "exit 1"); d.env["PATH"] = f"{d.tools}:/nowhere"

GO = ['root.go("Screenshots")', *["0"] * 5]
SHOTS = {
    "shots": ({}, GO, 1200, 1900, filled),
    "shots-film": ({}, [*GO, 'hand.find("shot 2026-12-29_14-02-01.png").forceActiveFocus()', "0"], 1200, 820, filming),
    "shots-small": ({"theme": "furarchy-ember"}, [*GO, "page.contentY = 150", "0"], 760, 520, held),
    "shots-soft": ({"hologram": False}, [*GO, "page.contentY = 500", "0"], 1200, 820, filled),
    "shots-still": ({"motion": False, "holoStyle": 0}, GO, 1200, 820, filled),
    "shots-none": ({}, GO, 1200, 1500, empty),
}


def test(t):
    say, check = t.say, t.check
    with t.Desk(t.out / "desk") as d:
        filled(d)
        code, log = d.run(t.program, ["0", "0", say("here.name + here.kind"), say('"n" + hand.find("gallery").count'),
            say('hand.find("add pawprint record toggle").parent.parent.help'), 'page.reveal(hand.find("add pawprint record toggle"))', "0", 'hand.tap("add pawprint record toggle")', "0", say("text.text"), 'hand.key("Ctrl+Z")', "0", "0", say('"again " + hand.find("add pawprint record toggle").visible'),
            'hand.tap("add pawprint record toggle")', "0", 'hand.tap("add pawprint window")', "0", "0", say("text.text"), say('hand.find("language").title + "|" + hand.find("language").help')], "Screenshots")
        check("the page is there, with the last pictures and films", "SAID Screenshotsown" in log and "SAID n12" in log, log)
        check("a shortcut says what it replaces", "SAID Super+Shift+R is \u201cRestart the shell\u201d now. That moves to Super+Ctrl+Shift+R." in log, log)
        check("one press adds it, and undo takes it back", "SAID Super+Shift+R is there. Restart the shell moved to Super+Ctrl+Shift+R." in log and "SAID again true" in log, log)
        binds = {b["keys"]: b.get("command") for b in json.loads((d.config / "hyprland.json").read_text())["binds"]}
        check("the restart keeps keys, and what is mine is not lost", binds.get("SUPER + SHIFT + R") == "pawprint record toggle" and binds.get("SUPER + CTRL + SHIFT + R") == "den shell restart" and binds.get("ALT + Print") == "pawprint window" and binds.get("") == "mine", json.dumps(binds))
        check("a language that is missing", "SAID Deutsch is not there yet|In a terminal: sudo pacman -S tesseract-data-deu" in log, log)
        check("nothing is wrong in its words", all("SAID" in l for l in log.strip().splitlines()), log)

        shots, name = d.at / "home/Pictures/Screenshots", "2026-12-30_14-02-00.png"
        film = "2026-12-31_09-30-00.mp4"
        code, log = d.run(t.program, ["0", "0", 'hand.tap("take")', 'hand.tap("words")', 'hand.tap("film")', "0", f'page.reveal(hand.find("shot {name}"))', "0", f'hand.tap("shot {name}")', f'hand.tap("shot {film}")', "0", f'hand.find("shot {name}").forceActiveFocus()', "0", f'hand.tap("copy {name}")', "0", say("text.text"),
            f'hand.tap("folder {name}")', "0", f'hand.find("shot {film}").forceActiveFocus()', "0", 'hand.key("Ctrl+C")', "0", f'hand.find("shot {name}").forceActiveFocus()', 'hand.key("Delete")', "0", "0", "0", say("text.text"), say('"n" + hand.find("gallery").count')], "Screenshots")
        asked = d.asked("pawprint").splitlines()
        check("a picture, words and a film are begun", asked[:3] == ["", "words", "record"] or sorted(asked[:3]) == ["", "record", "words"], str(asked) + log)
        check("a picture opens in Pawprint, a film in its player", f"open {shots / name}" in asked and film in d.asked("xdg-open"), str(asked) + d.asked("xdg-open") + log)
        check("a picture is copied, and a film as a file", "SAID Copied." in log and "image/png" in d.asked("wl-copy") and "text/uri-list" in d.asked("wl-copy") and film in (d.tools / "clipboard").read_text(), d.asked("wl-copy") + log)
        check("the folder is shown", "ShowItems" in d.asked("gdbus") and name in d.asked("gdbus"), d.asked("gdbus"))
        check("Delete moves it to the trash, and it goes from the list", not (shots / name).exists() and "is in the trash" in log and "SAID n11" in log, log)
        check("nothing is wrong in its words either", all("SAID" in l for l in log.strip().splitlines()), log)

    with t.Desk(t.out / "desk") as d:
        filming(d)
        heard = d.run_dir / "pawprint/film.sock"
        import socket, threading
        s, asked = socket.socket(socket.AF_UNIX), []
        s.bind(str(heard)); s.listen()
        def answer():
            while True:
                try: c, _ = s.accept()
                except OSError: return
                asked.append(c.makefile().readline().strip())
                if asked[-1] == "pause": d.film.write(d, paused=True, at=int(time.time() * 1000))
                if asked[-1].startswith("stop"): d.film.note.unlink(); d.film.lock.close()
                c.sendall((json.dumps({"file": "/v/a.mp4"}) if asked[-1].startswith("stop") else '{"film": ' + d.film.note.read_text() + "}").encode() + b"\n"); c.close()
        threading.Thread(target=answer, daemon=True).start()
        code, log = d.run(t.program, ["0", say('"time " + hand.find("film time").text'), 'hand.tap("hold")', "0", "0", say('"held " + hand.find("hold").words'), 'hand.tap("end")', "0", "0", "0", say("text.text"), say(f'"film " + {t.P}.film')], "Screenshots")
        s.close()
        check("a running film is seen, held and ended", "SAID time 01:1" in log and "SAID held Go on" in log and asked == ["pause", "stop quietly"] and "SAID a.mp4 is saved." in log and "SAID film null" in log, str(asked) + log)

    with t.Desk(t.out / "desk") as d:
        bare(d)
        code, log = d.run(t.program, ["0", "0", "0", say(f'"there " + {t.P}.there + " " + Rt.lists.shotsLast.count'), say('hand.find("language").title')], "Screenshots")
        check("without Pawprint, tesseract or any picture", "SAID there false 0" in log and "SAID Tesseract" in log and all("SAID" in l for l in log.strip().splitlines()), log)
