"""Cut the Gemini environment texture sheet (3x3) into game textures.

python3 -I tools/env_textures.py assets/env/source_sheet.png  -> assets/env/*.png

Each tile is cropped, made seamless (cross-faded with a half-offset copy so the
tile edges line up), and shrunk to PS1-ish sizes. The road texture is composed:
plain asphalt with the sheet's white edge line on both sides and its yellow
dashes down the middle, seamless top to bottom only.
"""
import os
import sys

import numpy as np
from PIL import Image

SRC = sys.argv[1] if len(sys.argv) > 1 else "assets/env/source_sheet.png"
OUT = os.path.join(os.path.dirname(os.path.abspath(SRC)))
SPANS = [(25, 333), (358, 666), (691, 999)]   # tile bounds in the 1024 sheet (measured)
INSET = 4

sheet = np.asarray(Image.open(SRC).convert("RGB")).astype(np.float32)


def tile(row, col):
    y0, y1 = SPANS[row]
    x0, x1 = SPANS[col]
    return sheet[y0 + INSET:y1 - INSET, x0 + INSET:x1 - INSET].copy()


def seamless(a, axes=(0, 1)):
    """Cross-fade with a copy rolled by half, weighted toward the original in the middle."""
    h, w = a.shape[:2]
    wy = 1.0 - np.abs(np.linspace(-1, 1, h))[:, None]
    wx = 1.0 - np.abs(np.linspace(-1, 1, w))[None, :]
    if axes == (0, 1):
        wgt = np.minimum(wy, wx)
        rolled = np.roll(np.roll(a, h // 2, 0), w // 2, 1)
    elif axes == (0,):
        wgt = wy * np.ones((1, w))
        rolled = np.roll(a, h // 2, 0)
    else:
        wgt = wx * np.ones((h, 1))
        rolled = np.roll(a, w // 2, 1)
    wgt = np.clip(wgt * 2.2, 0, 1)[..., None]   # keep most of the original, fade only near edges
    return a * wgt + rolled * (1 - wgt)


def save(name, a, size):
    im = Image.fromarray(np.clip(a, 0, 255).astype(np.uint8)).resize(size, Image.LANCZOS)
    im.save(os.path.join(OUT, name + ".png"))
    print("wrote", name, size)


# plain tiles
save("asphalt", seamless(tile(0, 0)), (128, 128))
save("gravel", seamless(tile(1, 0)), (128, 128))
save("grass", seamless(tile(1, 1)), (128, 128))
rail = tile(1, 2)
save("guardrail", seamless(rail[: rail.shape[0] // 2 - 2], axes=(1,)), (128, 32))   # one rail of the two
save("concrete", seamless(tile(2, 0), axes=(1,)), (128, 128))
save("bark", seamless(tile(2, 1)), (64, 128))
save("foliage", seamless(tile(2, 2)), (128, 128))

# road: asphalt across the full width, white edge lines both sides, yellow dashes in the middle
base = seamless(tile(0, 0))
road = np.array(Image.fromarray(base.astype(np.uint8)).resize((256, 256), Image.LANCZOS)).astype(np.float32)
edge = tile(0, 1)
cw = edge.shape[1]
line = edge[:, int(cw * 0.15):int(cw * 0.23)]                 # the white edge line strip
line = np.array(Image.fromarray(line.astype(np.uint8)).resize((7, 256), Image.LANCZOS)).astype(np.float32)
road[:, 8:15] = line
road[:, 241:248] = line[:, ::-1]
mid = tile(0, 2)
mw = mid.shape[1]
dash = mid[:, int(mw * 0.46):int(mw * 0.54)]                  # the yellow dashes strip
dash = np.array(Image.fromarray(dash.astype(np.uint8)).resize((6, 256), Image.LANCZOS)).astype(np.float32)
road[:, 125:131] = dash
save("road", seamless(road, axes=(0,)), (128, 128))
