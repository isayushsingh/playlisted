#!/usr/bin/env python3
"""Re-render the README / website images from docs/mock/mock.html.
Requires: pip install playwright && playwright install chromium
Set PLAYWRIGHT_CHROMIUM=/path/to/chrome to use an already-installed Chromium instead."""
import asyncio, os, pathlib
from playwright.async_api import async_playwright

ROOT = pathlib.Path(__file__).resolve().parent.parent
SHOTS = ["hero", "island", "add", "lyrics", "states", "panel", "badges"]

async def main():
    async with async_playwright() as p:
        exe = os.environ.get("PLAYWRIGHT_CHROMIUM")
        b = await p.chromium.launch(executable_path=exe) if exe else await p.chromium.launch()
        pg = await b.new_page(viewport={"width": 1400, "height": 900}, device_scale_factor=2)
        for s in SHOTS:
            await pg.goto((ROOT / "docs/mock/mock.html").as_uri() + f"?shot={s}")
            await pg.wait_for_timeout(400)
            el = await pg.query_selector("#shot")
            await el.screenshot(path=str(ROOT / f"docs/assets/{s}.png"), omit_background=True)
            print("✓", s)
        await b.close()

asyncio.run(main())
