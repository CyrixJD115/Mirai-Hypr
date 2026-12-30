#!/usr/bin/env python3
"""Measure where each ASCII character has ink, for src/fetch.rs.

Writes glyphs.bin beside this file: for each character from ' ' to '~', five
columns by ten rows, one byte each. Needs Pillow and JetBrains Mono.
"""
from pathlib import Path
import sys
from PIL import Image, ImageDraw, ImageFilter, ImageFont

W, H, COLS, ROWS, SCALE = 10, 22, 5, 10, 4
font = ImageFont.truetype(sys.argv[1] if len(sys.argv) > 1 else "/usr/share/fonts/TTF/JetBrainsMonoNerdFont-Bold.ttf", 16.6 * SCALE)
out = bytearray()
for char in map(chr, range(32, 127)):
    cell = Image.new("L", (W * SCALE, H * SCALE))
    ImageDraw.Draw(cell).text((0, round(H * SCALE * 0.78)), char, font=font, fill=255, anchor="ls")
    # Softened, so that a near miss still counts as close.
    out += cell.filter(ImageFilter.GaussianBlur(SCALE)).resize((COLS, ROWS), Image.BOX).tobytes()
Path(__file__).with_name("glyphs.bin").write_bytes(out)
