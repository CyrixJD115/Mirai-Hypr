"""Themes and Theme Studio, used as a person would."""
import json, pathlib, shutil

ROOT = pathlib.Path(__file__).resolve().parents[4]
def art(name): return str(next((ROOT / "themes").glob(f"*/backgrounds/{name}*")))

def own(d, name="fox-den", title="Fox den", **more):
    """A theme that was made here, with pictures of its own."""
    at = d.config / "themes" / name; (at / "backgrounds").mkdir(parents=True)
    base = ROOT / "themes/furarchy-twilight"
    shutil.copy(base / "colors.toml", at); shutil.copy(base / "logo.png", at)
    files = [f.name for f in sorted((base / "backgrounds").glob("*.webp"))]
    for f in files: shutil.copy(base / "backgrounds" / f, at / "backgrounds")
    (at / "theme.json").write_text(json.dumps({"title": title, "logo": "logo.png", "wallpaper": files[0], "wallpapers": files, "effect": "drift", "den": True} | more))
    return at

GO = ['root.go("Themes")', "0", "0", "0"]
STUDIO = [*GO, 'hand.tap("edit")', "0", "0", "0"]
HARD = 'root.ask("studio.do", { do: "color", key: "dark_foreground", to: "#20304A" }); root.ask("studio.do", { do: "color", key: "red", to: "#401020" })'
def many(d):
    own(d); own(d, "long", "A theme with a very long name that goes on and on until nobody reads it"); own(d, "plain", "No pictures", wallpapers=[], wallpaper="", logo="none.png")
SHOTS = {
    "themes": ({}, GO, 1200, 1100, many),
    "themes-synth": ({"theme": "furarchy-synth"}, GO, 1200, 820),
    "themes-small": ({"theme": "fox-den"}, GO, 760, 520, many),
    "themes-soft": ({"hologram": False}, GO, 1200, 820),
    "themes-still": ({"motion": False}, GO, 1200, 820),
    "themes-hot": ({}, [*GO, 'hand.over("theme fox-den", 60, 60)', "0"], 1200, 1300, many),
    "themes-deleting": ({}, [*GO, 'hand.over("theme fox-den", 60, 60)', 'hand.tap("delete fox-den")', "0"], 1200, 820, many),
    "themes-opening": ({"holoDuration": 1200, "motionSpeed": 0.5}, [*GO, "0", "root.arrive()"], 1200, 820),
    # The middle of the wave is beside the others, in `desk`.
    "themes-wearing": ({}, [*GO, "0", 'hand.tap("theme furarchy-ember")', 'hand.shot("../themes-wave.png")'], 1200, 820),
    "studio": ({}, STUDIO, 1200, 1400),
    "studio-hard": ({"theme": "furarchy-ember"}, [*STUDIO, HARD, "0", "0"], 1200, 820),
    "studio-modern": ({}, [*STUDIO, "body.item.children[0].item.look(0)", "0"], 1200, 820),
    "studio-half": ({}, [*STUDIO, "body.item.children[0].item.look(50)", "0"], 1200, 820),
    "studio-small": ({}, [*STUDIO, HARD, "0"], 760, 520),
    "studio-small-down": ({}, [*STUDIO, HARD, "0", "page.contentY = 700", "0"], 760, 700),
    "studio-soft": ({"hologram": False}, STUDIO, 1200, 1400),
    "studio-still": ({"motion": False}, STUDIO, 1200, 820),
    "studio-opening": ({"holoDuration": 1200, "motionSpeed": 0.5}, [*GO, *["0"] * 8, 'hand.over("theme furarchy-ember")', "0", "0", 'hand.tap("copy furarchy-ember")', "0", "0", 'hand.shot("../studio-middle.png")'], 1200, 820),
    "studio-turned": ({}, [*STUDIO, 'root.ask("studio.do", { do: "turn", to: { hue: 140, color: 1.3, depth: 1 } })', "0"], 1200, 820),
}


def test(t):
    say, check = t.say, t.check
    P = "body.item"
    S = P + ".children[0].item"          # Theme Studio
    D = "Rt.state.studio"
    # What Rust refuses Rt writes down as well.
    quiet = lambda log: all("SAID" in l or l.startswith("Rt: ") for l in log.strip().splitlines())
    def seen(log): return [l.split("SAID ")[1] for l in log.splitlines() if "SAID " in l]
    PIN = 'underway.pin = hand.find("theme mirai")'
    with t.Desk(t.out / "desk") as d:
        # The trash is the desktop's; here it is a folder.
        d.tool("gio", f'mkdir -p {d.at}/home/trash && mv "$2" {d.at}/home/trash/')
        own(d); mine = d.config / "themes"
        code, log = d.run(t.program, [say(f'hand.find("cards").count + " " + hand.find("worn").text'), PIN, "page.contentY = 20", 'hand.tap("theme furarchy-ember", 60, 40)', "0", "0",
            say('text.text + " " + hand.find("worn").text + " " + Look.o.theme + " " + page.contentY'), say('underway.pin === hand.find("theme mirai")'), say('[hand.find("theme mirai").t.worn, hand.find("theme furarchy-ember").t.worn]'),
            'hand.key("Ctrl+Z")', "0", say('Look.o.theme'), "page.contentY = 0", 'hand.tap("picture 2")', "0", say('hand.find("picture 2").on + " " + hand.find("picture 0").on')], "Themes")
        s = seen(log)
        check("cards of all themes, and the one that is worn", s[0] == "9 Mirai", log)
        check("a press wears it, and the cards stay the same ones", s[1] == "Wearing Ember. Ember Ember 20" and s[2:4] == ["true", "false,true"], log)
        check("that can be undone", s[4] == "Mirai" and d.desktop()["theme"] == "mirai", log)
        check("another of its wallpapers", s[5] == "true false" and "tide" in d.desktop()["wallpaper"], log + json.dumps(d.desktop()))
        check("nothing is wrong in its words", quiet(log), log)

        code, log = d.run(t.program, ['hand.find("theme mirai").forceActiveFocus(Qt.TabFocusReason)', 'hand.key("Right")', 'hand.key("Right")', say("activeFocusItem.objectName"), 'hand.key("Down")', "0", say("activeFocusItem.objectName"), 'hand.key("Return")', "0", say("Look.o.theme"), 'hand.key("Tab")', say("activeFocusItem.objectName")], "Themes")
        s = seen(log)
        check("arrows lead from card to card, Enter wears, Tab leads to its tools", s == ["theme fox-den", "theme furarchy-midnight", "Midnight", "copy furarchy-midnight"] and quiet(log), log)

        # Deleting asks, and what is worn cannot be deleted.
        code, log = d.run(t.program, ['hand.over("theme fox-den", 60, 60)', 'hand.tap("delete fox-den")', "0", say("root.question.title"), 'hand.tap("no")', "0", say('hand.find("cards").count'), 'hand.over("theme fox-den", 60, 60)', 'hand.tap("delete fox-den")', "0", 'hand.tap("yes")', "0", "0", say('text.text + " " + hand.find("cards").count')], "Themes")
        check("deleting asks first", seen(log)[:2] == ["Delete Fox den?", "9"], log)
        check("and leads into the trash", seen(log)[2] == "It's in the trash. 8" and (d.at / "home/trash/fox-den/theme.json").exists() and quiet(log), log)
        own(d); (d.config / "hypr-shell.json").write_text(json.dumps(d.desktop() | {"theme": "fox-den"}))
        code, log = d.run(t.program, [say('[hand.find("delete fox-den"), hand.find("edit").words]'), 'root.ask("themes.delete", "fox-den")', "0", say("text.text"), 'root.ask("themes.delete", "furarchy-ember")', "0", "0", say("text.text")], "Themes")
        check("not the one that is worn, and none that came with the desktop", seen(log)[0] == ",Edit" and "another theme" in seen(log)[1] and "made in Den" in seen(log)[2], log)

        # The studio: the window wears the draft, and gives the old colours back.
        (d.config / "hypr-shell.json").write_text(json.dumps(d.desktop() | {"theme": "mirai", "wallpaper": ""}))
        code, log = d.run(t.program, ['hand.tap("edit")', *["0"] * 2, say(f'[here.name, {P}.name, {P}.large, activeFocusItem === hand.find("title").input]'), 'hand.tap("colour blue")', say('hand.find("chosen").text + " " + hand.find("code").input.text'),
            'hand.find("code").input.text = ""', 'hand.tap("code")', 'hand.type("#ff")', "0", say('[hand.find("code").wrong, hand.find("save").enabled, Look.second]'), 'hand.type("8800")', "0", say(f'[hand.find("code").wrong, hand.find("save").enabled, Look.second, Look.o.draft.blue, {D}.changed]'),
            'hand.key("Ctrl+Z")', "0", say("Look.second"), 'hand.key("Ctrl+Y")', "0", say("Look.second"),
            'hand.tap("cancel")', "0", say("root.question.title"), 'hand.tap("no")', "0", say(f'{D} !== null'), 'root.go("Windows")', "0", 'hand.tap("no")', "0", say("here.name + nav.here"), 'hand.tap("cancel")', "0", 'hand.tap("yes")', "0", "0", say(f'[{D} === null, Look.second, hand.find("worn").text, here.large]')], "Themes")
        s = seen(log)
        check("a copy opens in the studio, at its name", s[0] == "Themes,Theme Studio,Mirai copy,true", log)
        check("a colour has its code; half a code is red and changes nothing", s[1].startswith("Second #") and s[2] == "true,false," + s[1].split()[1].lower(), log)
        check("a whole one is worn by the window", s[3] == "false,true,#ff8800,#FF8800,true", log)
        check("undo and redo belong to the draft", s[4] == s[1].split()[1].lower() and s[5] == "#ff8800", log)
        check("leaving asks when something would be lost, everywhere", s[6] == "Leave without saving?" and s[7] == "true" and s[8] == "ThemesThemes", log)
        check("and then the old colours are back", s[9] == f"true,{s[4]},Mirai,What everything wears", log)
        check("nothing was saved, and nothing is wrong in its words", d.desktop()["theme"] == "mirai" and [p.name for p in mine.iterdir()] == ["fox-den"] and quiet(log), log)

        pics = f'["{art("01-first")}", "{art("03-tide")}"]'
        code, log = d.run(t.program, ['hand.key("Ctrl+N")', "0", "0", say(f'[{P}.large, hand.find("save").enabled, {D}.pictures]'), 'hand.key("Ctrl+S")', "0", say("text.text"), 'hand.type("Neon Den")', "0", say(f"{P}.large"),
            f'root.choose = q => Promise.resolve(q.many ? {pics} : ["{ROOT}/themes/furarchy-ember/logo.png"])', 'page.reveal(hand.find("add"))', "0", 'hand.tap("add")', "0", 'hand.tap("logo")', "0", say(f"[{D}.pictures, {D}.cover.split('/').pop(), {D}.logo.split('/').pop(), Look.o.logo.includes('ember')]"),
            'page.reveal(hand.find("extract"))', "0", 'hand.tap("gallery 1")', "0", say(f"{D}.cover.split('/').pop()"), 'hand.tap("extract")', "0", "0", "0", "0", say(f"[Rt.state.undo, Look.accent !== '#7bf4db']"), 'hand.tap("remove 0")', "0", say(f"[{D}.pictures, {D}.cover.split('/').pop()]"),
            'hand.find("harmony across").clicked()', "0", say("Rt.state.undo"), f'{S}.act({{ do: "effect", to: "aurora" }})', "0", 'hand.key("Ctrl+S")', "0", "0", "0", say('[text.text, hand.find("worn").text, Rt.state.themes.about, hand.find("cards").count, root.holding]')], "Alerts")
        s = seen(log)
        check("Ctrl+N begins a new one from every page, with nothing but the colours", s[0] == "A theme without a name,false,0", log)
        check("without a name it is not saved, and that is said", s[1] == "Give the theme a name first." and s[2] == "Neon Den", log)
        check("pictures and a logo, chosen with the desktop's dialog", s[3] == "2,01-first-light.webp,logo.png,true" and s[4] == "03-tide.webp", log)
        check("colours of the cover; a picture less", s[5] == "Colours of the cover,true" and s[6] == "1,03-tide.webp", log)
        check("Ctrl+S saves and wears it", s[7] == "Opposite" and s[8] == "Wearing Neon Den.,Neon Den,Aurora · 1 wallpaper,10,", log)
        made = json.loads((mine / "neon-den/theme.json").read_text())
        check("the pack has what was chosen, and no position on the scale", made == {"title": "Neon Den", "logo": "logo.png", "wallpaper": "03-tide.webp", "wallpapers": ["03-tide.webp"], "effect": "aurora", "mark": [], "den": True} and d.desktop()["theme"] == "neon-den", json.dumps(made))
        check("nothing is wrong in its words", quiet(log), log)

        # Editing the worn one again: a new cover replaces the wallpaper that was chosen from it.
        (d.config / "hypr-shell.json").write_text(json.dumps(d.desktop() | {"theme": "fox-den", "wallpaper": str(mine / "fox-den/backgrounds" / sorted(f.name for f in (mine / "fox-den/backgrounds").iterdir())[1])}))
        code, log = d.run(t.program, ['hand.tap("edit")', "0", "0", say(f"[{D}.name, {D}.changed]"), 'page.reveal(hand.find("gallery 2"))', "0", 'hand.tap("gallery 2")', "0", 'hand.tap("save")', "0", "0", "0", say('hand.find("worn").text'),
            'hand.tap("edit")', "0", "0", 'hand.key("Escape")', 'hand.key("Escape")', "0", "0", say(f'[{D} === null, root.over]')], "Themes")
        made = json.loads((mine / "fox-den/theme.json").read_text())
        check("another cover is worn at once", made["wallpaper"] == "02-crest.webp" and d.desktop()["wallpaper"] == "" and seen(log)[0] == "fox-den,false" and seen(log)[1] == "Fox den", log + json.dumps(made) + json.dumps(d.desktop()))
        check("Escape leaves; without a change nobody asks", seen(log)[2] == "true,", log)

        # Contrast, and everything turned together.
        code, log = d.run(t.program, ['hand.tap("copy mirai")', "0", "0", f'{S}.act({{ do: "color", key: "foreground", to: "#101828" }})', "0", say(f'[hand.find("warning").text, {S}.sure.hslLightness > 0.6]'), 'hand.tap("repair")', "0", "0", say(f"[{D}.checks.every(c => c.good), Rt.state.undo]"),
            'page.reveal(hand.find("turn hue"))', "0", 'underway.a = String(Look.accent); hand.drag("turn hue", 60, 0)', "0", say(f'[{D}.turn.hue > 10, String(Look.accent) !== underway.a, Look.o.draft.red]'), 'hand.key("Ctrl+Z")', "0", say(f"[{D}.turn.hue, String(Look.accent) === underway.a, Rt.state.undo]"),
            'hand.tap("turn depth", hand.find("turn depth").width - 9)', "0", say(f"[{D}.turn.depth, Look.bg.hslLightness < 0.05, {D}.checks.every(c => c.good)]"),
            say(f'[{S}.st.at, {S}.st.radius]'), f'{S}.look(0)', "0", say(f'[{S}.st.at, {S}.st.radius, {S}.st.name, {D}.changed]')], "Themes")
        s = seen(log)
        check("says what is hard to read, and repairs it with one press", s[0] == "Hard to read on this background: text.,true" and s[1] == "true,Easier to read", log)
        check("all colours turn together, red stays red", s[2] == "true,true,#FF7E8A" or s[2].startswith("true,true,#"), log)
        check("a drag is one step back", s[3].startswith("0,true,Easier"), log)
        check("the base goes to nearly black, and can still be read", s[4] == "1,true,true", log)
        check("seen from futuristic to modern", s[5].startswith("100,2.5") and s[6].startswith("0,24,Modern"), log)
        check("nothing is wrong in its words", quiet(log), log)

        # From other programs and to them.
        good = json.loads((ROOT / "themes/example.mirai.json").read_text())
        (d.at / "bad.json").write_text("{"); (d.at / "good.json").write_text(json.dumps(good))
        put = lambda x: f"Rt.copy({json.dumps(x)})"
        code, log = d.run(t.program, ['hand.tap("prompt")', "0", say("text.text"), 'hand.tap("paste")', "0", say(f"[text.text.slice(0, 10), text === null, {D} === null]"), 'Rt.copy("")', 'hand.tap("paste")', "0", say("text.text"),
            put("```json\n" + json.dumps(good) + "\n```"), 'hand.tap("paste")', "0", "0", "0", say(f"[{P}.large, {D}.name, Look.o.draft.accent]"), 'hand.tap("cancel")', "0", "0",
            f'root.choose = q => Promise.resolve([q.dir ? "{d.at}/home" : "{d.at}/bad.json"])', 'hand.tap("import")', "0", say(f'[text.text.slice(0, 12), {D} === null]'), f'root.choose = q => Promise.resolve(["{d.at}/good.json"])', 'hand.tap("import")', "0", "0", say(f"{P}.large"), 'hand.tap("cancel")', "0", "0",
            f'root.choose = q => Promise.resolve(["{d.at}/home"])', 'hand.tap("export")', "0", "0", say("text.text"), 'hand.tap("export")', "0", "0", say("text.text"), 'root.choose = q => Promise.resolve([])', 'hand.tap("import")', "0", say(f"{D} === null")], "Themes")
        s = seen(log)
        check("the prompt for an AI is copied", s[0].startswith("Prompt copied."), log)
        check("what is no theme is refused with words, and the page stays", s[1] == "Theme JSON,false,true" and s[2] == "copy the theme JSON first", log)
        check("a theme from the clipboard is only looked at", s[3] == f'{good["title"]},,{good["colors"]["accent"]}' and not (mine / "jade-rain").exists(), log)
        check("a broken file is refused, a good one opens", s[4] == "Theme JSON —,true" and s[5] == good["title"], log)
        check("the worn one is exported, and never over another", s[6].startswith("Exported to ") and json.loads((d.at / "home/fox-den/theme.mirai.json").read_text())["title"] == "Fox den" and "new folder" in s[7], log)
        check("choosing nothing does nothing", s[8] == "true" and quiet(log), log)

        # A picture that is none, another theme by another program, and a search while something is not saved.
        (d.at / "bad.png").write_text("no picture")
        code, log = d.run(t.program, ['hand.tap("new")', "0", "0", f'root.choose = q => Promise.resolve(["{d.at}/bad.png", "{art("03-tide")}"])', 'page.reveal(hand.find("add"))', "0", 'hand.tap("add")', "0", say(f"[text.text.length > 10, {D}.pictures]"), 'root.wear("furarchy-ember")', "0", say("root.question.title"), 'hand.tap("yes")', *["0"] * 5, say(f'[{D} === null, hand.find("worn").text, text.text]'),
            'hand.tap("new")', "0", "0", 'hand.tap("nav Home")', "0", "0", "0", say(f"[here.name, Look.o.draft]")], "Themes")
        s = seen(log)
        check("a broken picture is named, the good one comes in", s[0] == "true,1", log)
        check("wearing another one leaves the studio, after a question", s[1] == "Leave without saving?" and s[2] == "true,Ember,Wearing Ember.", log)
        check("another page closes it", s[3] == "Home,", log)

        # The window closes only after the question.
        code, log = d.run(t.program, ['hand.tap("edit")', "0", "0", 'hand.type("!")', "0", "root.close()", "0", say("[root.visible, root.question.title]"), 'hand.tap("yes")', "0", "0"], "Themes", shot="", RT_SHOT="")
        check("closing the window asks as well", seen(log) == ["true,Leave without saving?"] and quiet(log), log)

        for how in ({"hologram": False}, {"motion": False}):
            (d.config / "hypr-shell.json").write_text(json.dumps({"theme": "mirai", "tuner": False} | how))
            code, log = d.run(t.program, ['hand.tap("theme furarchy-vortex", 60, 60)', "0", 'hand.tap("edit")', "0", "0", 'page.reveal(hand.find("harmony three"))', "0", 'hand.tap("harmony three")', "0", "page.contentY = 0", 'hand.tap("cancel")', "0", 'hand.tap("yes")', "0", "0", say("[Look.o.theme, here.name, part(9)]")], "Themes")
            check(f"with {how}", seen(log) == ["Furarchy,Themes,1"] and quiet(log), log)

    # Nothing of its own, no Hyprland, a theme that is gone.
    with t.Desk(t.out / "desk", desktop={"theme": "gone"}) as d:
        (d.config / "themes/broken").mkdir(parents=True); (d.config / "themes/broken/colors.toml").write_text("accent = ")
        code, log = d.run(t.program, [say('[hand.find("cards").count, Rt.state.themes, page.contentHeight > 500]'), 'hand.tap("new")', "0", "0", say(f"[{D} !== null, Look.o.draft.accent.length]")], "Themes", HYPRLAND_INSTANCE_SIGNATURE="")
        check("a theme that is gone leaves the others", seen(log) == ["8,,true", "true,7"] and quiet(log), log)
