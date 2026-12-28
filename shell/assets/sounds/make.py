#!/usr/bin/env python3
"""Makes the desktop's own sounds from nothing but arithmetic, so they are
free to share. Everything stays low and starts softly: no ticks, nothing above
about 1 kHz that stands out. ./make.py writes pulse/ and sweep/ (event sounds), drone/ and servo/ (sounds) and
each one's layer1 to layer3 (the ambience: they loop without a seam)."""
import wave
from pathlib import Path
import numpy as np

R = 48000
here = Path(__file__).parent
rng = lambda n: np.random.default_rng(n)

def time(s): return np.arange(int(s * R)) / R
def soft(t, a, d, hold=0.0):
    """Swells in, stays, dies away; no edges."""
    up = 0.5 - 0.5 * np.cos(np.pi * np.clip(t / a, 0, 1))
    e = up * np.exp(-np.maximum(0, t - a - hold) / d)
    return e * np.clip((t[-1] - t) / 0.06, 0, 1)
def noise(n, low, high, seed):
    s = np.fft.rfft(rng(seed).normal(size=n)); f = np.maximum(np.fft.rfftfreq(n, 1 / R), 1)
    s *= np.exp(-(np.log(f / np.sqrt(low * high)) / np.log(high / low) * 2.2) ** 2)
    x = np.fft.irfft(s, n); return x / np.abs(x).max()
def dull(x, cut):
    s = np.fft.rfft(x); f = np.fft.rfftfreq(len(x), 1 / R); return np.fft.irfft(s / (1 + (f / cut) ** 4), len(x))
def turning(t, f0, f1, curve=1.0):
    f = f0 + (f1 - f0) * (np.clip(t / t[-1], 0, 1) ** curve); return 2 * np.pi * np.cumsum(f) / R

def motor(s, f0, f1, a, d, grain=.35, seed=1, hold=0.0, curve=1.0, cut=680):
    """A small servo: a dull rounded buzz whose teeth can just be heard."""
    t = time(s); p = turning(t, f0 * 1.5, f1 * 1.5, curve) # small speakers cannot go lower
    body = sum(np.sin(p * k) / k ** 1.15 for k in (1, 2, 3, 4)) + .5 * np.sin(p * .5)
    teeth = 1 - .32 * (0.5 + 0.5 * np.sin(p * .25))
    x = body * teeth + grain * noise(len(t), 130, 520, seed) * 2
    return dull(x, cut) * soft(t, a, d, hold)
def tone(s, f, a, d, warm=.4):
    t = time(s); return (np.sin(2 * np.pi * f * t) + warm * np.sin(2 * np.pi * f * 1.003 * t) + .2 * np.sin(2 * np.pi * f * 2 * t)) * soft(t, a, d)
def thud(f=74, d=.05, s=.3):
    t = time(s); return np.sin(turning(t, f * 1.5, f, .3)) * soft(t, .008, d)

def write(path, x, loud, wide=0.0, seed=5, rate=R):
    x = np.asarray(x); x = x if x.ndim == 2 else np.stack([x, x], 1)
    if wide: # a little different left and right
        x = x + wide * np.stack([noise(len(x), 150, 500, seed), noise(len(x), 150, 500, seed + 1)], 1) * np.abs(x).mean()
    x = np.tanh(x / np.abs(x).max() * 1.1); x *= loud / np.abs(x).max()
    x = x[:: R // rate]; path.parent.mkdir(exist_ok=True)
    with wave.open(str(path), "wb") as w:
        w.setnchannels(2); w.setsampwidth(2); w.setframerate(rate); w.writeframes((x * 32767).astype("<i2").tobytes())

def mix(s, *parts):
    out = np.zeros(int(s * R))
    for at, x, g in parts:
        i = int(at * R); x = x[: len(out) - i]; out[i:i + len(x)] += x * g
    return out

def drone():
    """Hardly there: warm hums that lean in and out."""
    return {
        "open": (mix(1.0, (0, motor(.95, 58, 98, .22, .22), 1), (.12, tone(.8, 196, .2, .2), .22)), .42),
        "close": (mix(.85, (0, motor(.8, 96, 48, .08, .2), 1)), .38),
        "panel-open": (mix(.9, (0, motor(.85, 64, 110, .2, .18), 1), (.1, tone(.7, 165, .18, .18), .2)), .36),
        "panel-close": (mix(.7, (0, motor(.65, 104, 56, .06, .16), 1)), .32),
        "menu-open": (mix(.45, (0, motor(.4, 82, 118, .09, .09), 1)), .24), "menu-close": (mix(.36, (0, motor(.32, 112, 78, .05, .08), 1)), .2),
        "press": (mix(.26, (0, thud(88, .035), 1), (0, motor(.2, 120, 104, .02, .04, .2), .3)), .26),
        "on": (mix(.5, (0, thud(82, .04), .8), (.05, tone(.42, 220, .05, .1), .45)), .26), "off": (mix(.5, (0, thud(82, .04), .8), (.04, tone(.42, 147, .05, .1), .45)), .26),
        "hover": (mix(.14, (0, tone(.12, 110, .03, .03, .2), 1)), .08),
        "workspace": (mix(.8, (0, motor(.75, 70, 84, .2, .16, .9), 1)), .3),
        "note": (mix(1.7, (0, tone(1.6, 220, .09, .4), .6), (.16, tone(1.4, 329.6, .12, .38), .42), (0, tone(1.5, 110, .1, .4), .5)), .36),
        "alarm": (mix(2.0, *[(i * .55, tone(.9, f, .06, .2, .7), .8) for i, f in enumerate((220, 220, 174.6))], *[(i * .55, thud(70, .09), .8) for i in range(3)]), .5),
        "plug": (mix(1.2, (0, motor(1.1, 48, 132, .5, .2), 1), (.45, tone(.7, 196, .12, .2), .3)), .36), "unplug": (mix(1.0, (0, motor(.95, 126, 42, .05, .28), 1)), .34),
        "lock": (mix(1.2, (0, motor(.9, 110, 40, .08, .26), 1), (.5, thud(58, .09), .9)), .42), "unlock": (mix(1.4, (0, thud(66, .06), .7), (.1, motor(1.1, 44, 118, .45, .26), 1), (.55, tone(.8, 220, .16, .24), .26)), .42),
        "start": (mix(4.4, (0, motor(4.2, 28, 92, 2.4, .5, .5, 3, .1, 1.6, 420), 1), (.6, tone(3.0, 73.4, 1.7, .5), .5), (2.3, tone(2.0, 146.8, .3, .55), .42), (2.4, tone(1.9, 220, .35, .5), .3), (2.5, tone(1.8, 293.7, .4, .45), .16), (2.52, thud(48, .22, 1.2), .8)), .55),
    }

def servo():
    """The same, but you hear the machine: more gear, more travel."""
    out = {}
    for name, (x, loud) in drone().items():
        out[name] = (x, loud)
    def s(name, len_, f0, f1, a, d, loud, end=0.0):
        parts = [(0, motor(len_, f0, f1, a, d, .75, 7, len_ * .15, .8, 900), 1)]
        if end: parts += [(end, thud(76, .04), .9)]
        out[name] = (mix(len_ + .1, *parts), loud)
    s("open", .95, 90, 190, .1, .14, .36, .55); s("close", .8, 180, 80, .05, .14, .32, .45); s("panel-open", .8, 100, 210, .08, .12, .3, .46); s("panel-close", .65, 200, 100, .05, .11, .27, .36)
    s("menu-open", .36, 130, 200, .05, .06, .2); s("menu-close", .3, 190, 130, .03, .06, .17); s("workspace", .7, 120, 150, .1, .12, .26); s("lock", 1.0, 190, 60, .05, .2, .38, .62); s("unlock", 1.1, 70, 200, .25, .2, .38, .75)
    return out

LOOP = 24.0
def looped(low, high, seed): return noise(int(LOOP * R), low, high, seed) # made of whole waves, so it closes
def cycles(f): return round(f * LOOP) / LOOP
def slow(n, phase=0.0, depth=1.0): t = time(LOOP); return 1 - depth * (0.5 + 0.5 * np.cos(2 * np.pi * n * t / LOOP + phase))
def hum(f, bright=.3): t = time(LOOP); f = cycles(f); return np.sin(2 * np.pi * f * t) + bright * np.sin(4 * np.pi * f * t + .7) + bright * .4 * np.sin(6 * np.pi * f * t + 1.9)
def stereo(make): return np.stack([make(0), make(1)], 1)

def ambience(kind):
    m = kind == "servo"
    root = 61.7 if not m else 73.4
    # 1: always there. A deep hull hum with slow water around it.
    one = stereo(lambda c: hum(root + c * .0625, .7) * slow(2, c * .9, .35) + .5 * hum(root * 1.5 + c * .09, .2) * slow(3, 2 + c, .6) + .9 * looped(40, 160, 10 + c) * slow(1, c, .5) + .35 * looped(160, 420, 20 + c) * slow(3, 1 + c * 2, .8))
    # 2: comes in when the computer works. Motors turning far away.
    t = time(LOOP)
    def far(c):
        x = 0
        for i, f in enumerate((root * 2, root * 2.5, root * 3)):
            sway = 1.2 * np.sin(2 * np.pi * (i + 2) * t / LOOP + c)  # the speed of a motor is never quite steady
            p = 2 * np.pi * cycles(f) * t + sway
            x = x + sum(np.sin(p * k + k) / k ** 1.7 for k in (1, 2, 3, 4)) * (1 - .3 * (.5 + .5 * np.sin(2 * np.pi * cycles(5.5 + i) * t))) * slow(2 + i, i * 2.1 + c * .5, .75) * (.8, .5, .35)[i]
        return x + (.9 if m else .5) * looped(180, 620, 30 + c) * slow(4, c, .6)
    two = stereo(far); two = np.stack([dull(two[:, c], 900 if m else 620) for c in (0, 1)], 1)
    # 3: comes in with you: windows, keys, the net. Slow voices from below.
    def voices(c):
        x = 0
        for i, f in enumerate((root * 3, root * 4, root * 4.5, root * 6)):
            x = x + hum(f + c * .125, .12) * slow(1 + i % 3, i * 1.6 + c * .4, 1.0) ** 2 * (.7, .55, .4, .25)[i]
        return x + .25 * looped(300, 900, 40 + c) * slow(2, 1.5 + c, .9)
    three = stereo(voices)
    return [(one, .5), (two, .36), (three, .3)]


def digital(pulse):
    """Non-musical UI cues. Pulse gates a low carrier in soft packets.
    Sweep follows a longer, continuous motor with a sliding band of air."""
    # Length, start/end frequency, peak. Short cues end before the next gesture.
    events = {
        "open": (.51, 138, 369, .31), "close": (.29, 297, 120, .27),
        "panel-open": (.52, 172, 432, .28), "panel-close": (.26, 380, 134, .24),
        "menu-open": (.24, 212, 418, .18), "menu-close": (.18, 344, 188, .16),
        "workspace": (.38, 122, 245, .22), "press": (.105, 196, 92, .20),
        "on": (.17, 224, 422, .20), "off": (.16, 336, 150, .18),
        "hover": (.083, 288, 364, .065), "note": (.58, 334, 521, .29),
        "alarm": (.96, 421, 269, .40), "plug": (.46, 108, 382, .28),
        "unplug": (.46, 334, 99, .26), "lock": (.73, 315, 69, .32),
        "unlock": (.79, 82, 311, .32), "start": (3.3, 59, 298, .44),
    }
    for seed, (name, (s, lo, hi, peak)) in enumerate(events.items()):
        t = time(s)
        u = t / t[-1]
        phase = turning(t, lo, hi, .75 if pulse else 1.4)
        gate = np.sin(np.pi * u) ** 1.25
        if name == "start":  # peak with the first visible panels at 2.56 s
            gate = np.exp(-((u - .775) / .16) ** 2) * np.sin(np.pi * u) ** .4
        if name == "alarm":
            gate *= .35 + .65 * np.sin(3 * np.pi * u) ** 2
        body = .52 * np.sin(.5 * phase) + .18 * np.sin(phase)
        if pulse:
            packets = .5 + .5 * np.cos(2 * np.pi * (13 * t + 5 * t * u))
            chip = np.sin(phase + .26 * np.sin(1.62 * phase))
            x = body + .65 * chip * packets ** 2
        else:
            air = noise(len(t), 144, 925, seed)
            x = body + .48 * air + .28 * np.sin(phase + .42 * np.sin(.12 * phase))
        cue = dull(x, 940) * gate
        if name in ("press", "lock", "on", "off"):
            cue += .64 * thud(86, .031, s)
        yield name, cue, peak


def write_digital():
    for pack in ("pulse", "sweep"):
        for name, cue, peak in digital(pack == "pulse"):
            write(here / pack / f"{name}.wav", cue, peak, rate=24000)

if __name__ == "__main__":
    write_digital()
    for kind in (drone, servo):
        for name, (x, loud) in kind().items(): write(here / kind.__name__ / f"{name}.wav", x, loud, .25)
        for i, (x, loud) in enumerate(ambience(kind.__name__), 1): write(here / kind.__name__ / f"layer{i}.wav", np.stack([dull(x[:, c], 3000) for c in (0, 1)], 1), loud, rate=24000)
