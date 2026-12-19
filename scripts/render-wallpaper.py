#!/usr/bin/env python3
"""Render the website's made-up desktop wallpaper (rolling green hills under a blue sky)
to docs/assets/hills.jpg. Drawn from scratch here, so no Apple wallpaper is used.
Requires: pip install playwright (set PLAYWRIGHT_CHROMIUM=/path/to/chrome to reuse a browser)."""
import asyncio, os, pathlib, random
from playwright.async_api import async_playwright

ROOT = pathlib.Path(__file__).resolve().parent.parent
W, H = 1512, 982  # a 14-inch MacBook Pro screen, in points

def flowers(rng):
    """Small pale dots on the near hills, thicker towards the bottom."""
    out = []
    for _ in range(1100):
        y = H - (rng.random() ** 1.8) * 150
        x = rng.random() * W
        # keep them on the foreground hill (its top edge is roughly 845..900)
        edge = 870 - 30 * __import__("math").sin(x / W * 3.1)
        if y < edge + 6:
            continue
        r = 0.45 + rng.random() * (0.6 + (y - 800) / 140)
        c = rng.choice(["#ffffff", "#fffbe8", "#f4efff", "#e9e4ff", "#fff6d6"])
        out.append(f'<circle cx="{x:.1f}" cy="{y:.1f}" r="{r:.2f}" fill="{c}" opacity="{0.55 + rng.random() * 0.45:.2f}"/>')
    return "".join(out)

def svg():
    rng = random.Random(7)
    return f"""<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {W} {H}" width="{W}" height="{H}">
<defs>
  <linearGradient id="sky" x1="0" y1="0" x2="0" y2="1">
    <stop offset="0" stop-color="#1b56d8"/><stop offset=".32" stop-color="#3f8af0"/>
    <stop offset=".58" stop-color="#93c6f8"/><stop offset=".72" stop-color="#d4ebfd"/></linearGradient>
  <linearGradient id="far" x1="0" y1="0" x2="0" y2="1">
    <stop offset="0" stop-color="#8fb6cf"/><stop offset="1" stop-color="#b8d3e0"/></linearGradient>
  <linearGradient id="mid" gradientUnits="userSpaceOnUse" x1="0" y1="640" x2="0" y2="800">
    <stop offset="0" stop-color="#8db07a"/><stop offset="1" stop-color="#6f9555"/></linearGradient>
  <linearGradient id="main" gradientUnits="userSpaceOnUse" x1="420" y1="590" x2="900" y2="980">
    <stop offset="0" stop-color="#d2d965"/><stop offset=".3" stop-color="#a6b83e"/>
    <stop offset=".7" stop-color="#6c8a2a"/><stop offset="1" stop-color="#3e5f1c"/></linearGradient>
  <linearGradient id="right" gradientUnits="userSpaceOnUse" x1="1100" y1="690" x2="1300" y2="900">
    <stop offset="0" stop-color="#b9c64e"/><stop offset=".5" stop-color="#7f9a31"/><stop offset="1" stop-color="#4c6c20"/></linearGradient>
  <linearGradient id="fore" gradientUnits="userSpaceOnUse" x1="0" y1="840" x2="0" y2="982">
    <stop offset="0" stop-color="#9fb23e"/><stop offset=".35" stop-color="#6f8d2b"/><stop offset="1" stop-color="#3b5a1a"/></linearGradient>
  <radialGradient id="sun" cx=".46" cy=".62" r=".5">
    <stop offset="0" stop-color="#fff8d8" stop-opacity=".55"/><stop offset="1" stop-color="#fff8d8" stop-opacity="0"/></radialGradient>
  <linearGradient id="haze" x1="0" y1="0" x2="0" y2="1">
    <stop offset="0" stop-color="#e6f3ff" stop-opacity="0"/><stop offset=".55" stop-color="#e6f3ff" stop-opacity=".55"/>
    <stop offset="1" stop-color="#e6f3ff" stop-opacity="0"/></linearGradient>
  <filter id="soft" x="-20%" y="-50%" width="140%" height="200%"><feGaussianBlur stdDeviation="26"/></filter>
  <filter id="blur2"><feGaussianBlur stdDeviation="2"/></filter>
  <!-- grass: streaky noise multiplied over the hills -->
  <filter id="grass" x="0" y="0" width="100%" height="100%">
    <feTurbulence type="fractalNoise" baseFrequency="0.55 0.09" numOctaves="4" seed="3" result="n"/>
    <feColorMatrix in="n" type="matrix" values="0 0 0 0 0  0 0 0 0 0  0 0 0 0 0  0 0 0 -.8 .7" result="a"/>
    <feComposite in="a" in2="SourceGraphic" operator="in" result="t"/>
    <feBlend in="SourceGraphic" in2="t" mode="multiply"/>
  </filter>
  <filter id="fine" x="0" y="0" width="100%" height="100%">
    <feTurbulence type="fractalNoise" baseFrequency="1.6 0.35" numOctaves="2" seed="9" result="n"/>
    <feColorMatrix in="n" type="matrix" values="0 0 0 0 1  0 0 0 0 1  0 0 0 0 .85  0 0 0 1.3 -.75" result="a"/>
    <feComposite in="a" in2="SourceGraphic" operator="in" result="t"/>
    <feBlend in="t" in2="SourceGraphic" mode="screen"/>
  </filter>
</defs>
<rect width="{W}" height="{H}" fill="url(#sky)"/>
<g filter="url(#soft)" fill="#fff">
  <ellipse cx="300" cy="470" rx="260" ry="30" opacity=".45"/><ellipse cx="1150" cy="440" rx="300" ry="34" opacity=".4"/>
  <ellipse cx="760" cy="560" rx="620" ry="36" opacity=".55"/>
</g>
<path d="M0 652 C 180 630 330 628 520 644 S 860 652 1040 636 S 1360 626 1512 640 V982 H0Z" fill="url(#far)"/>
<path d="M0 690 C 160 672 300 668 460 682 C 640 698 760 712 900 700 C 1080 684 1260 668 1512 676 V982 H0Z" fill="url(#mid)" filter="url(#grass)"/>
<rect x="0" y="620" width="{W}" height="110" fill="url(#haze)"/>
<path d="M0 760 C 220 730 420 690 640 676 C 820 664 960 684 1080 712 C 1180 736 1260 770 1340 800 L1340 982 H0Z" fill="url(#main)" filter="url(#grass)"/>
<path d="M1512 690 C 1420 686 1330 694 1240 712 C 1120 738 1020 790 930 846 L 930 982 H1512Z" fill="url(#right)" filter="url(#grass)"/>
<path d="M0 858 C 200 812 420 790 640 806 C 820 820 980 870 1160 880 C 1300 888 1420 870 1512 856 V982 H0Z" fill="url(#fore)" filter="url(#grass)"/>
<g filter="url(#blur2)" opacity=".4">{flowers(random.Random(11))}</g>
{flowers(rng)}
</svg>"""

async def main():
    tmp = ROOT / "build" / "hills.svg"
    tmp.parent.mkdir(exist_ok=True)
    tmp.write_text(svg())
    async with async_playwright() as p:
        exe = os.environ.get("PLAYWRIGHT_CHROMIUM")
        b = await p.chromium.launch(executable_path=exe) if exe else await p.chromium.launch()
        pg = await b.new_page(viewport={"width": W, "height": H}, device_scale_factor=2)
        await pg.goto(tmp.as_uri())
        await pg.wait_for_timeout(300)
        await pg.screenshot(path=str(ROOT / "docs/assets/hills.jpg"), type="jpeg", quality=82)
        await b.close()
    print("✓ docs/assets/hills.jpg")

asyncio.run(main())
