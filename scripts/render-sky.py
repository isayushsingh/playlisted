#!/usr/bin/env python3
"""Render the website hero's background, drawn from scratch (no photo), in the app icon's blues:
  docs/assets/sky.jpg     a soft blue-hour sky with faint light streaks and grain
  docs/assets/record.webp a big vinyl record (grooves + the Groove mark as its label) that the page
                          turns at the bottom of the hero; its glow and shine are CSS.
Requires: pip install pillow numpy."""
import pathlib
import numpy as np
from PIL import Image, ImageFilter

ROOT = pathlib.Path(__file__).resolve().parent.parent
rng = np.random.default_rng(7)


def lerp(a, b, t):
    return a + (b - a) * t[..., None]


def smooth(a, b, v):
    t = np.clip((v - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


# ---- Sky ---------------------------------------------------------------------------------
W, H = 2400, 1500
yy, xx = np.mgrid[0:H, 0:W].astype(np.float32)
y = yy / H
c0 = np.array([46, 112, 196], np.float32)    # top
c1 = np.array([92, 160, 230], np.float32)    # middle
c2 = np.array([176, 216, 250], np.float32)   # horizon haze
sky = lerp(c0, c1, smooth(0.0, 0.55, y))
sky = lerp(sky, c2, smooth(0.5, 0.95, y))
streak = np.zeros((H, W), np.float32)
for _ in range(7):
    yc = rng.uniform(0.15, 0.7) * H
    tilt = rng.uniform(-0.05, 0.05)
    width = rng.uniform(40, 120)
    streak += rng.uniform(0.02, 0.045) * np.exp(-(((yy - yc - tilt * (xx - W / 2)) / width) ** 2))
sky += streak[..., None] * np.array([210, 235, 255], np.float32)
sky += rng.normal(0, 2.6, sky.shape).astype(np.float32)
out = Image.fromarray(np.clip(sky, 0, 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(0.5))
p = ROOT / "docs/assets/sky.jpg"
out.save(p, quality=82, optimize=True, progressive=True)
print("✓", p.relative_to(ROOT), f"{p.stat().st_size // 1024} KB")

# ---- Record ------------------------------------------------------------------------------
S = 1600
R = S / 2 - 2
yy, xx = np.mgrid[0:S, 0:S].astype(np.float32)
dx, dy = xx - S / 2, yy - S / 2
r = np.hypot(dx, dy)
ang = np.arctan2(dy, dx)

vinyl = np.array([12, 14, 20], np.float32)
grooves = 0.5 + 0.5 * np.sin(r / 2.6)
grooves *= 0.55 + 0.45 * np.sin(r / 47.0 + 1.3)
# Uneven pressing: brightness drifts with the angle, so the turning is visible.
drift = 0.65 + 0.2 * np.sin(3 * ang + 0.4) + 0.15 * np.sin(7 * ang + r / 90.0)
band = smooth(R * 0.33, R * 0.36, r) * smooth(R - 2, R - 26, r)
light = 0.09 * grooves * drift * band
rec = vinyl + light[..., None] * np.array([175, 215, 255], np.float32)
rec += (np.exp(-((r - R * 0.36) / 5) ** 2) * 18)[..., None]   # smooth lead-in ring

# Only the top edge of the record shows on the page, and round grooves look the same at any angle,
# so the turning needs marks that aren't round: two soft light wedges caught in the grooves
# (painted on, so they travel with the record), a couple of faint scuffs and some dust.
def wedge(center, width):
    d = np.angle(np.exp(1j * (ang - center)))
    return np.exp(-(d / width) ** 2)
sheen = 0.55 * wedge(-1.15, 0.22) + 0.35 * wedge(1.95, 0.3) + 0.18 * wedge(0.45, 0.12)
rec += ((0.35 + 0.65 * grooves) * sheen * band * 100)[..., None] * np.array([0.8, 0.92, 1.0], np.float32)
scuff = np.zeros_like(r)
for _ in range(9):
    rc, a0 = rng.uniform(R * 0.45, R * 0.97), rng.uniform(-np.pi, np.pi)
    span, w = rng.uniform(0.05, 0.22), rng.uniform(1.0, 2.2)
    scuff += rng.uniform(0.4, 1.0) * np.exp(-((r - rc) / w) ** 2) * wedge(a0, span)
dust = (rng.random(r.shape) > 0.99985).astype(np.float32)
dust = np.asarray(Image.fromarray((dust * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(1.1)), np.float32) / 255 * 4
rec += (np.clip(scuff * 26 + dust * 90, 0, 60) * band)[..., None] * np.array([0.85, 0.93, 1.0], np.float32)

# Label: the Groove mark (blue disc cut into rows, centre hole), as in the app icon.
LR = R * 0.31
lab = smooth(LR + 1.5, LR - 1.5, r)
col = lerp(np.array([140, 198, 255], np.float32), np.array([26, 98, 214], np.float32), np.clip(r / LR, 0, 1))
u = (dy / LR + 1) * 50                         # 0..100 down the label, like the mark's 100 box
cuts = np.zeros_like(r)
for c in (27.3, 42.1, 56.9, 71.7):
    cuts = np.maximum(cuts, smooth(2.9, 2.3, np.abs(u - c)))
col = lerp(col, np.array([12, 14, 20], np.float32), cuts * 0.92)
hole = smooth(LR * 0.138 + 1, LR * 0.138 - 1, r)
col = lerp(col, np.array([12, 14, 20], np.float32), hole)
rec = rec * (1 - lab[..., None]) + col * lab[..., None]

alpha = smooth(R + 1.2, R - 1.2, r)
rgba = np.dstack([np.clip(rec, 0, 255), alpha * 255]).astype(np.uint8)
p = ROOT / "docs/assets/record.webp"
Image.fromarray(rgba).save(p, quality=84, method=6)
print("✓", p.relative_to(ROOT), f"{p.stat().st_size // 1024} KB")
