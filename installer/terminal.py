"""A short terminal reveal, then a persistent, line-oriented install log."""

import json
import os
import shutil
import sys
import time


MINT, BLUE, VIOLET, CORAL = "123;244;219", "146;185;255", "182;157;255", "255;129;146"
INK, DIM, EDGE = "237;244;255", "158;181;211", "55;95;129"
RESET = "\033[0m"


class Terminal:
    def __init__(self, args, settings):
        try:
            prefs = json.loads(settings.read_bytes())
        except (OSError, ValueError):
            prefs = {}
        if not isinstance(prefs, dict):
            prefs = {}
        self.interactive = sys.stdin.isatty() and sys.stdout.isatty() and not args.yes
        columns, self.height = shutil.get_terminal_size()
        self.width = min(72, columns - 1)
        self.color = (sys.stdout.isatty() and not args.plain and "NO_COLOR" not in os.environ
                      and os.getenv("TERM", "dumb") != "dumb" and self.width >= 40
                      and sys.stdout.encoding.lower() == "utf-8" and prefs.get("hologram", True))
        self.motion = self.color and not args.no_motion and prefs.get("motion", True)
        self.heavy = prefs.get("holoFrame") == "heavy"
        self.dots = prefs.get("holoDots", True)
        self.glow = prefs.get("holoGlow", 1) != 0

    def paint(self, text, color):
        return f"\033[38;2;{color}m{text}{RESET}" if self.color else text

    def banner(self):
        if not self.color or self.height < 18:
            print(self.paint("MIRAI-HYPR  /  ARCH LINUX", MINT), flush=True)
            return
        width = self.width
        line, bar = ("━", "┃") if self.heavy else ("─", "│")
        # The two faces of the Mirai mark meet below the rising sun.
        rows = [
            [("      ●      ", CORAL), ("  M I R A I   /   H Y P R", INK)],
            [("   ◢◣", MINT), ("   ", DIM), ("◢◣   ", VIOLET), ("  ARCH LINUX", BLUE)],
            [("  ◢◤◥", MINT), ("◣ ◢", BLUE), ("◤◥◣  ", VIOLET), ("  In-place installer", DIM)],
            [(" ◢◤  ", MINT), ("◥◆◤", BLUE), ("  ◥◣ ", VIOLET), ("  · · ────────  ·  ·" if self.dots else "", EDGE)],
        ]

        def tint(s, c):
            return f"\033[38;2;{c}m{s}"

        def frame(sweep):
            bg = "\033[48;2;6;11;25m"
            top = "".join(tint(line, INK if abs(i - sweep) <= 1 else
                               (MINT, BLUE, VIOLET)[min(2, i * 3 // width)])
                          for i in range(width - 2))
            out = [bg + tint("┌", MINT) + top + tint("╲", VIOLET) + RESET]
            for i, row in enumerate(rows):
                left = max(0, (width - 57) // 2)
                text = "".join(tint(s, INK if self.glow and i == sweep // (width // 4) else c) for s, c in row)
                pad = width - 2 - left - sum(len(s) for s, _ in row)
                out.append(bg + tint(bar, EDGE) + " " * left + text + " " * pad + tint(bar, EDGE) + RESET)
            out.append(bg + tint("╲" + line * (width - 2) + "┘", EDGE) + RESET)
            return "\n".join(out)

        if self.motion:
            for i in range(8):
                print(frame(i * width // 8), end="\r", flush=True)
                time.sleep(0.035)
                print("\033[5A", end="")
        print(frame(-5), flush=True)

    def heading(self, text):
        print("\n" + self.paint("  ◢ " if self.color else "  > ", MINT) + self.paint(text.upper(), INK), flush=True)

    def row(self, label, value, tone=INK):
        print("    " + self.paint(f"{label:<13}", BLUE) + self.paint(value, tone), flush=True)

    def choose(self):
        if self.height >= 18:
            self.heading("Choose a workflow")
        if self.height < 12:
            print("  1 Desktop   2 Upgrade   3 Apps\n  4 Check     5 Restore   Q Quit")
        for key, name, desc in (
            ("1", "Desktop", "Set up the shell, themes, plugins and apps"),
            ("2", "Upgrade", "Refresh an existing Mirai desktop"),
            ("3", "Apps only", "Install the five apps and their helpers"),
            ("4", "Check", "Inspect desktop prerequisites"),
            ("5", "Restore", "Review the latest backup"),
            ("Q", "Quit", "Exit without changes"),
        ):
            if self.height >= 12:
                self.row(f"{key}  {name}", "  " + desc if self.width >= 64 else "")
        while True:
            choice = input(self.paint("\n  Select [1-5 / Q]  ", MINT)).strip().lower()
            if choice in ("1", "2", "3", "4", "5", "q"):
                return choice

    def confirm(self, message):
        return input(self.paint(f"\n  {message} [y/N]  ", MINT)).strip().lower() in ("y", "yes")
