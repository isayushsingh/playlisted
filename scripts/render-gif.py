#!/usr/bin/env python3
"""The README's demo GIF: the website's own notch demo (made-up songs, generated covers), recorded
off-screen with Playwright and turned into a GIF with ffmpeg.

Two moments, sped up: a song starts and the notch shows which playlists have it (step 1, "Glance"),
then a new song gets added to a playlist in one go (step 3, "Add"). → docs/assets/demo.gif

Requires: pip install playwright, and ffmpeg (brew install ffmpeg).
Set PLAYWRIGHT_CHROMIUM=/path/to/chrome to use an already-installed Chromium."""
import asyncio, os, pathlib, shutil, subprocess, tempfile, time
from playwright.async_api import async_playwright

ROOT = pathlib.Path(__file__).resolve().parent.parent
OUT = ROOT / "docs/assets/demo.gif"
VW, VH = 1840, 1240          # viewport (the video is recorded at this size)
WIDTH = 800                  # GIF width in pixels
FPS = 12
SPEED = 1.9                  # played this much faster than the website
# (step index on the website, seconds of it to keep)
CLIPS = [(0, 12.6), (2, 14.6)]


async def record(tmp: pathlib.Path):
    async with async_playwright() as p:
        exe = os.environ.get("PLAYWRIGHT_CHROMIUM")
        b = await p.chromium.launch(executable_path=exe) if exe else await p.chromium.launch()
        ctx = await b.new_context(viewport={"width": VW, "height": VH}, device_scale_factor=1,
                                  record_video_dir=str(tmp), record_video_size={"width": VW, "height": VH})
        pg = await ctx.new_page()
        t0 = time.monotonic()                     # the video starts with the page
        await pg.goto((ROOT / "docs/index.html").as_uri(), wait_until="load")
        # The demo alone, as wide as the window (sharper text once scaled down), steps hidden.
        await pg.add_style_tag(content=".demo{display:block!important;max-width:none!important;padding:0 20px!important}"
                                       ".demo .steps{display:none!important}.demo .mac{padding:0!important}")
        await pg.evaluate("document.getElementById('demo').scrollIntoView({block: 'center'})")
        await pg.wait_for_timeout(1200)
        box = await pg.locator("#demo .screen-box").bounding_box()
        marks = []
        for step, keep in CLIPS:
            # A script click (no pointer), so the demo doesn't hand over to "live" mode.
            await pg.evaluate(f"document.querySelector('#steps button[data-go=\"{step}\"]').click()")
            marks.append((time.monotonic() - t0 + 0.15, keep))
            await pg.wait_for_timeout(int(keep * 1000) + 300)
        await ctx.close()
        await b.close()
    video = next(tmp.glob("*.webm"))
    return video, box, marks


def to_gif(video: pathlib.Path, box, marks, tmp: pathlib.Path):
    x, y, w, h = (int(round(v)) for v in (box["x"], box["y"], box["width"], box["height"]))
    w -= w % 2; h -= h % 2
    parts = []
    for i, (start, keep) in enumerate(marks):
        part = tmp / f"part{i}.mp4"
        subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-ss", f"{start:.2f}", "-t", f"{keep:.2f}", "-i", str(video),
                        "-vf", f"crop={w}:{h}:{x}:{y},setpts=PTS/{SPEED}", "-an", "-c:v", "libx264", "-qp", "0", "-preset", "veryfast", str(part)],
                       check=True)
        parts.append(part)
    listing = tmp / "parts.txt"
    listing.write_text("".join(f"file '{p}'\n" for p in parts))
    joined = tmp / "joined.mp4"
    subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-f", "concat", "-safe", "0", "-i", str(listing), "-c", "copy", str(joined)], check=True)
    scale = f"fps={FPS},scale={WIDTH}:-2:flags=lanczos"
    palette = tmp / "palette.png"
    subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-i", str(joined), "-vf", f"{scale},palettegen=stats_mode=diff:max_colors=128", str(palette)], check=True)
    subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-i", str(joined), "-i", str(palette),
                    "-lavfi", f"{scale}[v];[v][1:v]paletteuse=dither=bayer:bayer_scale=4:diff_mode=rectangle", "-loop", "0", str(OUT)], check=True)


async def main():
    if not shutil.which("ffmpeg"):
        raise SystemExit("needs ffmpeg: brew install ffmpeg")
    with tempfile.TemporaryDirectory() as d:
        tmp = pathlib.Path(d)
        video, box, marks = await record(tmp)
        to_gif(video, box, marks, tmp)
    print(f"✓ {OUT.relative_to(ROOT)}  {OUT.stat().st_size / 1e6:.1f} MB")

asyncio.run(main())
