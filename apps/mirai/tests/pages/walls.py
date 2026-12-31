"""Wallpapers, used as a person would, with a made-up web."""
import io, json, os, pathlib, shutil

ROOT = pathlib.Path(__file__).resolve().parents[4]
# Stands in for curl: it knows the three places, takes its time with large files and does what `web.json` says.
CURL = r'''#!/usr/bin/env python3
import json, pathlib, sys, time
here = pathlib.Path(__file__).parent
do = json.loads((here / "web.json").read_text())
args = sys.argv[1:]
url = args[-1]
data = dict(a.split("=", 1) for f, a in zip(args, args[1:]) if f == "--data-urlencode")
with open(here / "curl.log", "a") as log: log.write(json.dumps([url, data]) + "\n")
if do.get("down"): sys.stderr.write("curl: (6) Could not resolve host: " + url.split("/")[2] + "\n"); sys.exit(6)
time.sleep(do.get("wait", 0))
def out(b): sys.stdout.buffer.write(b); sys.stdout.flush()
page, words = int(data.get("page", 1)), data.get("q", data.get("tags", ""))
if "api/v1/search" in url:
    n = 0 if "nothing" in words else 24
    out(json.dumps({"data": [{"path": f"https://w.wallhaven.cc/full/p{page}/wallhaven-{page}-{i}.jpg", "resolution": f"{2560 + i}x1440", "thumbs": {"large": f"https://th.wallhaven.cc/lg/{(page * 7 + i) % 9}.jpg"}} for i in range(n)]}).encode())
elif "posts.json" in url:
    out(json.dumps([{"rating": "s", "files": {"original": {"url": f"https://static1.e926.net/fox-{i}.png", "width": 3840, "height": 2160}, "sample": {"jpg": f"https://static1.e926.net/s{i}.jpg"}}} for i in range(3)]).encode())
elif url.startswith("https://motionbgs.com/") and "/dl/" not in url and "/i/" not in url:
    out("".join(f'<a title="Fox {i} live wallpaper" href=/fox-{i}><source srcset=/i/c/546x308/media/{i}/fox-{i}.jpg.webp></a>' for i in range(1, 4)).encode())
elif "-o" in args:
    b = b"<html>gone</html>" if do.get("page") else (here / "large.jpg").read_bytes()
    out(f"HTTP/2 302\r\ncontent-length: 5\r\n\r\nHTTP/2 200\r\ncontent-length: {len(b)}\r\n\r\n".encode())
    with open(args[args.index("-o") + 1], "wb") as f:
        for i in range(10): f.write(b[len(b) * i // 10:len(b) * (i + 1) // 10]); f.flush(); time.sleep(do.get("slow", 0) / 10)
else:
    out((here / f"small{sum(map(ord, url)) % 6}.jpg").read_bytes())
'''

def web(d, **do):
    """The made-up web. Call it again to change what it does."""
    from PIL import Image
    (d.tools / "web.json").write_text(json.dumps(do))
    if (d.tools / "curl").exists(): return
    (d.tools / "curl").write_text(CURL); (d.tools / "curl").chmod(0o755)
    art = sorted((ROOT / "themes").glob("*/backgrounds/*.webp"))
    for i in range(6): Image.open(art[i * 3]).convert("RGB").resize((432, 243)).save(d.tools / f"small{i}.jpg")
    Image.open(art[4]).convert("RGB").save(d.tools / "large.jpg", quality=92)

def folder(d, n=9):
    """Pictures in the user's folder, and a video that needs ffmpeg."""
    at = d.at / "home/Pictures/Wallpapers"; at.mkdir(parents=True, exist_ok=True)
    art = sorted((ROOT / "themes").glob("*/backgrounds/*.webp"))
    for i in range(n):
        a = art[i % len(art)]; f = at / f"{a.parts[-3].replace('furarchy-', '')} {a.stem}{'' if i < len(art) else f' {i}'}.webp"; shutil.copy(a, f); os.utime(f, (1.7e9 - i * 100,) * 2)
    return at

def film(d):
    at = folder(d) / "a fox that runs.mp4"
    at.write_bytes(b"\0\0\0\x20ftypisom" + b"\0" * 200)
    shutil.copy(d.tools / "small3.jpg", at.with_name(f".{at.name}.jpg"))

def both(d): web(d); film(d)

GO = ['root.go("Wallpapers")', *["0"] * 5]
far = lambda s: [*GO, f'hand.find("sources").chosen("{s}")', *["0"] * 5]
SHOTS = {
    "walls": ({}, GO, 1200, 1100, both),
    "walls-web": ({"theme": "furarchy-ember"}, far("wallhaven"), 1200, 1100, both),
    "walls-small": ({}, [*GO, "page.contentY = 120", "0"], 760, 520, both),
    "walls-soft": ({"hologram": False}, GO, 1200, 820, both),
    "walls-still": ({"motion": False}, GO, 1200, 820, both),
    "walls-none": ({}, GO, 1200, 820, web),
    "walls-down": ({"theme": "furarchy-aurora"}, far("wallhaven"), 1200, 820, lambda d: web(d, down=True)),
    "walls-coming": ({}, [*far("motion"), 'hand.tap("wall 1")', "0"], 1200, 900, lambda d: (web(d, slow=9), film(d))),
}


def test(t):
    say, check = t.say, t.check
    P = "body.item"
    quiet = lambda log: all("SAID" in l or l.startswith("Rt: ") for l in log.strip().splitlines())
    def seen(log): return [l.split("SAID ")[1] for l in log.splitlines() if "SAID " in l]
    N = 'hand.find("note")'; F = 'hand.find("found")'
    to = lambda s: (f'hand.find("sources").chosen("{s}")', "0", "0", "0")
    asked = lambda d: [json.loads(l) for l in (d.tools / "curl.log").read_text().splitlines()] if (d.tools / "curl.log").exists() else []
    with t.Desk(t.out / "desk") as d:
        web(d); d.tool("xdg-open")
        code, log = d.run(t.program, [say(f'[{F}.count, {N}.text, {N}.more]')], "Wallpapers")
        check("an empty folder has words, and where it is", seen(log)[0] == "0,Nothing here yet.,Put pictures or videos in ~/Pictures/Wallpapers, or look on the other tabs." and quiet(log), log)
        film(d); at = d.at / "home/Pictures/Wallpapers"
        code, log = d.run(t.program, [say(f'[{F}.count, hand.find("wall 0").live, hand.find("wall 0").about, hand.find("screens").of.length]'), 'page.reveal(hand.find("folder"))', "0", 'hand.tap("folder")', "page.contentY = 0", 'hand.tap("words")', 'hand.type("ember")', "0", say(f'[{F}.count, hand.find("wall 0").about, activeFocusItem === hand.find("words").input]'), 'hand.type("zzz")', "0", say(f'[{F}.count, {N}.more]'),
            'hand.find("words").input.text = ""', f'{P}.look("")', "0", "page.contentY = 90", 'hand.tap("wall 2")', "0", "0", say('[text.text, hand.find("wall 2").on, page.contentY, Rt.state.undo]'), 'hand.key("Ctrl+Z")', "0", say('hand.find("wall 2").on'),
            f'{P}.win.ask("walls.on", "DP-6")', "0", 'hand.tap("wall 1")', "0", "0", say('[Rt.state.walls.on, hand.find("wall 1").on, Rt.state.walls.own]'), f'{P}.win.ask("walls.on", "")', "0", say('[hand.find("wall 1").on, hand.find("own").enabled]'), f'{P}.win.ask("walls.on", "DP-6")', "0", "page.contentY = 0", 'hand.tap("own")', "0", say('[text.text, hand.find("own").enabled]')], "Wallpapers")
        s = seen(log)
        check("the own folder, the newest first, moving ones marked", s[0] == "10,true,a fox that runs.mp4,4" and "Pictures/Wallpapers" in d.asked("xdg-open"), log)
        check("it is searched while typing, and says when there is nothing", s[1].startswith("3,ember") and s[1].endswith("true") and s[2] == "0,Nothing in ~/Pictures/Wallpapers is called that.", log)
        check("a press wears one, with a step back, and nothing moves", s[3] == "Wallpaper changed.,true,90,Wallpaper" and s[4] == "false", log)
        check("one screen for itself, and back to the theme's own", s[5] == "DP-6,true,true" and s[6] == "false,false" and s[7] == "Wallpaper changed.,false" and d.desktop()["screens"] == {}, log + json.dumps(d.desktop()))
        check("nothing is wrong in its words", quiet(log), log)

        # Files that come and go while the page is open, one that is broken, and another file.
        (d.at / "late.py").write_text(f"import shutil, time; time.sleep(3); shutil.copy('{at}/{sorted(f.name for f in at.glob('ember*'))[0]}', '{at}/a new one.webp')")
        import subprocess, sys
        late = subprocess.Popen([sys.executable, str(d.at / "late.py")])
        (at / "broken.png").write_text("no picture"); os.utime(at / "broken.png", (1.8e9,) * 2)
        code, log = d.run(t.program, ["0", 'hand.tap("wall 0")', "0", "0", say("text.text"), *["0"] * 8, say(f'[{F}.count, hand.find("wall 0").about, hand.find("wall 1").about]'), f'root.choose = q => Promise.resolve(["{d.at}/nowhere.png"])', 'page.reveal(hand.find("file"))', "0", 'hand.tap("file")', "0", "0", "0", say("text.text")], "Wallpapers")
        late.wait(); s = seen(log)
        check("a broken picture is not worn, and that is said", s[0] == "broken.png is broken, or no picture" and "broken" not in d.desktop().get("wallpaper", ""), log)
        check("what others put there shows", s[1].startswith("12,") and "a new one.webp" in s[1], log)
        check("a file that is not there", s[2].endswith("nowhere.png is not there") and quiet(log), log)
        (at / "broken.png").unlink()

        # The web: nobody is asked before that is meant, more comes below, and one after another.
        code, log = d.run(t.program, [*to("wallhaven"), "0", say(f'[{F}.count, hand.find("more").visible, hand.find("words").live]'), 'hand.tap("words")', 'hand.type("fo")', "0", 'hand.type("x")', 'hand.key("Return")', "0", "0", "0", "0", say(f'{F}.count'),
            'page.reveal(hand.find("more"))', "0", 'underway.y = page.contentY; hand.tap("more")', *["0"] * 4, say(f'[{F}.count, page.contentY === underway.y]'), *to("furry"), say(f'[{F}.count, hand.find("wall 0").about]'), *to("mine"), say(f'{F}.count')], "Wallpapers")
        s, urls = seen(log), asked(d)
        check("others are asked on Enter, once", s[0] == "24,true,false" and [u[1].get("q") for u in urls if "search" in u[0]] == ["", "fox", "fox"], log + str(urls))
        check("the answer takes the place of what was there", s[1] == "24", log)
        check("more comes below, and the page keeps its place", s[2] == "48,true", log)
        check("each place has its own", s[3] == "3,3840x2160" and s[4] == "1", log)
        check("nothing is wrong in its words", quiet(log), log)

        web(d, slow=6)
        code, log = d.run(t.program, [*to("wallhaven"), "0", 'hand.tap("wall 1")', "0", 'hand.tap("wall 2")', "0", say('text.text'), say('[Rt.state.taking.here > 0, Rt.state.taking.all > Rt.state.taking.here, hand.find("coming").text]'), "0", "0", say('hand.find("coming").text'), *["0"] * 11, say('[Rt.state.taking, text.text, hand.find("wall 1").on]'),
            'hand.tap("wall 3")', "0", "0", 'hand.tap("stop")', "0", "0", say('[Rt.state.taking, hand.find("wall 3").on]')], "Wallpapers")
        s = seen(log)
        check("one at a time", s[0] == "One is still on its way.", log)
        check("it says how much is here, in real numbers", s[1].startswith("true,true,") and " of " in s[1] and s[1].split(",", 2)[2] != s[2], log)
        check("then it is worn, and in the folder", s[3] == ",Wallpaper changed.,true" and d.desktop()["wallpaper"].endswith("wallhaven-1-1.jpg") and (at / "wallhaven-1-1.jpg").exists(), log)
        check("one can be stopped, and leaves nothing", s[4] == ",false" and not list(at.glob(".wallhaven*")) and not (at / "wallhaven-1-3.jpg").exists() and quiet(log), log)

        # It goes on when the page is left.
        code, log = d.run(t.program, [*to("wallhaven"), "0", 'hand.tap("wall 4")', "0", 'root.go("Windows")', *["0"] * 14, say('[here.name, Rt.state.taking, text.text]')], "Wallpapers")
        check("leaving the page does not stop it", seen(log) == ["Windows,,Wallpaper changed."] and d.desktop()["wallpaper"].endswith("wallhaven-1-4.jpg") and quiet(log), log)

        web(d, page=True)
        code, log = d.run(t.program, [*to("wallhaven"), "0", 'hand.tap("wall 5")', "0", "0", say("text.text"), 'hand.tap("words")', 'hand.type("nothing")', 'hand.key("Return")', "0", "0", say(f'[{F}.count, {N}.text]')], "Wallpapers")
        check("an error page is no wallpaper; nothing found has words", seen(log)[0] == "what came is no picture or video" and seen(log)[1] == "0,Nothing found.", log)
        web(d, down=True)
        code, log = d.run(t.program, [*to("wallhaven"), say(f'[{N}.text, {N}.more, hand.find("again").visible]'), *to("mine"), say(f'[{F}.count > 9, {N}, hand.find("again")]')], "Wallpapers")
        check("no network: words, another try, and the own folder as ever", seen(log)[0] == "It did not answer.,There is no connection. Is there a network?,true" and seen(log)[1] == "true,," and quiet(log), log)
        web(d, wait=2)
        code, log = d.run(t.program, [*to("wallhaven"), say(f'[{N}.text, {N}.busy]'), 'hand.find("sources").chosen("mine")', "0", "0", say(f'{F}.count > 9'), *["0"] * 5, say(f'[{F}.count > 9, {N}]')], "Wallpapers")
        check("an answer that comes too late is dropped", seen(log) == ["Looking…,true", "true", "true,"] and quiet(log), log)

        # A theme from a wallpaper, and colours from each one.
        web(d)
        code, log = d.run(t.program, ["0", 'hand.over("wall 1")', "0", 'hand.tap("theme of 1")', *["0"] * 6, say(f'[here.name, {P}.name, {P}.large, Rt.state.studio.pictures]'), 'hand.tap("cancel")', "0", "0", "0", say("here.name + root.over"), *t.reach("desktop:colorsFromWallpaper"), f'const l = {P}.find("desktop:colorsFromWallpaper").line; hand.tap(l, l.width - 30)', "0", "page.contentY = 0", "0", 'hand.tap("wall 0")', *["0"] * 4, say("Look.o.theme"),
            f'{P}.win.ask("walls.own")', "0", say("Look.o.theme")], "Wallpapers")
        s = seen(log)
        check("a theme is made of one, and leaving goes back here", s[0].startswith("Themes,Theme Studio,") and s[0].endswith(",1") and s[1] == "Wallpapers", log)
        check("colours come from the wallpaper, and go with it", s[2] == "From the wallpaper" and s[3] == "Mirai", log)
        check("nothing is wrong in its words", quiet(log), log)

        code, log = d.run(t.program, ["0", 'hand.find("wall 0").forceActiveFocus(Qt.TabFocusReason)', *['hand.key("Down")'] * 3, "0", "0", say('[activeFocusItem.objectName, page.contentY > 0]'), 'hand.key("Tab")', say("activeFocusItem.objectName"), 'hand.key("Backtab")', 'hand.key("Return")', "0", "0", say("text.text")], "Wallpapers")
        check("with the keyboard alone", seen(log) == ["wall 9,true", "theme of 9", "Wallpaper changed."] and quiet(log), log)

    # Very many of them, and no Hyprland.
    with t.Desk(t.out / "desk") as d:
        at = d.at / "home/Pictures/Wallpapers"; at.mkdir(parents=True)
        one = next((ROOT / "themes/mirai/backgrounds").glob("*.webp")).read_bytes()
        for i in range(400): (at / f"{i}.webp").write_bytes(one)
        code, log = d.run(t.program, ["0", say(f'[{F}.count, {F}.grid.contentItem.children.length < 60, Rt.state.walls.screens.length]'), "page.contentY = page.contentHeight - page.height", "0", say(f'[hand.find("wall 399") !== null, hand.find("wall 0"), {F}.grid.contentItem.children.length < 60]')], "Wallpapers", HYPRLAND_INSTANCE_SIGNATURE="")
        check("of 400 only those in sight are there", seen(log) == ["400,true,0", "true,,true"] and quiet(log), log)
