<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/assets/icon-dark.png">
    <img src="docs/assets/icon.png" width="128" alt="Playlisted icon: a record tucked into a sleeve">
  </picture>
</p>

<h1 align="center">Playlisted</h1>

<p align="center">
  <b>Is this song already in your playlists?</b><br>
  Playlisted shows you instantly, right in your Mac's notch, even for songs you're streaming.
</p>

<p align="center">
  <a href="https://github.com/isayushsingh/playlisted/stargazers"><img src="https://img.shields.io/github/stars/isayushsingh/playlisted?style=flat&color=2D88FF" alt="GitHub stars"></a>
  <a href="https://github.com/isayushsingh/playlisted/releases/latest"><img src="https://img.shields.io/github/downloads/isayushsingh/playlisted/total?label=downloads&color=2D88FF" alt="Downloads"></a>
  <a href="https://github.com/isayushsingh/playlisted/releases/latest"><img src="https://img.shields.io/github/v/release/isayushsingh/playlisted?label=version&color=111111" alt="Latest version"></a>
</p>

<p align="center">
  <img src="docs/assets/demo.gif" width="800" alt="A song starts in Music; the notch says Saved and opens to the two playlists that have it. Then a new song shows Not saved: click Add, type 'chi', press Return, and it's in 'chill vibes only'.">
</p>

<p align="center">
  <b>Install</b> (Apple Silicon, macOS 13 or later):
</p>

```bash
brew install --cask isayushsingh/tap/playlisted
```

<p align="center">
  Or <a href="https://github.com/isayushsingh/playlisted/releases/latest">download the app</a> · <a href="#install">all the ways to install</a> · <a href="#features">features</a> · <a href="#privacy">privacy</a> · <a href="https://isayushsingh.github.io/playlisted/">website</a>
</p>

<p align="center">
  Free and open source. If it saves you a click, a ⭐ helps other Apple Music listeners find it.
</p>

---

## The problem

You're listening to a public playlist, you hear a song you love, and you can't remember if it's already in one of your playlists. In Apple Music the only way to find out is to try adding it, or to dig through the Songs list and right-click, which doesn't work at all for songs that aren't in your library.

Playlisted answers that question from the top of your screen, all the time. And because it's already there, it fixes the other small things Music gets wrong: songs saved twice, albums split in two, songs that went grey, a playlist lost to an accidental click.

## Features

It started as one question and grew into the Apple Music companion for your Mac: add or remove a song in one click, sing along with live lyrics, watch your songs line up as CDs in a full-screen player, and open its window for the rest: clean up duplicate copies, split albums and greyed-out songs, group your playlists, shuffle by album, browse every artist, and put back songs Music removed. No notch? It brings its own, or lives in the menu bar.

<p align="center">
  <img src="docs/assets/hero.png" alt="A MacBook playing music: Playlisted open in the notch with the three playlists that have the song, and the Playlisted window behind Music showing an artist page">
</p>

### Lives in the notch

On a MacBook with a notch, Playlisted grows out of it like a Dynamic Island.

- **Collapsed:** the album art sits left of the notch, a badge on the right: a green count when the song is in your playlists, an orange **＋** when it isn't.
- **New song:** the island peeks open for a few seconds with the title and *Saved* / *Not saved*.
- **Hover:** it expands into a player. Big artwork, title, a seekable progress bar and ⏮ ⏯ ⏭ on the left; the playlists that already have the song on the right, with when it was added to each ("3 days ago"). Click a playlist to open it in Music.
- **Changed your mind?** Hover a playlist and click the red ⊖, then **Remove**, to take the song out of it. It stays in your library and your other playlists.
- **In your library?** Next to the playlists it says *In library* or *Not in library*, even for a song streaming from a playlist you don't own.
- **Duplicates:** a song that's in a playlist twice gets an orange **2×**. Click it, then **Remove 1 copy**; the first copy stays.
- **Pinned playlists:** right-click a playlist in the Add list and choose **Pin to Top** (up to 6, in your order). They come first in the Add list, and a ▶ on hover plays them. With nothing playing, the island lists them so you can start one.
- **Back to where you were:** clicked a song by accident and lost your playlist? Until the next song starts (at most 30 seconds) the island offers **Back to** *that playlist*, starting again at the song you were on; ✕ dismisses it.
- **Greyed-out song?** If your library copy won't play and you play the song from search, the island offers **Replace**: the working version goes into your library and into your playlists in the same places, and the broken copy goes. It syncs, so your iPhone is fixed too.
- **Favourite it:** ♥ next to the title favourites the song in Music (the same as ♥ in Music), for songs in your library.
- **Credits:** ⓘ next to the title shows who wrote the song (from Music). Turn on **Song credits** in Settings for producers, engineers and players from MusicBrainz. Click any name to open that person's artist page in Music (handy for following a session player through jazz records).
- Click the title to **show the song in Music**.

<p align="center">
  <img src="docs/assets/states.png" alt="Collapsed island: in 3 playlists, not saved yet, and the peek shown when a new song starts" width="640">
</p>

### No notch? It brings its own

On an external monitor with the lid closed, an iMac or a Mac mini, Playlisted draws a small notch of its own at the top centre of your main display (about the size of a real one) and the island works exactly the same around it. It follows the menu bar: in a full-screen app, or with the menu bar set to hide, the pretend notch hides too. Push the pointer to the top edge and it slides back with the menu bar. A MacBook's real notch always wins when there is one, and the island moves when you plug in or unplug a display.

<p align="center">
  <img src="docs/assets/nonotch.png" alt="On an external display without a notch: the pretend notch at the top of the screen peeks with the song and Saved">
</p>

### Add to a playlist, with search

Click **＋ Add**, start typing, and press Return. The search ignores capitals and accents, and every word you type just has to appear somewhere in the name. Playlists that already have the song are ticked. It works for streamed songs too: Playlisted adds the song to your library first, the same way Music does.

<p align="center">
  <img src="docs/assets/add.png" alt="Searching playlists for 'chill' in the expanded island" width="640">
</p>

### Sing along

Tap the lyrics button next to the song title (or **⋯ › Show Lyrics**) and a slim strip under the notch shows the current lyric line in time with the song, just wide enough for the song's lines. Lyrics are time-synced and come from [LRCLIB](https://lrclib.net). The option is off by default.

<p align="center">
  <img src="docs/assets/lyrics.png" alt="Lyrics strip under the notch, above a text document">
</p>

### Or keep it in the menu bar

Prefer the menu bar? Pick **Menu Bar** in the first-run tour (or later in **⋯ › Settings…**). The panel has the same look: big artwork and controls in one row, then the playlists that have the song and the searchable add list.

<p align="center">
  <img src="docs/assets/panel.png" alt="Menu-bar panel with artwork, controls and playlist chips" width="460">
</p>

<p align="center">
  <img src="docs/assets/badges.png" alt="Menu-bar icon states: nothing playing, not saved, in 1 playlist, in 3 playlists" width="420">
</p>

### Full-screen player

Click the artwork (or **⋯ › Full Screen Player**) and the song fills the screen. Each song you play is printed on a CD, and the discs line up in a rising row: the one playing spins slowly in front, the songs before it trail off to the left, and a hand-drawn loop circles the current disc. When the song changes, the new disc slides in and the row moves along; go back and it slides the other way.

The right-hand column shows the title, artist, album, which of your playlists already have the song and when you added it, what's up next (when Music knows: shuffle off), the current lyric line if lyrics are on, and the controls. Switch between dark and light with ☀. The pointer and buttons fade after a few seconds. **Space** plays or pauses, **← →** change song, **Esc** closes. Your last 12 songs are kept between launches, so the row is there next time you open it.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: light)" srcset="docs/assets/player-light.jpg">
    <img src="docs/assets/player.jpg" alt="Full-screen player: a row of CDs printed with album art on the left, song details, playlists and controls on the right">
  </picture>
</p>

### The Playlisted window

The notch is for the song that's playing. For everything else there's a window: ⋯ › **Open Playlisted…** (or **Tidy Library…**, **Artists…**, **Genres…**, **Settings…**). While it's open Playlisted shows in the Dock and the app switcher; close it and it goes back to being just the notch.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/assets/window-artists-dark.png">
    <img src="docs/assets/window-artists-light.png" alt="The Playlisted window, Artists: a sidebar of numbered sections, the artist Saltwater in big letters next to a record with their album cover, then their popular songs with the playlists each one is in">
  </picture>
</p>

- **Artists:** every artist in your library, including the ones who are only *featured* (Music files "Drake feat. Rihanna" under Drake only). Pick one to see all their songs by album, **search within the artist** (handy for someone with 60 albums), or filter to their **favourites** (the songs you've hearted), the ones in your playlists, or the ones on this Mac. Play a song, add it to a playlist, or show it in Music.
- **Genres:** the column browser iTunes had. Genres, artists and albums side by side, each column narrowed by the one to its left (pick Jazz, then a player, then a record), with the songs below. The search box filters every column **as you type** (Music's own column browser stopped doing that on Tahoe), and tabs narrow it to a decade. Pick an album to play it start to finish.
- **Playlists and groups:** every playlist as a card of its album covers, with its size and length. Sort them by name, size, length or the one you added to last (Music can't reorder playlists, but this view can). Click one for its details **up top** (Music only shows them at the very bottom of a long list): songs, total length, artists, when you last added to it, how many aren't in your library or on this Mac, then every song with when it was added and how long it is. Pin the ones you use most (they come first in the notch's Add list and play with one click). Too many playlists? Put them in **groups**: ⋯ › New Group on a playlist makes a playlist folder in Music, and a group plays or shuffles as one big mix. (Taking a playlist out of a group is a drag in Music's sidebar: Music doesn't let apps do that.)
- **Shuffle by album:** iTunes could, Apple Music can't. Shuffle albums on any playlist, group or artist, or ⋯ › **Shuffle Albums** for 25 random albums from your library: whole albums in random order, each one start to finish. Playlisted puts them in a playlist called *Shuffled by Album* (rewritten each time, left out of everything else) and plays it with Shuffle off.
- **Collections:** the lists Music doesn't make. Every live version (by title or live album), acoustic take, remix, instrumental, a cappella, demo and sped-up or slowed edit, plus loved, recently added (last 30 days) and **never played** (songs you saved and forgot, oldest first). **Random album** picks a whole album from your library and plays it start to finish.
- **Compare:** two playlists side by side: what's in both, what's only in one, what's only in the other. **Add** copies the missing songs across (songs from a friend's shared playlist that aren't in your library can't be copied).
- **Shuffle with artists apart:** Music's shuffle happily plays three songs by one artist in a row. **Artists apart** (on a playlist, a group, or the whole library) keeps the same artist at least three songs apart and the same album at least five, as far as the songs allow. It plays from a playlist called *Shuffled by Playlisted*, rewritten each time.
- **On this Mac:** the albums and playlists that really are downloaded and play offline, not Music's "recently downloaded" list (which keeps things you've since removed).
- **History:** **Plays** are the last songs you played, including streamed ones. Play a library song again, see which playlists have it, or add it to one: handy when a song from radio was good and it's already gone.
- **Settings:** where to show Playlisted (notch or menu bar), Open at Login, lyrics, smart playlists, song credits, the skip list, and a shortcut to Music's Automation permission.
- **Skip list:** Music can't block an artist or a genre, and "Suggest less" barely helps. Add artists or genres (or ⋯ › **Never Play** *artist* while one is playing) and Playlisted skips their songs the moment they start, by default only songs that aren't in your library (radio, autoplay, recommendations). The notch says what it skipped, with **Undo**.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/assets/window-genres-dark.png">
    <img src="docs/assets/window-genres-light.png" alt="The Playlisted window, Genres: three columns, Electronic picked in Genres, Saltwater in Artists and the album Coastlines in Albums, with the album's cover, year, length and a Play Album button above its songs">
  </picture>
</p>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/assets/window-playlists-dark.png">
    <img src="docs/assets/window-playlists-light.png" alt="The Playlisted window, Playlists: a pinned playlist and a Workout group, each playlist shown as four album covers with its name and song count">
  </picture>
</p>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/assets/window-playlist-dark.png">
    <img src="docs/assets/window-playlist-light.png" alt="A playlist's details in the Playlisted window: its covers and name, then 6 songs, 20 min total length, 4 artists, last added today, 1 not in library, 2 on this Mac, then the songs with when each was added and how long it is">
  </picture>
</p>

#### Tidy up

The window's **Tidy up** section (⋯ › **Tidy Library…** goes straight there) is for the things Music makes hard to clean up:

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/assets/window-overview-dark.png">
    <img src="docs/assets/window-overview-light.png" alt="Tidy up, At a glance: the library in big numbers, then tiles for what needs a look (repeats, greyed-out songs, missing files, blank years) and where the songs come from">
  </picture>
</p>

- **At a glance:** your library in numbers (songs, total length, artists, albums, playlists) and everything that needs a look, as tiles: click one to go there. Below, where your songs come from (Apple Music, bought, your own files); click a number to list those songs.
- **Same song, several copies:** the same song on an album, a single, a deluxe edition… Pick the copy to keep (it suggests one: the copy in your playlists, an album copy over a single, the most played). It takes the other copies' places in your playlists, gets their play counts and last-played date (so smart playlists like "not played in a month" keep working), and the others are removed. Only copies of the same recording count: remixes, live and alternate versions, radio edits, re-recordings like *(Taylor's Version)* and songs of a clearly different length are left alone. If Music won't let a song keep its place in a playlist, the kept copy goes to the end of that playlist instead. A filter shows just the **singles that are now on an album**.
- **Repeats:** every song that's in a playlist more than once, across all your playlists, shown as a green **Keep** card (the first one) and red **Remove** cards. One click takes out the extras; the song stays in your library and your other playlists.
- **Split albums:** an album whose songs ended up under two editions (*1989* and *1989 (Deluxe Edition)*). Merge renames the album on the smaller part so they sit together.
- **Won't play:** songs greyed out in Music, with the playlists they're in and how to replace them. A second tab lists **missing files**: your own songs Music shows with a "!" because the file moved. **Look in a folder…** finds each one by its name, artist and folders (you check before anything changes), or choose a file by hand.
- **Fix details:** songs with no year, no genre or no cover. **Look up** asks the iTunes Store for each song (same title and artist, the same album if it can), shows what it found in green, and **Save** fills only what's empty. Covers can be added to your own files (Music doesn't let apps change the artwork of Apple Music songs). Any song can also be edited by hand (right-click › **Edit Details…**: title, artist, album, album artist, genre, year), and **Undo** in the window's footer puts the last change back.
- **Removed songs:** deleting a song from your library silently takes it out of every playlist too. Playlisted notes which playlists it was in; play the song again and **Put back** (in the window or the notch) adds it back to all of them.
- **Changed by Music:** Music sometimes re-matches a song to another release, and your album ends up split again. Playlisted compares album names with the last check, lists what Music changed, and **Undo** puts the old album name back. (Music can't be told to stop re-matching, and the audio stays the version it picked.)

Every change says what it will do and asks twice, and **History › Changes** lists every change made through Playlisted next to the ones Music made on its own.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/assets/window-copies-dark.png">
    <img src="docs/assets/window-copies-light.png" alt="Tidy up, Several copies: Golden Hour Drive on an album and as a single, the album copy suggested, and a Keep this copy button">
  </picture>
</p>

### Also

- **Works for any source:** Top 100, radio, autoplay, friends' playlists. Songs from your library are matched exactly by Music's track ID; streamed songs by title and artist.
- **Collaborative playlists count:** whether you created them or joined a friend's.
- **Smart playlists, if you want them:** turn on **Include smart playlists** in Settings (off by default). Music's built-in ones, like the whole-library "Music" playlist, are always skipped.
- **Smart matching:** ignores `(feat. …)`, `- Remastered`, punctuation and accents, and matches if any artist overlaps. Live, acoustic, remix, instrumental and sped-up versions count as different songs.
- **Themed by the album:** a dark, calm island with a soft glow around the artwork; the artist name and progress bar take on the album's colour.
- **Up to date:** your playlists are re-read whenever you switch away from Music, so a song you just added shows up within seconds.
- **Light on your Mac:** native Swift, no polling while closed (except a position check every few seconds while lyrics are on), and an **Open at Login** switch in Settings.

## Install

### With Homebrew (easiest)

```bash
brew install --cask isayushsingh/tap/playlisted
```

Opens without the "can't verify" warning (the cask removes the download flag; it says so when it installs). Needs an Apple Silicon Mac. Update with `brew upgrade --cask playlisted`.

### Or build it yourself

**Requirements:** macOS 13 Ventura or later, the Music app, and Apple's free command line tools (`xcode-select --install`). On Macs without a notch, the island sits under a notch Playlisted draws itself.

```bash
git clone https://github.com/isayushsingh/playlisted.git
cd playlisted
./install.sh
```

or in one line:

```bash
curl -fsSL https://raw.githubusercontent.com/isayushsingh/playlisted/main/install.sh | bash
```

This builds the app on your Mac, copies it to `~/Applications`, and starts it. On first launch:

1. A short tour shows the three places Playlisted lives: a notch you can try right there, the menu bar, and the Playlisted window (where ⋯ › Open Playlisted… is, and a small copy of the window whose sidebar you can click through). Along the way, choose **Dynamic Island** or **Menu Bar**; you can switch later in Settings. Settings › **Show the tour** plays it again.
2. When macOS asks whether **Playlisted** may control **Music**, click **Allow**. That's how it reads your playlists and controls playback.
3. Optional: turn on **Open at Login** in Settings and **⋯ › Show Lyrics**.

### Or download the app

Don't want to build it? Download `Playlisted.zip` from the [latest release](https://github.com/isayushsingh/playlisted/releases/latest), unzip it and move **Playlisted** to your Applications folder.

Each release also has `Playlisted.zip.sha256`, so you can check the zip is exactly what GitHub built (download both, then run `shasum -a 256 -c Playlisted.zip.sha256` in that folder; it should say `OK`).

The app isn't notarized by Apple (that needs a paid developer account), so macOS blocks it the first time:

<p>
  <img src="docs/assets/open-anyway-1.png" width="300" alt="The alert “Playlisted Not Opened”, with Done circled">
  <img src="docs/assets/open-anyway-2.png" width="440" alt="System Settings › Privacy &amp; Security, with Open Anyway circled">
</p>

1. Open **Playlisted**. When macOS says it can't verify the app, click **Done** (on older macOS, **OK**). Don't move it to the Bin.
2. Go to **System Settings → Privacy & Security**, scroll down to **Security**, and click **Open Anyway** next to the message about Playlisted.
3. Click **Open Anyway** again and enter your password. macOS remembers this, so you only do it once.

Or skip these steps: [install with Homebrew](#with-homebrew-easiest).

If macOS says the app is damaged instead, remove the download flag in Terminal and open it again:

```bash
xattr -dr com.apple.quarantine /Applications/Playlisted.app
```

The source is all in this repository, and building it yourself (above) avoids the warning entirely.

> **Tip:** to keep just one music player at the top of your screen, hide Apple's: **System Settings → Control Center → Now Playing → Don't Show in Menu Bar**.

To update, run `brew upgrade --cask playlisted`, or pull the latest code and run `./install.sh` (or `make install`) again, or download the new release and replace the app. Your settings are kept. Because the app isn't notarized, macOS may ask for the Music permission again after an update.

### Other commands

| Command | What it does |
|---|---|
| `make build` | Build `build/Playlisted.app` |
| `make run` | Build and launch from the build folder |
| `make install` | Build and install to `~/Applications` |
| `make uninstall` | Quit and remove from `~/Applications` |
| `make clean` | Remove build products |
| `make test` | Run the unit and integration tests (Music not needed) |
| `make test-live` | Also run read-only checks against the real Music app |

## How it works

| Piece | How |
|---|---|
| Now playing | Listens to the `com.apple.Music.playerInfo` notification Music broadcasts on every track change, which works even for streamed songs. |
| Your playlists | Reads every non-smart playlist's tracks (ID, title, artist, date added) in one AppleScript call and keeps a song-to-playlists index in memory. When you leave Music and every 5 minutes, a quick check of the playlists' IDs, names and lengths decides whether anything changed; only then is the full list re-read. |
| Matching | A song playing from your library is matched by its persistent ID, which is the same in every playlist. Streamed songs have their own ID, so they fall back to normalised titles and split artists (`&`, `feat.`, `x`, `,` …), keeping words like *Live* or *Remix*. |
| In library | One read-only lookup per song (about 0.2 s): is there a track in your library with the same title and artist, or the same ID? Checked again whenever you leave Music, so adding or deleting it there shows up. |
| Date added | Music only records when a song joined your library, so Playlisted notes when it first sees a song in each playlist (songs that were already there use their library date). |
| Adding | AppleScript `duplicate` to the playlist. Streamed songs can't be copied straight into a playlist, so they're added to your library first. It checks first so it never adds a duplicate. |
| Duplicates | Counts the entries of the playing song in each playlist. Removing the extra copies deletes the later ones by their position in the playlist (copies of one library song share an ID, so deleting by ID would remove them all). |
| Smart playlists | Off by default. When on, your own smart playlists are read too (Music's built-in ones, like the whole-library "Music" playlist, are skipped). They're shown but not offered for adding, since Music fills them by its rules. |
| Library tools | One read of every library song (title, artist, album, plays, last played, cloud status) with the playlists. Copies are grouped with the same matching as the island. Keep one swaps the kept copy into each playlist where another copy was (Music can't move songs, so the rest of the playlist is re-added after it, before anything is deleted), adds up play counts, keeps the latest last-played date, then deletes the other copies. Songs that won't play have the cloud status *no longer available* (or *error*, for Apple Music copies). |
| Back to where you were | On each song change it reads Music's current playlist and the song's position in it. If the music now plays from somewhere else while that playlist had songs left, it offers to start it again at that song. |
| Credits | "Written by" is Music's Composer field. With Song Credits on, MusicBrainz is searched by title and artist (closest length wins) and the recording's producer, engineer and performer credits are read; at most one request a second. |
| Removing | AppleScript `delete` on exactly the matched entries in that one playlist (found by their persistent IDs), which leaves the song in your library. |
| Lyrics | Searches LRCLIB by title and artist, picks the synced version closest in length to the playing track, and shows the line for the current position. |
| Artwork | Apple's public iTunes Search API, falling back to the artwork stored in Music. |
| Island | A borderless, click-through window over the notch with a SwiftUI shape that grows out of it. It takes keyboard focus only while you search. |
| Pretend notch | With no camera notch, the island is centred at the top of the screen that has the menu bar, 190 × 32 pt. An app counts as full screen when one of its windows exactly covers that screen (read from window sizes only, so no extra permission); the island hides until the pointer reaches the top edge. |
| Controls | AppleScript `playpause`, `next track`, `back track`, `set player position`. |
| Full-screen player | A SceneKit scene of bevelled CDs with the artwork printed on them (also used as a height map for the emboss), lit by a studio environment map. It only renders while something moves and is torn down when closed. "Up next" is the next track of Music's current playlist, read only when shuffle is off. |

```
Sources/Playlisted
├── main.swift               entry point
├── AppDelegate.swift        menu-bar item, panel, first-run tour window, island/menu-bar switching
├── Notch/NotchController.swift   the island window: hover, peek, keyboard focus
├── Model.swift              state, playlist index, playback sync, lyrics loading
├── Model+Add.swift          add to / remove from a playlist + error messages
├── Model+Theme.swift        colours from artwork, the ⋯ menu
├── Model+Window.swift       what the window does: add a library song, play it, show it in Music
├── Model+Library.swift      library tools: keep one copy, merge a split album, replace a broken song
├── Model+Extras.swift       pinned playlists, quick play, show in Music, back to where you were, credits
├── Credits.swift            songwriters from Music, MusicBrainz credits
├── DisplayMode.swift        island / menu bar, notch detection, the pretend notch and full-screen check
├── Lyrics.swift             LRCLIB lookup, LRC parsing
├── Matching.swift           title / artist normalisation
├── AddedLog.swift           when songs appeared in each playlist
├── MusicBridge.swift        AppleScript bridge to Music
├── Artwork.swift            artwork lookup + colour extraction
├── Network.swift            the app's only HTTP helper (artwork, lyrics, credits)
├── Library/                 LibraryLogic (copies, split albums, pins), LibraryScripts (AppleScript), BrowseLogic (the genre/artist/album columns), MoreLogic / MoreScripts (groups, album shuffle, removed songs, album changes, skip list), PlaylistDetails (playlist numbers, credits → artist pages)
├── Window/                  the Playlisted window: AppWindow (sidebar, page), Editorial (its look), ArtStore (covers read from Music, cached), LibrarySection (Tidy up), BrowsePanes (Artists, Playlists, On This Mac, History, Settings), GenreBrowser (Genres › Artists › Albums)
├── Discs/                   full-screen player: DiscScene (the CDs, the row, song history), DiscController (the window)
└── Views/                   NotchView, IslandWide, PanelPlayer, DiscScreen, PlaylistSearch, Liquid, RootView, WelcomeView (the first-run tour), Groove (the logo), Components
```

## Privacy

Everything runs locally, and your library and playlists never leave your Mac. The app makes a few kinds of network request, each carrying only a song's or an artist's name:

- **Artwork:** title and artist to Apple's iTunes Search API.
- **Lyrics (only if you turn them on):** title and artist to [LRCLIB](https://lrclib.net).
- **Song credits (only if you turn them on):** title and artist to [MusicBrainz](https://musicbrainz.org).
- **Artist pages:** when you click a name in the credits, that name to Apple's iTunes Search API to find their page.
- **Fix details (only when you click Look up):** each song's title and artist to Apple's iTunes Search API, one every 3 seconds, at most 40 at a time; covers you choose to save are downloaded from Apple.

No accounts, no analytics. What it keeps stays on your Mac: small files in `~/Library/Application Support/Playlisted` (when songs appeared in your playlists, songs that left your library, album names to spot Music's changes, your skip list, a log of the changes you made), small album covers read from Music and a copy of your playlist index (so the window opens at once) in `~/Library/Caches/Playlisted`, and the titles and artists of your last 12 songs (in the app's preferences).

## iPhone or Android?

Not yet; Playlisted is Mac only. It reads your playlists through the Music app on the Mac, which iPhone apps aren't allowed to do. An iPhone version could be built differently (without the always-there notch) if enough people ask: open an issue or give one a 👍. Android isn't possible: Apple Music there doesn't let other apps see your playlists or what's playing. Your playlists sync, though, so songs you add on your iPhone show up on the Mac too.

## Limitations

- Apple Music on macOS only (see [iPhone or Android?](#iphone-or-android); Spotify's API no longer allows this for small apps).
- Playlist folders and playlists you follow from Apple Music (like Today's Hits) are skipped, so listening to one doesn't make every song look saved. Smart playlists are skipped too unless you turn on Include smart playlists in Settings.
- Streamed songs are matched by title and artist, so two different songs with the same title by the same artist look the same.
- Dates added are exact for songs added while Playlisted is running; earlier ones show when the song joined your library.
- If two playlists share a name, adding goes to the first one.
- The pretend notch sits in the middle of the menu bar, so in an app with a very long menu bar it can cover one item (hovering still works, clicks pass through while it's closed).
- The light/dark app icon needs Xcode 26 to build (it uses macOS 26's icon format); with only the command line tools you get the light icon.
- Lyrics are community-sourced; some songs are missing or slightly out of time.
- Credits from MusicBrainz are good for popular music and patchy for regional music; some songs only show who wrote them.
- Music's scripting can't move a song within a playlist, so swapping a copy into a playlist (Keep one, Replace) re-adds the songs after it, in the same order, so every position is kept.
- Music doesn't let apps change the artwork of Apple Music songs, so Fix details adds covers to your own files only. Covers aren't part of Undo.
- Finding missing files matches file names, so a file renamed to something unrelated has to be chosen by hand.
- Merging a split album renames it in your library; Apple may undo that if it re-matches the album.
- The app is ad-hoc signed, not notarized, so a downloaded copy needs **Open Anyway** once (see [Install](#install)).

## Contributing

Issues and pull requests are welcome. Open the folder in Xcode (`open Package.swift`) or build with `swift build`, and run `make test` before sending a change (CI runs it too). The screenshots are rendered from the website itself (`docs/index.html?shot=…`, the same MacBook and desktop as the home page); the menu-bar panel and icon states come from `docs/mock/mock.html`. Re-render them with `python3 scripts/render-screenshots.py` (needs Playwright). The website is plain HTML in `docs/` (GitHub Pages): the MacBook demo on the home page is live HTML driven by a small script in `docs/index.html` (it plays itself, and visitors can take over by pointing at the screen), on a made-up wallpaper drawn by `scripts/render-wallpaper.py`, and the guide pages share `docs/guides.css`. The demo GIF at the top is the website's notch demo, recorded off-screen: `python3 scripts/render-gif.py` (needs Playwright and ffmpeg). The full-screen player shots come from the app's own disc scene with made-up songs: `scripts/render-player.sh`. The window shots are the app's own window with made-up songs and generated covers: `scripts/render-window.sh`. The small mark (menu bar, record label) is `Resources/Logo.svg`. The app icon, a record tucked into a sleeve, is `Resources/AppIcon.svg` and `AppIcon-Dark.svg`; `python3 scripts/render-icons.py` turns them into `Resources/AppIcon.icon` (macOS 26, light + dark), the classic icon sets and the website images.

## Like it?

Playlisted is free, made by one person, and grows by word of mouth. If it's useful to you:

- **[Star it on GitHub](https://github.com/isayushsingh/playlisted)** so other Apple Music listeners can find it.
- Tell a friend who keeps adding the same song twice.
- [Open an issue](https://github.com/isayushsingh/playlisted/issues) with the thing Apple Music still gets wrong for you.

## License

[MIT](LICENSE) © 2026 Ayush Singh

<sub>Not affiliated with Apple. Apple Music is a trademark of Apple Inc. Lyrics are provided by LRCLIB and belong to their respective rights holders; none are stored in this repository. Screenshots show illustrative songs and lyrics.</sub>
