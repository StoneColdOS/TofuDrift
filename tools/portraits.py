"""Pixel portraits for the codec pop-ups (48x48, two mouth frames each).
Run: python3 tools/portraits.py  -> assets/ui/<name>_a.png / _b.png
"""
import os
from PIL import Image, ImageDraw

OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "ui")
os.makedirs(OUT, exist_ok=True)


def scanlines(img):
    px = img.load()
    for y in range(0, img.height, 2):
        for x in range(img.width):
            r, g, b = px[x, y]
            px[x, y] = (int(r * 0.72), int(g * 0.72), int(b * 0.72))
    return img


def okabe(mouth_open):
    im = Image.new("RGB", (48, 48), (14, 44, 54))
    d = ImageDraw.Draw(im)
    d.rectangle([8, 38, 40, 47], fill=(170, 38, 48))          # red jacket
    d.rectangle([20, 34, 28, 40], fill=(214, 168, 130))       # neck
    d.ellipse([14, 10, 34, 36], fill=(226, 182, 142))         # face
    d.ellipse([12, 4, 36, 18], fill=(156, 156, 168))          # grey hair
    d.ellipse([19, 0, 29, 9], fill=(140, 140, 152))           # bun
    d.rectangle([12, 12, 15, 24], fill=(156, 156, 168))
    d.rectangle([33, 12, 36, 24], fill=(156, 156, 168))
    for x0 in (16, 25):                                       # round glasses
        d.ellipse([x0, 19, x0 + 7, 25], outline=(20, 20, 24))
        d.point((x0 + 2, 20), fill=(255, 255, 255))
    d.line([23, 22, 25, 22], fill=(20, 20, 24))
    d.point([(19, 22), (28, 22)], fill=(30, 24, 20))
    d.line([18, 17, 22, 18], fill=(90, 80, 80)); d.line([26, 18, 30, 17], fill=(90, 80, 80))  # stern brows
    if mouth_open:
        d.rectangle([21, 29, 27, 32], fill=(70, 20, 24))
    else:
        d.line([21, 30, 27, 30], fill=(120, 60, 60))
    return scanlines(im)


def dee(mouth_open):
    im = Image.new("RGB", (48, 48), (40, 24, 50))
    d = ImageDraw.Draw(im)
    d.rectangle([8, 38, 40, 47], fill=(48, 78, 140))          # overalls
    d.rectangle([14, 38, 17, 47], fill=(220, 190, 60))        # strap buckle
    d.rectangle([20, 33, 28, 40], fill=(190, 140, 104))
    d.ellipse([14, 11, 34, 36], fill=(204, 154, 114))
    d.rectangle([12, 14, 15, 34], fill=(30, 22, 26))          # dark hair
    d.rectangle([33, 14, 36, 34], fill=(30, 22, 26))
    d.chord([12, 4, 36, 22], 180, 360, fill=(232, 120, 40))   # orange cap
    d.rectangle([22, 12, 44, 15], fill=(200, 96, 30))         # brim, turned sideways
    d.point([(19, 22), (28, 22)], fill=(25, 20, 20))
    d.line([17, 19, 21, 18], fill=(30, 22, 26)); d.line([26, 18, 30, 19], fill=(30, 22, 26))
    d.rectangle([28, 26, 31, 27], fill=(80, 70, 70))          # grease smudge
    if mouth_open:
        d.rectangle([21, 29, 27, 32], fill=(70, 20, 24))
        d.rectangle([22, 29, 26, 29], fill=(240, 240, 240))
    else:
        d.line([21, 30, 27, 29], fill=(110, 60, 56))          # smirk
    return scanlines(im)


for name, fn in (("okabe", okabe), ("dee", dee)):
    fn(False).save(os.path.join(OUT, f"{name}_a.png"))
    fn(True).save(os.path.join(OUT, f"{name}_b.png"))
print("portraits ->", os.path.abspath(OUT))
