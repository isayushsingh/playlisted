//
//  LibrarySection.swift
//  Playlisted
//
//  The window's Library section: several copies of one song, albums split across editions,
//  songs that won't play, songs removed with their library copy, album names Music changed.
//  An index on the left, the picked item on the right. Everything that changes the library says
//  what it will do and asks twice.
//

import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// Small mono caps text button.
struct TextAction: View {
    @Environment(\.paper) var p
    let title: String
    var color: Color? = nil
    let action: () -> Void
    @State private var hover = false
    var body: some View {
        Button(action: action) {
            Text(title.uppercased()).font(.mono(10, .semibold)).tracking(0.7)
                .foregroundStyle(color ?? p.ink).underline(hover)
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
    }
}

/// Index row on the left of a list + detail page.
struct IndexRow<Leading: View>: View {
    @Environment(\.paper) var p
    let n: Int
    let title: String
    let detail: String
    let trailing: String
    let on: Bool
    @ViewBuilder var leading: Leading
    let pick: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: pick) {
            HStack(spacing: 12) {
                Text(String(format: "%02d", n)).font(.mono(9.5)).foregroundStyle(on ? Paper.accent : p.faint).frame(width: 20, alignment: .leading)
                leading
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).font(.system(size: 12.5, weight: .semibold)).foregroundStyle(p.ink).lineLimit(1)
                    Mono(detail, size: 9)
                }
                Spacer(minLength: 6)
                Text(trailing).font(.mono(10, .medium)).foregroundStyle(on ? p.ink : p.faint)
            }
            .padding(.horizontal, 10).padding(.vertical, 8)
            .background(RoundedRectangle(cornerRadius: 6).fill(on ? p.ink.opacity(0.07) : (hover ? p.ink.opacity(0.035) : Color.clear)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
    }
}

/// Index on the left, detail on the right.
struct Split<Item: Identifiable, Row: View, Detail: View>: View where Item.ID == String {
    @Environment(\.paper) var p
    let items: [Item]
    @Binding var selection: String?
    @ViewBuilder let row: (Int, Item, Bool) -> Row
    @ViewBuilder let detail: (Item) -> Detail

    var body: some View {
        let current = items.first { $0.id == selection } ?? items.first
        HStack(spacing: 0) {
            ScrollView {
                LazyVStack(spacing: 2) {
                    ForEach(Array(items.enumerated()), id: \.element.id) { i, item in
                        row(i + 1, item, item.id == current?.id)
                    }
                }
                .padding(.horizontal, 18).padding(.vertical, 14)
            }
            .frame(width: 320)
            Rectangle().fill(p.line).frame(width: 1)
            if let current {
                ScrollView { detail(current).padding(.horizontal, 36).padding(.vertical, 28).frame(maxWidth: .infinity, alignment: .leading) }
                    .id(current.id)
            }
        }
    }
}

/// A detail heading: big title + mono line.
struct DetailHead: View {
    @Environment(\.paper) var p
    let title: String
    let line: String
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title.uppercased()).font(.display(40)).tracking(-1.3).foregroundStyle(p.ink)
                .lineLimit(2).minimumScaleFactor(0.5).fixedSize(horizontal: false, vertical: true)
            Mono(line)
        }
    }
}

struct Prose: View {
    @Environment(\.paper) var p
    let text: String
    var body: some View {
        Text(text).font(.system(size: 12.5)).foregroundStyle(p.sub).lineSpacing(2).fixedSize(horizontal: false, vertical: true)
    }
}

// MARK: - Several copies

struct CopiesPane: View {
    @ObservedObject var m: Model
    @State private var selection: String?
    @State private var singlesOnly = false

    var body: some View {
        let groups = m.duplicates
        let singles = groups.filter(\.singleOnAlbum)
        let shown = singlesOnly ? singles : groups
        Page(m: m, kicker: WindowSection.copies.kicker, title: "Several copies",
             line: "\(plural(groups.count, "song")) saved more than once · keep one, your playlists stay as they are") {
            TabStrip(items: [(false, "All \(groups.count)"), (true, "Singles on an album \(singles.count)")], selection: $singlesOnly)
        } content: {
            libraryGate(m) {
                if shown.isEmpty {
                    Blank(title: singlesOnly ? "No singles with an album copy" : "Every song is here once")
                } else {
                    Split(items: shown, selection: $selection) { n, g, on in
                        IndexRow(n: n, title: g.suggested.title, detail: g.suggested.artist, trailing: "×\(g.tracks.count)", on: on) {
                            Cover(g.suggested, size: 34)
                        } pick: { selection = g.id }
                    } detail: { g in
                        CopyDetail(m: m, group: g)
                    }
                }
            }
        }
        .disabled(m.tidyBusy != nil)
    }
}

struct CopyDetail: View {
    @Environment(\.paper) var p
    @ObservedObject var m: Model
    let group: DupGroup
    @State private var keepID: String?

    var body: some View {
        let keep = group.tracks.first { $0.id == keepID } ?? group.suggested
        let others = group.tracks.filter { $0.id != keep.id }
        VStack(alignment: .leading, spacing: 22) {
            DetailHead(title: keep.title, line: "\(keep.artist) · \(plural(group.tracks.count, "copy", "copies")) · pick the one to keep")
            VStack(spacing: 10) {
                ForEach(group.tracks) { t in
                    CopyCard(t: t, lists: m.playlists(of: t.id), chosen: t.id == keep.id, suggested: t.id == group.suggested.id) { keepID = t.id }
                }
            }
            Prose(text: summary(keep: keep, others: others))
            ConfirmButton(title: "Keep this copy", confirm: "Remove \(plural(others.count, "copy", "copies"))") {
                m.keepOne(keep, of: group)
            }
        }
    }

    func summary(keep: LibTrack, others: [LibTrack]) -> String {
        let plays = others.reduce(0) { $0 + $1.plays }
        let lists = Set(others.flatMap { m.playlists(of: $0.id) }).count
        var s = "Keeps the copy from “\(keep.album.isEmpty ? "no album" : keep.album)”"
        if plays > 0 { s += ", adds \(plural(plays, "play")) to it" }
        if lists > 0 { s += ", puts it in \(plural(lists, "playlist")) where the others were" }
        return s + ", and removes \(plural(others.count, "copy", "copies")) from your library."
    }
}

struct CopyCard: View {
    @Environment(\.paper) var p
    let t: LibTrack
    let lists: [String]
    let chosen: Bool
    let suggested: Bool
    let pick: () -> Void

    var body: some View {
        Button(action: pick) { card.contentShape(Rectangle()) }.buttonStyle(.plain)
    }

    var card: some View {
        // Keep / Remove cards: the one that stays is green, the ones that go are red.
        let tone = chosen ? Paper.keep : Paper.alert
        return HStack(spacing: 16) {
            ZStack {
                Circle().strokeBorder(chosen ? Paper.keep : p.faint, lineWidth: 1.5).frame(width: 18, height: 18)
                if chosen { Circle().fill(Paper.keep).frame(width: 9, height: 9) }
            }
            Cover(t, size: 56, radius: 4)
            VStack(alignment: .leading, spacing: 5) {
                Mono(chosen ? "Keep" : "Remove", size: 9, color: tone, weight: .bold)
                HStack(spacing: 8) {
                    Text(t.album.isEmpty ? "No album" : t.album).font(.system(size: 15, weight: .semibold)).foregroundStyle(p.ink).lineLimit(1)
                    if suggested { Mono("Suggested", size: 9, color: Paper.accent, weight: .semibold) }
                    if t.broken { Mono("Won’t play", size: 9, color: .orange, weight: .semibold) }
                }
                Mono(meta, size: 9.5)
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 10).fill(tone.opacity(p.dark ? 0.12 : 0.07)))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(tone.opacity(chosen ? 0.8 : 0.35), lineWidth: chosen ? 1.5 : 1))
    }

    var meta: String {
        var parts = [plural(t.plays, "play")]
        if let d = t.lastPlayed, let s = addedLabel(d) { parts.append("played " + s) }
        parts.append(lists.isEmpty ? "in no playlists" : "in " + lists.joined(separator: ", "))
        return parts.joined(separator: " · ")
    }
}

// MARK: - Split albums

struct SplitsPane: View {
    @Environment(\.paper) var p
    @ObservedObject var m: Model
    @State private var selection: String?

    var body: some View {
        let splits = m.splits
        Page(m: m, kicker: WindowSection.splits.kicker, title: "Split albums",
             line: "One album filed under two editions · merge renames the smaller part") {
            libraryGate(m) {
                if splits.isEmpty {
                    Blank(title: "No split albums", text: "Albums filed under two editions, like “1989” and “1989 (Deluxe Edition)”, show up here.")
                } else {
                    Split(items: splits, selection: $selection) { n, s, on in
                        IndexRow(n: n, title: s.target, detail: s.artist, trailing: "×\(s.parts.count)", on: on) {
                            if let t = s.parts.first?.tracks.first { Cover(t, size: 34) }
                        } pick: { selection = s.id }
                    } detail: { s in
                        VStack(alignment: .leading, spacing: 22) {
                            DetailHead(title: s.target, line: "\(s.artist) · split into \(s.parts.count) albums")
                            VStack(spacing: 10) {
                                ForEach(s.parts, id: \.album) { part in
                                    HStack(spacing: 16) {
                                        if let t = part.tracks.first { Cover(t, size: 56, radius: 4) }
                                        VStack(alignment: .leading, spacing: 5) {
                                            Text(part.album).font(.system(size: 15, weight: .semibold)).foregroundStyle(p.ink).lineLimit(1)
                                            Mono(plural(part.tracks.count, "song") + (part.album == s.target ? " · keeps its name" : " · will be renamed"),
                                                 size: 9.5, color: part.album == s.target ? Paper.accent : nil)
                                        }
                                        Spacer()
                                    }
                                    .padding(14)
                                    .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(p.line))
                                }
                            }
                            Prose(text: "Moves \(plural(s.toMove.count, "song")) to “\(s.target)”. If Apple re-matches the album and splits it again, Changed by Music shows it.")
                            ConfirmButton(title: "Merge", confirm: "Rename \(plural(s.toMove.count, "song"))") { m.merge(s) }
                        }
                    }
                }
            }
        }
        .disabled(m.tidyBusy != nil)
    }
}

// MARK: - Won't play

struct BrokenPane: View {
    @Environment(\.paper) var p
    @ObservedObject var m: Model
    @State private var missingTab: Bool
    /// From "Look in a folder": the file found for each missing song (by ID).
    @State private var found: [String: String] = [:]
    @State private var searched: String?
    @State private var searching = false

    init(m: Model, missing: Bool = false) {
        self.m = m
        _missingTab = State(initialValue: missing)
    }

    var body: some View {
        let missing = m.missingFiles
        Page(m: m, kicker: WindowSection.broken.kicker, title: "Won’t play",
             line: missingTab ? "Your own files Music can’t find · point it at the file again"
                              : "Greyed out in Music · play the song from search and the notch offers Replace") {
            VStack(alignment: .trailing, spacing: 10) {
                TabStrip(items: [(false, "Greyed out \(m.brokenTracks.count)"), (true, "File missing \(missing.count)")], selection: $missingTab)
                if missingTab && !missing.isEmpty {
                    HStack(spacing: 10) {
                        if searching { ProgressView().controlSize(.small) }
                        InkButton(title: "Look in a folder…", symbol: "folder", filled: false) { lookInFolder(missing) }.disabled(searching)
                    }
                }
            }
        } content: {
            libraryGate(m) {
                if missingTab {
                    missingList(missing)
                } else if m.brokenTracks.isEmpty {
                    Blank(title: "Everything plays")
                } else {
                    SongList(m: m, tracks: m.brokenTracks)
                }
            }
        }
        .disabled(m.tidyBusy != nil)
    }

    @ViewBuilder func missingList(_ missing: [LibTrack]) -> some View {
        if missing.isEmpty {
            Blank(title: "No files missing", text: "If one of your own songs (not from Apple Music) is moved or deleted in Finder, Music shows “!” and it shows up here.")
        } else {
            let ready = missing.compactMap { t in found[t.id].map { (t, $0) } }
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    if let searched {
                        HStack(spacing: 14) {
                            Mono(ready.isEmpty ? "Nothing found in \(searched)" : "Found \(plural(ready.count, "file")) in \(searched)", color: p.ink)
                            Spacer()
                            if !ready.isEmpty {
                                ConfirmButton(title: "Use \(plural(ready.count, "file"))", confirm: "Point \(plural(ready.count, "song")) at them") {
                                    m.relinkAll(ready)
                                    found = [:]
                                }
                            }
                        }
                        .padding(.vertical, 12)
                        .overlay(alignment: .bottom) { Rule() }
                    }
                    LazyVStack(spacing: 0) {
                        ForEach(Array(missing.enumerated()), id: \.element.id) { i, t in
                            MissingRow(m: m, n: i + 1, t: t, found: found[t.id]) { path in m.relink(t, to: path) }
                        }
                    }
                }
                .padding(.horizontal, 26).padding(.vertical, 16)
            }
        }
    }

    /// Picks a folder, then looks through it (and its folders) for each missing song's file.
    func lookInFolder(_ missing: [LibTrack]) {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.prompt = "Look Here"
        panel.message = "Choose the folder where your music files are now."
        guard panel.runModal() == .OK, let url = panel.url else { return }
        searching = true
        let songs = missing.map { ($0.id, $0.title, $0.artist) }
        DispatchQueue.global(qos: .userInitiated).async {
            let files = audioFiles(under: url)
            var hits: [String: String] = [:]
            for (id, title, artist) in songs {
                if let f = bestRelink(title: title, artist: artist, paths: files) { hits[id] = f }
            }
            DispatchQueue.main.async {
                found = hits
                searched = url.lastPathComponent
                searching = false
            }
        }
    }
}

/// A song whose file is missing: what it is, the file found for it, and Choose file….
struct MissingRow: View {
    @Environment(\.paper) var p
    @ObservedObject var m: Model
    let n: Int
    let t: LibTrack
    let found: String?
    let relink: (String) -> Void

    var body: some View {
        HStack(spacing: 14) {
            Text(String(format: "%02d", n)).font(.mono(10.5)).foregroundStyle(p.faint).frame(width: 22, alignment: .leading)
            Cover(t)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(t.title).font(.system(size: 13, weight: .semibold)).foregroundStyle(p.ink).lineLimit(1)
                    Mono("File missing", size: 9, color: .orange, weight: .semibold)
                }
                Mono([t.artist, t.album].filter { !$0.isEmpty }.joined(separator: " · "), size: 9.5)
            }
            .frame(minWidth: 160, alignment: .leading)
            Spacer(minLength: 10)
            if let found {
                Mono("Found: " + URL(fileURLWithPath: found).lastPathComponent, size: 9.5, color: Paper.keep)
                    .frame(maxWidth: 260, alignment: .trailing).help(found)
                TextAction(title: "Use it", color: Paper.accent) { relink(found) }
            }
            TextAction(title: "Choose file…") { choose() }
            TextAction(title: "Show in Music", color: p.sub) { m.reveal(t) }
        }
        .padding(.horizontal, 10).padding(.vertical, 10)
        .overlay(alignment: .bottom) { Rule() }
        .contextMenu { SongMenu(m: m, tracks: [t]) }
    }

    func choose() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowedContentTypes = [.audio]
        panel.prompt = "Use This File"
        panel.message = "Where is “\(t.title)” now?"
        if panel.runModal() == .OK, let url = panel.url { relink(url.path) }
    }
}

// MARK: - Removed with the library copy

struct RemovedPane: View {
    @Environment(\.paper) var p
    @ObservedObject var m: Model

    var body: some View {
        let playing = m.removedPlaying
        Page(m: m, kicker: WindowSection.removed.kicker, title: "Removed songs",
             line: "Deleting a song from your library takes it out of every playlist · play it again to put it back") {
            if let r = playing { InkButton(title: "Put back “\(r.title)”", symbol: "arrow.uturn.backward", color: Paper.accent) { m.putBack(r) } }
        } content: {
            if m.removedSongs.isEmpty {
                Blank(title: "Nothing removed", text: "If a song in your playlists is deleted from your library while Playlisted is running, it shows up here with the playlists it was in.")
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(Array(m.removedSongs.enumerated()), id: \.element.id) { i, r in
                            RecordRow(n: i + 1, title: r.title, line: [r.artist, r.album].filter { !$0.isEmpty }.joined(separator: " · "),
                                      note: "Was in " + r.playlists.joined(separator: ", "), when: r.when, seed: r.album + r.artist,
                                      highlight: playing?.id == r.id) {
                                if playing?.id == r.id { TextAction(title: "Put back", color: Paper.accent) { m.putBack(r) } }
                                TextAction(title: "Find in Music") { m.searchInMusic(r) }
                                TextAction(title: "Forget", color: p.sub) { m.dropRemoved([r.id]) }
                            }
                        }
                    }
                    .padding(.horizontal, 26).padding(.vertical, 16)
                }
            }
        }
        .disabled(m.tidyBusy != nil)
    }
}

/// A row for something that happened: № · cover · title / line · note · when · actions.
struct RecordRow<Actions: View>: View {
    @Environment(\.paper) var p
    let n: Int
    let title: String
    let line: String
    let note: String
    let when: Date
    let seed: String
    var track: LibTrack? = nil
    var highlight = false
    @ViewBuilder var actions: Actions

    var body: some View {
        HStack(spacing: 14) {
            Text(String(format: "%02d", n)).font(.mono(10.5)).foregroundStyle(p.faint).frame(width: 22, alignment: .leading)
            if let track { Cover(track) } else { Cover(key: "#" + seed, trackID: nil, seed: seed) }
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(title).font(.system(size: 13, weight: .semibold)).foregroundStyle(p.ink).lineLimit(1)
                    if highlight { Mono("Playing", size: 9, color: Paper.accent, weight: .semibold) }
                }
                Mono(line, size: 9.5)
            }
            .frame(minWidth: 160, alignment: .leading)
            Spacer(minLength: 10)
            Mono(note, size: 9.5, color: p.ink).frame(maxWidth: 260, alignment: .leading)
            Mono(addedLabel(when) ?? "", size: 9.5, color: p.faint).frame(width: 90, alignment: .trailing)
            HStack(spacing: 14) { actions }.frame(minWidth: 150, alignment: .trailing)
        }
        .padding(.horizontal, 10).padding(.vertical, 10)
        .overlay(alignment: .bottom) { Rule() }
    }
}

// MARK: - Album changed by Music

struct ChangedPane: View {
    @Environment(\.paper) var p
    @ObservedObject var m: Model

    var body: some View {
        Page(m: m, kicker: WindowSection.changed.kicker, title: "Changed by Music",
             line: "Songs Music moved to another release on its own · undo puts the album name back") {
            if !m.albumChanges.isEmpty { InkButton(title: "Keep all", filled: false) { m.dismissAlbumChanges(m.albumChanges.map(\.id)) } }
        } content: {
            if m.albumChanges.isEmpty {
                Blank(title: "No changes", text: "Every time your library is read, album names are compared with the last time. Changes Music makes on its own show up here.")
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(Array(m.albumChanges.enumerated()), id: \.element.id) { i, c in
                            RecordRow(n: i + 1, title: c.title, line: c.artist, note: "\(c.from) → \(c.to)", when: c.when, seed: c.to + c.artist,
                                      track: m.library.first { $0.id == c.id }) {
                                TextAction(title: "Undo", color: Paper.accent) { m.undoAlbumChange(c) }
                                TextAction(title: "Keep", color: p.sub) { m.dismissAlbumChanges([c.id]) }
                            }
                        }
                    }
                    .padding(.horizontal, 26).padding(.vertical, 16)
                }
            }
        }
        .disabled(m.tidyBusy != nil)
    }
}
