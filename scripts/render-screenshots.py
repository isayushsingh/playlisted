#!/usr/bin/env python3
"""Re-render the README / website images.
Most come from the website itself (docs/index.html?shot=…): the MacBook and the desktop close-ups,
on the made-up hills wallpaper. The menu-bar panel and icon states still come from docs/mock/mock.html.
Requires: pip install playwright && playwright install chromium
Set PLAYWRIGHT_CHROMIUM=/path/to/chrome to use an already-installed Chromium instead."""
import asyncio, os, pathlib, sys
from playwright.async_api import async_playwright

ROOT = pathlib.Path(__file__).resolve().parent.parent
ASSETS = ROOT / "docs/assets"
# image name → element to capture on docs/index.html?shot=<name>
SITE = {
    "hero": ".mac",
    "states": "#shotStates",
    "island": ".pshot:has(#islPairWhere)",
    "add": ".pshot:has(#islPairAdd)",
    "lyrics": ".crop:has(#islLyrics)",
    "nonotch": ".crop:has(#islMonitor)",
}
MOCK = ["panel", "badges"]
# docs/mock/open-anyway.html → open-anyway-1.png (the alert), open-anyway-2.png (Privacy & Security)
OPEN_ANYWAY = ["1", "2"]
# Names on the command line render only those, e.g. `render-screenshots.py open-anyway-1 open-anyway-2`.
ONLY = set(sys.argv[1:])
want = lambda n: not ONLY or n in ONLY

async def main():
    async with async_playwright() as p:
        exe = os.environ.get("PLAYWRIGHT_CHROMIUM")
        b = await p.chromium.launch(executable_path=exe) if exe else await p.chromium.launch()
        pg = await b.new_page(viewport={"width": 1440, "height": 1000}, device_scale_factor=2)
        for name, sel in SITE.items():
            if not want(name): continue
            await pg.goto((ROOT / "docs/index.html").as_uri() + f"?shot={name}", wait_until="domcontentloaded")
            await pg.wait_for_timeout(900)
            await pg.locator(sel).first.screenshot(path=str(ASSETS / f"{name}.png"), omit_background=True)
            print("✓", name)
        for s in MOCK:
            if not want(s): continue
            await pg.goto((ROOT / "docs/mock/mock.html").as_uri() + f"?shot={s}")
            await pg.wait_for_timeout(400)
            el = await pg.query_selector("#shot")
            await el.screenshot(path=str(ASSETS / f"{s}.png"), omit_background=True)
            print("✓", s)
        for n in OPEN_ANYWAY:
            if not want(f"open-anyway-{n}"): continue
            await pg.goto((ROOT / "docs/mock/open-anyway.html").as_uri() + f"?shot={n}")
            await pg.wait_for_timeout(400)
            await pg.locator(f"#s{n}").screenshot(path=str(ASSETS / f"open-anyway-{n}.png"), omit_background=True)
            print("✓", f"open-anyway-{n}")
        await b.close()

asyncio.run(main())
