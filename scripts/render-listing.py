#!/usr/bin/env python3
"""16:10 screenshots for app directories (MacBase, MacAppIndex, PickMacApps, TryMacApps…).

Each slide = a short headline on the website's made-up sky + one of the docs/assets images
(made-up songs and covers only). Writes build/listing/NN-name.jpg at 2880 × 1800 (and a 1440 × 900 copy
in build/listing/small/ for sites with a size limit).
Needs: pip install playwright; PLAYWRIGHT_CHROMIUM=/path/to/chromium (optional)."""
import os
import pathlib
from playwright.sync_api import sync_playwright

ROOT = pathlib.Path(__file__).resolve().parent.parent
A = ROOT / "docs/assets"
OUT = ROOT / "build/listing"

# (file name, image, headline, line under it, how the image sits: "mac" = transparent MacBook, "shot" = framed)
SLIDES = [
    ("01-notch", "hero.png", "Is this song already saved?", "Look at the notch: it shows which of your playlists have it.", "mac"),
    ("02-add", "add.png", "Not saved? Add it from here.", "Pick a playlist without opening Music.", "shot"),
    ("03-overview", "window-overview-dark.png", "Your whole library, checked.", "Duplicates, split albums, songs that won’t play. One click each.", "shot"),
    ("04-copies", "window-copies-dark.png", "One song. One copy.", "Keep one; its plays and playlist spots carry over.", "shot"),
    ("05-genres", "window-genres-dark.png", "Browse like iTunes did.", "Genres, artists and albums side by side, filtered as you type.", "shot"),
    ("06-artists", "window-artists-dark.png", "Every artist, every album.", "Popular songs, albums in order, shuffle by album.", "shot"),
    ("07-player", "player.jpg", "Your songs, pressed on CDs.", "A full-screen player that lines up what you play.", "shot"),
    ("08-nonotch", "nonotch.png", "No notch? It brings its own.", "On a monitor, an iMac or a Mac mini. Or keep it in the menu bar.", "shot"),
]

PAGE = """<!DOCTYPE html><html><head><meta charset="utf-8"><style>
  html, body { margin: 0; width: 1440px; height: 900px; overflow: hidden; }
  body { background: url('{sky}') center 30% / cover, #5c9fe0; color: #fff; display: flex; flex-direction: column; align-items: center;
         font-family: -apple-system, BlinkMacSystemFont, "SF Pro Display", "Helvetica Neue", Arial, sans-serif; -webkit-font-smoothing: antialiased; }
  body::after { content: ""; position: fixed; inset: auto 0 0; height: 360px; background: linear-gradient(180deg, rgba(11,11,12,0), rgba(11,11,12,.55)); z-index: -1; }
  .brand { position: absolute; left: 44px; top: 38px; display: flex; align-items: center; gap: 12px; font-size: 22px; font-weight: 650; letter-spacing: -.02em; }
  .brand img { width: 40px; height: 40px; }
  h1 { margin: 92px 0 0; font-size: 64px; line-height: 1; font-weight: 700; letter-spacing: -.045em; text-shadow: 0 2px 24px rgba(20,60,120,.25); }
  p { margin: 18px 0 0; font-size: 24px; font-weight: 500; letter-spacing: -.01em; color: rgba(255,255,255,.95); text-shadow: 0 1px 12px rgba(20,60,120,.2); }
  .pic { flex: 1; min-height: 0; width: 100%; display: flex; align-items: center; justify-content: center; padding: 44px 90px 56px; box-sizing: border-box; }
  .pic img { max-width: 100%; max-height: 100%; display: block; }
  .shot img { border-radius: 18px; box-shadow: 0 0 0 1px rgba(255,255,255,.14), 0 40px 90px -20px rgba(5,25,60,.65), 0 10px 30px rgba(5,25,60,.3); }
  .mac { padding: 26px 60px 0; align-items: flex-end; }
  .mac img { filter: drop-shadow(0 30px 50px rgba(5,25,60,.45)); }
</style></head><body>
  <div class="brand"><img src="{icon}" alt="">Playlisted</div>
  <h1>{h}</h1><p>{p}</p>
  <div class="pic {kind}"><img src="{img}" alt=""></div>
</body></html>"""


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    (OUT / "small").mkdir(exist_ok=True)
    tmp = OUT / "_slide.html"
    with sync_playwright() as pw:
        exe = os.environ.get("PLAYWRIGHT_CHROMIUM")
        browser = pw.chromium.launch(**({"executable_path": exe} if exe else {}))
        for scale, folder in ((2, OUT), (1, OUT / "small")):
            page = browser.new_page(viewport={"width": 1440, "height": 900}, device_scale_factor=scale)
            for name, img, h, p, kind in SLIDES:
                html = (PAGE.replace("{sky}", (A / "sky.jpg").as_uri()).replace("{icon}", (A / "icon.png").as_uri())
                        .replace("{img}", (A / img).as_uri()).replace("{h}", h).replace("{p}", p).replace("{kind}", kind))
                tmp.write_text(html)
                page.goto(tmp.as_uri())
                page.wait_for_load_state("networkidle")
                page.screenshot(path=str(folder / f"{name}.jpg"), type="jpeg", quality=90)
            page.close()
        browser.close()
    tmp.unlink()
    print("✓", OUT.relative_to(ROOT), f"{len(SLIDES)} slides, 2880×1800 + small/ 1440×900")


if __name__ == "__main__":
    main()
