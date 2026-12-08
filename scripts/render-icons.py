#!/usr/bin/env python3
"""Render Resources/AppIcon.svg and AppIcon-Dark.svg to:
  Resources/AppIcon.icon/Assets/light.png, dark.png   edge-to-edge art for macOS 26's icon format
                                                      (macOS rounds the corners; follows dark mode)
  Resources/AppIcon.iconset                           classic rounded-tile icon (builds without Xcode 26)
  docs/assets/icon.png, icon-dark.png                 for the website and README
Requires: pip install playwright && playwright install chromium
Set PLAYWRIGHT_CHROMIUM=/path/to/chrome to use an already-installed Chromium instead."""
import asyncio, os, pathlib, re
from playwright.async_api import async_playwright

ROOT = pathlib.Path(__file__).resolve().parent.parent
# file name -> pixel size
OUT = {f"icon_{s}x{s}{'@2x' if x == 2 else ''}.png": s * x for s in (16, 32, 128, 256, 512) for x in (1, 2)}
VARIANTS = [("AppIcon", "icon", "light"), ("AppIcon-Dark", "icon-dark", "dark")]

def full_bleed(svg):
    """The same art without the rounded tile, filling the whole square."""
    svg = svg.replace('viewBox="0 0 1024 1024"', 'viewBox="100 100 824 824"', 1)
    return re.sub(r'(<clipPath id="tile\d*"><rect x="100" y="100" width="824" height="824") rx="185"/>', r'\1/>', svg)

async def render(page, svg, px, path):
    await page.set_viewport_size({"width": px, "height": px})
    svg = svg.replace('width="1024" height="1024"', f'width="{px}" height="{px}"', 1)
    await page.set_content(f'<body style="margin:0;line-height:0">{svg}')
    await page.screenshot(path=str(path), omit_background=True)

async def main():
    async with async_playwright() as p:
        exe = os.environ.get("PLAYWRIGHT_CHROMIUM")
        b = await p.chromium.launch(executable_path=exe) if exe else await p.chromium.launch()
        page = await b.new_page()
        for name, web, look in VARIANTS:
            svg = (ROOT / f"Resources/{name}.svg").read_text()
            await render(page, full_bleed(svg), 1024, ROOT / f"Resources/AppIcon.icon/Assets/{look}.png")
            if look == "light":
                iconset = ROOT / "Resources/AppIcon.iconset"
                iconset.mkdir(exist_ok=True)
                for file, px in OUT.items():
                    await render(page, svg, px, iconset / file)
            await render(page, svg, 256, ROOT / f"docs/assets/{web}.png")
            print("✓", name)
        await b.close()

asyncio.run(main())
