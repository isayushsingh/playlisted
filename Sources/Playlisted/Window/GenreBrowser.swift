//
//  GenreBrowser.swift
//  Playlisted
//
//  Browse › Genres: Genres | Artists | Albums columns over the song list, like Music's old column
//  browser, with a search box that filters every column as you type and decade tabs.
//  The logic is in Library/BrowseLogic.swift.
//

import SwiftUI

struct GenresPane: View {
    @Environment(\.paper) var p
    @ObservedObject var m: Model
    @State private var f = BrowseFilter()
    @State private var r = BrowseResult()

    init(m: Model, start: BrowseFilter? = nil) {
        self.m = m
        _f = State(initialValue: start ?? BrowseFilter())
    }

    var body: some View {
        Page(m: m, kicker: WindowSection.genres.kicker, title: "Genres",
             line: "Genre › artist › album · \(plural(r.songs.count, "song"))\(r.songs.isEmpty ? "" : " · " + fmtLength(Double(r.songs.reduce(0) { $0 + $1.duration })))") {
            VStack(alignment: .trailing, spacing: 12) {
                LineSearch(prompt: "Filter as you type", text: $f.query).frame(width: 220)
                if r.decades.count > 1 {
                    TabStrip(items: [(-1, "All")] + r.decades.suffix(7).map { ($0, decadeName($0)) },
                             selection: Binding(get: { f.decade ?? -1 }, set: { f.decade = $0 < 0 ? nil : $0 }))
                }
            }
        } content: {
            libraryGate(m) {
                VStack(spacing: 0) {
                    HStack(spacing: 0) {
                        BrowseColumn(title: "Genres", items: r.genres, all: "All genres", selection: $f.genre)
                        Rectangle().fill(p.line).frame(width: 1)
                        BrowseColumn(title: "Artists", items: r.artists, all: "All artists", selection: $f.artist)
                        Rectangle().fill(p.line).frame(width: 1)
                        BrowseColumn(title: "Albums", items: r.albums, all: "All albums", selection: $f.album, covers: true)
                    }
                    .frame(height: 214)
                    .padding(.horizontal, 26)
                    Rule().padding(.horizontal, 36)
                    if let al = f.album, let item = r.albums.first(where: { $0.id == al }), let first = r.songs.first {
                        AlbumStrip(m: m, item: item, songs: r.songs, cover: first)
                        Rule().padding(.horizontal, 36)
                    }
                    if r.songs.isEmpty {
                        Blank(title: "No songs match", text: f.query.isEmpty ? "" : "Nothing in your library matches “\(f.query)”.")
                    } else {
                        SongList(m: m, tracks: r.songs, showArtist: f.artist == nil)
                    }
                }
            }
        }
        .onAppear(perform: update)
        .onChange(of: f) { _ in update() }
        .onChange(of: m.library) { _ in update() }
    }

    func update() {
        let next = browse(m.library, f)
        r = next
        // Drop picks the columns to the left no longer list (another genre, a search).
        if next.filter != f { f = next.filter }
    }

    func decadeName(_ d: Int) -> String { "’" + String(format: "%02d", d % 100) + "s" }
}

/// One column: a mono heading, "All …" and the items with song counts.
struct BrowseColumn: View {
    @Environment(\.paper) var p
    let title: String
    let items: [BrowseItem]
    let all: String
    @Binding var selection: String?
    var covers = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Mono("\(title) · \(items.count)", size: 9.5, color: p.faint).padding(.top, 14).padding(.bottom, 6).padding(.horizontal, 10)
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 1) {
                        BrowseRow(name: all, detail: "", count: nil, cover: nil, on: selection == nil) { selection = nil }
                            .id("__all")
                        ForEach(items) { i in
                            BrowseRow(name: i.name, detail: i.detail, count: i.count, cover: covers ? i.sample : nil, on: selection == i.id) {
                                selection = selection == i.id ? nil : i.id
                            }
                            .id(i.id)
                        }
                    }
                    .padding(.horizontal, 10).padding(.bottom, 12)
                }
                .onAppear { if let s = selection { proxy.scrollTo(s, anchor: .center) } }
            }
        }
        .frame(maxWidth: .infinity)
    }
}

struct BrowseRow: View {
    @Environment(\.paper) var p
    let name: String
    let detail: String
    let count: Int?
    let cover: LibTrack?
    let on: Bool
    let pick: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: pick) {
            HStack(spacing: 8) {
                if let c = cover { Cover(c, size: 24, radius: 2) }
                VStack(alignment: .leading, spacing: 1) {
                    Text(name).font(.system(size: 12.5, weight: on ? .semibold : .regular))
                        .foregroundStyle(on ? p.ink : p.sub).lineLimit(1)
                    if !detail.isEmpty { Text(detail).font(.system(size: 10.5)).foregroundStyle(p.faint).lineLimit(1) }
                }
                Spacer(minLength: 6)
                if let n = count { Text("\(n)").font(.mono(10)).foregroundStyle(on ? Paper.accent : p.faint) }
            }
            .padding(.horizontal, 8).padding(.vertical, cover == nil ? 5 : 3)
            .background(RoundedRectangle(cornerRadius: 6).fill(on ? p.ink.opacity(0.07) : (hover ? p.ink.opacity(0.035) : Color.clear)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
    }
}

/// The picked album: cover, name, artist · year · length, Play.
struct AlbumStrip: View {
    @Environment(\.paper) var p
    @ObservedObject var m: Model
    let item: BrowseItem
    let songs: [LibTrack]
    let cover: LibTrack

    var body: some View {
        let year = albumYear(songs)
        let secs = Double(songs.reduce(0) { $0 + $1.duration })
        HStack(spacing: 16) {
            Cover(cover, size: 58, radius: 4)
            VStack(alignment: .leading, spacing: 5) {
                Text(item.name).font(.system(size: 19, weight: .bold)).foregroundStyle(p.ink).lineLimit(1)
                Mono(([browseArtist(cover), year > 0 ? String(year) : "", cover.genre, plural(songs.count, "song"), secs > 0 ? fmtLength(secs) : ""]
                    .filter { !$0.isEmpty }).joined(separator: " · "), size: 9.5)
            }
            Spacer(minLength: 12)
            InkButton(title: "Play album", symbol: "play.fill") { m.shuffleByAlbum(songs, from: item.name) }
                .disabled(m.tidyBusy != nil)
        }
        .padding(.horizontal, 36).padding(.vertical, 12)
    }
}
