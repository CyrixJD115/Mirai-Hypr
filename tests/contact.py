"""Tile test screenshots: contact.py OUT.png WIDTH_EACH COLUMNS shot.png..."""
import sys
from PIL import Image
out, w, cols, *files = sys.argv[1:]
w, cols = int(w), int(cols); h = w * 9 // 16
sheet = Image.new("RGB", (w * cols, h * -(-len(files) // cols)))
for i, f in enumerate(files):
    sheet.paste(Image.open(f).convert("RGB").resize((w, h), Image.LANCZOS), (i % cols * w, i // cols * h))
sheet.save(out)
