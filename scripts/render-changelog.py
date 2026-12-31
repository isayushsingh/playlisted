#!/usr/bin/env python3
"""Build docs/changelog.html from the GitHub release notes.

Reads the public releases API (no token needed). Releases published without notes get the text in
NOTES below. "Install" sections are left out: the page links to the download section instead.
Run it after each release:  python3 scripts/render-changelog.py"""
import datetime
import html
import json
import pathlib
import re
import urllib.request

ROOT = pathlib.Path(__file__).resolve().parent.parent
API = "https://api.github.com/repos/isayushsingh/playlisted/releases?per_page=100"

# Notes for releases that went out without any (Markdown, same rules as GitHub's).
NOTES = {
    "v1.11.0": """A big update to the Playlisted window, and a new icon.

**New in the window**
- **At a glance:** your library in numbers, and everything that needs a look as tiles you can click.
- **Repeats:** every song that's in a playlist twice, across all your playlists, as Keep / Remove cards. One click takes out the extras.
- **Compare:** two playlists side by side. Copy what one is missing in one go.
- **Collections:** live versions, acoustic takes, remixes, sped-up edits, loved, recently added and never played. Plus **Random album**.
- **Fix details:** fill in blank years, genres and covers from the iTunes Store (only what's empty; you check first). Edit any song's details by hand, with **Undo**.
- **Missing files:** your own songs Music shows with "!" can be found again in a folder, or picked by hand.
- **Shuffle with artists apart:** no more three songs by one artist in a row, on any playlist, group or the whole library.
- **History › Changes:** every change made through Playlisted, next to the ones Music made on its own.
- Opens instantly: your playlists are remembered between launches.

**Also**
- New 3D icon, light and dark.
- Install with Homebrew: `brew install --cask isayushsingh/tap/playlisted`.
""",
    "v1.6.1": """**Fixed**
- The pretend notch on a monitor now fades in over full-screen apps when you point at the top edge, instead of showing up on the desktop.
""",
    "v1.6.0": """Three things people asked for.

**New**
- **In your library?** The notch shows whether the song that's playing is in your library, even when it streams from someone else's playlist.
- **2×:** a song that's in a playlist twice is marked, and **Remove 1 copy** takes out the extra.
- **Smart playlists, if you want them:** turn on ⋯ › Include Smart Playlists to see them too.
""",
    "v1.5.1": """A new website, with an animated MacBook demo of the notch. No changes to the app.
""",
    "v1.5.0": """No notch? It brings its own.

**New**
- On a monitor, an iMac or a Mac mini, Playlisted draws a small notch at the top of the screen, in the menu bar, and works just like the real one.
- It hides with the menu bar when an app is full screen. Point at the top edge to bring it down.
""",
    "v1.4.0": """Your songs, pressed on CDs.

**New**
- **Full-screen player:** click the artwork. Each song you play becomes a disc printed with its cover, lined up as you listen, with the song's details, lyrics and controls beside it. Light or dark.

**Also**
- Unit and integration tests, run on every build.
""",
    "v1.1.0": """A new logo and app icon: a record cut into list rows.
""",
    "v1.0.1": """**Fixed**
- Buttons that needed several clicks now work on the first.
""",
    "v1.0.0": """The first release.

**New**
- See which of your playlists have the song that's playing, even when it streams from a public playlist, radio or autoplay.
- Lives in the MacBook notch or in the menu bar. You choose when you first open it.
- Add the song to a playlist without opening Music, with a search box for your playlists.
- Now playing: artwork, a progress bar you can drag, previous, play/pause and next.
- Live lyrics under the notch, one line at a time. Off until you turn them on.
""",
}

CATEGORY = re.compile(r"^(new|fixed|fix|changed|also|notes|safer|improved)\b", re.I)   # these become tags
SKIP = re.compile(r"^(install|playlisted \d)", re.I)     # headings whose section is left out / dropped


def inline(t):
    t = html.escape(t, quote=False)
    t = re.sub(r"`([^`]+)`", r"<code>\1</code>", t)
    t = re.sub(r"\*\*(.+?)\*\*", r"<b>\1</b>", t)
    t = re.sub(r"(?<![\w*])\*(?!\s)(.+?)(?<!\s)\*(?![\w*])", r"<i>\1</i>", t)
    t = re.sub(r"\[([^\]]+)\]\((https?://[^)\s]+)\)", r'<a href="\2">\1</a>', t)
    t = re.sub(r'(?<![">])(https?://[^\s<]+[^\s<.,;:)])', r'<a href="\1">\1</a>', t)
    return t


def tag(text):
    kind = "fix" if re.match(r"fix", text, re.I) else ""
    return f'<span class="tag {kind}">{inline(text)}</span>'


def render(body):
    """Markdown → (lead paragraph or '', HTML of the rest)."""
    out, lead, para, items, skipping = [], "", [], [], False

    def flush():
        nonlocal para, items, lead
        if para:
            text = " ".join(para)
            if not out and not lead:
                lead = inline(text)
            else:
                out.append(f"<p>{inline(text)}</p>")
            para = []
        if items:
            out.append("<ul>" + "".join(f"<li>{inline(i)}</li>" for i in items) + "</ul>")
            items = []

    for raw in body.replace("\r\n", "\n").split("\n"):
        line = raw.strip()
        h = re.match(r"^#{1,4}\s+(.*)", line)
        bold_only = re.fullmatch(r"\*\*([^*]+)\*\*", line)
        if h or bold_only:
            flush()
            text = (h or bold_only).group(1).strip()
            skipping = bool(SKIP.match(text))
            if skipping and not re.match(r"install", text, re.I):
                skipping = False          # "Playlisted 1.7.0": drop the heading, keep what follows
                continue
            if skipping:
                continue
            out.append(tag(text) if CATEGORY.match(text) else f"<h3>{inline(text)}</h3>")
            continue
        if skipping:
            continue
        if not line:
            flush()
        elif re.match(r"^[-*]\s+", line):
            if para:
                flush()
            items.append(re.sub(r"^[-*]\s+", "", line))
        elif items and raw.startswith((" ", "\t")):
            items[-1] += " " + line
        else:
            if items:
                flush()
            para.append(line)
    flush()
    return lead, "\n".join(out)


def main():
    req = urllib.request.Request(API, headers={"User-Agent": "playlisted-site-build", "Accept": "application/vnd.github+json"})
    releases = json.load(urllib.request.urlopen(req, timeout=20))
    releases = [r for r in releases if not r["draft"] and not r["prerelease"]]
    releases.sort(key=lambda r: r["published_at"], reverse=True)
    blocks = []
    for i, r in enumerate(releases):
        tagname = r["tag_name"]
        body = (r.get("body") or "").strip() or NOTES.get(tagname, "")
        lead, rest = render(body)
        title = r.get("name") or ""
        if not lead and ":" in title:
            t = title.split(":", 1)[1].strip()
            lead = inline(t[0].upper() + t[1:] + ".")
        day = datetime.datetime.fromisoformat(r["published_at"].replace("Z", "+00:00")).date()
        date = f"{day:%B} {day.day}, {day.year}"
        latest = ' <span class="latest">Latest</span>' if i == 0 else ""
        ver = tagname.lstrip("v")
        blocks.append(f"""  <article class="rel" id="{html.escape(ver)}">
    <div class="side"><a class="ver" href="#{html.escape(ver)}">{html.escape(ver)}</a><div class="date"><time datetime="{day}">{date}</time>{latest}</div></div>
    <div class="body">
      {f'<p class="lead">{lead}</p>' if lead else ''}
      {rest}
      <a class="gh" href="{html.escape(r['html_url'])}">On GitHub ↗</a>
    </div>
  </article>""")
    page = TEMPLATE.replace("{{RELEASES}}", "\n".join(blocks))
    out = ROOT / "docs/changelog.html"
    out.write_text(page)
    print("✓", out.relative_to(ROOT), f"{len(releases)} releases")


TEMPLATE = """<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>What's new in Playlisted</title>
<meta name="description" content="Every release of Playlisted, the Apple Music companion for Mac, and what changed in it.">
<link rel="canonical" href="https://isayushsingh.github.io/playlisted/changelog.html">
<link rel="icon" type="image/png" href="assets/icon.png?v=4">
<link rel="apple-touch-icon" href="assets/icon.png?v=4">
<!-- Generated by scripts/render-changelog.py from the GitHub release notes: edit the script, not this file. -->
<style>
  @font-face { font-family: "Inter"; font-style: normal; font-weight: 400 700; font-display: swap; src: url(assets/fonts/inter.woff2) format("woff2"); }
  :root {
    --sans: -apple-system, BlinkMacSystemFont, "SF Pro Text", "Inter", "Helvetica Neue", Arial, sans-serif;
    --display: -apple-system, BlinkMacSystemFont, "SF Pro Display", "Inter", "Helvetica Neue", Arial, sans-serif;
    --mono: ui-monospace, "SF Mono", Menlo, Consolas, monospace;
    --ink: #f2f2f4; --muted: rgba(255,255,255,.62); --blue: #2d88ff; --blue-hi: #6cb6ff;
  }
  * { box-sizing: border-box; }
  html { background: #0b0b0c; color: var(--ink); scroll-behavior: smooth; scroll-padding-top: 90px; }
  body { margin: 0; font: 17px/1.5 var(--sans); -webkit-font-smoothing: antialiased; }
  a { color: inherit; }
  .wrap { max-width: 1180px; margin: 0 auto; padding: 0 28px; }

  nav { position: fixed; top: 0; left: 50%; transform: translateX(-50%); z-index: 60; display: flex; width: max-content; align-items: center; gap: 2px;
        height: 56px; padding: 0 9px 0 16px; background: #000; color: #fff; border-radius: 0 0 22px 22px; white-space: nowrap; box-shadow: 0 10px 30px rgba(0,0,0,.12); }
  nav::before, nav::after { content: ""; position: absolute; top: 0; width: 16px; height: 16px; }
  nav::before { right: 100%; background: radial-gradient(circle at 0 100%, transparent 15.5px, #000 16px); }
  nav::after { left: 100%; background: radial-gradient(circle at 100% 100%, transparent 15.5px, #000 16px); }
  nav .brand { display: flex; align-items: center; gap: 9px; font: 650 17px var(--display); letter-spacing: -.02em; text-decoration: none; margin-right: 22px; }
  nav .brand img { width: 30px; height: 30px; }
  nav .lk { color: rgba(255,255,255,.7); text-decoration: none; font-size: 15px; padding: 8px 12px; }
  nav .lk:hover, nav .lk[aria-current] { color: #fff; }
  nav .dl { margin-left: 14px; background: linear-gradient(180deg, #9ad6ff, #5aaeff); color: #04203f; font: 600 14.5px var(--sans); text-decoration: none;
            padding: 9px 18px; border-radius: 999px; box-shadow: inset 0 0 0 1.5px rgba(255,255,255,.55), 0 0 18px rgba(90,174,255,.35); }
  nav .dl:hover { background: linear-gradient(180deg, #b0e0ff, #6cb6ff); }
  @media (max-width: 640px) { nav .lk.opt { display: none; } nav .brand { margin-right: 8px; } }

  /* The hero's made-up sky (scripts/render-sky.py), fading into the page */
  .top { position: relative; background: url(assets/sky.jpg) center 30% / cover, #5c9fe0; color: #fff; padding: 190px 0 150px; }
  .top::after { content: ""; position: absolute; inset: auto 0 0; height: 140px; background: linear-gradient(180deg, rgba(11,11,12,0), #0b0b0c); }
  .top h1 { margin: 0; font: 700 clamp(54px, 7.4vw, 100px)/1 var(--display); letter-spacing: -.05em; text-shadow: 0 2px 24px rgba(20,60,120,.25); }
  .top p { margin: 22px 0 0; max-width: 560px; font: 500 clamp(18px, 1.7vw, 22px)/1.55 var(--sans); color: rgba(255,255,255,.95); text-shadow: 0 1px 12px rgba(20,60,120,.2); }
  .top p a { text-underline-offset: 3px; }

  .rel { display: grid; grid-template-columns: 300px minmax(0, 1fr); gap: 40px; padding: 64px 0; border-top: 1px solid rgba(255,255,255,.1); }
  .rel:first-child { border-top: 0; padding-top: 40px; }
  .side { position: sticky; top: 90px; align-self: start; }
  .ver { font: 600 32px var(--display); letter-spacing: -.02em; text-decoration: none; }
  .ver:hover { color: var(--blue-hi); }
  .date { margin-top: 8px; display: flex; align-items: center; gap: 10px; color: rgba(255,255,255,.55); font-size: 15.5px; }
  .latest { background: var(--blue); color: #fff; font: 600 13px var(--sans); border-radius: 999px; padding: 3px 10px; }
  .body { max-width: 760px; color: rgba(255,255,255,.8); font-size: 17.5px; line-height: 1.7; }
  .body .lead { margin: 0 0 6px; font-size: 19px; color: var(--ink); }
  .body p { margin: 14px 0; }
  .body h3 { margin: 34px 0 6px; font: 600 20px/1.3 var(--display); letter-spacing: -.01em; color: var(--ink); }
  .tag { display: inline-block; margin: 30px 0 4px; font: 600 13.5px var(--sans); color: var(--blue-hi); border-radius: 999px; padding: 4px 12px; box-shadow: inset 0 0 0 1.2px rgba(108,182,255,.55); }
  .tag.fix { color: rgba(255,255,255,.75); background: rgba(255,255,255,.08); box-shadow: none; }
  .body ul { margin: 12px 0 0; padding-left: 1.2em; }
  .body li { margin: 10px 0; padding-left: 8px; }
  .body li::marker { color: rgba(255,255,255,.35); }
  .body b { color: var(--ink); font-weight: 600; }
  .body code { font: .86em var(--mono); background: rgba(255,255,255,.08); border-radius: 6px; padding: 2px 6px; }
  .body a { color: var(--blue-hi); text-decoration: none; } .body a:hover { text-decoration: underline; }
  .body .gh { display: inline-block; margin-top: 26px; font: 500 12.5px var(--mono); letter-spacing: .05em; text-transform: uppercase; color: rgba(255,255,255,.45); }
  @media (max-width: 860px) { .rel { grid-template-columns: 1fr; gap: 18px; padding: 48px 0; } .side { position: static; } }

  .get { margin: 40px 0 0; padding: 70px 0 90px; border-top: 1px solid rgba(255,255,255,.1); text-align: center; }
  .get h2 { margin: 0; font: 700 clamp(34px, 4.4vw, 56px)/1.05 var(--display); letter-spacing: -.04em; }
  .get a.btn { display: inline-block; margin-top: 28px; background: linear-gradient(180deg, #9ad6ff, #5aaeff); color: #04203f; font: 600 18px var(--sans); text-decoration: none; padding: 16px 30px; border-radius: 999px; }
  footer { border-top: 1px solid rgba(255,255,255,.1); padding: 34px 0 50px; color: rgba(255,255,255,.45); font-size: 14px; }
  footer .wrap { display: flex; justify-content: space-between; gap: 20px; flex-wrap: wrap; }
  footer a { text-decoration: none; } footer a:hover { color: #fff; }
</style>
</head>
<body>
<nav aria-label="Main">
  <a class="brand" href="./"><img src="assets/icon.png?v=4" alt="">Playlisted</a>
  <a class="lk opt" href="./#features">Features</a>
  <a class="lk opt" href="./#more">More</a>
  <a class="lk" href="changelog.html" aria-current="page">Changelog</a>
  <a class="lk opt" href="./#faq">FAQ</a>
  <a class="dl" href="./#download">Download</a>
</nav>

<header class="top">
  <div class="wrap">
    <h1>What’s new</h1>
    <p>Every release of Playlisted and what changed in it. To update, download the new version and replace the app, or run <code style="font:.85em var(--mono)">brew upgrade</code>. Your settings stay.</p>
  </div>
</header>

<main class="wrap">
{{RELEASES}}
  <section class="get">
    <h2>Free, on your Mac in a minute.</h2>
    <a class="btn" href="./#download">Download Playlisted</a>
  </section>
</main>

<footer>
  <div class="wrap"><span>© 2026 Ayush Singh · MIT license · Not affiliated with Apple.</span><span><a href="./">Home</a> · <a href="https://github.com/isayushsingh/playlisted">Source code</a> · <a href="https://github.com/isayushsingh/playlisted/issues">Feedback and bugs</a></span></div>
</footer>
</body>
</html>
"""

if __name__ == "__main__":
    main()
