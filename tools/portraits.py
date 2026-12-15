"""Anime-style pixel portraits for the codec pop-ups (48x48, mouth closed / open).
Generic, original characters. Run: python3 tools/portraits.py -> assets/ui/<name>_a.png / _b.png
"""
import os
from PIL import Image, ImageDraw

OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "ui")
os.makedirs(OUT, exist_ok=True)
INK = (24, 18, 28)


def shade(c, k):
    return tuple(max(0, min(255, int(v * k))) for v in c)


def base(bg_top, bg_bot):
    im = Image.new("RGB", (48, 48))
    d = ImageDraw.Draw(im)
    for y in range(48):
        t = y / 47
        d.line([(0, y), (47, y)], fill=tuple(int(a + (b - a) * t) for a, b in zip(bg_top, bg_bot)))
    return im, d


def body(d, cloth, skin):
    d.polygon([(6, 47), (10, 40), (18, 37), (30, 37), (38, 40), (42, 47)], fill=cloth, outline=INK)
    d.polygon([(10, 47), (12, 42), (18, 39)], fill=shade(cloth, 0.75))
    d.rectangle([20, 33, 28, 38], fill=shade(skin, 0.8))           # neck in shadow


def face(d, skin):
    pts = [(15, 15), (33, 15), (34, 25), (31, 32), (24, 37), (17, 32), (14, 25)]
    d.polygon(pts, fill=skin, outline=INK)
    d.polygon([(31, 24), (34, 25), (31, 32), (26, 35)], fill=shade(skin, 0.88))  # cel shade on the right cheek
    d.point((24, 30), fill=shade(skin, 0.72))                                     # nose


def eyes(d, iris, narrow=False):
    for x0 in (17, 26):
        top = 23 if not narrow else 24
        d.rectangle([x0, top, x0 + 5, 29], fill=(244, 244, 248))
        d.rectangle([x0 + 1, top, x0 + 4, 29], fill=iris)
        d.rectangle([x0 + 1, top + 3, x0 + 4, 29], fill=shade(iris, 0.7))
        d.rectangle([x0 + 2, top + 2, x0 + 3, 28], fill=INK)                       # pupil
        d.point((x0 + 1, top + 1), fill=(255, 255, 255))                           # highlight
        d.point((x0 + 4, top + 4), fill=(230, 240, 255))
        d.line([(x0 - 1, top - 1), (x0 + 6, top - 1)], fill=INK, width=1)          # lash line
        d.point((x0 - 1 if x0 == 17 else x0 + 6, top), fill=INK)                   # lash flick


def mouth(d, open_, skin, grin=False):
    if open_:
        d.polygon([(22, 33), (27, 33), (26, 35), (23, 35)], fill=(96, 26, 36))
        d.line([(23, 34), (26, 34)], fill=(200, 90, 100))
    elif grin:
        d.line([(22, 33), (25, 34), (27, 32)], fill=shade(skin, 0.55))
    else:
        d.line([(22, 33), (26, 33)], fill=shade(skin, 0.55))


def scanlines(im):
    px = im.load()
    for y in range(0, 48, 2):
        for x in range(48):
            px[x, y] = shade(px[x, y], 0.8)
    return im


def okabe(open_):
    """Retired rally driver who runs the shop: silver bun, glasses, red driving jacket, stern."""
    im, d = base((18, 50, 62), (8, 22, 30))
    skin, hair = (240, 204, 176), (196, 196, 216)
    body(d, (184, 36, 48), skin)
    d.line([(24, 38), (24, 47)], fill=(240, 220, 120))                # jacket zip
    d.ellipse([18, 1, 30, 10], fill=hair, outline=INK)                # bun
    d.polygon([(11, 26), (12, 11), (18, 6), (30, 6), (36, 11), (37, 26), (34, 17), (14, 17)], fill=hair, outline=INK)
    face(d, skin)
    # swept bangs
    d.polygon([(14, 17), (17, 11), (26, 10), (34, 13), (34, 18), (29, 15), (24, 19), (21, 15), (16, 20)], fill=hair, outline=INK)
    d.line([(19, 12), (27, 11)], fill=(236, 236, 248))                # hair highlight
    eyes(d, (120, 90, 70), narrow=True)
    d.line([(16, 21), (22, 22)], fill=shade(hair, 0.6)); d.line([(26, 22), (32, 21)], fill=shade(hair, 0.6))  # stern brows
    for x0 in (16, 25):                                               # thin half-frame reading glasses
        d.line([(x0, 30), (x0 + 7, 30)], fill=(150, 140, 160))
        d.point((x0, 29), fill=(150, 140, 160)); d.point((x0 + 7, 29), fill=(150, 140, 160))
    d.line([(23, 29), (25, 29)], fill=(150, 140, 160))
    mouth(d, open_, skin)
    return scanlines(im)


def dee(open_):
    """Young mechanic: spiky teal hair, backwards orange cap, freckles, overalls, cocky grin."""
    im, d = base((52, 30, 70), (20, 12, 32))
    skin, hair = (228, 180, 140), (40, 150, 150)
    body(d, (52, 84, 150), skin)
    d.rectangle([14, 40, 17, 47], fill=(230, 196, 70)); d.rectangle([31, 40, 34, 47], fill=(230, 196, 70))
    d.polygon([(10, 30), (11, 14), (24, 8), (37, 14), (38, 30), (35, 20), (13, 20)], fill=hair, outline=INK)
    face(d, skin)
    d.chord([12, 5, 36, 23], 180, 360, fill=(236, 120, 40), outline=INK)   # cap, backwards
    d.rectangle([9, 13, 15, 15], fill=(200, 96, 30), outline=INK)          # brim sticking out the back
    # spiky bangs poking out under the cap
    d.polygon([(15, 15), (18, 22), (20, 15), (23, 21), (25, 15), (28, 22), (30, 15), (33, 20), (33, 14), (15, 14)], fill=hair, outline=INK)
    d.line([(18, 16), (22, 16)], fill=(120, 220, 210))
    eyes(d, (60, 170, 90))
    d.line([(17, 21), (22, 20)], fill=shade(hair, 0.5)); d.line([(26, 20), (31, 21)], fill=shade(hair, 0.5))
    for p in ((18, 31), (20, 32), (29, 31), (31, 32)):                      # freckles
        d.point(p, fill=shade(skin, 0.7))
    d.rectangle([30, 28, 32, 29], fill=(90, 80, 80))                        # grease smudge
    mouth(d, open_, skin, grin=True)
    return scanlines(im)


for name, fn in (("okabe", okabe), ("dee", dee)):
    fn(False).save(os.path.join(OUT, f"{name}_a.png"))
    fn(True).save(os.path.join(OUT, f"{name}_b.png"))
print("portraits ->", os.path.abspath(OUT))
