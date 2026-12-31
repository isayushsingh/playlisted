//
//  BrowsePanes.swift
//  Playlisted
//
//  The window's Browse section: artists (a record with their cover, popular songs, every album,
//  featured songs too, search and favourites), playlists as cover cards with pins and groups
//  (Music's folders), what's on this Mac, history. And Settings.
//

import AppKit
import SwiftUI

// MARK: - Artists

struct ArtistsPane: View {
    @Environment(\.paper) var p
    @ObservedObject var m: Model
    @State private var query = ""
    @State private var selected: String?
    @State private var groups: [ArtistGroup] = []

    var body: some View {
        let shown = query.isEmpty ? groups : groups.filter { fold($0.name).contains(fold(query)) }
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                Mono(WindowSection.artists.kicker, color: Paper.accent, weight: .medium).padding(.top, 46)
                Text("ARTISTS").font(.display(34)).tracking(-1).foregroundStyle(p.ink).padding(.top, 6)
                LineSearch(prompt: "Search \(groups.count) artists", text: $query).padding(.top, 14).padding(.bottom, 10)
                ScrollView {
                    LazyVStack(spacing: 1) {
                        ForEach(shown) { g in
                            ArtistRow(g: g, on: g.id == selected) { selected = g.id }
                        }
                    }
                    .padding(.bottom, 20)
                }
            }
            .padding(.horizontal, 22)
            .frame(width: 270)
            Rectangle().fill(p.line).frame(width: 1)
            libraryGate(m) {
                if let g = groups.first(where: { $0.id == selected }) {
                    ArtistDetail(m: m, group: g).id(g.id)
                } else {
                    Blank(title: "Pick an artist", text: "Every artist in your library, including the ones who are only featured on a song.")
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .onAppear {
            groups = libraryArtists(m.library)
            if selected == nil { selected = groups.max { $0.tracks.reduce(0) { $0 + $1.plays } < $1.tracks.reduce(0) { $0 + $1.plays } }?.id }
        }
        .onChange(of: m.library) { groups = libraryArtists($0) }
    }
}

struct ArtistRow: View {
    @Environment(\.paper) var p
    let g: ArtistGroup
    let on: Bool
    let pick: () -> Void
    @State private var hover = false
    var body: some View {
        Button(action: pick) {
            HStack(spacing: 8) {
                Text(g.name).font(.system(size: 13, weight: on ? .semibold : .regular)).foregroundStyle(on ? p.ink : p.sub).lineLimit(1)
                Spacer()
                if g.tracks.contains(where: \.favorited) { Image(systemName: "heart.fill").font(.system(size: 8)).foregroundStyle(Paper.alert) }
                Text("\(g.tracks.count)").font(.mono(10)).foregroundStyle(p.faint)
            }
            .padding(.horizontal, 8).padding(.vertical, 6)
            .background(RoundedRectangle(cornerRadius: 6).fill(on ? p.ink.opacity(0.07) : (hover ? p.ink.opacity(0.035) : Color.clear)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.horizontal, -8)
        .onHover { hover = $0 }
    }
}

struct ArtistDetail: View {
    @Environment(\.paper) var p
    @ObservedObject var m: Model
    let group: ArtistGroup
    @State private var query = ""
    @State private var filter = 0

    var body: some View {
        let byPlays = group.tracks.sorted { $0.plays > $1.plays }
        let top = byPlays.first
        let words = fold(query).split(separator: " ").map(String.init)
        let shown = group.tracks.filter { t in
            (words.isEmpty || words.allSatisfy { fold(t.title + " " + t.album + " " + t.artist).contains($0) })
                && (filter == 0 || (filter == 1 && t.favorited) || (filter == 2 && !m.playlists(of: t.id).isEmpty) || (filter == 3 && t.onMac))
        }
        let albums = Dictionary(grouping: shown, by: \.album)
        let albumNames = albums.keys.sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
        let inLists = group.tracks.filter { !m.playlists(of: $0.id).isEmpty }.count
        let favs = group.tracks.filter(\.favorited).count
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                // The record, half off the page, with their most played song's cover as its label.
                HStack(alignment: .center, spacing: 34) {
                    let live = m.isPlaying(artist: group.name)
                    let playingTrack = live ? group.tracks.first { m.isNowPlaying($0) } : nil
                    TimelineView(.periodic(from: .now, by: 1)) { ctx in
                        Vinyl(label: playingTrack ?? top, size: 330,
                              caption: live ? "▶ " + (m.nowTitle ?? "") : (top.map { "01." + $0.title } ?? ""),
                              spinning: live && m.isPlaying,
                              progress: live && m.duration > 0 ? m.currentPosition(at: ctx.date) / m.duration : nil)
                    }
                    .frame(width: 330).offset(x: -150).frame(width: 180, alignment: .leading)
                    VStack(alignment: .leading, spacing: 10) {
                        Mono("Artist · \(plural(Set(group.tracks.map(\.album)).count, "album"))", color: Paper.accent, weight: .medium)
                        Text(group.name.uppercased()).font(.display(68)).tracking(-2.4).foregroundStyle(p.ink)
                            .lineLimit(2).minimumScaleFactor(0.4).fixedSize(horizontal: false, vertical: true)
                        Mono("\(plural(group.tracks.count, "song")) · \(inLists) in your playlists · \(plural(favs, "favourite"))")
                        InkButton(title: "Shuffle albums", symbol: "square.stack") { m.shuffleByAlbum(group.tracks, from: group.name) }
                            .disabled(m.tidyBusy != nil).padding(.top, 8)
                    }
                    Spacer(minLength: 0)
                }
                .frame(height: 340)
                .clipped()

                HStack(alignment: .bottom) {
                    TabStrip(items: [(0, "All"), (1, "Favourites"), (2, "In playlists"), (3, "On this Mac")], selection: $filter)
                    Spacer(minLength: 16)
                    LineSearch(prompt: "Search in \(group.name)", text: $query).frame(maxWidth: 230)
                }
                .padding(.horizontal, 36).padding(.top, 8)
                Rule().padding(.horizontal, 36).padding(.top, 6)

                if shown.isEmpty {
                    Blank(title: filter == 1 && query.isEmpty ? "No favourites yet" : "No songs match",
                          text: filter == 1 && query.isEmpty ? "Favourite a song in Music and it shows up here." : "").frame(height: 240)
                } else {
                    if filter == 0 && query.isEmpty && group.tracks.count > 5 {
                        Mono("Popular", color: Paper.accent, weight: .semibold).padding(.horizontal, 36).padding(.top, 22).padding(.bottom, 6)
                        VStack(spacing: 0) {
                            ForEach(Array(byPlays.prefix(5).enumerated()), id: \.element.id) { i, t in
                                SongLine(m: m, index: i + 1, t: t, showArtist: false)
                            }
                        }
                        .padding(.horizontal, 26)
                    }
                    ForEach(albumNames, id: \.self) { a in
                        let ts = albums[a]!.sorted { ($0.discNo, $0.trackNo, $0.title) < ($1.discNo, $1.trackNo, $1.title) }
                        HStack(spacing: 14) {
                            Cover(ts[0], size: 46, radius: 4)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(a.isEmpty ? "No album" : a).font(.system(size: 16, weight: .bold)).foregroundStyle(p.ink).lineLimit(1)
                                Mono(plural(ts.count, "song"), size: 9.5)
                            }
                        }
                        .padding(.horizontal, 36).padding(.top, 26).padding(.bottom, 8)
                        VStack(spacing: 0) {
                            ForEach(Array(ts.enumerated()), id: \.element.id) { i, t in
                                SongLine(m: m, index: t.trackNo > 0 ? t.trackNo : i + 1, t: t, showArtist: fold(t.artist) != fold(group.name))
                            }
                        }
                        .padding(.horizontal, 26)
                    }
                    Color.clear.frame(height: 30)
                }
            }
        }
    }
}

// MARK: - Playlists and groups

struct PlaylistsPane: View {
    @Environment(\.paper) var p
    @ObservedObject var m: Model
    @State private var query = ""
    @State private var newGroupFor: String?
    @State private var groupName = ""
    @State private var open: String?
    @AppStorage("playlistSort") private var sort = PlaylistSort.music.rawValue

    init(m: Model, open: String? = nil) {
        self.m = m
        _open = State(initialValue: open)
    }

    var body: some View {
        if let name = open, m.allPlaylists.contains(name) {
            PlaylistDetail(m: m, name: name, tracks: playlistTracks()[name] ?? []) { open = nil }
        } else {
            shelves
        }
    }

    @ViewBuilder var shelves: some View {
        let sizes = m.playlistSizes
        let pins = m.livePins
        let art = playlistTracks()
        let matches = { (s: String) in query.isEmpty || fold(s).contains(fold(query)) }
        let order = PlaylistSort(rawValue: sort) ?? .music
        let sorted = { (names: [String]) in sortPlaylists(names, by: order, sizes: sizes, lengths: m.playlistDuration, songs: m.songs) }
        let loose = sorted(m.allPlaylists.filter { m.playlistFolder[$0] == nil && matches($0) && (!query.isEmpty || !pins.contains($0)) })
        Page(m: m, kicker: WindowSection.playlists.kicker, title: "Playlists",
             line: "\(plural(m.allPlaylists.count, "playlist")) · \(plural(m.folders.count, "group")) · \(pins.count) pinned") {
            HStack(spacing: 16) {
                LineSearch(prompt: "Search playlists", text: $query).frame(width: 150)
                Menu {
                    Picker("Sort", selection: $sort) {
                        ForEach(PlaylistSort.allCases, id: \.rawValue) { Text($0.title).tag($0.rawValue) }
                    }
                    .pickerStyle(.inline).labelsHidden()
                } label: {
                    Mono("↕ " + order.title, color: p.ink, weight: .medium)
                }
                .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                Menu {
                    Button("Whole albums in random order") { m.shuffleByAlbum(from: "your library") }
                    Button("Songs, with artists kept apart") { m.spreadShuffle(from: "your library") }
                } label: {
                    Mono("⤨ Shuffle library", color: p.ink, weight: .medium)
                }
                .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                .disabled(m.tidyBusy != nil || m.library.isEmpty)
            }
        } content: {
            ScrollView {
                VStack(alignment: .leading, spacing: 34) {
                    if query.isEmpty {
                        shelf("Pinned", note: pins.isEmpty ? "Right-click a playlist › Pin. Pinned ones come first in the notch’s Add list." : nil,
                              items: pins, sizes: sizes, art: art, pins: pins)
                    }
                    ForEach(m.folders) { f in
                        let members = sorted(m.playlists(inGroup: f.id).filter(matches))
                        if query.isEmpty || !members.isEmpty {
                            VStack(alignment: .leading, spacing: 14) {
                                HStack(alignment: .firstTextBaseline, spacing: 12) {
                                    Text(f.name.uppercased()).font(.display(30)).tracking(-0.9).foregroundStyle(p.ink)
                                    Mono("Group · \(plural(members.count, "playlist"))")
                                    Spacer()
                                    TextAction(title: "Play") { m.playGroup(f, shuffle: false) }
                                    TextAction(title: "Shuffle") { m.playGroup(f, shuffle: true) }
                                    TextAction(title: "By album") {
                                        var seen = Set<String>()
                                        m.shuffleByAlbum(members.flatMap { art[$0] ?? [] }.filter { seen.insert($0.id).inserted }, from: f.name)
                                    }
                                    TextAction(title: "Artists apart") { m.spreadShuffle(members.flatMap { art[$0] ?? [] }, from: f.name) }
                                }
                                Rule()
                                grid(members, sizes: sizes, art: art, pins: pins)
                            }
                        }
                    }
                    shelf(m.folders.isEmpty ? "All playlists" : "Not in a group",
                          note: m.folders.isEmpty ? "Too many playlists? Right-click one › New Group. A group is a playlist folder in Music, and plays as one mix." : nil,
                          items: loose, sizes: sizes, art: art, pins: pins)
                }
                .padding(.horizontal, 36).padding(.vertical, 26)
            }
        }
        .disabled(m.tidyBusy != nil)
        .sheet(item: Binding(get: { newGroupFor.map(Ident.init) }, set: { newGroupFor = $0?.id })) { item in
            NewGroupSheet(playlist: item.id, name: $groupName) { newGroupFor = nil } create: {
                let n = groupName.trimmingCharacters(in: .whitespaces)
                guard !n.isEmpty else { return }
                m.newGroup(n, with: item.id)
                groupName = ""
                newGroupFor = nil
            }
            .environment(\.paper, p)
        }
    }

    /// Library songs of every playlist (for the covers), in playlist order.
    func playlistTracks() -> [String: [LibTrack]] {
        let byID = Dictionary(m.library.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        var r: [String: [LibTrack]] = [:]
        for s in m.songs { if let t = byID[s.id] { r[s.playlist, default: []].append(t) } }
        return r
    }

    @ViewBuilder func shelf(_ title: String, note: String?, items: [String], sizes: [String: Int], art: [String: [LibTrack]], pins: [String]) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Mono(title, color: p.ink, weight: .semibold)
                Mono("\(items.count)", color: p.faint)
            }
            Rule()
            if let note { Prose(text: note) }
            grid(items, sizes: sizes, art: art, pins: pins)
        }
    }

    func grid(_ items: [String], sizes: [String: Int], art: [String: [LibTrack]], pins: [String]) -> some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 150, maximum: 190), spacing: 24, alignment: .top)], alignment: .leading, spacing: 28) {
            ForEach(items, id: \.self) { name in
                PlaylistCard(m: m, name: name, size: sizes[name] ?? 0, tracks: art[name] ?? [], pinned: pins.contains(name),
                             pinIndex: pins.firstIndex(of: name), pinCount: pins.count, onOpen: { open = name }) { newGroupFor = name }
            }
        }
    }
}

struct Ident: Identifiable { let id: String }

/// One playlist: its size and length up top (Music shows them only at the very bottom), then its songs.
struct PlaylistDetail: View {
    @Environment(\.paper) var p
    @ObservedObject var m: Model
    let name: String
    let tracks: [LibTrack]
    let back: () -> Void

    var body: some View {
        let entries = m.songs.filter { $0.playlist == name }
        let st = playlistStats(entries, library: m.library, musicLength: m.playlistDuration[name])
        let lib = Dictionary(m.library.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let group = m.playlistFolder[name].flatMap { id in m.folders.first { $0.id == id }?.name }
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Button(action: back) { Mono("← Playlists", color: p.sub, weight: .medium) }
                    .buttonStyle(.plain).padding(.top, 46)
                HStack(alignment: .bottom, spacing: 28) {
                    Mosaic(tracks: tracks, size: 190, seed: name).shadow(color: .black.opacity(0.15), radius: 10, y: 5)
                    VStack(alignment: .leading, spacing: 10) {
                        Mono(group.map { "Playlist · in \($0)" } ?? "Playlist", color: Paper.accent, weight: .medium)
                        Text(name.uppercased()).font(.display(56)).tracking(-1.9).foregroundStyle(p.ink)
                            .lineLimit(2).minimumScaleFactor(0.45).fixedSize(horizontal: false, vertical: true)
                        HStack(spacing: 10) {
                            InkButton(title: "Play", symbol: "play.fill") { m.play(playlist: name) }
                            InkButton(title: "Shuffle by album", symbol: "square.stack", filled: false) { m.shuffleByAlbum(tracks, from: name) }
                                .disabled(m.tidyBusy != nil || tracks.isEmpty)
                            InkButton(title: "Artists apart", symbol: "shuffle", filled: false) { m.spreadShuffle(tracks, from: name) }
                                .disabled(m.tidyBusy != nil || tracks.isEmpty)
                                .help("Shuffle with the same artist never back to back")
                            if let id = m.playlistIDs[name] { TextAction(title: "Show in Music") { m.revealPlaylist(id: id) } }
                        }
                        .padding(.top, 4)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.top, 18)
                // The numbers, up top.
                HStack(alignment: .top, spacing: 0) {
                    stat("\(st.songs)", st.songs == 1 ? "Song" : "Songs")
                    stat(st.seconds > 0 ? fmtLength(st.seconds) : "—", "Total length")
                    stat("\(st.artists)", st.artists == 1 ? "Artist" : "Artists")
                    stat(addedLabel(st.lastAdded).map { $0.prefix(1).uppercased() + $0.dropFirst() } ?? "—", "Last added")
                    if st.notInLibrary > 0 { stat("\(st.notInLibrary)", "Not in library") }
                    if st.onMac > 0 { stat("\(st.onMac)", "On this Mac") }
                }
                .padding(.top, 30)
                Rule(strong: true).padding(.top, 14)
                if entries.isEmpty {
                    Blank(title: "Empty", text: "Add songs to it from the notch: Add, then type its name.").frame(height: 220)
                } else {
                    LazyVStack(spacing: 0) {
                        ForEach(Array(entries.enumerated()), id: \.offset) { i, e in
                            EntryLine(m: m, n: i + 1, entry: e, track: lib[e.id])
                        }
                    }
                    .padding(.horizontal, -10).padding(.top, 8).padding(.bottom, 30)
                }
            }
            .padding(.horizontal, 36)
        }
    }

    func stat(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(value).font(.display(30)).tracking(-0.8).foregroundStyle(p.ink).lineLimit(1).minimumScaleFactor(0.6)
            Mono(label, size: 9.5)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct EntryLine: View {
    @Environment(\.paper) var p
    @ObservedObject var m: Model
    let n: Int
    let entry: Song
    let track: LibTrack?
    @State private var hover = false

    var body: some View {
        HStack(spacing: 14) {
            Text(String(format: "%02d", n)).font(.mono(10.5)).foregroundStyle(p.faint).frame(width: 30, alignment: .leading)
            if let track { Cover(track) } else { Cover(key: "#" + entry.title + entry.artist, trackID: nil, seed: entry.title + entry.artist) }
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(entry.title).font(.system(size: 13, weight: .semibold)).foregroundStyle(p.ink).lineLimit(1)
                    if track?.favorited == true { Image(systemName: "heart.fill").font(.system(size: 8)).foregroundStyle(Paper.alert) }
                    if track?.broken == true { Mono("Won’t play", size: 8.5, color: Paper.alert, weight: .semibold) }
                }
                Mono([entry.artist, track?.album ?? ""].filter { !$0.isEmpty }.joined(separator: " · "), size: 9.5)
            }
            Spacer(minLength: 12)
            if track == nil { Mono("Not in library", size: 9, color: p.faint) }
            Mono(addedLabel(entry.added) ?? "", size: 9.5, color: p.sub).frame(width: 110, alignment: .trailing)
            Mono(entry.duration > 0 ? fmtTime(entry.duration) : "", size: 10, color: p.sub).frame(width: 44, alignment: .trailing)
        }
        .padding(.horizontal, 10).padding(.vertical, 7)
        .background(RoundedRectangle(cornerRadius: 6).fill(hover ? p.ink.opacity(0.05) : Color.clear))
        .contentShape(Rectangle())
        .onHover { hover = $0 }
        .onTapGesture(count: 2) { if let track { m.play(track) } }
        .contextMenu { if let track { SongMenu(m: m, tracks: [track]) } }
    }
}

struct NewGroupSheet: View {
    @Environment(\.paper) var p
    let playlist: String
    @Binding var name: String
    let cancel: () -> Void
    let create: () -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Mono("New group", color: Paper.accent, weight: .semibold)
            Text("Makes a playlist folder in Music with “\(playlist)” in it. Add more playlists by right-clicking them › Move to Group.")
                .font(.system(size: 12.5)).foregroundStyle(p.sub).fixedSize(horizontal: false, vertical: true)
            TextField("Name, e.g. Workout", text: $name).textFieldStyle(.roundedBorder).onSubmit(create)
            HStack {
                Spacer()
                Button("Cancel", action: cancel).keyboardShortcut(.cancelAction)
                Button("Create", action: create).keyboardShortcut(.defaultAction)
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .padding(22).frame(width: 400)
    }
}

struct PlaylistCard: View {
    @Environment(\.paper) var p
    @ObservedObject var m: Model
    let name: String
    let size: Int
    let tracks: [LibTrack]
    let pinned: Bool
    let pinIndex: Int?
    let pinCount: Int
    let onOpen: () -> Void
    let onNewGroup: () -> Void
    @State private var hover = false

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            ZStack(alignment: .bottomTrailing) {
                Mosaic(tracks: tracks, size: 160, seed: name)
                    .shadow(color: .black.opacity(hover ? 0.22 : 0.1), radius: hover ? 14 : 6, y: hover ? 8 : 3)
                if hover {
                    Button { m.play(playlist: name) } label: {
                        Image(systemName: "play.fill").font(.system(size: 13)).foregroundStyle(p.bg)
                            .frame(width: 36, height: 36).background(Circle().fill(p.ink))
                    }
                    .buttonStyle(.plain).padding(10).help("Play")
                }
            }
            .frame(width: 160, height: 160)
            HStack(spacing: 5) {
                if pinned { Image(systemName: "pin.fill").font(.system(size: 9)).foregroundStyle(Paper.accent) }
                Text(name).font(.system(size: 13, weight: .semibold)).foregroundStyle(p.ink).lineLimit(1)
            }
            Mono(plural(size, "song") + ((m.playlistDuration[name] ?? 0) > 0 ? " · " + fmtLength(m.playlistDuration[name]!) : ""), size: 9.5)
        }
        .frame(width: 160, alignment: .leading)
        .contentShape(Rectangle())
        .onHover { h in withAnimation(.easeOut(duration: 0.15)) { hover = h } }
        .onTapGesture(perform: onOpen)
        .help("Click for details")
        .contextMenu {
            Button("Show Details", action: onOpen)
            Button("Play") { m.play(playlist: name) }
            Button("Shuffle by Album") { m.shuffleByAlbum(tracks, from: name) }
            Divider()
            if pinned {
                Button("Unpin") { m.togglePin(name) }
                Button("Move Up") { m.movePin(name, by: -1) }.disabled(pinIndex == 0)
                Button("Move Down") { m.movePin(name, by: 1) }.disabled(pinIndex == pinCount - 1)
            } else {
                Button("Pin") { m.togglePin(name) }.disabled(m.pinned.count >= Model.maxPins)
            }
            Divider()
            Menu("Move to Group") {
                ForEach(m.folders.filter { $0.id != m.playlistFolder[name] }) { f in
                    Button(f.name) { m.moveToGroup(name, folderID: f.id) }
                }
            }
            .disabled(m.folders.filter { $0.id != m.playlistFolder[name] }.isEmpty)
            Button("New Group…", action: onNewGroup)
            Divider()
            if let id = m.playlistIDs[name] { Button("Show in Music") { m.revealPlaylist(id: id) } }
        }
    }
}

// MARK: - On this Mac

struct OnMacPane: View {
    @Environment(\.paper) var p
    @ObservedObject var m: Model
    @State private var kind = 0
    @State private var showPartly = true

    struct Row: Identifiable { let id: String; let name: String; let detail: String; let local: Int; let total: Int; let tracks: [LibTrack] }

    var body: some View {
        let localSongs = m.library.filter(\.onMac).count
        let counts = localPlaylistCounts(m.songs, onMac: m.onMacIDs)
        let lists = m.allPlaylists.compactMap { name -> Row? in
            guard let c = counts[name], c.local > 0 else { return nil }
            return Row(id: name, name: name, detail: plural(c.total, "song"), local: c.local, total: c.total, tracks: m.libraryTracks(inPlaylist: name))
        }
        let albums = localAlbums(m.library).map { a in
            Row(id: a.id, name: a.name, detail: a.artist, local: a.local, total: a.total, tracks: m.library.filter { albumKey($0) == a.id }.prefix(1).map { $0 })
        }
        let rows = (kind == 0 ? lists : albums).filter { showPartly || $0.local == $0.total }
        Page(m: m, kicker: WindowSection.onMac.kicker, title: "On this Mac",
             line: "What plays offline · \(plural(localSongs, "song")) with a file on this Mac") {
            VStack(alignment: .trailing, spacing: 10) {
                TabStrip(items: [(0, "Playlists"), (1, "Albums")], selection: $kind)
                Toggle("Include partly downloaded", isOn: $showPartly).toggleStyle(.checkbox).font(.system(size: 11.5)).foregroundStyle(p.sub)
            }
        } content: {
            libraryGate(m) {
                if rows.isEmpty {
                    Blank(title: localSongs == 0 ? "Nothing downloaded" : "Nothing fully downloaded",
                          text: localSongs == 0 ? "In Music, click ⤓ on an album or playlist to keep it on this Mac." : "Tick “Include partly downloaded” to see the rest.")
                } else {
                    ScrollView {
                        LazyVStack(spacing: 0) {
                            ForEach(Array(rows.enumerated()), id: \.element.id) { i, r in
                                HStack(spacing: 14) {
                                    Text(String(format: "%02d", i + 1)).font(.mono(10.5)).foregroundStyle(p.faint).frame(width: 22, alignment: .leading)
                                    if kind == 0 { Mosaic(tracks: r.tracks, size: 38, seed: r.name) } else if let t = r.tracks.first { Cover(t) }
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(r.name).font(.system(size: 13, weight: .semibold)).foregroundStyle(p.ink).lineLimit(1)
                                        Mono(r.detail, size: 9.5)
                                    }
                                    Spacer()
                                    ZStack(alignment: .leading) {
                                        Capsule().fill(p.line).frame(width: 120, height: 3)
                                        Capsule().fill(r.local == r.total ? Paper.accent : p.sub).frame(width: 120 * CGFloat(r.local) / CGFloat(max(r.total, 1)), height: 3)
                                    }
                                    Mono(r.local == r.total ? "All \(r.total)" : "\(r.local) of \(r.total)", size: 9.5, color: r.local == r.total ? p.ink : p.sub)
                                        .frame(width: 80, alignment: .trailing)
                                }
                                .padding(.horizontal, 10).padding(.vertical, 9)
                                .overlay(alignment: .bottom) { Rule() }
                                .contentShape(Rectangle())
                                .onTapGesture(count: 2) { if kind == 0 { m.play(playlist: r.name) } }
                            }
                        }
                        .padding(.horizontal, 26).padding(.vertical, 16)
                    }
                }
            }
        }
    }
}

// MARK: - History

struct HistoryPane: View {
    @Environment(\.paper) var p
    @ObservedObject var m: Model
    let entries: [DiscEntry]
    @State private var changes: Bool

    init(m: Model, entries: [DiscEntry], changes: Bool = false) {
        self.m = m
        self.entries = entries
        _changes = State(initialValue: changes)
    }

    var body: some View {
        let lines = m.changeLines
        Page(m: m, kicker: WindowSection.history.kicker, title: "History",
             line: changes ? "What changed in your library: by you through Playlisted, and by Music on its own"
                           : "The last \(DiscHistory.limit) songs you played, streamed ones too · double-click to play again") {
            TabStrip(items: [(false, "Plays \(entries.count)"), (true, "Changes \(lines.count)")], selection: $changes)
        } content: {
            if changes {
                if lines.isEmpty {
                    Blank(title: "No changes yet", text: "Keeping one copy, merging an album, edits and adds made here are listed, with album names Music changed on its own.")
                } else {
                    ScrollView {
                        LazyVStack(spacing: 0) {
                            ForEach(Array(lines.enumerated()), id: \.element.id) { i, c in
                                HStack(spacing: 14) {
                                    Text(String(format: "%02d", i + 1)).font(.mono(10.5)).foregroundStyle(p.faint).frame(width: 22, alignment: .leading)
                                    Mono(c.byMusic ? "By Music" : "By you", size: 9, color: c.byMusic ? .orange : Paper.accent, weight: .semibold)
                                        .frame(width: 70, alignment: .leading)
                                    Text(c.text).font(.system(size: 12.5)).foregroundStyle(p.ink).lineLimit(2)
                                    Spacer(minLength: 10)
                                    Mono(addedLabel(c.when) ?? "", size: 9.5, color: p.faint).frame(width: 100, alignment: .trailing)
                                }
                                .padding(.horizontal, 10).padding(.vertical, 10)
                                .overlay(alignment: .bottom) { Rule() }
                            }
                        }
                        .padding(.horizontal, 26).padding(.vertical, 16)
                    }
                }
            } else if entries.isEmpty {
                Blank(title: "Nothing played yet", text: "Songs you play show up here.")
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(Array(entries.reversed().enumerated()), id: \.element.id) { i, e in
                            HistoryLine(m: m, n: i + 1, title: e.title, artist: e.artist,
                                        track: libraryCopies(title: e.title, artist: e.artist, in: m.library).first,
                                        playing: e.title == m.nowTitle && e.artist == m.nowArtist)
                        }
                    }
                    .padding(.horizontal, 26).padding(.vertical, 16)
                }
            }
        }
    }
}

struct HistoryLine: View {
    @Environment(\.paper) var p
    @ObservedObject var m: Model
    let n: Int
    let title: String
    let artist: String
    let track: LibTrack?
    let playing: Bool
    @State private var hover = false

    var body: some View {
        let lists = track.map { m.playlists(of: $0.id) } ?? []
        HStack(spacing: 14) {
            Text(String(format: "%02d", n)).font(.mono(10.5)).foregroundStyle(p.faint).frame(width: 22, alignment: .leading)
            if let track { Cover(track) } else { Cover(key: "#" + title + artist, trackID: nil, seed: title + artist) }
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(title).font(.system(size: 13, weight: .semibold)).foregroundStyle(p.ink).lineLimit(1)
                    if playing { Mono("Playing", size: 9, color: Paper.accent, weight: .semibold) }
                }
                Mono([artist, track?.album ?? ""].filter { !$0.isEmpty }.joined(separator: " · "), size: 9.5)
            }
            Spacer(minLength: 12)
            Mono(track == nil ? "Streamed" : "In library", size: 9.5, color: track == nil ? p.faint : p.ink).frame(width: 90, alignment: .leading)
            Mono(lists.isEmpty ? "—" : listText(lists), size: 9.5, color: lists.isEmpty ? p.faint : Paper.accent).frame(width: 170, alignment: .leading)
        }
        .padding(.horizontal, 10).padding(.vertical, 8)
        .background(RoundedRectangle(cornerRadius: 6).fill(hover ? p.ink.opacity(0.05) : Color.clear))
        .contentShape(Rectangle())
        .onHover { hover = $0 }
        .onTapGesture(count: 2) { if let track { m.play(track) } }
        .contextMenu { if let track { SongMenu(m: m, tracks: [track]) } }
    }
}

// MARK: - Settings

struct SettingsPane: View {
    @Environment(\.paper) var p
    @ObservedObject var m: Model

    var body: some View {
        Page(m: m, kicker: WindowSection.settings.kicker + " · Playlisted " + version, title: "Settings", line: "Where it lives, what it shows, what it skips", footer: false) {
            ScrollView {
                VStack(alignment: .leading, spacing: 34) {
                    group("Where it lives") {
                        SettingRow(title: "Show in", detail: hasNotch() ? "" : "No notch on this screen: the island draws a small notch of its own at the top of your main display.") {
                            Picker("", selection: Binding(get: { m.displayMode ?? .island }, set: { m.displayMode = $0 })) {
                                ForEach(DisplayMode.allCases, id: \.self) { Text($0.title).tag($0) }
                            }
                            .pickerStyle(.segmented).labelsHidden().fixedSize()
                        }
                        SettingRow(title: "Open at Login") {
                            Toggle("", isOn: Binding(get: { m.loginEnabled }, set: { m.setLogin($0) })).toggleStyle(.switch).labelsHidden()
                        }
                        SettingRow(title: "Tour", detail: "The notch, the menu bar and this window, in six short steps.") {
                            InkButton(title: "Show the tour", symbol: "sparkles", filled: false) { m.onTour?() }
                        }
                    }
                    group("In the notch") {
                        SettingRow(title: "Show lyrics", detail: "One line of time-synced lyrics under the notch, from lrclib.net. Sends the song’s title, artist and length.") {
                            Toggle("", isOn: $m.showLyrics).toggleStyle(.switch).labelsHidden().disabled(m.displayMode == .menuBar)
                        }
                        SettingRow(title: "Song credits", detail: "Producers, engineers and players from musicbrainz.org. Sends the song’s title and artist. Songwriters show either way.") {
                            Toggle("", isOn: $m.showCredits).toggleStyle(.switch).labelsHidden()
                        }
                    }
                    group("Playlists") {
                        SettingRow(title: "Include smart playlists", detail: "Also show smart playlists that have the song. Music fills them by their rules, so you can’t add to them.") {
                            Toggle("", isOn: $m.includeSmart).toggleStyle(.switch).labelsHidden()
                        }
                    }
                    group("Skip in radio and autoplay") { SkipSection(m: m) }
                    group("Permissions") {
                        SettingRow(title: "Automation", detail: "Playlisted controls Music to read and change your playlists.") {
                            InkButton(title: "Open settings", filled: false) { m.openPrivacy() }
                        }
                    }
                    group("Like Playlisted?") {
                        SettingRow(title: "Star it on GitHub", detail: "It’s free and made by one person. A star helps other Apple Music listeners find it.") {
                            InkButton(title: "Star on GitHub", symbol: "star", filled: false) {
                                NSWorkspace.shared.open(URL(string: "https://github.com/isayushsingh/playlisted")!)
                            }
                        }
                    }
                    HStack(spacing: 22) {
                        Link(destination: URL(string: "https://isayushsingh.github.io/playlisted/")!) { Mono("Website ↗", color: p.ink) }
                        Link(destination: URL(string: "https://github.com/isayushsingh/playlisted")!) { Mono("Source code ↗", color: p.ink) }
                        Link(destination: URL(string: "https://github.com/isayushsingh/playlisted/issues")!) { Mono("Report a problem ↗", color: p.ink) }
                    }
                }
                .frame(maxWidth: 720, alignment: .leading)
                .padding(.horizontal, 36).padding(.vertical, 28)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    func group<C: View>(_ title: String, @ViewBuilder content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Mono(title, color: p.ink, weight: .semibold).padding(.bottom, 10)
            Rule(strong: true)
            content()
        }
    }

    var version: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "" }
}

struct SettingRow<Control: View>: View {
    @Environment(\.paper) var p
    let title: String
    var detail: String = ""
    @ViewBuilder var control: Control
    var body: some View {
        HStack(alignment: .center, spacing: 20) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.system(size: 13.5, weight: .semibold)).foregroundStyle(p.ink)
                if !detail.isEmpty {
                    Text(detail).font(.system(size: 11.5)).foregroundStyle(p.sub).fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 12)
            control
        }
        .padding(.vertical, 14)
        .overlay(alignment: .bottom) { Rule() }
    }
}

struct SkipSection: View {
    @Environment(\.paper) var p
    @ObservedObject var m: Model
    @State private var text = ""
    @State private var kind = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SettingRow(title: "Skip list", detail: "Music can’t block an artist, and “Suggest less” barely helps. Songs by these artists or in these genres are skipped as soon as they start.") {
                EmptyView()
            }
            if !m.skipRules.isEmpty {
                Flow(spacing: 8) {
                    ForEach(m.skipRules.artists, id: \.self) { a in chip(a, kind: "Artist") { m.skipRules.artists.removeAll { $0 == a } } }
                    ForEach(m.skipRules.genres, id: \.self) { g in chip(g, kind: "Genre") { m.skipRules.genres.removeAll { $0 == g } } }
                }
                .padding(.vertical, 14)
            }
            HStack(spacing: 14) {
                TabStrip(items: [(0, "Artist"), (1, "Genre")], selection: $kind)
                LineSearch(prompt: kind == 0 ? "Artist name" : "Genre, e.g. Country", text: $text).onSubmit(add)
                InkButton(title: "Add", action: add).disabled(text.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            .padding(.vertical, 14)
            .overlay(alignment: .bottom) { Rule() }
            if m.nowTitle != nil {
                HStack(spacing: 16) {
                    Mono("Playing now", color: p.faint)
                    if let a = artistNames(m.nowArtist).first { TextAction(title: "Skip \(a)") { m.addSkip(artist: a) } }
                    if !m.nowGenre.isEmpty { TextAction(title: "Skip \(m.nowGenre)") { m.addSkip(genre: m.nowGenre) } }
                }
                .padding(.vertical, 12)
                .overlay(alignment: .bottom) { Rule() }
            }
            SettingRow(title: "Only songs that aren’t in my library", detail: "Radio, autoplay and recommendations. Your own songs always play.") {
                Toggle("", isOn: $m.skipRules.onlyNotInLibrary).toggleStyle(.switch).labelsHidden()
            }
        }
    }

    func add() {
        let t = text.trimmingCharacters(in: .whitespaces)
        guard !t.isEmpty else { return }
        if kind == 0 { m.addSkip(artist: t) } else { m.addSkip(genre: t) }
        text = ""
    }

    func chip(_ s: String, kind: String, remove: @escaping () -> Void) -> some View {
        HStack(spacing: 7) {
            Mono(kind, size: 8.5, color: p.faint)
            Text(s).font(.system(size: 12, weight: .medium)).foregroundStyle(p.ink)
            Button(action: remove) { Image(systemName: "xmark").font(.system(size: 8, weight: .bold)).foregroundStyle(p.sub) }.buttonStyle(.plain)
        }
        .padding(.horizontal, 11).padding(.vertical, 6)
        .overlay(Capsule().strokeBorder(p.ink.opacity(0.3)))
    }
}
