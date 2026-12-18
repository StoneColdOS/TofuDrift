"""Slice the Gemini ground sheet (3x2 grid) into game textures.

Ground tiles are made seamless by blending each one with a half-offset copy of itself
(the seam of one hides in the middle of the other), then shrunk to 256 px.
The grass-blade tile becomes an RGBA cutout: alpha keyed from brightness off the black.
Usage: python3 -I tools/ground_textures.py assets/env/ground_sheet.jpg assets/env
"""
import sys
import numpy as np
from PIL import Image, ImageFilter

src, out = sys.argv[1], sys.argv[2]
im = Image.open(src).convert("RGB")
W, H = im.size
tw, th = W // 3, H // 2
names = ["ground_grass", "ground_mud", "ground_forest", "ground_moss", "ground_roadside", None]


def seamless(tile: Image.Image) -> Image.Image:
    a = np.asarray(tile).astype(np.float32)
    n = a.shape[0]
    b = np.roll(np.roll(a, n // 2, 0), n // 2, 1)
    # weight: 1 in the middle of the tile, 0 at its edges (where b is seamless instead)
    t = np.linspace(-1, 1, n)
    wx = 1 - np.abs(t)
    w = np.minimum(wx[None, :], wx[:, None])
    w = np.clip(w * 2.2, 0, 1)[..., None]
    w = w * w * (3 - 2 * w)
    return Image.fromarray(np.clip(a * w + b * (1 - w), 0, 255).astype(np.uint8))


for k, name in enumerate(names):
    x, y = (k % 3) * tw, (k // 3) * th
    tile = im.crop((x + 4, y + 4, x + tw - 4, y + th - 4))
    s = min(tile.size)
    tile = tile.crop((0, 0, s, s))
    if name:
        seamless(tile).resize((256, 256), Image.LANCZOS).save(f"{out}/{name}.png")
    else:
        a = np.asarray(tile).astype(np.float32)
        lum = a.max(axis=2)
        alpha = np.clip((lum - 18) / 40.0, 0, 1) * 255
        rgba = np.dstack([a, alpha]).astype(np.uint8)
        img = Image.fromarray(rgba, "RGBA")
        bbox = img.getchannel("A").point(lambda v: 255 if v > 30 else 0).getbbox()
        img = img.crop((bbox[0] - 6, bbox[1] - 6, bbox[2] + 6, bbox[3] + 2))
        # bleed colour into the transparent area so filtering doesn't fringe black
        rgb = img.convert("RGB").filter(ImageFilter.MaxFilter(9))
        base = Image.composite(img.convert("RGB"), rgb, img.getchannel("A").point(lambda v: 255 if v > 8 else 0))
        out_img = base.convert("RGBA")
        out_img.putalpha(img.getchannel("A"))
        out_img = out_img.resize((128, int(128 * out_img.size[1] / out_img.size[0])), Image.LANCZOS)
        out_img.save(f"{out}/grass_blades.png")
        print("blades", out_img.size)
print("done", tw, th)
