"""Make the NgcFarm_Switcher textures from the NgcFarm logo:

    python tools/make_icon.py <NgcFarm>/curseforge/logo.png [preview.png]

Media/switcher.tga (64 px: TOC IconTexture, Modules list, module menu, login question) and
Media/switcher_logo.tga (128 px: page header) = the original logo (paw, gold ring) with a badge in
the bottom-right corner like the other modules: a dark round plate with a thin gold edge and two
swap arrows (green to the right above, gold to the left below): "switch device profile".
Transparent background, 32-bit TGA (what the WoW client reads).
"""
import pathlib
import sys

from PIL import Image, ImageDraw

src = Image.open(sys.argv[1]).convert('RGBA')
S = 512
base = src.resize((S, S), Image.LANCZOS)
d = ImageDraw.Draw(base)

DARK = (18, 18, 20, 255)
GOLD = (217, 161, 107, 255)
GREEN = (98, 214, 120, 255)

r = 114                      # badge radius (the same as the other modules)
cx, cy = S - r - 10, S - r - 10
d.ellipse((cx - r, cy - r, cx + r, cy + r), fill=DARK)
d.ellipse((cx - r + 10, cy - r + 10, cx + r - 10, cy + r - 10), outline=GOLD, width=10)


def arrow(y, right, colour):
    """A horizontal arrow across the badge at height y; head on the right (right=True) or left."""
    half, shaft, head = 58, 13, 34
    x0, x1 = cx - half, cx + half
    tip_x = x1 if right else x0
    base_x = tip_x - head if right else tip_x + head
    tail_x = x0 if right else x1
    # dark outline first, then the colour
    for grow, fill in ((9, DARK), (0, colour)):
        d.rectangle((min(tail_x, base_x) - grow, y - shaft - grow, max(tail_x, base_x) + grow, y + shaft + grow), fill=fill)
        d.polygon([(tip_x + (grow if right else -grow), y), (base_x, y - head - grow), (base_x, y + head + grow)], fill=fill)


arrow(cy - 30, True, GREEN)
arrow(cy + 34, False, GOLD)

ROOT = pathlib.Path(__file__).resolve().parent.parent
(ROOT / 'Media').mkdir(exist_ok=True)
for size, out in ((64, 'switcher.tga'), (128, 'switcher_logo.tga')):
    base.resize((size, size), Image.LANCZOS).save(ROOT / 'Media' / out)
if len(sys.argv) > 2:        # optional preview sheet (16, 32, 64, 128 px on the NgcFarm background)
    sheet = Image.new('RGBA', (16 + 32 + 64 + 128 + 50, 140), (14, 14, 15, 255))
    x = 10
    for size in (16, 32, 64, 128):
        sheet.alpha_composite(base.resize((size, size), Image.LANCZOS), (x, 6))
        x += size + 10
    sheet.save(sys.argv[2])
