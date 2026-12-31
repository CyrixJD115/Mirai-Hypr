"""Login & lock, used as a person would: the system's files are made up, and so is pkexec."""
import json, os, pathlib, shutil, struct, zlib

GO = 'root.go("Login & lock")', "0", "0", "0"
CONF = "[General]\naccent=#00E0F0\naccent2=#60A8F0\nrose=#F06A98\nbg=#081020\nink=#000010\nfg=#E8F4FC\nsteel=#305070\ndim=#7E9ABC\nfont=X\nclock24=true\nreducedMotion=false\nambient=true\neffects=high\nshowBattery=true\npreferredSession=\n"


def picture(file, color):
    """A small PNG with a slope of one colour."""
    w, h = 64, 36
    rows = b"".join(b"\0" + bytes(int(c * (x + y) / (w + h)) for x in range(w) for c in color) for y in range(h))
    part = lambda kind, data: struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))
    file.parent.mkdir(parents=True, exist_ok=True)
    file.write_bytes(b"\x89PNG\r\n\x1a\n" + part(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0)) + part(b"IDAT", zlib.compress(rows)) + part(b"IEND", b""))


def prepare(d):
    root = d.at / "root"
    shutil.rmtree(root, ignore_errors=True)
    def put(file, text):
        (root / file).parent.mkdir(parents=True, exist_ok=True); (root / file).write_text(text)
    sddm = "usr/share/sddm/themes/"
    for name, shot, color in (("fox-v4-vortex-greeter", "preview/preview.png", (40, 220, 240)), ("breeze", "preview.png", (90, 150, 250)), ("a-design-with-quite-a-long-name-greeter", "", None), ("maldives", "maldives.png", (250, 160, 90))):
        put(sddm + name + "/Main.qml", "")
        put(sddm + name + "/metadata.desktop", f"[SddmGreeterTheme]\nName={name}\nScreenshot={shot}\n")
        if color: picture(root / sddm / name / shot, color)
    put(sddm + "fox-v4-vortex-greeter/theme.conf", CONF)
    # One that Den knows, but without a picture of itself.
    put(sddm + "owl-greeter/Main.qml", ""); put(sddm + "owl-greeter/theme.conf", CONF.replace("#00E0F0", "#F0B040").replace("#081020", "#201008"))
    put("etc/sddm.conf.d/10-theme.conf", "[Theme]\nCurrent=fox-v4-vortex-greeter\n")
    for name in ("bgrt", "details", "fox", "fox-v4", "spinner"): put(f"usr/share/plymouth/themes/{name}/{name}.plymouth", "")
    picture(root / "usr/share/plymouth/themes/fox-v4/bg.png", (150, 90, 250))
    put("etc/plymouth/plymouthd.conf", "[Daemon]\nTheme=fox-v4\n")
    for name in ("fox-v4", "starfield"): put(f"boot/grub/themes/{name}/theme.txt", "")
    picture(root / "boot/grub/themes/fox-v4/background.png", (40, 200, 160))
    put("etc/default/grub", "GRUB_TIMEOUT=5\nGRUB_THEME=/boot/grub/themes/fox-v4/theme.txt\n")
    d.env["DEN_ROOT"] = str(root)
    # Notes what it was asked, and what it was handed.
    d.tool("pkexec", f'cat >>{d.tools}/pkexec.in; echo >>{d.tools}/pkexec.in')
    d.tool("sddm-greeter-qt6")


SHOTS = {
    "login": ({}, [*GO], 1200, 1700, prepare),
    "login-ember": ({"theme": "furarchy-ember"}, [*GO, 'hand.tap("colors mine")', "0", "0"], 1200, 900, prepare),
    "login-plain": ({}, [*GO, 'hand.tap("login breeze")', "0", "0"], 1200, 900, prepare),
    "login-asks": ({}, [*GO, 'hand.tap("login breeze")', "0", 'page.reveal(hand.find("login use"))', "0", 'hand.tap("login use")', "0", "0"], 1200, 820, prepare),
    "login-small": ({}, [*GO], 760, 1500, prepare),
    "login-soft": ({"hologram": False}, [*GO], 1200, 1700, prepare),
    "login-still": ({"motion": False}, [*GO], 1200, 820, prepare),
    "login-opening": ({"holoDuration": 1200, "motionSpeed": 0.5}, [*GO, "root.arrive()", "0"], 1200, 820, prepare),
}


def test(t):
    say, check, P = t.say, t.check, t.P
    tap = lambda what: (f'page.reveal(hand.find("{what}"))', "0", f'hand.tap("{what}")', "0")
    toast = say('"toast " + text.text')
    clean = lambda log: all("SAID" in l for l in log.strip().splitlines())
    with t.Desk(t.out / "desk") as d:
        prepare(d)
        root = d.at / "root"
        handed = lambda: [json.loads(l) for l in (d.tools / "pkexec.in").read_text().splitlines() if l] if (d.tools / "pkexec.in").exists() else []
        before = {p: p.read_bytes() for p in root.rglob("*") if p.is_file()}
        code, log = d.run(t.program, ["0", say(f'{P}.login.now + " " + {P}.login.options.length + " " + {P}.login.changed + " " + hand.find("login use").enabled'), 'hand.tap(hand.find("option clock24"), hand.find("option clock24").width - 30)', "0", say(f'"draft " + {P}.login.changed + " " + hand.find("sample").clock24'),
            *tap("colors mine"), say(f'"mine " + {P}.login.colors[0].color + " " + Qt.colorEqual(Look.accent, {P}.login.colors[0].color)'), 'hand.tap("colors own")', "0", say(f'"own " + {P}.login.colors[0].color'), *tap("login back"), say(f'"back " + {P}.login.changed')], "Login & lock")
        check("login: how it is now, and nothing to do", "SAID fox-v4-vortex-greeter 6 false false" in log, log)
        check("login: an option is a draft, seen at once", "SAID draft true false" in log, log)
        check("login: the colours of the theme, its own, and as it was", "SAID mine " in log and " true\n" in log.split("SAID mine ")[1][:20] and "SAID own #00E0F0" in log and "SAID back false" in log, log)
        check("login: nothing is wrong in its words", clean(log), log)

        code, log = d.run(t.program, ["0", 'hand.tap(hand.find("option clock24"), hand.find("option clock24").width - 30)', "0", *tap("login use"), say('root.question.text'), 'hand.key("Return")', "0", say(f'"no " + {P}.login.changed'), 'hand.tap("login use")', "0", 'hand.tap("yes")', "0", "0", "0", toast], "Login & lock")
        asked = d.asked("pkexec").split()
        check("login: used after a question, by den as root", "/var/backups/den" in log and "SAID no true" in log and len(handed()) == 1 and asked == [str(t.program.with_name("den")), "apply-as-root"], log + d.asked("pkexec"))
        check("login: what is handed over is the wish and nothing else", handed()[0]["login"]["theme"] == "fox-v4-vortex-greeter" and handed()[0]["login"]["options"]["clock24"] == "false" and "font" not in handed()[0]["login"]["options"] and handed()[0]["splash"] is None and handed()[0]["menu"] is None, str(handed()))
        check("login: that it is done is said", "SAID toast Done. You will see it at the next start." in log, log)

        code, log = d.run(t.program, ["0", *tap("login breeze"), say(f'{P}.login.options.length + " " + {P}.login.theme'), 'page.reveal(hand.find("splash designs"))', "0", 'hand.tap(hand.find("splash designs").children[2])', "0", *tap("splash use"), say("root.question.text"), 'hand.tap("yes")', "0", "0", say(f'"kept " + {P}.login.changed'),
            'page.reveal(hand.find("seconds"))', "0", 'const l = hand.find("seconds"); hand.tap(l, l.width - 18 - 94 - 210 + 202)', "0", *tap("menu use"), 'hand.tap("yes")', "0", "0"], "Login & lock")
        check("login: a design without options is one too", "SAID 0 breeze" in log, log)
        check("login: the start picture, with how long that takes", "a minute or two" in log and handed()[1] == {"login": None, "splash": "fox", "menu": None}, log + str(handed()))
        check("login: the boot menu and how long it waits; other drafts stay", handed()[2] == {"login": None, "splash": None, "menu": {"theme": "fox-v4", "seconds": 30}} and "SAID kept true" in log, log + str(handed()))

        # No password, and something that goes wrong.
        for words, does in (("Nothing was changed: no password was given.", "exit 126"), ("the boot menu stays as it was: no", 'echo "den: the boot menu stays as it was: no" >&2; exit 1')):
            d.tool("pkexec", does)
            code, log = d.run(t.program, ["0", 'hand.tap(hand.find("option ambient"), hand.find("option ambient").width - 30)', "0", *tap("login use"), 'hand.tap("yes")', "0", "0", "0", toast, say(f'"draft " + {P}.login.changed + {P}.busy')], "Login & lock")
            check(f"login: {words[:34]}… is said, and the draft stays", f"SAID toast {words}" in log and "SAID draft true" in log, log)
        check("login: nothing of the system was touched by the window", before == {p: p.read_bytes() for p in root.rglob("*") if p.is_file()}, "")

        code, log = d.run(t.program, ["0", 'hand.tap(hand.find("option effects"), hand.find("option effects").width - 40)', "0", *tap("preview login"), "0", *tap("preview lock"), "0"], "Login & lock")
        copy = d.at / "home/.cache/den/login/fox-v4-vortex-greeter"
        check("login: the preview is a copy with the draft", f"--test-mode --theme {copy}" in d.asked("sddm-greeter-qt6") and "effects=off" in (copy / "theme.conf.user").read_text(), d.asked("sddm-greeter-qt6") + log)
        check("login: the lock screen is shown by the shell", "lock preview" in (t.out / "den.log").read_text(), log)
        code, log = d.run(t.program, [*t.reach("desktop:lockSleep"), f'const l = {P}.find("desktop:lockSleep").line; hand.tap(l, l.width - 30)', "0"], "lock")
        check("login: the rows of the lock screen", d.desktop().get("lockSleep") is True, log)
    with t.Desk(t.out / "desk") as d:
        d.env["DEN_ROOT"] = str(d.at / "nothing")
        code, log = d.run(t.program, ["0", say(f'{P}.o.designs.login.length + " " + !!hand.find("menu designs")')], "Login & lock")
        check("login: a computer without any of it", "SAID 0 false" in log and clean(log), log)
