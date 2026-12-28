"""Read legacy emoji lists or index the installed emoji font once per session."""
import subprocess
import unicodedata
from pathlib import Path

legacy = Path.home() / ".config/hypr/hyprland/scripts/fuzzel-emoji.sh"
if legacy.is_file():
    entries = legacy.read_text().partition("### DATA ###\n")[2].strip()
    if entries:
        print(entries)
        raise SystemExit

# Start with common choices. Unicode names alone miss searches like "lol".
favorites = {
    "😀": "happy smile", "😂": "laugh lol", "😍": "love", "🥰": "love",
    "😭": "cry", "😅": "sweat", "😎": "cool", "🥺": "please",
    "👍": "yes", "❤️": "red heart love", "🔥": "fire", "✨": "sparkles",
    "✅": "check", "👋": "wave", "🎉": "party", "🙏": "thanks",
    "💀": "skull", "😺": "cat", "🐺": "wolf", "🦊": "fox",
}
seen = set()
for symbol, alias in favorites.items():
    name = unicodedata.name(symbol[0]).lower()
    print(symbol, name if alias in name else f"{name} · {alias}")
    seen.add(ord(symbol[0]))

# Use Fontconfig's character coverage so unsupported symbols stay out of the grid.
charset = subprocess.check_output(["fc-match", "-f", "%{charset}", "emoji"], text=True)
for block in charset.split():
    bounds = block.split("-")
    for code in range(int(bounds[0], 16), int(bounds[-1], 16) + 1):
        if code in seen or not (0x2000 <= code <= 0x3299 or 0x1F300 <= code <= 0x1FAFF):
            continue
        char = chr(code)
        if unicodedata.category(char) == "So":
            print(char + ("\ufe0f" if code < 0x10000 else ""), unicodedata.name(char).lower())
