"""Paints the low-res PS1-style textures for the hatch.

Run: python3 tools/car_textures.py
Writes PNGs into assets/car/textures/.
"""
import os
import random
from PIL import Image, ImageDraw

OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "car", "textures")
os.makedirs(OUT, exist_ok=True)
random.seed(7)

PAINT = (47, 138, 92)
PAINT_L = (74, 168, 119)
PAINT_D = (31, 102, 68)


def noise(img, amount=10, density=0.3):
    px = img.load()
    w, h = img.size
    for _ in range(int(w * h * density)):
        x, y = random.randrange(w), random.randrange(h)
        c = px[x, y]
        d = random.randint(-amount, amount)
        px[x, y] = tuple(max(0, min(255, v + d)) for v in c[:3]) + tuple(c[3:])


def vgrad(d, box, top, bottom):
    x0, y0, x1, y1 = box
    for y in range(int(y0), int(y1)):
        t = (y - y0) / max(1, (y1 - y0 - 1))
        col = tuple(int(a + (b - a) * t) for a, b in zip(top, bottom))
        d.line([(x0, y), (x1 - 1, y)], fill=col)


def lerp3(a, b, c, t):
    if t < 0.35:
        k = t / 0.35
        return tuple(int(x + (y - x) * k) for x, y in zip(a, b))
    k = (t - 0.35) / 0.65
    return tuple(int(x + (y - x) * k) for x, y in zip(b, c))


# ---- side of the lower body: x -1.95..1.95, z 0.25..0.95
def side():
    w, h = 512, 96
    img = Image.new("RGB", (w, h))
    d = ImageDraw.Draw(img)
    ux = lambda x: (x + 1.95) / 3.9 * w
    py = lambda z: (0.95 - z) / 0.7 * h
    top, mid = py(0.82), py(0.5)
    for y in range(h):
        if y < mid:
            t = max(0.0, (y - top) / (mid - top))
            d.line([(0, y), (w, y)], fill=lerp3(PAINT_L, PAINT, PAINT_D, t))
    vgrad(d, (0, py(0.47), w, h), (214, 217, 220), (128, 132, 137))
    d.rectangle([0, py(0.5), w, py(0.465)], fill=(30, 33, 37))
    d.rectangle([0, 0, w, py(0.805)], fill=(14, 16, 18))
    for x in (0.8, -0.78):  # door shut lines
        d.line([(ux(x), py(0.8)), (ux(x), py(0.31))], fill=(16, 52, 36))
    d.rectangle([ux(-0.68), py(0.735), ux(-0.56), py(0.705)], fill=(20, 22, 24))
    d.line([(ux(-0.68), py(0.735)), (ux(-0.56), py(0.735))], fill=(100, 104, 108))
    d.rectangle([ux(-1.52), py(0.74), ux(-1.41), py(0.65)], outline=PAINT_D)
    d.rectangle([ux(1.68), py(0.64), ux(1.82), py(0.6)], fill=(232, 149, 42))
    noise(img, 8)
    img.save(os.path.join(OUT, "side.png"))


# ---- side glass / pillars: x -1.95..1.95, z 0.78..1.36
def glass_side():
    w, h = 512, 80
    img = Image.new("RGB", (w, h), PAINT)
    d = ImageDraw.Draw(img)
    ux = lambda x: (x + 1.95) / 3.9 * w
    py = lambda z: (1.36 - z) / 0.58 * h

    def window(pts):
        P = [(ux(x), py(z)) for x, z in pts]
        d.polygon(P, fill=(13, 15, 16))
        cx = sum(p[0] for p in P) / len(P)
        cy = sum(p[1] for p in P) / len(P)
        inner = [(cx + (x - cx) * 0.93, cy + (y - cy) * 0.8) for x, y in P]
        # glass gradient: light top-left, dark bottom
        mask = Image.new("L", (w, h), 0)
        ImageDraw.Draw(mask).polygon(inner, fill=255)
        g = Image.new("RGB", (w, h))
        gd = ImageDraw.Draw(g)
        for y in range(h):
            t = y / h
            gd.line([(0, y), (w, y)], fill=lerp3((95, 132, 135), (47, 75, 79), (27, 42, 45), t))
        img.paste(g, (0, 0), mask)

    window([(0.7, 0.82), (0.05, 1.24), (-0.7, 1.25), (-0.7, 0.82)])
    window([(-0.8, 0.82), (-0.8, 1.25), (-1.3, 1.26), (-1.68, 0.86)])
    d.rectangle([0, py(0.83), w, py(0.8)], fill=(13, 15, 16))
    # reflection streaks
    for x0, x1 in ((0.3, -0.15), (-1.0, -1.25)):
        d.line([(ux(x0), py(0.86)), (ux(x1), py(1.22))], fill=(78, 108, 111), width=7)
    noise(img, 6)
    img.save(os.path.join(OUT, "glass_side.png"))


# ---- front fascia between bumper and hood
def front():
    w, h = 256, 40
    img = Image.new("RGB", (w, h), (18, 20, 22))
    d = ImageDraw.Draw(img)

    def lamp(a, b):
        d.rectangle([a, 5, b, h - 6], fill=(226, 231, 234))
        for x in range(a + 3, b, 7):
            d.line([(x, 5), (x, h - 6)], fill=(160, 168, 173))
        d.line([(a, h // 2), (b, h // 2)], fill=(160, 168, 173))
        d.rectangle([a + 5, 8, a + 20, 15], fill=(250, 251, 252))
        d.rectangle([a, 5, b, h - 6], outline=(90, 96, 100))

    lamp(26, 96)
    lamp(160, 230)
    d.rectangle([4, 5, 23, h - 6], fill=(234, 150, 44))
    d.rectangle([233, 5, 252, h - 6], fill=(234, 150, 44))
    for y in range(9, h - 7, 4):
        d.line([(100, y), (156, y)], fill=(48, 52, 56))
    d.line([(100, 6), (156, 6)], fill=(80, 86, 92))
    noise(img, 8)
    img.save(os.path.join(OUT, "front.png"))


# ---- rear panel below the hatch glass
def rear():
    w, h = 256, 64
    img = Image.new("RGB", (w, h), (17, 19, 21))
    d = ImageDraw.Draw(img)
    d.rectangle([0, 0, w, 5], fill=(28, 31, 34))

    def lamp(a, outer_left):
        d.rectangle([a, 24, a + 58, 48], fill=(168, 24, 34))
        d.rectangle([a + 2, 26, a + 56, 32], fill=(216, 51, 61))
        for x in range(a + 8, a + 58, 12):
            d.line([(x, 24), (x, 48)], fill=(122, 16, 24))
        if outer_left:
            d.rectangle([a - 20, 24, a - 1, 48], fill=(234, 150, 44))
            d.rectangle([a + 62, 28, a + 75, 44], fill=(218, 218, 218))
        else:
            d.rectangle([a + 59, 24, a + 78, 48], fill=(234, 150, 44))
            d.rectangle([a - 17, 28, a - 4, 44], fill=(218, 218, 218))

    lamp(24, True)
    lamp(174, False)
    d.rectangle([112, 34, 144, 39], fill=(42, 46, 50))
    noise(img, 8)
    img.save(os.path.join(OUT, "rear.png"))


# ---- 8-slot hubcap
def hubcap():
    s = 128
    img = Image.new("RGB", (s, s), (22, 22, 24))
    d = ImageDraw.Draw(img)
    c = s / 2
    for r in range(int(c * 0.86), 0, -1):
        t = r / (c * 0.86)
        col = tuple(int(a + (b - a) * t) for a, b in zip((228, 231, 234), (130, 135, 140)))
        d.ellipse([c - r - 6 * (1 - t), c - r - 8 * (1 - t), c + r - 6 * (1 - t), c + r - 8 * (1 - t)], fill=col)
    import math
    pts = [(c + math.cos(i * math.pi / 4 + math.pi / 8) * 46, c + math.sin(i * math.pi / 4 + math.pi / 8) * 46) for i in range(8)]
    d.polygon(pts, outline=(100, 105, 110))
    for i in range(8):
        a = i * math.pi / 4
        x, y = c + math.cos(a) * 33, c + math.sin(a) * 33
        dx, dy = math.cos(a), math.sin(a)
        quad = [(x + dx * 8 - dy * 4, y + dy * 8 + dx * 4), (x + dx * 8 + dy * 4, y + dy * 8 - dx * 4),
                (x - dx * 8 + dy * 4, y - dy * 8 - dx * 4), (x - dx * 8 - dy * 4, y - dy * 8 + dx * 4)]
        d.polygon(quad, fill=(58, 62, 66))
    d.rectangle([c - 14, c - 14, c + 14, c + 14], fill=(182, 187, 192), outline=(110, 114, 118))
    for ox, oy in ((-8, -8), (6, -8), (-8, 6), (6, 6)):
        d.rectangle([c + ox, c + oy, c + ox + 3, c + oy + 3], fill=(60, 64, 68))
    noise(img, 7)
    img.save(os.path.join(OUT, "hubcap.png"))


# ---- showroom floor checker
def checker():
    s = 64
    img = Image.new("RGB", (s, s))
    d = ImageDraw.Draw(img)
    for y in range(2):
        for x in range(2):
            d.rectangle([x * 32, y * 32, x * 32 + 31, y * 32 + 31], fill=(146, 146, 146) if (x + y) % 2 else (104, 104, 104))
    noise(img, 12, 0.5)
    img.save(os.path.join(OUT, "checker.png"))


def plate():
    img = Image.new("RGB", (64, 32), (236, 236, 230))
    d = ImageDraw.Draw(img)
    d.rectangle([0, 0, 63, 31], outline=(150, 150, 145))
    d.rectangle([6, 10, 57, 22], fill=(220, 220, 214))
    noise(img, 6)
    img.save(os.path.join(OUT, "plate.png"))


if __name__ == "__main__":
    side(); glass_side(); front(); rear(); hubcap(); checker(); plate()
    print("textures written to", os.path.abspath(OUT))
