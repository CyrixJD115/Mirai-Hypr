"""Sound, used as a person would."""
import subprocess
from pages._computer import Computer, clean, inside, said

def prepare(d): Computer(d)


OPEN = ['root.go("Sound")', *["0"] * 6]
SHOTS = {
    "sound": ({}, OPEN, 1200, 820, prepare),
    "sound-ember": ({"theme": "furarchy-ember"}, OPEN, 1200, 820, prepare),
    "sound-small": ({}, OPEN, 760, 520, prepare),
    "sound-soft": ({"hologram": False}, OPEN, 1200, 820, prepare),
    "sound-still": ({"motion": False}, OPEN, 1200, 820, prepare),
}


def test(t):
    P = "sound Firefox"
    bar = inside(P, "volume")
    with t.Desk(t.out / "sound") as d:
        c = Computer(d)
        names = '["soundOut", "soundIn", "soundApps"].map(l => { const m = Rt.lists[l]; return [...Array(m.count).keys()].map(i => m.get(i).title + m.get(i).volume).join() })'
        code, log = d.run(t.program, ["0", "0", t.say(names), f"hand.tap({bar})", "0", t.say(f"{bar}.shown"), "0", "0", "0", "0", t.say(f'"still " + {bar}.shown + {bar}.held'), f"{bar}.forceActiveFocus(); hand.key('Right')", "0", "0", t.say(f"{bar}.shown")], "Sound")
        s = said(log)
        t.check("shows what there is to hear, without the monitors", s and "Fox DAC Analog Stereo56" in s[0] and "Built-in Microphone85" in s[0] and "Firefox100,Spotify72" in s[0] and "Monitor" not in s[0], log)
        t.check("a volume follows the hand, and no reading pulls it back", s[1:3] == ["75", "still 75false"] and "set-sink-input-volume 91 75%" in d.asked("pactl"), log + d.asked("pactl"))
        t.check("and the arrow keys", s[-1] == "76" and c["inputs"][0]["volume"] == 76, log)
        t.check("nothing is wrong in its words", clean(log), log)

        c.slow("pactl -f json list sinks", 0.9)
        code, log = d.run(t.program, ["0", "0", "0", "0", f"hand.tap({bar}, 9, 10)", *[t.say(f"Math.round({bar}.shown)")] * 8], "Sound")
        t.check("a reading that began before the change does not count", set(said(log)) == {"0"}, log)
        c["slow"] = {}

        hdmi = "sound AD107 High Definition Audio Controller Digital Stereo (HDMI 2)"
        code, log = d.run(t.program, ["0", "0", f'hand.tap({inside(hdmi, "mute")})', f'hand.tap({inside(hdmi, "use")})', "0", t.say(f'{inside(hdmi, "use")}.words + hand.find("{hdmi}").mute + " " + {inside("sound Fox DAC Analog Stereo", "use")}.words')], "Sound")
        t.check("one can be silenced, and be the one in use", said(log) == ["In usefalse Use"] and c["sink"].endswith("hdmi-stereo") and "set-sink-mute alsa_output.pci-0000_01_00.1.hdmi-stereo 0" in d.asked("pactl"), log)

        # A program begins and another ends while the third is being listened to.
        new = [i for i in c["inputs"] if i["app"] == "Firefox"] + [{"index": 200, "app": "mpv", "media": "fox.flac", "volume": 55, "mute": False}]
        c.later(3.2, lambda: c.__setitem__("inputs", new))
        code, log = d.run(t.program, ["0", "0", f"{bar}.forceActiveFocus()", t.say("Rt.lists.soundApps.count"), *["0"] * 8, t.say(f'Rt.lists.soundApps.get(1).title + {bar}.activeFocus + hand.find("sound mpv").opacity + hand.find("sound mpv").x')], "Sound", step=600)
        t.check("programs come and go, and the focus stays", said(log) == ["2", "mpvtrue10"] and clean(log), log)

        level = 'Math.round(body.item.level * 100)'
        n = d.asked("parec").count("Level")
        c.later(5, lambda: c.__setitem__("inputs", [i | {"paused": True} for i in c["inputs"]]))
        code, log = d.run(t.program, ["0", "0", "0", t.say(level), *["0"] * 9, t.say(level)], "Sound", step=600)
        t.check("what plays is seen, and silence is not listened to", said(log) == ["87", "0"] and d.asked("parec").count("Level") == n + 1 and "dac-00.analog-stereo.monitor" in d.asked("parec").lower() and not subprocess.run(["pgrep", "-f", str(d.tools) + " parec"], capture_output=True).stdout, log + d.asked("parec"))

        n = d.asked("pactl").count("info")
        code, log = d.run(t.program, ["0", "0", 'root.go("Power")', *["0"] * 9], "Sound")
        t.check("nothing is read once the page is left", 1 <= d.asked("pactl").count("info") - n <= 3, d.asked("pactl")[-600:])

        c.fail("pactl", "Connection failure: Connection refused")
        code, log = d.run(t.program, ["0", "0", t.say('Rt.state.sound.problem + "|" + Rt.lists.soundOut.count + toast.shown')], "Sound")
        t.check("without sound it says why, once", said(log) == ["Connection failure: Connection refused|0false"], log)
        c.heals(); c["inputs"] = []
        c.without("pactl")
        code, log = d.run(t.program, ["0", "0", t.say("Rt.state.sound.problem")], "Sound")
        t.check("without pactl as well", said(log) == ["pactl is not installed"] and clean(log), log)
