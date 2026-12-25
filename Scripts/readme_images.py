#!/usr/bin/env python3
"""Rounds the corners of window captures and adds a shadow. Needs Pillow.

FOLIO_README=<captures> swift test --filter ReadmeScreenshotTests
python3 Scripts/readme_images.py <captures> Docs/Images
"""

import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter

WIDTH, MARGIN, RADIUS = 1600, 48, 22

source, target = Path(sys.argv[1]), Path(sys.argv[2])
target.mkdir(parents=True, exist_ok=True)
for file in sorted(source.glob("*.png")):
    window = Image.open(file).convert("RGB")
    width = WIDTH - 2 * MARGIN
    window = window.resize((width, round(window.height * width / window.width)), Image.LANCZOS)
    mask = Image.new("L", (window.width * 4, window.height * 4))
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, mask.width - 1, mask.height - 1), RADIUS * 4, 255)
    mask = mask.resize(window.size, Image.LANCZOS)
    page = Image.new("RGBA", (WIDTH, window.height + 2 * MARGIN))
    shadow = Image.new("L", page.size)
    shadow.paste(mask.point(lambda value: value * 0.34), (MARGIN, MARGIN + 12))
    page.putalpha(shadow.filter(ImageFilter.GaussianBlur(16)))
    page.paste(window, (MARGIN, MARGIN), mask)
    # Pasting mixes the shadow's alpha into the window, so the window's own is put back.
    alpha = page.getchannel("A")
    alpha.paste(255, (MARGIN, MARGIN), mask)
    page.putalpha(alpha)
    page.save(target / file.name, optimize=True)
    print(file.name, page.size, (target / file.name).stat().st_size // 1024, "KiB")
