"""Plugins and add-ons, used as a person would: with a made-up plugin, compiler and Hyprland."""
import json, os

GO = 'root.go("Plugins")', "0", "0", "0"
SOURCE = '''CIntValue>("plugin:%s:height", "Height", 15); CStringValue>("plugin:%s:mode", "Mode (soft, loud)", "soft");'''


def prepare(d, slow=""):
    """The shell as it is, beside plugins that are made up: nothing is built in the checkout."""
    root = d.at / "mirai"
    if not (root / "shell").exists():
        real = os.path.realpath(d.env["FURARCHY_SHELL"])
        (root / "plugins/fox").mkdir(parents=True, exist_ok=True)
        os.symlink(real, root / "shell"); os.symlink(os.path.dirname(real) + "/themes", root / "themes")
        (root / "plugins/fox/CMakeLists.txt").write_text("")
        (root / "plugins/fox/main.cpp").write_text(SOURCE % ("fox", "fox"))
        (root / "plugins/fox/plugin.json").write_text(json.dumps({"title": "Fox tail", "help": "A tail that follows each window"}))
    own = d.config / "hypr-plugins/owl"; own.mkdir(parents=True, exist_ok=True)
    (own / "CMakeLists.txt").write_text(""); (own / "main.cpp").write_text(SOURCE % ("owl", "owl")); (own / "plugin.json").write_text(json.dumps({"title": "Owl eyes", "help": ""}))
    d.env["FURARCHY_SHELL"] = str(root / "shell")
    d.answers["j/version"] = {"version": "0.57.2", "commit": "abcdef12"}
    # cmake as it talks, and the library it leaves: -S FROM -B TO, then --build TO.
    d.tool("cmake", f'''if [ "$1" = -S ]; then mkdir -p "$4"; echo "-- The CXX compiler identification is GNU 16.1.1"; echo "-- Configuring done (0.4s)"; echo "-- Generating done (0.0s)"; exit 0; fi
n=0; while [ $n -lt 8 ]; do n=$((n+1)); echo "[ $((n*100/8))%] Building CXX object CMakeFiles/plugin.dir/part$n.cpp.o"; {slow} done
echo x >"$2/lib$(basename "$(dirname "$2")").so"''')
    d.tool("Hyprland"); d.tool("xdg-open"); d.tool("git"); d.tool("bwrap")


def failing(d):
    prepare(d)
    d.tool("cmake", '[ "$1" = -S ] && exit 0\necho "[ 25%] Building CXX object CMakeFiles/fox.dir/main.cpp.o"\necho "/x/main.cpp:12:9: error: ‘CWindow’ has no member named ‘m_realPosition’; did you mean ‘m_position’?" >&2\nexit 2')


SHOTS = {
    "plugins": ({}, [*GO], 1200, 1500, prepare),
    "plugins-open": ({}, [*GO, 'hand.tap("plugin fox switch")', *["0"] * 5, 'hand.tap("addon snow")', "0", "0"], 1200, 1200, prepare),
    "plugins-building": ({}, [*GO, 'hand.tap("plugin fox switch")', *["0"] * 5], 1200, 900, lambda d: prepare(d, "sleep 1;")),
    "plugins-broken": ({"theme": "furarchy-ember"}, [*GO, 'hand.tap("plugin fox switch")', *["0"] * 5], 1200, 900, failing),
    "plugins-small": ({}, [*GO, 'hand.tap("plugin fox switch")', *["0"] * 5], 760, 520, lambda d: prepare(d, "sleep 1;")),
    "plugins-soft": ({"hologram": False}, [*GO, 'hand.tap("plugin fox switch")', *["0"] * 5], 1200, 1500, prepare),
    "plugins-still": ({"motion": False}, [*GO, 'hand.tap("plugin fox switch")', *["0"] * 5], 1200, 900, lambda d: prepare(d, "sleep 1;")),
    "plugins-opening": ({"holoDuration": 1200, "motionSpeed": 0.5}, [*GO, "root.arrive()", "0"], 1200, 820, prepare),
}


def test(t):
    say, check, P = t.say, t.check, t.P
    tap = lambda what: (f'page.reveal(hand.find("{what}"))', "0", f'hand.tap("{what}")', "0")
    toast = say('"toast " + text.text')
    on = lambda d: json.loads((d.config / "hyprland.json").read_text()).get("plugins", {}) if (d.config / "hyprland.json").exists() else {}
    chosen = lambda d: d.desktop().get("addons", {})
    help_ = lambda n: say(f'"help " + hand.find("plugin {n} help").text')
    quiet = lambda log: [l for l in log.strip().splitlines() if "SAID" not in l and not l.startswith("Rt: ")]
    with t.Desk(t.out / "desk") as d:
        prepare(d)
        so = d.at / "home/.local/share/furarchy/hypr-plugins"
        code, log = d.run(t.program, ["0", say('Rt.lists.plugins.rowCount() + " " + Rt.lists.addons.rowCount() + " " + Rt.lists.offers.rowCount()'), 'hand.tap("plugin fox switch")', *["0"] * 6, say(f'JSON.stringify(Rt.lists.plugins.get(0).options.map(o => o.title))'),
            f'const l = hand.find("plugin fox").parent.parent.parent.find("hypr:plugin:fox:mode").line; hand.tap(l, l.width - 40)', "0", "0", *tap("plugin fox folder")], "Plugins")
        check("plugins: those there are, and what one could get", "SAID 2 4 6" in log, log)
        check("plugins: switched on, it is built", on(d) == {"fox": True} and (so / "fox.for").read_text() == "0.57.2" and "--build" in d.asked("cmake") and "plugin" not in d.asked("Hyprland"), log + str(on(d)) + d.asked("cmake"))
        check("plugins: then its options are there, and can be set", 'SAID ["Height","Mode"]' in log and json.loads((d.config / "hyprland.json").read_text())["options"].get("plugin:fox:mode") == "loud", log)
        check("plugins: its folder", d.asked("xdg-open").strip().endswith("plugins/fox"), d.asked("xdg-open"))
        check("plugins: nothing is wrong in its words", not quiet(log), log)

        # Slowly: its own lines and numbers, one at a time, and stopped halfway.
        prepare(d, "sleep 1.5;")
        code, log = d.run(t.program, [*tap("plugin fox"), "0", 'hand.tap("plugin fox build")', "0", "0", "0", "0", say('hand.find("work what").text + " " + (Rt.state.pluginWork.share > 0.1) + " " + /part[0-9].cpp/.test(Rt.state.pluginWork.lines.join())'),
            'Rt.call("plugins.build", "owl").catch(e => console.warn("SAID " + e.message))', "0", 'root.go("Windows")', "0", "0", 'root.go("Plugins")', "0", "0", say('"still " + (Rt.state.pluginWork.over === false)'), 'hand.tap("stop work")', "0", "0", toast, say('"over " + Rt.state.pluginWork.over')], "Plugins")
        check("plugins: what the build says, as it comes", "SAID Building it for your Hyprland true true" in log, log)
        check("plugins: one after the other", "one at a time: fox is not done yet" in log, log)
        check("plugins: it goes on while one is elsewhere, and can be stopped", "SAID still true" in log and "SAID toast Stopped." in log and "SAID over true" in log, log)
        failing(d)
        code, log = d.run(t.program, [*tap("plugin fox"), "0", 'hand.tap("plugin fox build")', *["0"] * 4, say('hand.find("work what").text + ": " + Rt.state.pluginWork.bad'), 'hand.tap("copy work")', "0", toast], "Plugins")
        check("plugins: why it does not build, with all it said to copy", "SAID It did not work: fox does not build with this Hyprland: /x/main.cpp:12:9: error:" in log and "SAID toast Copied." in log, log)

        # One of your own proves itself in a second Hyprland, which here ends at once.
        prepare(d)
        code, log = d.run(t.program, ['hand.tap("plugin owl switch")', *["0"] * 6, say("Rt.state.pluginWork.bad")], "Plugins")
        check("plugins: one that ends Hyprland stays off", "SAID owl makes Hyprland crash, so it stays off" in log and not on(d).get("owl"), log + str(on(d)))
        # Built for another Hyprland; then one that ended with it.
        d.answers["j/version"] = {"version": "0.60.0", "commit": "ffff"}
        code, log = d.run(t.program, ["0", help_("fox")], "Plugins")
        check("plugins: one from before an update says so", "SAID help Built for another Hyprland, so it is asleep." in log, log)
        (so / "fox.trying").write_text("somebody else")
        code, log = d.run(t.program, ["0", help_("fox"), say('Rt.lists.plugins.get(0).on'), 'hand.tap("plugin fox switch")', *["0"] * 5, help_("fox")], "Plugins")
        check("plugins: one that ended Hyprland is left out until it is built again", "SAID help Left out: Hyprland ended soon after loading it." in log and "SAID false" in log and "SAID help A tail" in log and (so / "fox.for").read_text() == "0.60.0", log)

        # Add-ons for the shell.
        code, log = d.run(t.program, [*tap("addon snow switch"), *tap("addon snow"), 'const l = body.item.find("flakes").line; hand.tap(l, l.width - 18 - 94 - 210 + 202)', "0", "0", say('"n" + Rt.lists.addons.get(2).options[0].v'), 'hand.key("Ctrl+Z")', "0", 'hand.key("Ctrl+Z")', "0", say('"back " + Rt.lists.addons.get(2).on')], "Plugins")
        check("plugins: an add-on is switched, set and undone", "SAID n200" in log and "SAID back false" in log and chosen(d) == {}, log + str(chosen(d)))

        # From the net, with a stand-in for git that makes a project.
        d.tool("git", 'case "$*" in *checkout*) for a in "$@"; do [ "$b" = -C ] && at=$a; b=$a; done; mkdir -p "$at"; echo "Receiving objects:  40% (4/10)"; printf \'%s\' \'{"title":"Rain","options":[]}\' >"$at/addon.json"; echo >"$at/Bar.qml";; esac')
        code, log = d.run(t.program, ['page.reveal(hand.find("address"))', "0", 'hand.tap("address")', 'hand.type("http://bad")', 'hand.key("Return")', *["0"] * 3, say('"bad " + Rt.state.pluginWork.bad'), 'hand.tap("address")', 'hand.key("Ctrl+A")', 'hand.type("https://github.com/who/rain")', 'hand.tap("get")', *["0"] * 4, toast, say('Rt.lists.addons.rowCount() + "|" + hand.find("address").input.text + "|"')], "Plugins")
        check("plugins: an address that is none is refused", "SAID bad the address must begin with https://" in log or "must begin with https://" in log, log)
        check("plugins: an add-on from any address", "SAID toast The add-on rain is here. Switch it on above." in log and "SAID 5||" in log, log)
        check("plugins: the shell is told", "addon reload" in (t.out / "den.log").read_text(), "")

        # One's own.
        code, log = d.run(t.program, ['page.reveal(hand.find("name"))', "0", 'hand.tap("name")', 'hand.type("My Meter")', 'hand.tap("make addon")', "0", "0", 'hand.tap("name")', 'hand.type("Bend")', 'hand.tap("make plugin")', "0", "0", say('Rt.lists.addons.rowCount() + " " + Rt.lists.plugins.rowCount()')], "Plugins")
        check("plugins: one's own are begun", (d.config / "addons/my-meter/Bar.qml").exists() and (d.config / "hypr-plugins/bend/main.cpp").exists() and "SAID 6 3" in log, log)
        # One that came from the net goes after a question.
        net = so / "src/who-tail"; net.mkdir(parents=True, exist_ok=True)
        (net / "hyprpm.toml").write_text("[repository]\nname='x'\n[tail]\noutput='tail.so'\nbuild=['make']\n"); (net / "tail.so").write_text("x"); (so / "tail.so").write_text("x")
        code, log = d.run(t.program, ["0", *tap("plugin tail"), *tap("plugin tail remove"), 'hand.key("Escape")', "0", say('"there " + Rt.lists.plugins.rowCount()'), 'hand.tap("plugin tail remove")', "0", 'hand.tap("yes")', "0", "0", toast, say('"left " + Rt.lists.plugins.rowCount()')], "Plugins")
        check("plugins: what came from the net goes after a question", "SAID there 4" in log and "SAID toast tail is gone." in log and "SAID left 3" in log and not net.exists(), log)
        # Search leads to an option of a plugin.
        d.answers["j/version"] = {"version": "0.60.0", "commit": "ffff"}
        code, log = d.run(t.program, ["0", 'hand.key("Ctrl+K")', "0", 'hand.type("tail that")', 'hand.key("Escape")', "0", 'root.lead({ go: "Plugins", row: "hypr:plugin:fox:height" })', *["0"] * 4, say(f'here.name + " " + {P}.open')], "Windows")
        check("plugins: a found option opens its plugin", "SAID Plugins plugin fox" in log, log)
