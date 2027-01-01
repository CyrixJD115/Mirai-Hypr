#!/usr/bin/env python3
"""Uses Pawprint as a person would, on a made-up desk without a screen: nothing of the
real one is seen or changed. usage: tests/window.py PROGRAM OUT [NAME…]
NAME is choose, tools, picture, words, theme, film or start; without one all of them."""
import json, os, pathlib, shutil, subprocess, sys, time
sys.path.insert(0, os.path.dirname(__file__))
from paper import desk, SECRET
from PIL import Image, ImageChops

program, out = pathlib.Path(sys.argv[1]).resolve(), pathlib.Path(sys.argv[2]).resolve(); out.mkdir(parents=True, exist_ok=True)
only, bad = sys.argv[3:], 0
def check(what, good, more=""):
    global bad
    bad += not good
    print("ok  " if good else "BAD ", what, "" if good else str(more)[-3000:])
def say(x): return f'console.warn("SAID " + ({x}))'
def quiet(log): return all("SAID" in l for l in log.strip().splitlines())
def saved(d): return sorted(d.pictures.glob("*")) if d.pictures.exists() else []
def clip(d): return d.clipboard.read_text(errors="replace") if d.clipboard.exists() else ""
def shot(name): return Image.open(name).convert("RGB")
def drawn(steps, tool, a, b, mods=0): return [*steps, f'studio.pick("{tool}"); studio.press({{x:{a[0]},y:{a[1]}}},1,{mods}); studio.drag({{x:{(a[0]+b[0])/2},y:{(a[1]+b[1])/2}}},1,{mods}); studio.drag({{x:{b[0]},y:{b[1]}}},1,{mods})', f'studio.release({{x:{b[0]},y:{b[1]}}},1)', "0"]
def press(what): return f'hand.tap("{what}")'
def key(k): return f'hand.key("{k}")'

def choose():
    """What is under the pointer, regions, and where the picture goes."""
    with desk(out / "desk") as d:
        LIT = say('chooser.lit.sort + " " + chooser.name(chooser.lit)')
        HOLE = say("JSON.stringify(chooser.region)")
        code, log = d.run(program, [say("chooser.still.screens.length"), 'hand.over("desk", 420, 300)', LIT, 'hand.wheel("desk", -1)', LIT, key("Tab"), LIT, key("Tab"), LIT, 'hand.over("desk", 60, 12)', LIT, 'hand.over("desk", 800, 500)', LIT, 'hand.over("desk", 1100, 300)', LIT, "0", say("chooser.color")])
        check("what lies under the pointer is lit, and what is beneath it", all(f"SAID {t}" in log for t in ("window Mirai Den", "window fox@den", "screen DP-4", "desk All screens", "panel ", "window The quick")), log)
        check("the colour under the pointer is known", "SAID #" in log, log)
        check("nothing is wrong in its words", quiet(log), log)

        code, log = d.run(program, ['hand.tap("desk", 420, 300)', "0", "0", say('mode + " " + here.sheet.title + " " + here.sheet.w + "x" + here.sheet.h + " " + here.sheet.unsaved + " " + (here.sheet.file !== "")')], shot=out / "taken.png")
        # The words of that window are what is light in the middle of ours.
        check("a click takes the window, and the editor shows it", "SAID edit org.mirai.Den" in log and " false true" in log and shot(out / "taken.png").crop((400, 300, 760, 500)).convert("L").getextrema()[1] > 180, log)

        code, log = d.run(program, ['hand.over("desk", 200, 150)', LIT, key("Right"), LIT, key("Right"), LIT, key("Left"), LIT, key("S"), HOLE, key("Alt+Shift+Left"), HOLE], step=250)
        lit = [l.split("SAID ")[1] for l in log.splitlines() if "SAID " in l]
        check("without a mouse: from one thing to the next, and a screen made smaller", lit[0].startswith("window fox@den") and lit[1] == "window Mirai Den" and lit[2].startswith("window The quick") and lit[3] == "window Mirai Den" and lit[5].startswith('{"x":0,"y":0,"w":950,'), log)

        # The one below is covered: it is asked for by itself, by what Wayland knows it by.
        d.run(program, ['hand.tap("desk", 100, 200)', "0", "0", "0"])
        check("a covered window is asked for alone", "-T" in d.asked("grim") and "0xa1" in d.asked("grim"), d.asked("grim"))

        # Over both screens: from 700,100 to 1400,400.
        DRAG = 'const s = hand.find("shade DP-4"); hand.over(s, 700, 100); chooser.press(700, 100, "new", 0); chooser.drag(1100, 300, 0); chooser.drag(1400, 400, 0); chooser.release(1400, 400)'
        code, log = d.run(program, [DRAG, "0", HOLE, key("Right"), key("Shift+Down"), key("Alt+Left"), HOLE, 'hand.tap("width")', 'hand.type("640")', key("Return"), key("Escape"), say('"typing " + (activeFocusItem.text !== undefined)'), HOLE, 'hand.tap("copy")', "0", "0"])
        got = [json.loads(l.split("SAID ")[1]) for l in log.splitlines() if "SAID {" in l]
        check("a region over two screens", len(got) == 3 and got[0] == {"x": 700, "y": 100, "w": 700, "h": 300}, log)
        check("arrows move it, Shift by ten, Alt its size", len(got) == 3 and got[1] == {"x": 701, "y": 110, "w": 699, "h": 300}, log)
        check("its numbers can be typed, and Escape goes back to choosing", "SAID typing false" in log and len(got) == 3 and got[2]["w"] == 640, log)
        im = Image.open(d.clipboard).convert("RGB") if d.clipboard.exists() else Image.new("RGB", (1, 1))
        left, right = (Image.open(out / f"desk/screens/{n}.ppm") for n in ("DP-4", "DP-6"))
        check("the clipboard has exactly these pixels, of both", im.size == (640, 300) and im.crop((0, 0, 259, 300)).tobytes() == left.crop((701, 110, 960, 410)).tobytes() and im.crop((259, 0, 640, 300)).tobytes() == right.crop((0, 110, 381, 410)).tobytes(), f"{im.size} {log}")

        d.clipboard.unlink(missing_ok=True)
        code, log = d.run(program, ['chooser.set({ x: 100, y: 100, w: 300, h: 200 })', "0", 'hand.drag("region DP-4 se", 40, 30)', HOLE, 'chooser.press(200, 200, "move", 0); chooser.drag(150, 160, 0); chooser.release(0, 0)', HOLE,
            'chooser.press(0, 0, "e", 0); chooser.drag(100, 0, Qt.ShiftModifier); chooser.release(0, 0)', HOLE, 'chooser.set({ x: 100, y: 100, w: 300, h: 200 }); chooser.press(400, 300, "se", 0); chooser.drag(456, 356, 0); chooser.release(0, 0)', HOLE, key("Escape"), "0"])
        got = [json.loads(l.split("SAID ")[1]) for l in log.splitlines() if "SAID {" in l]
        check("a handle pulls it", got and (got[0]["w"], got[0]["h"]) == (340, 230), log)
        check("inside it is moved", len(got) > 1 and (got[1]["w"], got[1]["h"]) == (340, 230) and got[1]["x"] < 100, log)
        check("Shift keeps the ratio", len(got) > 2 and abs(got[2]["w"] / got[2]["h"] - 340 / 230) < 0.02 and got[2]["w"] == 440, log)
        check("edges of windows hold it lightly", len(got) > 3 and (got[3]["x"] + got[3]["w"], got[3]["y"] + got[3]["h"]) == (460, 360), log)
        check("Escape leaves without a picture", code == 0 and not d.clipboard.exists() and not saved(d), log)

        code, log = d.run(program, ['hand.over("desk", 1100, 300)', key("Space"), say("chooser.thing.sort"), key("R"), say("studio.tool"), *drawn([], "box", (1060, 180), (1300, 260)), 'hand.tap("save")', "0", "0"])
        files = saved(d)
        im = shot(files[0]) if files else Image.new("RGB", (1, 1))
        check("Space holds a window to draw on it, a key takes the tool", "SAID window" in log and "SAID box" in log, log)
        check("what was drawn on the desk is in the file", len(files) == 1 and im.size == (900, 560) and im.getpixel((60, 100)) != im.getpixel((55, 90)) and im.getpixel((60, 130))[1] > 200 > im.getpixel((60, 130))[0], f"{im.size} {im.getpixel((60, 130)) if files else ''} {log}")

        code, log = d.run(program, ['chooser.set({ x: 100, y: 100, w: 300, h: 150 })', *drawn([], "arrow", (120, 120), (300, 200)), 'hand.tap("edit")', "0", "0", say('mode + " " + here.sheet.w + " " + studio.count + " " + studio.row.tool'), 'const m = Rt.lists.marks.get(0).mark; ' + say("m.at[0]")])
        check("Edit takes the marks along, still as marks", "SAID edit 300 1 arrow" in log and "SAID 20,20" in log, log)

        code, log = d.run(program, ['hand.tap("take window")', 'hand.over("desk", 800, 500)', say('"lit " + chooser.lit'), 'hand.tap("take screen")', "0", say("chooser.now.sort + chooser.region.w"), 'hand.tap("take desk")', "0", HOLE, 'hand.tap("pointer")', say("chooser.pointer"), 'hand.tap("copy")', "0", "0"])
        im = Image.open(d.clipboard).convert("RGB") if d.clipboard.exists() else Image.new("RGB", (1, 1))
        check("only windows are lit when only they are wanted", "SAID lit null" in log, log)
        check("a screen, and all of them", "SAID screen960" in log and '"w":2240' in log and im.size == (2240, 720), log)
        check("the pointer can still be switched on", "SAID true" in log and im.getpixel((203, 165)) == (255, 255, 255), log)
        check("nothing is wrong in its words, up to here", quiet(log), log)

    with desk(out / "desk", fine=2) as d:
        code, log = d.run(program, ['chooser.set({ x: 1000, y: 50, w: 100, h: 60 })', "0", 'hand.tap("save")', "0", "0"])
        right = Image.open(out / "desk/screens/DP-6.ppm")
        check("on a fine screen every pixel is kept", saved(d) and shot(saved(d)[0]).tobytes() == right.crop((80, 100, 280, 220)).tobytes(), log)
        # The marks count in the finest pixels, wherever they are: from 1000,50 to 1050,80 on the desk.
        code, log = d.run(program, ['chooser.set({ x: 1000, y: 50, w: 100, h: 60 })', *drawn([], "cover", (2000, 100), (2100, 160)), 'hand.tap("save")', "0", "0", ])
        im = shot(saved(d)[-1])
        check("and marks lie where they were drawn", im.size == (200, 120) and im.getpixel((5, 5)) == im.getpixel((95, 55)) != im.getpixel((110, 70)) and im.crop((101, 61, 200, 120)).tobytes() == right.crop((181, 161, 280, 220)).tobytes(), log)
        code, log = d.run(program, ['chooser.set({ x: 100, y: 50, w: 100, h: 60 })', *drawn([], "cover", (200, 100), (300, 160)), 'hand.tap("save")', "0", "0"])
        im = shot(saved(d)[-1])
        check("on the coarse one beside it as well", im.size == (100, 60) and im.getpixel((2, 2)) == im.getpixel((48, 28)) != im.getpixel((60, 40)), f"{im.size} {log}")
    with desk(out / "desk", desktop={"pawAfter": "ask"}) as d:
        code, log = d.run(program, ['hand.tap("desk", 100, 200)', "0", "0", say('mode + (here.sheet.file !== "")'), 'hand.tap("save")', "0"])
        check("when asked for, it asks what shall become of it", "SAID asktrue" in log and len(saved(d)) == 1 and quiet(log), log)
    with desk(out / "desk") as d:
        d.tool("grim", "echo 'compositor does not support it' >&2; exit 1")
        code, log = d.run(program, ["0", "0"], shot="", RT_SHOT="")
        check("when the screen cannot be seen that is said, and it ends", code == 1 and "does not support it" in log and "did not work" in d.asked("notify-send"), log)

base = None
def paper(d):
    """A picture with words, to be opened."""
    global base
    base = pathlib.Path(d.at) / "paper.png"
    Image.open(d.at / "screens/DP-6.ppm").save(base)
    return "open", str(base)

def tools():
    """Every tool, by hand and by its handles; what is seen and what is saved."""
    ROWS = say('JSON.stringify(Array.from({ length: Rt.lists.marks.count }, (_, i) => Rt.lists.marks.get(i).mark.tool))')
    with desk(out / "desk") as d:
        words = paper(d)
        steps, at = [], 0
        for i, t in enumerate(["arrow", "line", "box", "ellipse", "pen", "marker", "blur", "mosaic", "cover", "spot", "lens"]):
            steps += drawn([], t, (60 + i % 4 * 290, 60 + i // 4 * 200), (240 + i % 4 * 290, 160 + i // 4 * 200))
        steps += ['studio.pick("number"); studio.press({x:1100,y:560},1,0); studio.release({x:1100,y:560},1)', "0", 'studio.pick("number"); studio.press({x:1160,y:560},1,0); studio.release({x:1160,y:560},1)', "0", 'studio.pick("stamp"); studio.press({x:900,y:620},1,0); studio.release({x:900,y:620},1)', "0",
            'studio.pick("text"); studio.press({x:640,y:600},1,0)', 'hand.type("Fox says hi")', "0", key("Return"), "0", ROWS]
        code, log = d.run(program, [*steps, 'here.size(1 / here.fine); studio.sel = 0; studio.pick("select")', "0", "0", 'console.warn("SAID AT " + hand.find("page").width)', 'hand.tap("save")', "0", "0"], *words, step=260, shot=out / "tools.png")
        names = ["arrow", "line", "box", "ellipse", "pen", "marker", "blur", "mosaic", "cover", "spot", "lens", "number", "number", "stamp", "text"]
        check("every tool leaves its mark", f"SAID {json.dumps(names, separators=(',', ':'))}" in log, log)
        check("nothing is wrong in its words", quiet(log), log)
        files = saved(d)
        check("and all of them are saved", len(files) == 1 and ImageChops.difference(shot(files[0]), shot(base)).getbbox() is not None, log)

        # What is on the screen is what is in the file: the same picture in a window at its real size.
        code, log = d.run(program, ['root.width = 1800; root.height = 1000', "0", *steps, 'here.whole(); studio.sel = 0; studio.pick("select")', "0", "0", '' + say('"AT " + JSON.stringify([here.place.x, here.place.y, here.zoom * here.fine])'), 'hand.shot("%s")' % (out / "seen.png"), 'hand.tap("save")', "0", "0"], *words, step=260)
        # Where the picture begins in the window: the first pixels of its bar.
        seen, file = shot(out / "seen.png"), shot(saved(d)[-1])
        place = json.loads(log.split("SAID AT ")[1].splitlines()[0]) if "SAID AT " in log else None
        if place and abs(place[2] - 1) < 1e-6:
            x, y = round(place[0]), round(place[1])
            diff = ImageChops.difference(seen.crop((x, y, x + file.width, y + file.height)), file)
            worst = max(hi for _, hi in diff.getextrema())
            check(f"on the screen it looks as in the file (off by {worst} of 255 at most)", worst <= 3, diff.getbbox())
        else: check("on the screen it looks as in the file", False, log)

    with desk(out / "desk") as d:
        words = paper(d)
        M = say('JSON.stringify(studio.row?.mark ?? null)')
        def marks(log): return [json.loads(l.split("SAID ")[1]) for l in log.splitlines() if "SAID {" in l or "SAID null" in l]
        code, log = d.run(program, [*drawn([], "box", (200, 200), (400, 300)), M, 'hand.drag("grip se", 40, 30)', "0", M, 'hand.drag("grip turn", 90, 60)', "0", M, key("V"), 'studio.press({x:900,y:600},1,0); studio.release({x:900,y:600},1)', "0", M,
            'studio.sel = 1', M, key("Escape"), 'studio.sel = 1', key("Right"), key("Shift+Down"), "0", M, 'hand.tap("double")', "0", say("studio.count"), 'hand.key("Delete")', "0", say("studio.count"), *[k for _ in range(6) for k in (key("Ctrl+Z"), "0")], say('"left " + studio.count'), *[k for _ in range(6) for k in (key("Ctrl+Shift+Z"), "0")], say('"again " + studio.count')], *words, step=200)
        m = marks(log)
        check("a new mark is chosen, and its corner pulls it", len(m) > 2 and m[1]["at"][1][0] > m[0]["at"][1][0] + 30 and m[1]["at"][0] == m[0]["at"][0], log)
        check("it can be turned", len(m) > 2 and abs(m[2]["turn"]) > 5 and m[2]["at"] == m[1]["at"], log)
        check("a click beside it lets go", len(m) > 3 and m[3] is None, log)
        check("arrows move it", len(m) > 5 and m[5] and round(m[5]["at"][0][0] - m[2]["at"][0][0]) == 1 and round(m[5]["at"][0][1] - m[2]["at"][0][1]) == 10, log)
        check("double, delete, all the way back and forth again", "SAID 2" in log and "SAID 1" in log and "SAID left 0" in log and "SAID again 1" in log, log)

        code, log = d.run(program, [*drawn([], "arrow", (200, 200), (400, 300)), 'hand.tap("ink 2")', 'hand.tap("head both")', 'const s = hand.find("set width"); hand.tap(s, s.width - 12)', 'hand.tap("set shadow")', "0", "0", M, key("Ctrl+Z"), "0", M, key("L"), say('studio.value("width")'), key("A"), say('studio.value("width") + " " + studio.value("head")'), "0", "0", "0"], *words)
        m = marks(log)
        check("how a mark looks can be changed later", m and m[0]["head"] == "both" and m[0]["width"] >= 28 and m[0]["shadow"] is False, log)
        check("one change is one step back", len(m) > 1 and m[1]["shadow"] is True and m[1]["head"] == "both", log)
        check("each tool keeps its own", "SAID 5" in log and any(l.endswith(" both") for l in log.splitlines()), log)
        code, log = d.run(program, [key("A"), say('studio.value("head")')], *words)
        check("also until the next time", "SAID both" in log, log)

        code, log = d.run(program, ['studio.pick("text"); studio.press({x:200,y:200},1,0)', 'hand.type("one")', key("Shift+Return"), 'hand.type("two")', "0", key("Escape"), "0", say('"gone " + studio.count'), 'studio.press({x:200,y:200},1,0)', 'hand.type("fox")', "0", key("Return"), "0", key("V"), 'studio.sel = 1', key("F2"), "0", 'hand.type("es")', "0", key("Return"), "0", M], *words)
        m = marks(log)
        check("words: Escape throws them away, F2 writes on", "SAID gone 0" in log and m and m[-1]["words"] == "foxes", log)

def picture():
    """Crop, turn, size, frame, and where the picture goes."""
    S = say('"S " + JSON.stringify([here.sheet.w, here.sheet.h, here.sheet.crop, studio.count, here.sheet.unsaved])')
    def states(log): return [json.loads(l.split("SAID S ")[1]) for l in log.splitlines() if "SAID S " in l]
    with desk(out / "desk") as d:
        words = paper(d)
        code, log = d.run(program, [S, key("C"), "0", 'hand.drag("cropper", 100, 80)', "0", key("Return"), "0", S, key("]"), "0", S, 'hand.tap("wide")', key("Ctrl+A"), 'hand.type("200")', key("Return"), "0", "0", "0", S, key("Escape"), *[k for _ in range(4) for k in (key("Ctrl+Z"), "0")], "0", "0", S], *words)
        s = states(log)
        check("a picture that was opened needs no saving", s and s[0] == [1280, 720, None, 0, False], log)
        check("cropped to what was dragged", len(s) > 1 and s[1][2] and s[1][2][2] > 90 and s[1][4], log)
        check("turned with its crop", len(s) > 2 and s[2][:2] == [720, 1280] and s[2][2][2:] == s[1][2][2:][::-1], log)
        check("another width", len(s) > 3 and s[3][2][2] == 200, log)
        check("and all of it back", s and s[-1] == [1280, 720, None, 0, False], log)

        code, log = d.run(program, [*drawn([], "cover", (0, 0), (640, 720)), 'hand.tap("frame")', "0", "0", 'hand.tap("back none")', "0", "0", say('"pad " + here.pad'), key("Ctrl+C"), "0", "0", S, key("Ctrl+S"), "0", "0", say("here.file"), 'win_ = null', press("path"), "0"], *words, step=400)
        log = "\n".join(l for l in log.splitlines() if "win_" not in l)
        im = Image.open(saved(d)[0]) if saved(d) else Image.new("RGBA", (1, 1))
        check("a frame goes round it, see-through when wanted", im.width > 1280 and im.convert("RGBA").getpixel((1, 1))[3] < 40 and im.convert("RGBA").getpixel((im.width // 2 + 40, im.height // 2))[3] == 255, f"{im.size} {log}")
        check("copied and saved, it needs no question", states(log)[-1][4] is False and "SAID " + str(saved(d)[0]) in log, log)
        check("its path can be copied", clip(d) == str(saved(d)[0]) if saved(d) else False, log)

        code, log = d.run(program, [f'root.choose = q => Promise.resolve(["{out}/other.webp"])', *drawn([], "cover", (0, 0), (300, 300)), key("Ctrl+Shift+S"), "0", "0", "root.close()", "0"], *words)
        check("saved as another kind of file", Image.open(out / "other.webp").format == "WEBP" and Image.open(out / "other.webp").size == (1280, 720), log)

        code, log = d.run(program, [*drawn([], "cover", (0, 0), (300, 300)), "root.close()", "0", say("modal"), key("Escape"), "0", say('"still " + modal + studio.count'), "root.close()", "0", 'hand.tap("yes")', "0"], *words, shot="", RT_SHOT="")
        check("marks that are nowhere else are not thrown away without a question", code == 0 and "SAID ask" in log and "SAID still 1" in log, log)
        code, log = d.run(program, [*drawn([], "line", (10, 10), (300, 300)), key("Return"), "0", "0"], *words, shot="", RT_SHOT="")
        check("Enter copies and closes", code == 0 and Image.open(d.clipboard).size == (1280, 720), log)

        Image.new("RGB", (50, 40), (9, 8, 7)).save(d.clipboard, "PNG")
        code, log = d.run(program, [key("Ctrl+V"), "0", "0", S, key("Ctrl+Z"), "0", S, f'here.replace("bring", "{out}/other.webp")', "0", "0", S, 'here.replace("bring", "/nowhere.png")', "0", say('hand.find("toast").words')], *words)
        s = states(log)
        check("a picture is pasted, and dropped", [x[:2] for x in s] == [[50, 40], [1280, 720], [1280, 720]], log)
        check("what cannot be opened is said", "SAID /nowhere.png" in log, log)
        code, log = d.run(program, ["here.size(2)", S, say("here.zoom"), key("Ctrl+0"), "0", "0", say("here.fitted + ' ' + (here.zoom <= 1)"), 'here.size(3, 10, 10)', "0", "0", say('"off " + (Math.abs(here.off.x) > 100)'), "root.width = 760; root.height = 520", "0", "0", say('"small " + here.small'), 'hand.tap("tool arrow")', say("studio.tool")], *words)
        check("larger, all of it, and in a small window", "SAID true true" in log and "SAID off true" in log and "SAID small true" in log and "SAID arrow" in log and quiet(log), log)

def words():
    """The words in a picture, and that hidden ones cannot be read."""
    F = say('JSON.stringify(Rt.state.words.found)')
    with desk(out / "desk", desktop={"pawWords": "show"}) as d:
        # As a table: where each word stands, and what it is.
        rows = [(1, 1, "Hello"), (1, 2, "fox"), (2, 1, "See"), (2, 2, "https://example.org/fox"), (2, 3, "now")]
        table = "level\tpage_num\tblock_num\tpar_num\tline_num\tword_num\tleft\ttop\twidth\theight\tconf\ttext\n" + "".join(f"5\t1\t1\t1\t{l}\t{w}\t{w * 240}\t{l * 60}\t{len(t) * 20}\t30\t95\t{t}\n" for l, w, t in rows)
        (out / "table.tsv").write_text(table)
        d.tool("tesseract", f'[ "$1" = --list-langs ] && printf "List of languages\\neng\\n" || cat {out}/table.tsv'); d.tool("zbarimg", "exit 4")
        code, log = d.run(program, ['chooser.set({ x: 1000, y: 80, w: 600, h: 200 })', "0", 'hand.tap("words")', "0", "0", "0", F, say("mode"), 'hand.tap("link")', "0", 'hand.find("words").text = "Hello den"', "0", 'hand.tap("copy words")', "0"], "words")
        check("the words are read, copied, and shown", "Hello" in log and "fox\\nSee" in log and "SAID words" in log and "https://example.org/fox" in log, log)
        check("a link opens", "https://example.org/fox" in d.asked("xdg-open"), log + d.asked("xdg-open"))
        check("what was changed there is copied again", clip(d) == "Hello den", log)
        check("nothing is wrong in its words", quiet(log), log)
        d.tool("tesseract", "exit 1")
        code, log = d.run(program, ['hand.tap("words")', "0", "0", say("modal"), say("root.found.why"), key("Escape"), "0", say('"over " + modal')], *paper(d))
        check("no words are no accident", "SAID found" in log and "SAID over" in log and code == 0, log)
    # As usual: nobody asked for a window, so there is none.
    with desk(out / "desk") as d:
        take = ['chooser.set({ x: 1000, y: 80, w: 600, h: 200 })', "0", 'hand.tap("words")', *["0"] * 8, say('"still here"')]
        d.tool("tesseract", f'[ "$1" = --list-langs ] && printf "List of languages\\neng\\n" || cat {out}/table.tsv'); d.tool("zbarimg", "exit 4")
        code, log = d.run(program, take, "words")
        check("words go to the clipboard, and it ends by itself", clip(d).split() == ["Hello", "fox", "See", "https://example.org/fox", "now"] and "still here" not in log and code == 0, log + clip(d))
        check("a message says so", "Copied Hello" in d.asked("notify-send") and quiet(log), d.asked("notify-send") + log)
        d.clipboard.unlink(); d.tool("tesseract", "exit 1")
        code, log = d.run(program, take, "words")
        check("no words: that is said, and nothing is copied", "Nothing copied" in d.asked("notify-send") and clip(d) == "" and "still here" not in log, d.asked("notify-send") + log)
        rules = [h for h in d.heard if "window_rule" in h]
        check("its windows are to float in the middle", rules and "center = true" in rules[0] and "enabled = true" in rules[0], str(d.heard)[-600:])
    with desk(out / "desk", desktop={"pawFloat": False}) as d:
        d.run(program, ["0"], "home")
        check("unless that was switched off", any("enabled = false" in h for h in d.heard if "window_rule" in h), str(d.heard)[-600:])
    if not shutil.which("tesseract"): return print("     tesseract is not here: whether hidden words can be read was not tried")
    with desk(out / "desk") as d:
        words = paper(d)
        read = lambda f: subprocess.run(["tesseract", str(f), "-"], capture_output=True, text=True).stdout
        box = (40, 40), (960, 660)
        check("without a mark they can be read", "hunter2" in read(base), read(base))
        for tool in ("blur", "mosaic", "cover"):
            for old in saved(d): old.unlink()
            code, log = d.run(program, [*drawn([], tool, *box), 'hand.tap("save")', "0", "0"], *words)
            big = Image.open(saved(d)[0]).convert("L").crop((40, 40, 960, 660)); big.resize((1840, 1240)).save(out / f"hidden-{tool}.png")
            got = [w for w in read(out / f"hidden-{tool}.png").split() if len(w) > 2 and w.isalnum()]
            check(f"at its usual strength {tool} leaves nothing to read", not any(w.lower() in SECRET.lower() + " the quick brown fox jumps over lazy dog pictures screen words marks films" for w in got), got)

def theme():
    """Another theme while it is open, and without motion or hologram."""
    with desk(out / "desk") as d:
        words = paper(d)
        env = d.env | {"QT_QPA_PLATFORM": "offscreen", "QT_QUICK_BACKEND": "software", "RT_SHOT": str(out / "outside.png"), "RT_STEP": "900", "RT_WAIT": "1800", "RT_SCRIPT": "\n".join([*drawn([], "arrow", (100, 100), (300, 200)), say('"was " + Look.accent + studio.count'), "0", "0", "0", say('"now " + Look.accent + studio.count + studio.sel')])}
        p = subprocess.Popen([program, *words], env=env, stderr=subprocess.PIPE, text=True)
        time.sleep(4.2)
        (d.config / "new.json").write_text(json.dumps(d.desktop() | {"theme": "furarchy-ember"})); os.replace(d.config / "new.json", d.config / "hypr-shell.json")
        log = p.communicate(timeout=60)[1]
        was, now = (next((l.split(f"SAID {k} ")[1] for l in log.splitlines() if f"SAID {k} " in l), "") for k in ("was", "now"))
        check("another theme changes the colours and nothing else", was and now and was[:7] != now[:7] and now[7:] == "11" and quiet(log), log)
    for how in ({"hologram": False}, {"motion": False}, {"holoStyle": 50}, {"hologram": False, "motion": False}):
        with desk(out / "desk", desktop=how) as d:
            code, log = d.run(program, ['hand.over("desk", 420, 300)', 'chooser.set({ x: 100, y: 100, w: 300, h: 200 })', "0", key("A"), 'hand.tap("edit")', "0", "0", say("mode + Look.motion"), key("B"), "0", 'hand.tap("frame")', "0"])
            check(f"with {how}", f"SAID edit{str(how.get('motion', True)).lower()}" in log and quiet(log), log)

def film():
    """From the count to the panel after it, with a stand-in for the recorder."""
    # Its two parts, before and after the pause, are four seconds each. The player says much that is not ours.
    def ours(log): return not any(k in log for k in (".qml", "RT_SCRIPT", "TypeError"))
    def films(d): return sorted(d.films.glob("*")) if d.films.exists() else []
    with desk(out / "desk") as d:
        RIM = say('JSON.stringify([reel.count, reel.counting, reel.on, reel.at])')
        code, log = d.run(program, ['chooser.set({ x: 100, y: 100, w: 500, h: 250 })', "0", 'hand.tap("sound desktop")', 'hand.tap("film")', "0", RIM, "0", 'hand.tap("skip")', "0", "0", RIM, say('"clock " + hand.find("clock").text + " " + (reel.ms > 300)'), 'hand.tap("hold")', "0", "0", say('"held " + reel.hold + " " + reel.ms'), "0", "0", say('"held " + reel.hold + " " + reel.ms'), 'hand.tap("hold")', "0", "0", 'hand.tap("stop")', "0", "0", "0", "0", say('mode + " " + here.o.kind + " " + here.o.seconds + " " + here.o.bytes'), say('"strip " + here.strip.length')], "record")
        held = [l.split("SAID held ")[1] for l in log.splitlines() if "SAID held" in l]
        check("a count that can be skipped, then it films", "SAID [3,true,false" in log and "SAID [" in log and ",false,true," in log, log)
        check("the pill has a running clock", "SAID clock 00:0" in log and " true" in log, log)
        check("held, the clock stands still", len(held) == 2 and held[0] == held[1] and held[0].startswith("true"), log)
        check("then there is the film", len(films(d)) == 1 and "SAID film mp4 8" in log, f"{films(d)} {log}")
        check("nothing is wrong in its words", ours(log), log)
        check("what was filmed is what was chosen, without sound", '100,100 500x250' in d.asked("wf-recorder") and "-a" not in d.asked("wf-recorder").split(), d.asked("wf-recorder"))
        name = str(films(d)[0]) if films(d) else ""
        code, log = d.run(program, ["0", "0", 'hand.drag("begin", 200, 0)', "0", 'hand.drag("end", -100, 0)', "0", say('"cut " + here.from.toFixed(1) + " " + here.to.toFixed(1)'), 'hand.tap("cut")', *["0"] * 5, say('"now " + here.o.name + " " + here.o.seconds.toFixed(1)'), 'hand.tap("as gif")', *["0"] * 8, say('"done " + here.working + here.last'), 'hand.tap("copy")', "0", 'hand.tap("folder")', "0", 'hand.key("Delete")', "0", say("modal"), 'hand.tap("yes")', "0"], "open", name, shot="", RT_SHOT="")
        check("cut at both ends, as a new file", 1 < float(log.split("SAID cut ")[1].split()[0]) < 2.2 and 6.8 < float(log.split("SAID cut ")[1].split()[1]) < 7.8 and "SAID now" in log and len(films(d)) >= 2, f"{films(d)} {log}")
        check("made into a GIF", any(f.suffix == ".gif" and f.stat().st_size > 1000 for f in films(d)), f"{films(d)} {log}")
        check("copied, shown and, after a question, thrown away", "file://" in clip(d) and "SAID ask" in log and "trash" in d.asked("gio") and code == 0, d.asked("gio") + log)
        check("nothing is wrong in its words, up to here", ours(log), log)
        code, log = d.run(program, ['chooser.set({ x: 100, y: 100, w: 500, h: 250 })', "0", 'hand.tap("film")', "0", 'hand.key("Escape")', "0", "0"], "record", shot="", RT_SHOT="")
        check("Escape during the count: no film", code == 0 and '"recording":false' in subprocess.run([str(program), "record", "state"], env=d.env, capture_output=True, text=True).stdout.replace(" ", ""), log)
        code, log = d.run(program, ['hand.tap("take desk")', "0", 'hand.tap("film")', "0", say('"all " + reel.hidden + JSON.stringify(reel.at)'), 'hand.tap("cancel")', "0"], "record", shot="", RT_SHOT="")
        check("when all is filmed there is no place for the pill", "SAID all true" in log, log)

def start():
    """The start window: what to take, how, and the last ones."""
    with desk(out / "desk") as d:
        d.answers["j/animations"] = [[{"name": "global", "overridden": False, "enabled": True, "speed": 8}, {"name": "windows", "overridden": True, "enabled": True, "speed": 2}, {"name": "windowsOut", "overridden": False, "enabled": True, "speed": 0}, {"name": "fade", "overridden": True, "enabled": True, "speed": 2}], []]
        code, log = d.run(program, [say("mode + Rt.lists.recent.count"), 'hand.tap("home pointer")', "0", say('"pointer " + here.o.how.pointer'), 'hand.tap("start area")', *["0"] * 4, say('mode + " " + chooser.pointer + " [" + chooser.only + "]"'), 'hand.tap("desk", 420, 300)', "0", "0", say("mode"), 'hand.tap("save")', "0", "0"], "home")
        check("a choice is kept for all of Pawprint", d.desktop().get("pawPointer") is True and "SAID pointer true" in log, str(d.desktop()) + log)
        check("from there to an area, and to the editor", "SAID home0" in log and "SAID choose true []" in log and "SAID edit" in log and len(saved(d)) == 1, log)
        check("nothing is wrong in its words", quiet(log), log)
        code, log = d.run(program, [key("W"), *["0"] * 4, say('mode + " [" + chooser.only + "]"')], "home")
        check("only a window, by its key", "SAID choose [window]" in log, log)
        code, log = d.run(program, [key("S"), *["0"] * 5, say('mode + " " + here.sheet.w')], "home")
        check("the screen at once", "SAID edit 960" in log, log)
        name = saved(d)[0].name
        code, log = d.run(program, ["root.height = 1300", "0", say("Rt.lists.recent.count"), f'hand.over("recent {name}")', "0", f'hand.tap("trash {name}")', "0", 'hand.tap("no")', "0", f'hand.over("recent {name}")', "0", f'hand.tap("copy {name}")', "0", f'hand.tap("recent {name}", 20, 60)', "0", "0", say('mode + " " + here.sheet.unsaved')], "home")
        check("the last picture is there, can be copied and opened", "SAID 1" in log and "SAID edit false" in log and "file://" in clip(d) and "trash" not in d.asked("gio"), log)
        code, log = d.run(program, ["root.width = 720; root.height = 480", 'hand.tap("goal film")', "0", say("here.tight + here.goal"), 'hand.find("home microphone").clicked()', "0"], "home")
        check("in a small window, for films, with the microphone", "SAID truefilm" in log and d.desktop().get("pawSound") == "both" and quiet(log), str(d.desktop()) + log)

for name, test in list(globals().items()):
    if name in ("choose", "tools", "picture", "words", "theme", "film", "start") and callable(test) and (not only or name in only): test()
print("BAD:", bad)
sys.exit(bad > 0)
