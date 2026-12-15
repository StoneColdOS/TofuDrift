"""Turn a crop of a (Gemini / concept) image into a PS1 codec portrait.

python3 tools/portrait_from_image.py SRC NAME LEFT TOP SIZE MOUTH_X MOUTH_Y
  - crops a SIZExSIZE square at LEFT,TOP, shrinks to 64x64, limits the palette, adds scanlines
  - MOUTH_X/Y (in the 64px result) is where the open-mouth frame gets its small dark opening
Writes assets/ui/NAME_a.png (closed) and NAME_b.png (talking).
"""
import os
import sys
from PIL import Image, ImageDraw, ImageEnhance, ImageFilter

S = 64
src, name = sys.argv[1], sys.argv[2]
left, top, size, mx, my = map(int, sys.argv[3:8])
out = os.path.join(os.path.dirname(__file__), "..", "assets", "ui")

im = Image.open(src).convert("RGB").crop((left, top, left + size, top + size))
im = im.filter(ImageFilter.UnsharpMask(radius=2, percent=120, threshold=2))
im = im.resize((S, S), Image.LANCZOS)
im = ImageEnhance.Contrast(im).enhance(1.12)
im = ImageEnhance.Color(im).enhance(1.1)
im = im.quantize(colors=40, method=Image.Quantize.MEDIANCUT, dither=Image.Dither.NONE).convert("RGB")


def finish(img):
    px = img.load()
    for y in range(0, S, 2):
        for x in range(S):
            r, g, b = px[x, y]
            px[x, y] = (int(r * 0.8), int(g * 0.8), int(b * 0.8))
    return img


finish(im.copy()).save(os.path.join(out, f"{name}_a.png"))
talk = im.copy()
d = ImageDraw.Draw(talk)
d.rectangle([mx - 2, my - 1, mx + 2, my + 1], fill=(60, 22, 26))
d.line([(mx - 1, my), (mx + 1, my)], fill=(130, 50, 56))
finish(talk).save(os.path.join(out, f"{name}_b.png"))
print("wrote", name)
