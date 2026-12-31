"""Animations, used as a person would."""
import json, os, pathlib, shutil, time

def vortex(d): (d.config / "hyprland.json").write_text(json.dumps({"plugins": {"vortex": True}}))
OPEN = 'root.go("Animations")', "0", "0", "0"
def at(y): return f"page.contentY = {y}", "0"
ONE = at("page.contentHeight - page.height - 560")

SHOTS = {
    "animations": ({}, [*OPEN, "0", "0"], 1200, 820, vortex),
    "animations-films": ({}, [*OPEN, *at(470), "0", "0"], 1200, 820, vortex),
    "animations-one": ({}, [*OPEN, *ONE, 'hand.tap("curve Overshoot")', "0", "0"], 1200, 820, vortex),
    "animations-drag": ({"motionSpeed": 0.5}, [*OPEN, *ONE, 'hand.tap("leaf workspaces")', "0", 'hand.tap("curve Rubber")', "0"], 1200, 820, vortex),
    "animations-off": ({}, [*OPEN, "0", "0"], 1200, 820),
    "animations-ember": ({"theme": "furarchy-ember"}, [*OPEN, *["0"] * 5], 1200, 820, vortex),
    "animations-small": ({}, [*OPEN, *["0"] * 5], 760, 520, vortex),
    "animations-small-one": ({}, [*OPEN, *["0"] * 3, 'page.contentY = hand.find("leaf windowsIn").mapToItem(page.contentItem, 0, 0).y - 60', "0"], 760, 1000, vortex),
    "animations-soft": ({"hologram": False}, [*OPEN, *["0"] * 5], 1200, 1500, vortex),
    "animations-still": ({"motion": False}, [*OPEN, "0"], 1200, 1500, vortex),
    "animations-opening": ({"holoDuration": 1200, "motionSpeed": 0.5}, [*OPEN, *["0"] * 5, "root.arrive()", "0"], 1200, 820, vortex),
}

def said(log): return [l.split("SAID ", 1)[1] for l in log.splitlines() if "SAID " in l]
# What a command refuses is noted there as well.
def quiet(log): return all("SAID" in l or l.startswith("Rt: ") for l in log.strip().splitlines())

def workshop(d, root):
    """A copy of the plugin to build, with a compiler that only pretends, and a Hyprland to build it for."""
    at = d.at / "mirai"; shutil.rmtree(at, ignore_errors=True); at.mkdir()
    (at / "shell").symlink_to(root / "shell")
    shutil.copytree(root / "plugins/vortex", at / "plugins/vortex", ignore=shutil.ignore_patterns("build"))
    d.env["FURARCHY_SHELL"] = str(at / "shell")
    d.tool("cmake", '[ -e "$0.broken" ] && { echo "error: no such header" >&2; exit 1; }\n[ "$1" = -S ] && mkdir -p "$4"\n[ "$1" = --build ] && { sleep 1; echo so >"$2/furarchy-vortex.so"; }')
    d.answers["j/version"] = {"version": "0.57.2", "commit": "abc"}
    return at / "plugins/vortex"

def test(t):
    say, P = t.say, t.P
    A = "Rt.state.animation"
    says = say('hand.find("vortex says").text')
    with t.Desk(t.out / "desk-animations") as d:
        source = workshop(d, pathlib.Path(__file__).resolve().parents[4])
        desk = lambda: json.loads((d.config / "hyprland.json").read_text())
        option = lambda k: desk()["options"].get(f"plugin:vortex:{k}")
        code, log = d.run(t.program, ["0", says, say('!!hand.find("film Iris")'), 'hand.tap("vortex")', says, say('hand.find("vortex").enabled'), *["0"] * 5, says, say('!!hand.find("film Iris") + " " + Rt.state.films.all.length')], "Animations")
        w = said(log)
        t.check("without the plugin only its switch is there", w[0].startswith("Enable Vortex") and w[1] == "false", log)
        t.check("switching it on builds it, and says so meanwhile", w[-2].startswith("Choose separate opening") and w[-1] == "true 14" and "--build" in d.asked("cmake") and desk()["plugins"] == {"vortex": True}, log + str(w))
        t.check("nothing is wrong in its words", quiet(log), log)

        code, log = d.run(t.program, ["0", 'hand.tap("film Particles")', "0", say('hand.find("opens").text + " " + hand.find("closes").text'), f'page.reveal(hand.find("closes Iris"))', "0", 'hand.tap("closes Iris")', "0", say('hand.find("closes").text'), 'hand.key("Ctrl+Z")', "0", say("Rt.state.films.closes + text.text"),
            'page.contentY = 0', "0", 'hand.tap("pause")', say(f'{P}.worn + " " + hand.find("phase").text'), "0", "0", say(f'{P}.worn + " " + hand.find("phase").text'), 'hand.tap("pause")', "0", say(f'{P}.worn'), 'hand.tap("replay")', say(f'{P}.worn')], "Animations")
        w = said(log)
        t.check("a film is taken for both, or one of them", w[:2] == ["Particles Particles", "Iris"] and option("open_style") == 8, log)
        t.check("one step to undo", w[2].startswith("8Undone: Window effect"), log)
        t.check("a pause keeps the picture, and it goes on from there", w[3] == w[4] and "PAUSED" in w[3].upper() and 0 < float(w[5]) - float(w[3].split()[0]) < 2.5, log)
        t.check("a replay begins anew", float(w[6]) < 0.9 and quiet(log), log)

        code, log = d.run(t.program, ["0", say(f'{P}.seen'), 'page.contentY = page.contentHeight - page.height', "0", say(f'{P}.seen'), 'root.go("Windows")', "0", "0"], "Animations")
        w = said(log)
        t.check("only films in sight play", 2 <= int(w[0]) <= 10 and int(w[1]) < 3 and quiet(log), log)

        code, log = d.run(t.program, ["0", 'page.reveal(hand.find("film Snappy"))', "0", 'hand.tap("film Snappy")', "0", say("Rt.state.animations.worn"), 'hand.tap("slower")', "0", say("Rt.state.animations.worn + Rt.state.animations.list[0].says"), 'hand.tap("faster")', "0"], "Animations")
        t.check("a whole style, slower and faster", said(log) == ["1", "null275 ms"] and abs(desk()["animations"]["windowsIn"]["time"] - 2.2) < 0.01, log)

        go = 'page.reveal(hand.find("bezier"))', "0"
        code, log = d.run(t.program, ["0", *go, 'hand.tap("leaf workspaces")', "0", say('hand.find("act").shown'), 'hand.tap("curve Glide")', "0", 'hand.drag("handle 0", 60, 40)', "0", say(f'JSON.stringify({A}.curve.bezier)'), 'hand.key("Shift+Right")', "0", say(f'JSON.stringify({A}.curve.bezier)'),
            'hand.drag("handle 1", 900, -900)', "0", say(f'JSON.stringify({A}.curve.bezier.slice(2))'), 'hand.key("Ctrl+Z")', "0", say("text.text"), say(f'{A}.way.length + " " + hand.find("bezier").shown.length')], "Animations")
        w = said(log)
        t.check("one is chosen, and its film follows", w[0] == "workspaces", log)
        a, b = json.loads(w[1]), json.loads(w[2])
        t.check("a handle is dragged, and moved with the keys", a[0] > 0.3 and a[1] < 0.8 and a[2:] == [0.32, 1] and abs(b[0] - a[0] - 0.05) < 0.001, log)
        t.check("as far as it may go", w[3] == "[1,1.5]", log)
        t.check("a curve is one step to undo", w[4] == "Undone: Switch workspace." or w[4].startswith("Undone: Switch workspace"), log)
        t.check("the curve that is drawn is the one that is meant", w[5] == "91 91" and quiet(log), log)

        code, log = d.run(t.program, ["0", *go, 'hand.tap("curve Rubber")', "0", "0", say(f'{A}.curve.spring'), 'page.reveal(hand.find("damping"))', "0", 'const l = hand.find("damping").bar; hand.tap(l, l.width - 8)', "0", 'const m = hand.find("takes").bar; hand.tap(m, m.width - 8)', "0", *go, 'hand.tap("leaf on")', "0", say("Rt.state.animations.list[0].says"), f'hand.tap("leaf windowsMove")', "0", say(f'{A}.hows.length')], "Animations")
        a = desk()["animations"]["windowsIn"]
        t.check("a spring with its damping, how long it takes, and off", a["curve"] == {"spring": [160.0, 60.0]} and a["time"] == 20.0 and a["on"] is False and said(log)[1] == "off", str(a) + log)
        t.check("what has no styles offers none", said(log)[2] == "0" and quiet(log), log)

        code, log = d.run(t.program, ['hand.key("Ctrl+K")', "0", 'hand.type("windows close with")', "0", 'hand.key("Return")', "0", "0", "0", say('here.name + " " + (page.contentY > 200)')], "Windows")
        t.check("search leads to the effects", said(log) == ["Animations true"] and quiet(log), log)

        # The plugin grows with Mirai: then it is built again.
        os.utime(source / "main.cpp", (time.time() + 5, time.time() + 5))
        code, log = d.run(t.program, ["0", says, 'hand.tap("rebuild")', *["0"] * 6, say("text.text"), 'hand.tap("preview")', "0"], "Animations")
        t.check("an old build is noticed and made again", said(log)[0].startswith("Build the current version") and said(log)[1] == "Vortex works with this Hyprland." and any("plugin load" in h or h == "reload" for h in d.heard), log)
        t.check("a real window to look at", "preview" in (t.out / "den.log").read_text() and quiet(log), log)

        # Hyprland ended soon after it had loaded it.
        made = d.at / "home/.local/share/furarchy/hypr-plugins"
        (made / "vortex.trying").write_text("another")
        code, log = d.run(t.program, ["0", says, say('!!hand.find("rebuild")')], "Animations")
        t.check("one that Hyprland did not live with is paused", said(log)[0].startswith("Vortex was paused after Hyprland exited") and said(log)[1] == "true" and quiet(log), log)
        (d.tools / "cmake.broken").write_text("")
        (d.config / "hyprland.json").write_text(json.dumps(desk() | {"plugins": {"vortex": False}}))
        code, log = d.run(t.program, ["0", 'hand.tap("vortex")', "0", "0", "0", say("text.text"), say('hand.find("vortex").on + " " + hand.find("vortex").enabled')], "Animations")
        t.check("what does not build stays off, and that is said", "does not build with this Hyprland: error: no such header" in said(log)[0] and said(log)[1] == "false true" and quiet(log), log)

    with t.Desk(t.out / "desk-animations", desktop={"motion": False}) as d:
        vortex(d)
        code, log = d.run(t.program, ["0", say('hand.find("phase").text'), say('Math.round(hand.find("worn film").gone * 100) + " " + hand.find("replay").enabled'), *go, 'hand.tap("curve Overshoot")', "0", say('hand.find("act").v')], "Animations")
        w = said(log)
        t.check("without motion there are pictures of the middle", w[0].startswith("Still") and w[1] == "45 false" and w[2] == "1" and quiet(log), log)
