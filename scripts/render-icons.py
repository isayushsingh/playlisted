#!/usr/bin/env python3
"""Render Resources/AppIcon.svg to Resources/AppIcon.iconset and docs/assets/icon.png.
Requires: pip install playwright && playwright install chromium
Set PLAYWRIGHT_CHROMIUM=/path/to/chrome to use an already-installed Chromium instead."""
import asyncio, os, pathlib
from playwright.async_api import async_playwright

ROOT = pathlib.Path(__file__).resolve().parent.parent
SVG = (ROOT / "Resources/AppIcon.svg").read_text()
ICONSET = ROOT / "Resources/AppIcon.iconset"
# file name -> pixel size
OUT = {f"icon_{s}x{s}{'@2x' if x == 2 else ''}.png": s * x for s in (16, 32, 128, 256, 512) for x in (1, 2)}

async def render(page, px, path):
    await page.set_viewport_size({"width": px, "height": px})
    svg = SVG.replace('width="1024" height="1024"', f'width="{px}" height="{px}"', 1)
    await page.set_content(f'<body style="margin:0;line-height:0">{svg}')
    await page.screenshot(path=str(path), omit_background=True)

async def main():
    async with async_playwright() as p:
        exe = os.environ.get("PLAYWRIGHT_CHROMIUM")
        b = await p.chromium.launch(executable_path=exe) if exe else await p.chromium.launch()
        page = await b.new_page()
        ICONSET.mkdir(exist_ok=True)
        for name, px in OUT.items():
            await render(page, px, ICONSET / name)
        await render(page, 256, ROOT / "docs/assets/icon.png")
        print("✓ icons")
        await b.close()

asyncio.run(main())
