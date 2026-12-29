"""The installer's face: the Mirai mark, menus for the keyboard, and a log that stays."""

import json
import os
import select
import shutil
import sys
import termios
import textwrap
import time
import tty


MINT, BLUE, VIOLET, CORAL = "123;244;219", "146;185;255", "182;157;255", "255;129;146"
INK, DIM, EDGE = "237;244;255", "158;181;211", "55;95;129"
RESET = "\033[0m"
# The two faces of the mark meet below the rising sun. Beside it, the name.
MARK = [
    [("       ●       ", CORAL)],
    [("    ◢◣", MINT), ("   ", DIM), ("◢◣    ", VIOLET)],
    [("   ◢◤◥", MINT), ("◣ ◢", BLUE), ("◤◥◣   ", VIOLET)],
    [("  ◢◤  ", MINT), ("◥◆◤", BLUE), ("  ◥◣  ", VIOLET)],
    [(" ◢◤    ", MINT), ("◆", INK), ("    ◥◣ ", VIOLET)],
]
NAME = [
    "█▄ ▄█  ▀█▀  █▀▀█▄   ▄▀▀▄   ▀█▀",
    "█ ▀ █   █   █▄▄█▀  █▄▄▄▄█   █ ",
    "█   █   █   █ ▀█▄  █    █   █ ",
    "▀   ▀  ▀▀▀  ▀   ▀▀ ▀    ▀  ▀▀▀",
]


def blend(at):
    """Mint to blue to violet, from 0 to 1."""
    stops = [tuple(map(int, c.split(";"))) for c in (MINT, BLUE, VIOLET)]
    at = max(0, min(1, at)) * 2
    a, b = (stops[0], stops[1]) if at < 1 else (stops[1], stops[2])
    part = at % 1 if at < 2 else 1
    return ";".join(str(round(x + (y - x) * part)) for x, y in zip(a, b))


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
        self.width = min(76, columns - 1)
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
        width, line, bar = self.width, "━" if self.heavy else "─", "┃" if self.heavy else "│"
        wide = width >= 64
        body = []
        for i, mark in enumerate(MARK):
            cells = [(c, tone) for s, tone in mark for c in s]
            if wide and i < 4:
                cells += [(" ", DIM)] * 4 + [(c, blend(n / len(NAME[i]))) for n, c in enumerate(NAME[i])]
            elif wide:
                cells += [(c, DIM) for c in "    未来  ·  HYPRLAND ON ARCH LINUX"]
            elif i in (1, 2):
                cells += [(c, INK if i == 1 else BLUE) for c in ("  M I R A I", "  HYPR / ARCH LINUX")[i - 1]]
            # The two signs for the name take two columns each.
            taken = len(cells) + sum(c in "未来" for c, _ in cells)
            body.append(cells + [("·" if self.dots and (n + i) % 6 == 0 else " ", EDGE) for n in range(width - 2 - taken)])

        def frame(sweep):
            """`sweep` is the column of the light. What it has not reached is dark."""
            bg = "\033[48;2;6;11;25m"
            def edge(i):
                return INK if abs(i - sweep) <= 1 else blend(i / width)
            out = [bg + f"\033[38;2;{edge(0)}m┌" + "".join(f"\033[38;2;{edge(i)}m{line}" for i in range(1, width - 1)) + f"\033[38;2;{VIOLET}m╲" + RESET]
            for cells in body:
                text = "".join(f"\033[38;2;{INK if self.glow and 0 <= i - sweep + 2 <= 2 else tone}m{c if i <= sweep else ' ' * (1 + (c in '未来'))}"
                               for i, (c, tone) in enumerate(cells))
                out.append(bg + f"\033[38;2;{EDGE}m{bar}" + text + f"\033[38;2;{EDGE}m{bar}" + RESET)
            out.append(bg + f"\033[38;2;{EDGE}m╲" + line * (width - 2) + "┘" + RESET)
            return "\n".join(out)

        if self.motion:
            for i in range(1, 15):
                print(frame(i * width // 14), flush=True)
                time.sleep(0.03)
                print(f"\033[{len(body) + 2}A", end="")
        print(frame(width * 2), flush=True)

    def heading(self, text):
        print("\n" + self.paint("  ◢ " if self.color else "  > ", MINT) + self.paint(text.upper(), INK)
              + (self.paint(" " + "─" * max(0, self.width - len(text) - 6), EDGE) if self.color else ""), flush=True)

    def row(self, label, value, tone=INK):
        room = self.width - 17
        value = value.replace(os.path.expanduser("~") + "/", "~/")
        # Long lists of packages stay below their label. A path stays whole.
        lines = textwrap.wrap(value, room, break_long_words=False, break_on_hyphens=False) if self.color and room > 20 else [value]
        for i, part in enumerate(lines or [""]):
            print("    " + self.paint(f"{label if i == 0 else '':<13}", BLUE) + self.paint(part, tone), flush=True)

    # Menus

    @property
    def keys(self):
        """Room for menus that redraw themselves. Otherwise: lines and Enter."""
        return self.interactive and self.color and self.height >= 18

    def key(self):
        fd = sys.stdin.fileno()
        key = os.read(fd, 1)
        if not key:
            raise EOFError
        if key == b"\033" and select.select([fd], [], [], 0.05)[0]:
            key += os.read(fd, 2)
        return {b"\033[A": "up", b"\033[B": "down", b"k": "up", b"j": "down", b"\033OA": "up", b"\033OB": "down",
                b"\r": "enter", b"\n": "enter", b" ": "space", b"\033": "q", b"\x04": "q"}.get(key) or key.decode("latin-1").lower()

    def listed(self, draw, size, act):
        """Redraws in place until `act` answers something."""
        fd = sys.stdin.fileno()
        before = termios.tcgetattr(fd)
        at = 0
        print("\033[?25l", end="")
        try:
            tty.setcbreak(fd, termios.TCSADRAIN)
            while True:
                lines = draw(at)
                print("\n".join(line + "\033[K" for line in lines), flush=True)
                key = self.key()
                if key in ("up", "down"):
                    at = (at + (1 if key == "down" else -1)) % size
                else:
                    answer, at = act(key, at)
                    if answer is not None:
                        return answer
                print(f"\033[{len(lines)}A", end="")
        finally:
            termios.tcsetattr(fd, termios.TCSADRAIN, before)
            print("\033[?25h", end="", flush=True)

    def pointed(self, here, left, right, tone=INK):
        """One line of a menu; the light is on the chosen one."""
        right = right[:max(0, self.width - len(left) - 8)]
        return "  " + self.paint("▌ " if here else "  ", MINT) + self.paint(left, MINT if here else tone) + "  " + self.paint(right, INK if here else DIM)

    def choose(self):
        choices = (
            ("1", "Everything", "Packages, desktop, apps and startup, in one go"),
            ("2", "Upgrade", "Refresh the Mirai that is here"),
            ("3", "Apps only", "The five apps and their helpers"),
            ("4", "Check", "See what is missing, change nothing"),
            ("5", "Restore", "Go back to the latest backup"),
            ("Q", "Quit", "Leave everything as it is"),
        )
        valid = [c[0].lower() for c in choices]
        if self.keys:
            self.heading("What shall it be")

            def act(key, at):
                if key == "enter":
                    return valid[at], at
                return (key, at) if key in valid else (None, at)
            return self.listed(lambda at: [self.pointed(i == at, f"{k}  {name:<12}", about) for i, (k, name, about) in enumerate(choices)]
                               + ["", self.paint("    ↑ ↓ move   ·   Enter choose   ·   or press its key", EDGE)], len(choices), act)
        if self.height >= 18:
            self.heading("Choose a workflow")
        if self.height < 12:
            print("  1 Everything   2 Upgrade   3 Apps\n  4 Check        5 Restore   Q Quit")
        else:
            for key, name, about in choices:
                self.row(f"{key}  {name}", "  " + about if self.width >= 64 else "")
        while True:
            choice = input(self.paint("\n  Select [1-5 / Q]  ", MINT)).strip().lower()
            if choice in valid:
                return choice

    def checklist(self, items):
        """`items` are [key, title, about, on]. Answers the keys that are on, or None to leave."""
        if not items:
            return set()
        if not self.keys:
            return {key for key, title, about, on in items if self.confirm(f"{title}? {about}")}
        on = {key for key, _, _, is_on in items if is_on}
        self.heading("What it includes")

        def draw(at):
            lines = [self.pointed(i == at, f"{'■' if key in on else '□'}  {title:<20}", about, INK if key in on else DIM) for i, (key, title, about, _) in enumerate(items)]
            return lines + [self.pointed(at == len(items), "→  Go on", "to the plan, nothing is changed yet"), "",
                            self.paint("    Space switch   ·   Enter go on   ·   Q quit", EDGE)]

        def act(key, at):
            if key == "space" and at < len(items):
                on.symmetric_difference_update({items[at][0]})
            elif key == "enter" or (key == "space" and at == len(items)):
                return on, at
            elif key == "q":
                return False, at
            elif key.isdigit() and 0 < int(key) <= len(items):
                on.symmetric_difference_update({items[int(key) - 1][0]})
                return None, int(key) - 1
            return None, at
        answer = self.listed(draw, len(items) + 1, act)
        return None if answer is False else answer

    def confirm(self, message):
        return input(self.paint(f"\n  {message} [y/N]  ", MINT)).strip().lower() in ("y", "yes")

    # Long work

    def progress(self, part, words, since):
        """One line that is drawn over. Call `settled` when it is done."""
        room = max(10, min(34, self.width - 44))
        full = part * room
        bar = "".join(self.paint("━" if i < full else "─", blend(i / room) if i < full else EDGE) for i in range(room))
        took = int(time.monotonic() - since)
        print(f"\r    {bar} {self.paint(f'{part:4.0%}', INK)} {self.paint(f'{took // 60}:{took % 60:02}', BLUE)}  {self.paint(words[:max(0, self.width - room - 20)], DIM)}\033[K", end="", flush=True)

    def settled(self):
        print("\r\033[K", end="", flush=True)

    def panel(self, title, rows):
        """The last thing to read."""
        if not self.color:
            self.heading(title)
            for label, value in rows:
                self.row(label, value)
            return
        width = self.width
        print("\n" + "".join(self.paint(c, blend(i / width)) for i, c in enumerate("┌─ " + title.upper() + " " + "─" * (width - len(title) - 5) + "╲")))
        for label, value in rows:
            print(self.paint("│ ", EDGE) + self.paint(f"{label:<17}", MINT) + self.paint(value, INK))
        print(self.paint("╲" + "─" * (width - 2) + "┘", EDGE), flush=True)
