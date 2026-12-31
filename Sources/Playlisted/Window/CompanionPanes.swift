//
//  CompanionPanes.swift
//  Playlisted
//
//  The 1.11 pages of the window:
//  - At a glance: count tiles; problems open their page, library tiles list their songs below
//  - Repeats: songs that are in one playlist more than once, as Keep / Remove cards side by side
//  - Fix details: blank years, genres and covers, filled from the iTunes Search API
//  - Collections: live, acoustic, remixes…, loved, recently added, never played
//  - Compare: two playlists side by side, add what one is missing
//  - Edit Details: a song's title, artist, album, album artist, genre and year (with Undo)
//

import AppKit
import SwiftUI

// MARK: - Tiles

/// A count tile: a mono label, a big number, a hint. Ink-filled when picked.
struct StatTile: View {
    @Environment(\.paper) var p
    let label: String
    let value: String
    var hint: String = ""
    var on = false
    var alert = false
    let action: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 6) {
                Mono(label, size: 9, color: on ? p.bg.opacity(0.75) : (alert ? Paper.alert : p.sub), weight: .medium)
                Text(value).font(.display(34)).tracking(-1).foregroundStyle(on ? p.bg : (value == "0" ? p.faint : p.ink))
                    .lineLimit(1).minimumScaleFactor(0.5)
                Mono(hint.isEmpty ? " " : hint, size: 8.5, color: on ? p.bg.opacity(0.6) : p.faint)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 14).padding(.vertical, 12)
            .background(RoundedRectangle(cornerRadius: 8).fill(on ? p.ink : (hover ? p.ink.opacity(0.06) : p.card)))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(on ? Color.clear : p.line))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
    }
}

// MARK: - At a glance

struct OverviewPane: View {
    @Environment(\.paper) var p
    @ObservedObject var m: Model
    @ObservedObject var nav: WindowNav
    @State private var picked: String?

    /// Library tiles that list their songs under the tiles.
    var lists: [(String, String, (LibTrack) -> Bool)] {
        [("apple", "Apple Music", { $0.cloud == "subscription" }), ("own", "Your own files", { $0.ownFile }),
         ("bought", "Purchased", { $0.cloud == "purchased" })]
    }

    var body: some View {
        let s = m.stats
        let columns = [GridItem(.adaptive(minimum: 150, maximum: 260), spacing: 12)]
        Page(m: m, kicker: WindowSection.overview.kicker, title: "At a glance", line: m.library.isEmpty ? "Your library, counted" : librarySummary(s)) {
            libraryGate(m) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 26) {
                        HStack(alignment: .firstTextBaseline, spacing: 34) {
                            big(s.songs.formatted(), "songs")
                            big(fmtSpan(s.seconds), "to play it all")
                            big(s.artists.formatted(), "artists")
                            big(s.albums.formatted(), "albums")
                            big(m.allPlaylists.count.formatted(), "playlists")
                        }
                        section("Needs a look") {
                            LazyVGrid(columns: columns, alignment: .leading, spacing: 12) {
                                tile("Several copies", m.duplicates.count, "Keep one", alert: true) { nav.go(.copies) }
                                tile("Repeats", m.repeats.count, "Same song twice", alert: true) { nav.go(.repeats) }
                                tile("Split albums", m.splits.count, "Merge", alert: true) { nav.go(.splits) }
                                tile("Greyed out", s.broken, "Apple stopped streaming", alert: true) { nav.go(.broken) }
                                tile("File missing", s.fileMissing, "Music shows “!”", alert: true) { nav.go(.broken, missing: true) }
                                tile("No year", s.noYear, "Fill in") { nav.go(.details) }
                                tile("No genre", s.noGenre, "Fill in") { nav.go(.details) }
                                tile("Removed songs", m.removedSongs.count, "Put back") { nav.go(.removed) }
                                tile("Changed by Music", m.albumChanges.count, "Undo") { nav.go(.changed) }
                            }
                        }
                        section("Your library") {
                            LazyVGrid(columns: columns, alignment: .leading, spacing: 12) {
                                ForEach(lists, id: \.0) { item in
                                    let n = item.0 == "apple" ? s.appleMusic : (item.0 == "own" ? s.ownFiles : s.purchased)
                                    StatTile(label: item.1, value: n.formatted(), hint: picked == item.0 ? "Listed below" : "Show the songs", on: picked == item.0) {
                                        picked = picked == item.0 ? nil : item.0
                                    }
                                }
                                tile("On this Mac", s.onMac, "Plays offline") { nav.go(.onMac) }
                                tile("Loved", s.favourites, "♥ in Music") { nav.go(.collections, collection: .loved) }
                                tile("Never played", s.neverPlayed, "Saved, not heard") { nav.go(.collections, collection: .neverPlayed) }
                                tile("Recently added", collectionTracks(.recent, m.library).count, "Last 30 days") { nav.go(.collections, collection: .recent) }
                            }
                        }
                        if let picked, let item = lists.first(where: { $0.0 == picked }) {
                            let tracks = m.library.filter(item.2)
                            section(item.1) {
                                LazyVStack(spacing: 0) {
                                    SongHeader().padding(.top, 4)
                                    ForEach(Array(tracks.prefix(500).enumerated()), id: \.element.id) { i, t in
                                        SongLine(m: m, index: i + 1, t: t)
                                    }
                                    if tracks.count > 500 { Mono("And \(tracks.count - 500) more", color: p.faint).padding(.top, 10) }
                                }
                                .padding(.horizontal, -10)
                            }
                        }
                    }
                    .padding(.horizontal, 36).padding(.vertical, 24)
                }
            }
        }
    }

    func big(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(.display(44)).tracking(-1.4).foregroundStyle(p.ink).lineLimit(1)
            Mono(label, size: 9.5)
        }
    }

    func tile(_ label: String, _ n: Int, _ hint: String, alert: Bool = false, _ go: @escaping () -> Void) -> some View {
        StatTile(label: label, value: n.formatted(), hint: n == 0 ? "All good" : hint + " →", alert: alert && n > 0, action: go)
    }

    func section<C: View>(_ title: String, @ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Mono(title, color: p.ink, weight: .semibold)
            Rule(strong: true)
            content()
        }
    }
}

// MARK: - Repeats in a playlist

struct RepeatsPane: View {
    @Environment(\.paper) var p
    @ObservedObject var m: Model
    @State private var selection: String?

    var body: some View {
        let repeats = m.repeats
        let lists = Set(repeats.map(\.playlist)).count
        Page(m: m, kicker: WindowSection.repeats.kicker, title: "Repeats",
             line: "\(plural(repeats.count, "song")) in a playlist more than once · \(plural(lists, "playlist")) · the first stays, the rest go") {
            if repeats.isEmpty {
                Blank(title: "No repeats", text: "When a song is in the same playlist twice (the same library song, or two copies of it), it shows up here.")
            } else {
                Split(items: repeats, selection: $selection) { n, r, on in
                    IndexRow(n: n, title: r.keep.song.title, detail: r.playlist, trailing: "×\(r.entries.count)", on: on) {
                        cover(r.keep.song, 34)
                    } pick: { selection = r.id }
                } detail: { r in
                    RepeatDetail(m: m, r: r)
                }
            }
        }
        .disabled(m.tidyBusy != nil)
    }

    @ViewBuilder func cover(_ s: Song, _ size: CGFloat) -> some View {
        if let t = m.library.first(where: { $0.id == s.id }) { Cover(t, size: size) } else { Cover(key: "#" + s.title + s.artist, trackID: nil, size: size, seed: s.title + s.artist) }
    }
}

struct RepeatDetail: View {
    @Environment(\.paper) var p
    @ObservedObject var m: Model
    let r: PlaylistRepeat

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            DetailHead(title: r.keep.song.title, line: "\(r.keep.song.artist) · in \(r.playlist) \(r.entries.count) times")
            // Keep / Remove cards side by side.
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 210, maximum: 300), spacing: 14, alignment: .top)], alignment: .leading, spacing: 14) {
                ForEach(Array(r.entries.enumerated()), id: \.offset) { i, e in
                    EntryCard(m: m, e: e, keep: i == 0)
                }
            }
            Prose(text: "Takes \(plural(r.extras.count, "extra copy", "extra copies")) out of “\(r.playlist)” and keeps the one at No. \(r.keep.position). The song stays in your library and your other playlists.")
            ConfirmButton(title: "Remove the extras", confirm: "Remove \(plural(r.extras.count, "entry", "entries"))") { m.removeRepeat(r) }
                .disabled(m.smartPlaylists.contains(r.playlist))
        }
    }
}

/// One entry of a repeated song: where it is in the playlist, when it went in.
struct EntryCard: View {
    @Environment(\.paper) var p
    @ObservedObject var m: Model
    let e: PlaylistRepeat.Entry
    let keep: Bool

    var body: some View {
        let tone = keep ? Paper.keep : Paper.alert
        let t = m.library.first { $0.id == e.song.id }
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Mono(keep ? "Keep" : "Remove", size: 9.5, color: tone, weight: .bold)
                Spacer()
                Mono("No. \(e.position)", size: 9.5, color: p.ink, weight: .semibold)
            }
            HStack(spacing: 12) {
                if let t { Cover(t, size: 46, radius: 4) } else { Cover(key: "#" + e.song.title, trackID: nil, size: 46, radius: 4, seed: e.song.title + e.song.artist) }
                VStack(alignment: .leading, spacing: 4) {
                    Text(e.song.title).font(.system(size: 13, weight: .semibold)).foregroundStyle(p.ink).lineLimit(2)
                    Mono(t?.album.isEmpty == false ? t!.album : e.song.artist, size: 9)
                }
            }
            Rule()
            VStack(alignment: .leading, spacing: 4) {
                row("Length", e.song.duration > 0 ? fmtTime(e.song.duration) : "—")
                row("Added", addedLabel(e.song.added) ?? "—")
                row("Library", t == nil ? "Not in your library" : (t!.broken ? "Won’t play" : "In your library"))
            }
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 10).fill(tone.opacity(p.dark ? 0.12 : 0.07)))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(tone.opacity(keep ? 0.8 : 0.35), lineWidth: keep ? 1.5 : 1))
    }

    func row(_ k: String, _ v: String) -> some View {
        HStack { Mono(k, size: 9); Spacer(); Mono(v, size: 9, color: p.ink) }
    }
}

// MARK: - Fix details

struct DetailsPane: View {
    @Environment(\.paper) var p
    @ObservedObject var m: Model
    @State private var tab = 0

    var body: some View {
        let noYear = m.library.filter { $0.year == 0 && !$0.broken }
        let noGenre = m.library.filter { $0.genre.isEmpty && !$0.broken }
        let noCover = m.missingArtwork.map { ids in m.library.filter { ids.contains($0.id) } }
        let list = tab == 0 ? noYear : (tab == 1 ? noGenre : (noCover ?? []))
        let ready = list.filter { t in m.foundDetails[t.id].map { !fillBlanks(t, $0).isEmpty || (tab == 2 && $0.artworkURL != nil) } ?? false }
        Page(m: m, kicker: WindowSection.details.kicker, title: "Fix details",
             line: "Blank years, genres and covers · only blanks are filled · edit any song from its ⋯ menu › Edit Details") {
            VStack(alignment: .trailing, spacing: 10) {
                TabStrip(items: [(0, "No year \(noYear.count)"), (1, "No genre \(noGenre.count)"), (2, "No cover " + (noCover.map { "\($0.count)" } ?? "?"))], selection: $tab)
                HStack(spacing: 10) {
                    if let prog = m.lookupProgress {
                        ProgressView().controlSize(.small)
                        Mono(prog, color: p.ink)
                        TextAction(title: "Stop", color: p.sub) { m.stopLookup() }
                    } else if !list.isEmpty {
                        InkButton(title: "Look up \(min(list.filter { m.foundDetails[$0.id] == nil }.count, Model.lookupLimit))", symbol: "magnifyingglass", filled: false) { m.lookUpDetails(list) }
                            .disabled(list.allSatisfy { m.foundDetails[$0.id] != nil })
                            .help("Asks Apple’s iTunes Search, sending each song’s title and artist. About 3 seconds a song.")
                    }
                    if !ready.isEmpty && m.lookupProgress == nil {
                        ConfirmButton(title: "Save \(ready.count)", confirm: "Fill in \(plural(ready.count, "song"))") { m.saveFound(ready) }
                    }
                }
            }
        } content: {
            libraryGate(m) {
                if tab == 2 && noCover == nil {
                    VStack(spacing: 14) {
                        Blank(title: "Covers not checked yet", text: "Checks your own files (uploads, CDs, downloads from elsewhere) for a missing cover. Apple Music songs get their covers from Apple.")
                        InkButton(title: "Check covers", symbol: "photo") { m.checkMissingArtwork() }.padding(.bottom, 60)
                    }
                } else if list.isEmpty {
                    Blank(title: tab == 0 ? "Every song has a year" : (tab == 1 ? "Every song has a genre" : "Every file has a cover"))
                } else {
                    ScrollView {
                        LazyVStack(spacing: 0) {
                            ForEach(Array(list.prefix(1000).enumerated()), id: \.element.id) { i, t in
                                DetailsRow(m: m, n: i + 1, t: t, tab: tab, found: m.foundDetails[t.id])
                            }
                        }
                        .padding(.horizontal, 26).padding(.vertical, 16)
                    }
                }
            }
        }
        .disabled(m.tidyBusy != nil)
    }
}

struct DetailsRow: View {
    @Environment(\.paper) var p
    @ObservedObject var m: Model
    let n: Int
    let t: LibTrack
    let tab: Int
    let found: FoundDetails?

    var body: some View {
        HStack(spacing: 14) {
            Text(String(format: "%02d", n)).font(.mono(10.5)).foregroundStyle(p.faint).frame(width: 22, alignment: .leading)
            Cover(t)
            VStack(alignment: .leading, spacing: 3) {
                Text(t.title).font(.system(size: 13, weight: .semibold)).foregroundStyle(p.ink).lineLimit(1)
                Mono([t.artist, t.album].filter { !$0.isEmpty }.joined(separator: " · "), size: 9.5)
            }
            Spacer(minLength: 12)
            Mono(foundText, size: 9.5, color: foundColor).frame(width: 170, alignment: .leading)
            TextAction(title: "Edit…") { m.editingTrack = t }
        }
        .padding(.horizontal, 10).padding(.vertical, 8)
        .overlay(alignment: .bottom) { Rule() }
        .contextMenu { SongMenu(m: m, tracks: [t]) }
    }

    var foundText: String {
        guard let found else { return "—" }
        switch tab {
        case 0: return found.year > 0 ? "→ \(found.year)" : "Not found"
        case 1: return found.genre.isEmpty ? "Not found" : "→ " + found.genre
        default: return found.artworkURL == nil ? "Not found" : "→ Cover found"
        }
    }

    var foundColor: Color {
        foundText.hasPrefix("→") ? Paper.keep : p.faint
    }
}

// MARK: - Collections

struct CollectionsPane: View {
    @Environment(\.paper) var p
    @ObservedObject var m: Model
    @State private var current: SongCollection

    init(m: Model, start: SongCollection? = nil) {
        self.m = m
        _current = State(initialValue: start ?? .live)
    }

    var body: some View {
        let all = SongCollection.allCases.map { ($0, collectionTracks($0, m.library)) }
        let tracks = all.first { $0.0 == current }?.1 ?? []
        Page(m: m, kicker: WindowSection.collections.kicker, title: "Collections",
             line: "Live, acoustic, remixes and more, found from titles and albums · your loved, new and never-played songs") {
            HStack(spacing: 10) {
                InkButton(title: "Random album", symbol: "die.face.5", filled: false) { m.playRandomAlbum(from: tracks) }
                    .disabled(m.tidyBusy != nil || tracks.allSatisfy(\.album.isEmpty))
                    .help("Plays one of these songs’ albums, start to finish")
                InkButton(title: "Artists apart", symbol: "shuffle", filled: false) { m.spreadShuffle(tracks, from: current.title) }
                    .disabled(m.tidyBusy != nil || tracks.isEmpty)
            }
        } content: {
            libraryGate(m) {
                HStack(spacing: 0) {
                    ScrollView {
                        LazyVStack(spacing: 2) {
                            ForEach(Array(all.enumerated()), id: \.element.0) { i, item in
                                IndexRow(n: i + 1, title: item.0.title, detail: item.0.note, trailing: "\(item.1.count)", on: item.0 == current) {
                                    EmptyView()
                                } pick: { current = item.0 }
                            }
                        }
                        .padding(.horizontal, 18).padding(.vertical, 14)
                    }
                    .frame(width: 300)
                    Rectangle().fill(p.line).frame(width: 1)
                    if tracks.isEmpty {
                        Blank(title: "Nothing here", text: current.tags.isEmpty ? "" : "Songs with “\(current.title)” in brackets or after a dash in their title (or a live album) show up here.")
                    } else {
                        SongList(m: m, tracks: tracks).id(current)
                    }
                }
            }
        }
    }
}

// MARK: - Compare two playlists

struct ComparePane: View {
    @Environment(\.paper) var p
    @ObservedObject var m: Model
    @State private var a: String?
    @State private var b: String?
    @State private var tab = 1

    init(m: Model, a: String? = nil, b: String? = nil) {
        self.m = m
        _a = State(initialValue: a)
        _b = State(initialValue: b)
    }

    var body: some View {
        let names = m.allPlaylists + m.smartPlaylists.sorted()
        let pa = a.flatMap { names.contains($0) ? $0 : nil } ?? names.first
        let pb = b.flatMap { names.contains($0) ? $0 : nil } ?? names.dropFirst().first
        let c = comparePlaylists(m.songs.filter { $0.playlist == pa }, m.songs.filter { $0.playlist == pb })
        let shown = tab == 0 ? c.both : (tab == 1 ? c.onlyA : c.onlyB)
        let target = tab == 1 ? pb : (tab == 2 ? pa : nil)
        Page(m: m, kicker: WindowSection.compare.kicker, title: "Compare",
             line: "Two playlists side by side · what they share, what each is missing") {
            HStack(spacing: 14) {
                picker("A", pa, names) { a = $0 }
                Mono("vs", color: p.faint)
                picker("B", pb, names) { b = $0 }
            }
        } content: {
            if names.count < 2 {
                Blank(title: "One playlist", text: "Make a second playlist in Music to compare them.")
            } else if let pa, let pb {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(alignment: .bottom, spacing: 14) {
                        StatTile(label: "In both", value: "\(c.both.count)", on: tab == 0) { tab = 0 }
                        StatTile(label: "Only in " + pa, value: "\(c.onlyA.count)", on: tab == 1) { tab = 1 }
                        StatTile(label: "Only in " + pb, value: "\(c.onlyB.count)", on: tab == 2) { tab = 2 }
                    }
                    .padding(.horizontal, 36).padding(.top, 20)
                    if let target, !shown.isEmpty, !m.smartPlaylists.contains(target) {
                        let inLib = shown.filter { m.libraryIDs.contains($0.id) }.count
                        HStack(spacing: 12) {
                            Prose(text: inLib < shown.count ? (shown.count - inLib == 1 ? "1 of these isn’t" : "\(shown.count - inLib) of these aren’t") + " in your library (a friend’s songs in a shared playlist), so they can’t be copied." : "Copies them to the end of “\(target)”. Nothing is removed.")
                            Spacer()
                            if inLib > 0 {
                                ConfirmButton(title: "Add \(inLib) to \(target)", confirm: "Add \(plural(inLib, "song")) to \(target)") { m.addMissing(shown, to: target) }
                            }
                        }
                        .padding(.horizontal, 36).padding(.top, 16)
                    }
                    if shown.isEmpty {
                        Blank(title: tab == 0 ? "Nothing in common" : "Nothing missing")
                    } else {
                        ScrollView {
                            LazyVStack(spacing: 0) {
                                SongHeader().padding(.top, 16)
                                ForEach(Array(shown.enumerated()), id: \.offset) { i, s in
                                    if let t = m.library.first(where: { $0.id == s.id }) {
                                        SongLine(m: m, index: i + 1, t: t)
                                    } else {
                                        PlainSongLine(n: i + 1, s: s)
                                    }
                                }
                            }
                            .padding(.horizontal, 26).padding(.bottom, 24)
                        }
                    }
                }
            }
        }
        .disabled(m.tidyBusy != nil)
    }

    func picker(_ label: String, _ current: String?, _ names: [String], set: @escaping (String) -> Void) -> some View {
        Menu {
            ForEach(names, id: \.self) { n in Button(n) { set(n) } }
        } label: {
            HStack(spacing: 6) {
                Mono(label, size: 9, color: Paper.accent, weight: .semibold)
                Text(current ?? "Choose").font(.system(size: 13, weight: .semibold)).foregroundStyle(p.ink).lineLimit(1)
                Image(systemName: "chevron.down").font(.system(size: 9, weight: .bold)).foregroundStyle(p.sub)
            }
            .padding(.horizontal, 12).frame(height: 30)
            .overlay(Capsule().strokeBorder(p.ink.opacity(0.3)))
            .contentShape(Capsule())
        }
        .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize()
    }
}

/// A playlist entry that isn't in the library (a friend's song in a shared playlist).
struct PlainSongLine: View {
    @Environment(\.paper) var p
    let n: Int
    let s: Song
    var body: some View {
        HStack(spacing: 14) {
            Text(String(format: "%02d", n)).font(.mono(10.5)).foregroundStyle(p.faint).frame(width: 22, alignment: .leading)
            Cover(key: "#" + s.title + s.artist, trackID: nil, seed: s.title + s.artist)
            VStack(alignment: .leading, spacing: 3) {
                Text(s.title).font(.system(size: 13, weight: .semibold)).foregroundStyle(p.ink).lineLimit(1)
                Mono(s.artist, size: 9.5)
            }
            Spacer(minLength: 12)
            Mono("Not in your library", size: 9.5, color: p.faint).frame(width: 170, alignment: .leading)
            Color.clear.frame(width: 52)
        }
        .padding(.horizontal, 10).padding(.vertical, 7)
    }
}

// MARK: - Edit details

struct EditDetailsSheet: View {
    @Environment(\.paper) var p
    @ObservedObject var m: Model
    let t: LibTrack
    @State private var e: TrackEdit

    init(m: Model, t: LibTrack) {
        self.m = m
        self.t = t
        _e = State(initialValue: TrackEdit(t))
    }

    var body: some View {
        let changes = editChanges(t, e)
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 14) {
                Cover(t, size: 54, radius: 4)
                VStack(alignment: .leading, spacing: 4) {
                    Mono("Edit details", color: Paper.accent, weight: .medium)
                    Text(t.title.uppercased()).font(.display(28)).tracking(-0.8).foregroundStyle(p.ink).lineLimit(1).minimumScaleFactor(0.6)
                }
            }
            VStack(spacing: 12) {
                field(.title, $e.title)
                field(.artist, $e.artist)
                field(.album, $e.album)
                field(.albumArtist, $e.albumArtist)
                HStack(spacing: 18) {
                    field(.genre, $e.genre)
                    field(.year, $e.year).frame(width: 140)
                }
            }
            Prose(text: t.cloud == "subscription"
                  ? "Apple Music song: the change is saved in your library and shows on your other devices. Apple may change it back if it matches the song again."
                  : "Saved in your library, and in the file if it’s on this Mac.")
            HStack {
                Mono(changes.isEmpty ? "Nothing changed" : "Changes: " + changes.map { $0.field.label }.joined(separator: ", "), size: 9.5, color: changes.isEmpty ? p.faint : p.ink)
                Spacer()
                InkButton(title: "Cancel", filled: false) { m.editingTrack = nil }.keyboardShortcut(.cancelAction)
                InkButton(title: "Save") { m.edit(t, e); m.editingTrack = nil }
                    .keyboardShortcut(.defaultAction)
                    .disabled(changes.isEmpty)
            }
        }
        .padding(28)
        .frame(width: 520)
        .background(p.bg)
    }

    func field(_ f: TrackField, _ text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Mono(f.label, size: 9)
            TextField("", text: text, prompt: Text(f == .year ? "e.g. 2019" : "—").foregroundColor(p.faint))
                .textFieldStyle(.plain).font(.system(size: 13)).foregroundStyle(p.ink)
            Rectangle().fill(p.line).frame(height: 1)
        }
    }
}
