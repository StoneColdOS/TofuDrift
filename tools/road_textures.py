"""Road surface textures with some history: python3 tools/road_textures.py

-> assets/env/road.png     (256 x 512: full road width x 20 m, centre dashes + edge lines)
   assets/env/asphalt.png  (same, no paint: town lanes and back streets)

Old country asphalt: aggregate speckle, two darker polished wheel tracks per lane, rectangular
patches of newer tarmac with seams, tar-sealed crack snakes, a patch of alligator cracking, oil
drips down the middle of each lane, and paint that's chipped and worn through where tyres run.
Tiles seamlessly along the road (v wraps); u spans the road edge to edge.
"""
import numpy as np
from PIL import Image

W, H = 256, 512
rng = np.random.default_rng(7)


def value_noise(cells_x, cells_y, seed, wrap_y=True):
    r = np.random.default_rng(seed)
    g = r.random((cells_y + 1, cells_x + 1))
    if wrap_y:
        g[-1, :] = g[0, :]
    y = np.linspace(0, cells_y, H, endpoint=False)
    x = np.linspace(0, cells_x, W)
    yi, xi = np.floor(y).astype(int), np.minimum(np.floor(x).astype(int), cells_x - 1)
    fy, fx = (y - yi)[:, None], (x - xi)[None, :]
    fy, fx = fy * fy * (3 - 2 * fy), fx * fx * (3 - 2 * fx)
    a = g[yi][:, xi]
    b = g[yi][:, xi + 1]
    c = g[yi + 1][:, xi]
    d = g[yi + 1][:, xi + 1]
    return (a * (1 - fx) + b * fx) * (1 - fy) + (c * (1 - fx) + d * fx) * fy


def fbm(seed, base=4):
    n = np.zeros((H, W))
    amp, tot = 1.0, 0.0
    for o in range(5):
        n += value_noise(base * 2 ** o, base * 2 * 2 ** o, seed + o) * amp
        tot += amp
        amp *= 0.5
    return n / tot


def crack(img, x, y, steps, dark, width=1, wander=0.9, dirn=None):
    a = rng.uniform(0, 2 * np.pi) if dirn is None else dirn
    for _ in range(steps):
        a += rng.normal(0, wander)
        x += np.cos(a) * 1.3
        y += np.sin(a) * 1.3
        xi, yi = int(x) % W, int(y) % H
        for dx in range(width):
            img[yi, (xi + dx) % W] *= dark
        if rng.random() < 0.025:   # branch
            crack(img, x, y, steps // 3, dark, 1, wander)


def make(paint):
    u = np.linspace(0, 1, W)[None, :]
    base = 0.19 + 0.09 * fbm(1) + 0.05 * (fbm(2, 16) - 0.5)
    speck = rng.random((H, W))
    base += np.where(speck > 0.93, 0.07, 0) - np.where(speck < 0.05, 0.05, 0)   # aggregate
    # wheel tracks: two per lane, darker and smoother (tyres polish the stones flat)
    tracks = np.zeros((1, W))
    for c in (0.14, 0.36, 0.64, 0.86):
        tracks = np.maximum(tracks, np.exp(-((u - c) / 0.045) ** 2))
    base = base * (1 - 0.18 * tracks) + 0.01 * tracks
    # oil drips down the middle of each lane
    for c in (0.25, 0.75):
        oil = np.exp(-((u - c) / 0.05) ** 2) * (fbm(9, 3) > 0.55)
        base *= 1 - 0.25 * oil
    # patches of newer tarmac with a dark seam
    for _ in range(2):
        pw, ph = rng.integers(36, 80), rng.integers(40, 110)
        px, py = rng.integers(10, W - pw - 10), rng.integers(0, H)
        ys = (np.arange(py, py + ph) % H)
        patch = 0.155 + 0.07 * fbm(20 + _, 8)[ys][:, px:px + pw] + 0.04 * (speck[ys][:, px:px + pw] > 0.9)
        base[ys, px:px + pw] = base[ys, px:px + pw] * 0.35 + patch * 0.65
        base[ys, px] *= 0.7
        base[ys, px + pw - 1] *= 0.7
        base[ys[0], px:px + pw] *= 0.7
        base[ys[-1], px:px + pw] *= 0.7
    img = np.repeat(base[:, :, None], 3, axis=2)
    img *= np.array([1.0, 1.0, 1.03])   # asphalt reads a touch cool
    # cracks and tar snakes (tar = shinier black squiggles over old cracks)
    for _ in range(14):
        crack(img, rng.uniform(0, W), rng.uniform(0, H), rng.integers(20, 70), 0.6, wander=0.3)
    for _ in range(5):
        crack(img, rng.uniform(0, W), rng.uniform(0, H), rng.integers(40, 110), 0.45, width=2, wander=0.18)
    # alligator cracking in one wheel track
    ax, ay = int(W * 0.14) - 20, rng.integers(0, H - 80)
    for _ in range(30):
        crack(img, ax + rng.uniform(0, 40), ay + rng.uniform(0, 80), 7, 0.7, wander=0.9)
    # edges crumble: darker, broken, a few loose stones
    edge = np.minimum(u, 1 - u)
    ragged = edge + 0.02 * (fbm(30, 6)[:, :] - 0.5)
    img *= (0.75 + 0.25 * np.clip(ragged / 0.04, 0, 1))[:, :, None]
    if paint:
        wear = fbm(40, 6)
        chip = value_noise(64, 128, 77)
        def stripe(c, half, col, dash=None, keep=1.0):
            m = (np.abs(u - c) < half).astype(float) * np.ones((H, 1))
            if dash:
                v = np.arange(H)[:, None]
                m *= ((v % dash[0]) < dash[1])
            m *= (wear > 0.3) * (chip > 0.22) * keep
            # paint is worn where the tyres run over it
            m *= 1 - 0.6 * tracks
            for k in range(3):
                img[:, :, k] = img[:, :, k] * (1 - m) + col[k] * m * (0.85 + 0.15 * wear)
        stripe(0.5, 0.012, (0.78, 0.6, 0.18), dash=(128, 64))      # centre: dashed, faded yellow
        stripe(0.035, 0.01, (0.72, 0.72, 0.68))                    # edge lines
        stripe(0.965, 0.01, (0.72, 0.72, 0.68))
    return np.clip(img * 255, 0, 255).astype(np.uint8)


Image.fromarray(make(True)).save("assets/env/road.png")
Image.fromarray(make(False)).save("assets/env/asphalt.png")
print("wrote road.png, asphalt.png")
