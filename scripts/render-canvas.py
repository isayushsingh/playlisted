#!/usr/bin/env python3
"""Render the demo's desktop wallpaper on the website: a muted, grainy, painted-plaster texture
(slate blue-grey with warm patches) to docs/assets/canvas.jpg. Drawn from noise, no photo.
Requires: pip install pillow numpy."""
import pathlib
import numpy as np
from PIL import Image, ImageFilter

ROOT = pathlib.Path(__file__).resolve().parent.parent
W, H = 1512, 982
rng = np.random.default_rng(3)


def noise(cell):
    gw, gh = W // cell + 3, H // cell + 3
    g = Image.fromarray((rng.random((gh, gw)) * 255).astype(np.uint8)).resize((gw * cell, gh * cell), Image.BICUBIC)
    g = g.filter(ImageFilter.GaussianBlur(cell * 0.45))
    a = np.asarray(g, np.float32)[:H, :W] / 255
    return (a - a.min()) / (a.max() - a.min() + 1e-6)


def fbm(base, octaves=6):
    out, amp, tot, cell = np.zeros((H, W), np.float32), 1.0, 0.0, base
    for _ in range(octaves):
        out += amp * noise(max(cell, 2)); tot += amp; amp *= 0.55; cell //= 2
    return out / tot


slate = np.array([118, 134, 142], np.float32)
mist = np.array([168, 178, 180], np.float32)
sand = np.array([176, 166, 140], np.float32)
deep = np.array([92, 106, 116], np.float32)

a = fbm(300)               # broad patches
b = fbm(120, 5)            # brush texture
c = fbm(40, 4)             # fine mottling
t = np.clip(a * 0.7 + b * 0.3, 0, 1)
img = slate + (mist - slate) * np.clip((t - 0.35) * 2.2, 0, 1)[..., None]
img = img + (sand - img) * np.clip((b - 0.58) * 2.6, 0, 1)[..., None] * 0.55
img = img + (deep - img) * np.clip((0.4 - a) * 2.5, 0, 1)[..., None] * 0.6
img += (c[..., None] - 0.5) * 16                                  # mottled plaster
streaks = noise(6)[:, :]                                          # dry-brush flecks
img += (np.clip(streaks - 0.7, 0, 1) * 30)[..., None]
img += rng.normal(0, 5.5, img.shape).astype(np.float32)          # film grain
out = Image.fromarray(np.clip(img, 0, 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(0.4))
p = ROOT / "docs/assets/canvas.jpg"
out.save(p, quality=84, optimize=True, progressive=True)
print("✓", p.relative_to(ROOT), f"{p.stat().st_size // 1024} KB")
