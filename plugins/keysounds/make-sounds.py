#!/usr/bin/env python3
"""Makes the sounds from nothing but arithmetic, so they are free to share.
Four keys of each kind, and "big" for Enter, Space and Backspace."""
import math, random, struct, wave
from pathlib import Path

RATE = 48000

def write(path, samples):
    top = max(abs(s) for s in samples)
    path.parent.mkdir(parents=True, exist_ok=True)
    with wave.open(str(path), "wb") as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(RATE)
        w.writeframes(b"".join(struct.pack("<h", int(s / top * 22000)) for s in samples))

def make(seconds, voices, noise, bright, seed):
    """voices: (pitch, strength, fade). noise: (strength, fade). bright: 0 dull to 1 sharp."""
    rnd, low, out = random.Random(seed), 0.0, []
    for i in range(int(seconds * RATE)):
        t = i / RATE
        low += (rnd.uniform(-1, 1) - low) * bright
        s = low * noise[0] * math.exp(-t / noise[1])
        s += sum(v * math.sin(2 * math.pi * p * t) * math.exp(-t / f) for p, v, f in voices)
        out.append(s * min(1, i / 40) * min(1, (int(seconds * RATE) - i) / 200))
    return out

def drop(seconds, start, end, seed):
    out, phase = [], 0.0
    for i in range(int(seconds * RATE)):
        t = i / RATE
        phase += 2 * math.pi * (start + (end - start) * min(1, t / 0.05)) / RATE
        out.append(math.sin(phase) * math.exp(-t / 0.028) * min(1, i / 60) * min(1, (int(seconds * RATE) - i) / 200))
    return out

here = Path(__file__).parent / "sounds"
for n in range(5):
    big, name = n == 4, "big" if n == 4 else str(n + 1)
    k = 0.72 if big else 1 + (n - 1.5) * 0.045
    write(here / "soft" / f"{name}.wav", make(.09, [(190 * k, .8, .016), (420 * k, .25, .008)], (.9, .007), .12, n))
    write(here / "clicky" / f"{name}.wav", make(.07, [(2300 * k, .35, .004), (3900 * k, .2, .003), (310 * k, .35, .012)], (1, .004), .7, 10 + n))
    write(here / "typewriter" / f"{name}.wav", make(.14, [(850 * k, .3, .018), (1730 * k, .22, .012), (140 * k, .6, .02)] + ([(2650, .3, .06)] if big else []), (1.1, .009), .5, 20 + n))
    write(here / "drops" / f"{name}.wav", drop(.12, 520 * k, 1150 * k, n))
