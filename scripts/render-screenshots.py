#!/usr/bin/env python3
"""Re-render the README / website images.
Most come from the website itself (docs/index.html?shot=…): the MacBook and the desktop close-ups,
on the made-up hills wallpaper. The menu-bar panel and icon states still come from docs/mock/mock.html.
Requires: pip install playwright && playwright install chromium
Set PLAYWRIGHT_CHROMIUM=/path/to/chrome to use an already-installed Chromium instead."""
import asyncio, os, pathlib
from playwright.async_api import async_playwright

ROOT = pathlib.Path(__file__).resolve().parent.parent
ASSETS = ROOT / "docs/assets"
# image name → element to capture on docs/index.html?shot=<name>
SITE = {
    "hero": ".mac",
    "states": "#shotStates",
    "island": ".crop:has(#islWhere)",
    "add": ".crop:has(#islAdd)",
    "lyrics": ".crop:has(#islLyrics)",
    "nonotch": ".crop:has(#islMonitor)",
}
MOCK = ["panel", "badges"]

async def main():
    async with async_playwright() as p:
        exe = os.environ.get("PLAYWRIGHT_CHROMIUM")
        b = await p.chromium.launch(executable_path=exe) if exe else await p.chromium.launch()
        pg = await b.new_page(viewport={"width": 1440, "height": 1000}, device_scale_factor=2)
        for name, sel in SITE.items():
            await pg.goto((ROOT / "docs/index.html").as_uri() + f"?shot={name}", wait_until="domcontentloaded")
            await pg.wait_for_timeout(900)
            await pg.locator(sel).first.screenshot(path=str(ASSETS / f"{name}.png"), omit_background=True)
            print("✓", name)
        for s in MOCK:
            await pg.goto((ROOT / "docs/mock/mock.html").as_uri() + f"?shot={s}")
            await pg.wait_for_timeout(400)
            el = await pg.query_selector("#shot")
            await el.screenshot(path=str(ASSETS / f"{s}.png"), omit_background=True)
            print("✓", s)
        await b.close()

asyncio.run(main())
