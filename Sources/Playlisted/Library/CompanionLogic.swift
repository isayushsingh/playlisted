//
//  CompanionLogic.swift
//  Playlisted
//
//  Logic for the 1.11 window features, free of UI and Music so it can be tested:
//  - a shuffle that keeps the same artist (and album) apart
//  - songs repeated inside one playlist, for every playlist
//  - two playlists compared (in both, only in one)
//  - library at a glance: counts for the overview tiles and the footer line
//  - files that went missing, and finding them again in a folder
//  - collections: live, acoustic, remixes…, loved, recently added, never played
//  - editing a song's details, filling blanks from the iTunes Search API
//  - the index saved to disk so the window opens instantly
//  - a log of what Playlisted changed (History › Changes)
//

import Foundation

// MARK: - Shuffle with artists apart

/// The artists a song counts as for spacing: everyone named in the artist field (featured too).
func spreadArtists(_ t: LibTrack) -> Set<String> {
    let names = artistNames(t.artist).map { alnum(fold($0)) }.filter { !$0.isEmpty }
    return names.isEmpty ? ["#" + t.id] : Set(names)
}

/// Every song once, in random order, but the same artist never within `artistGap` songs of
/// itself and the same album never within `albumGap`, when the songs allow it (one artist with
/// half the playlist can't be spread out; it comes as evenly as it can). Artists with the most
/// songs left go first among the songs allowed, so the big ones don't pile up at the end.
/// Songs that won't play are left out.
func spreadShuffleOrder<G: RandomNumberGenerator>(_ tracks: [LibTrack], artistGap: Int = 3, albumGap: Int = 5,
                                                  using rng: inout G) -> [LibTrack] {
    var seen = Set<String>()
    var pool = tracks.filter { !$0.broken && seen.insert($0.id).inserted }
    pool.shuffle(using: &rng)
    let artists = pool.map(spreadArtists)
    let albums = pool.map(albumKey)
    var left: [String: Int] = [:]
    for a in artists { for n in a { left[n, default: 0] += 1 } }
    var lastArtist: [String: Int] = [:]
    var lastAlbum: [String: Int] = [:]
    var idx = Array(pool.indices)
    var out: [LibTrack] = []
    out.reserveCapacity(pool.count)
    while !idx.isEmpty {
        let pos = out.count
        func artistDistance(_ i: Int) -> Int { artists[i].map { lastArtist[$0].map { pos - $0 } ?? Int.max }.min() ?? Int.max }
        func albumDistance(_ i: Int) -> Int { lastAlbum[albums[i]].map { pos - $0 } ?? Int.max }
        func weight(_ i: Int) -> Int { artists[i].map { left[$0] ?? 0 }.max() ?? 0 }
        var best: Int?
        for (k, i) in idx.enumerated() where artistDistance(i) > artistGap && albumDistance(i) > albumGap {
            if best == nil || weight(i) > weight(idx[best!]) { best = k }
        }
        if best == nil {
            // Nothing fits: take the song whose artist was heard longest ago.
            best = idx.indices.max { a, b in
                let da = artistDistance(idx[a]), db = artistDistance(idx[b])
                return da != db ? da < db : albumDistance(idx[a]) < albumDistance(idx[b])
            }
        }
        let i = idx.remove(at: best!)
        for n in artists[i] { lastArtist[n] = pos; left[n, default: 1] -= 1 }
        lastAlbum[albums[i]] = pos
        out.append(pool[i])
    }
    return out
}

func spreadShuffleOrder(_ tracks: [LibTrack], artistGap: Int = 3, albumGap: Int = 5) -> [LibTrack] {
    var g = SystemRandomNumberGenerator()
    return spreadShuffleOrder(tracks, artistGap: artistGap, albumGap: albumGap, using: &g)
}

/// How many times the same artist plays twice within `gap` songs (0 = spread out). For tests and the result message.
func artistClashes(_ order: [LibTrack], gap: Int = 1) -> Int {
    var n = 0
    for i in order.indices {
        let a = spreadArtists(order[i])
        for j in max(0, i - gap)..<i where !spreadArtists(order[j]).isDisjoint(with: a) { n += 1; break }
    }
    return n
}

// MARK: - Repeats inside one playlist

/// One song that's in a playlist more than once. The first entry stays.
struct PlaylistRepeat: Identifiable, Equatable {
    struct Entry: Equatable {
        /// Position in the playlist, from 1.
        let position: Int
        let song: Song
    }
    let playlist: String
    let playlistID: String
    let entries: [Entry]
    var id: String { playlistID + "|" + playlist + "|" + entries.map { "\($0.position)" }.joined(separator: ",") }
    var keep: Entry { entries[0] }
    var extras: [Entry] { Array(entries.dropFirst()) }
    /// The persistent IDs to hand to `removeExtraCopiesScript` (it keeps the first entry with any of them).
    var trackIDs: [String] {
        var seen = Set<String>()
        return entries.map(\.song.id).filter { seen.insert($0).inserted }
    }
}

/// Two playlist entries that are the same recording: the same library song, or two library copies
/// of it (same `copyKey`, an artist in common, lengths within 3 s or 2.5 %). Two remixes or a live
/// version aren't repeats.
func sameRecording(_ a: Song, _ b: Song) -> Bool {
    a.id == b.id || sameRecording(a, b, keyA: copyKey(a.title), keyB: copyKey(b.title))
}

private func sameRecording(_ a: Song, _ b: Song, keyA: String, keyB: String) -> Bool {
    if a.id == b.id { return true }
    guard !keyA.isEmpty, keyA == keyB else { return false }
    guard a.akeys.isEmpty || b.akeys.isEmpty || !a.akeys.isDisjoint(with: b.akeys) else { return false }
    if a.duration > 0 && b.duration > 0 {
        let gap = abs(a.duration - b.duration)
        if gap > max(3, 0.025 * max(a.duration, b.duration)) { return false }
    }
    return true
}

/// Every song that's in one of your playlists more than once, playlist by playlist (in the order
/// given, which is Music's), entries in playlist order. Smart playlists are skipped: Music fills them.
func playlistRepeats(_ songs: [Song], skip: Set<String> = []) -> [PlaylistRepeat] {
    var order: [String] = []
    var byList: [String: [Song]] = [:]
    for s in songs where !skip.contains(s.playlist) {
        if byList[s.playlist] == nil { order.append(s.playlist) }
        byList[s.playlist, default: []].append(s)
    }
    var keyOf: [String: String] = [:]   // title → copyKey (titles repeat a lot)
    var out: [PlaylistRepeat] = []
    for name in order {
        // Only entries with the same copyKey can be the same recording: compare within those.
        var buckets: [String: [PlaylistRepeat.Entry]] = [:]
        var bucketOrder: [String] = []
        for (i, s) in byList[name]!.enumerated() {
            let k: String
            if let c = keyOf[s.title] { k = c } else { k = copyKey(s.title); keyOf[s.title] = k }
            let bk = k.isEmpty ? "#" + s.id : k
            if buckets[bk] == nil { bucketOrder.append(bk) }
            buckets[bk, default: []].append(PlaylistRepeat.Entry(position: i + 1, song: s))
        }
        var found: [[PlaylistRepeat.Entry]] = []
        for bk in bucketOrder {
            let entries = buckets[bk]!
            guard entries.count > 1 else { continue }
            var groups: [[PlaylistRepeat.Entry]] = []
            for e in entries {
                if let g = groups.firstIndex(where: { $0.contains { sameRecording($0.song, e.song, keyA: bk, keyB: bk) } }) {
                    groups[g].append(e)
                } else {
                    groups.append([e])
                }
            }
            found += groups.filter { $0.count > 1 }
        }
        for g in found.sorted(by: { $0[0].position < $1[0].position }) {
            out.append(PlaylistRepeat(playlist: name, playlistID: g[0].song.playlistID, entries: g))
        }
    }
    return out
}

// MARK: - Compare two playlists

struct PlaylistComparison: Equatable {
    /// Songs in both (as they are in the first playlist), only in the first, only in the second.
    let both: [Song]
    let onlyA: [Song]
    let onlyB: [Song]
}

/// Same song for comparing: the same library song, or the same title (versions kept apart, like
/// the notch's matching) with an artist in common.
func sameSongEntry(_ a: Song, _ b: Song) -> Bool {
    a.id == b.id || (a.tkey == b.tkey && !a.tkey.isEmpty && (a.akeys.isEmpty || b.akeys.isEmpty || !a.akeys.isDisjoint(with: b.akeys)))
}

/// Songs looked up by ID and by title, for quick "is this song in here?".
private struct SongSet {
    var ids = Set<String>()
    var byTitle: [String: [Song]] = [:]
    init(_ songs: [Song]) { for s in songs { add(s) } }
    mutating func add(_ s: Song) { ids.insert(s.id); byTitle[s.tkey, default: []].append(s) }
    func contains(_ s: Song) -> Bool { ids.contains(s.id) || (byTitle[s.tkey] ?? []).contains { sameSongEntry($0, s) } }
}

/// Which songs two playlists share. Each song is listed once, in its playlist's order.
func comparePlaylists(_ a: [Song], _ b: [Song]) -> PlaylistComparison {
    func once(_ list: [Song]) -> [Song] {
        var set = SongSet([])
        var out: [Song] = []
        for s in list where !set.contains(s) { set.add(s); out.append(s) }
        return out
    }
    let ua = once(a), ub = once(b)
    let setA = SongSet(ua), setB = SongSet(ub)
    return PlaylistComparison(both: ua.filter(setB.contains), onlyA: ua.filter { !setB.contains($0) }, onlyB: ub.filter { !setA.contains($0) })
}

// MARK: - Library at a glance

/// Cloud statuses of a copy that lives in iCloud (can be downloaded again).
let cloudBacked: Set<String> = ["matched", "uploaded", "purchased", "subscription"]

extension LibTrack {
    /// One of your own files whose file is gone from this Mac and that isn't in iCloud either:
    /// Music shows "!" and can't play it.
    var fileMissing: Bool { cls == "file track" && !onMac && !cloudBacked.contains(cloud) }
    /// Your own file (an upload, a CD, a download from elsewhere), not Apple Music or a purchase.
    var ownFile: Bool { cloud != "subscription" && cloud != "purchased" && cloud != "no longer available" && (cls == "file track" || cloud == "matched" || cloud == "uploaded") }
}

struct LibraryStats: Equatable {
    var songs = 0, albums = 0, artists = 0
    var seconds = 0
    var appleMusic = 0, purchased = 0, ownFiles = 0, onMac = 0
    var favourites = 0, neverPlayed = 0
    var noYear = 0, noGenre = 0
    var broken = 0, fileMissing = 0
}

func libraryStats(_ tracks: [LibTrack]) -> LibraryStats {
    var s = LibraryStats()
    var albums = Set<String>(), artists = Set<String>()
    for t in tracks {
        s.songs += 1
        s.seconds += t.duration
        let who = t.albumArtist.isEmpty ? (artistNames(t.artist).first ?? t.artist) : t.albumArtist
        if !who.isEmpty { artists.insert(fold(who)) }
        // By the album's main artist, so a "feat." song doesn't make its album count twice.
        if !t.album.isEmpty { albums.insert(fold(who) + "|" + fold(t.album)) }
        if t.cloud == "subscription" { s.appleMusic += 1 }
        if t.cloud == "purchased" { s.purchased += 1 }
        if t.ownFile { s.ownFiles += 1 }
        if t.onMac { s.onMac += 1 }
        if t.favorited { s.favourites += 1 }
        if t.plays == 0 && !t.broken { s.neverPlayed += 1 }
        if t.year == 0 { s.noYear += 1 }
        if t.genre.isEmpty { s.noGenre += 1 }
        if t.broken { s.broken += 1 }
        if t.fileMissing { s.fileMissing += 1 }
    }
    s.albums = albums.count
    s.artists = artists.count
    return s
}

/// "5.6 days", "14 hr", "42 min" (how long it would take to play everything).
func fmtSpan(_ seconds: Int) -> String {
    let h = Double(seconds) / 3600
    if h >= 48 { return String(format: "%.1f days", h / 24) }
    if h >= 1 { return "\(Int(h.rounded())) hr" }
    return "\(max(0, seconds / 60)) min"
}

/// The window's footer line, like a music library's status bar:
/// "2,068 songs · 5.6 days · 412 artists · 230 albums".
func librarySummary(_ s: LibraryStats) -> String {
    var parts = [plural(s.songs, "song")]
    if s.seconds > 0 { parts.append(fmtSpan(s.seconds)) }
    parts.append(plural(s.artists, "artist"))
    parts.append(plural(s.albums, "album"))
    return parts.joined(separator: " · ")
}

// MARK: - Missing files

/// Audio files Music can play.
let audioExtensions: Set<String> = ["mp3", "m4a", "m4p", "m4b", "aac", "aif", "aiff", "aifc", "wav", "caf", "mp4"]

/// How well a file fits a missing song (0 = not at all): its name must have the song's title in it
/// (punctuation, case and accents ignored). Naming the artist, in the file name or a folder above
/// it, the whole title (with its "(Live)" part) and a short name all count for more.
func relinkScore(title: String, artist: String, path: String) -> Int {
    let url = URL(fileURLWithPath: path)
    guard audioExtensions.contains(url.pathExtension.lowercased()) else { return 0 }
    let bare = alnum(fold(title))
    let base = alnum(fold(title.components(separatedBy: " (")[0].components(separatedBy: " - ")[0]))
    guard base.count >= 2 else { return 0 }
    let name = alnum(fold(url.deletingPathExtension().lastPathComponent))
    guard name.contains(base) else { return 0 }
    var score = 1
    if name.contains(bare) { score += 2 }
    let folders = alnum(fold(url.deletingLastPathComponent().path))
    if artistKeys(artist).contains(where: { !$0.isEmpty && (name.contains($0) || folders.contains($0)) }) { score += 4 }
    // A name that's mostly the title beats one where it's a small part ("Home" in "Homeward Bound").
    if name.count <= bare.count + 40 { score += 1 }
    return score
}

/// Files in `paths` that could be the missing song, best first.
func relinkCandidates(title: String, artist: String, paths: [String]) -> [String] {
    paths.map { ($0, relinkScore(title: title, artist: artist, path: $0)) }
        .filter { $0.1 > 0 }
        .sorted { $0.1 != $1.1 ? $0.1 > $1.1 : $0.0 < $1.0 }
        .map(\.0)
}

/// The file to relink to without asking: the best candidate, if no other file scores as well.
func bestRelink(title: String, artist: String, paths: [String]) -> String? {
    let c = relinkCandidates(title: title, artist: artist, paths: paths)
    guard let first = c.first else { return nil }
    guard c.count > 1 else { return first }
    return relinkScore(title: title, artist: artist, path: first) > relinkScore(title: title, artist: artist, path: c[1]) ? first : nil
}

// MARK: - Collections

enum SongCollection: String, CaseIterable, Identifiable {
    case live, acoustic, remixes, instrumentals, acapella, demos, spedSlowed, loved, recent, neverPlayed
    var id: String { rawValue }

    var title: String {
        switch self {
        case .live: return "Live"
        case .acoustic: return "Acoustic"
        case .remixes: return "Remixes"
        case .instrumentals: return "Instrumentals"
        case .acapella: return "A cappella"
        case .demos: return "Demos"
        case .spedSlowed: return "Sped up & slowed"
        case .loved: return "Loved"
        case .recent: return "Recently added"
        case .neverPlayed: return "Never played"
        }
    }

    var note: String {
        switch self {
        case .loved: return "Songs you ♥ in Music"
        case .recent: return "Saved in the last 30 days, newest first"
        case .neverPlayed: return "Saved and never played, oldest first"
        case .live: return "“Live” in the title, or a live album"
        case .acoustic: return "Acoustic and unplugged versions"
        case .remixes: return "Remixes, from the song’s title"
        case .instrumentals: return "Instrumental and karaoke versions"
        case .acapella: return "Vocals only, from the song’s title"
        case .demos: return "Demos, from the song’s title"
        case .spedSlowed: return "Sped up, slowed and reverb edits"
        }
    }

    /// The `titleKey` tags that put a song here.
    var tags: Set<String> {
        switch self {
        case .live: return ["live"]
        case .acoustic: return ["acoustic", "unplugged"]
        case .remixes: return ["remix"]
        case .instrumentals: return ["instrumental", "karaoke"]
        case .acapella: return ["acapella"]
        case .demos: return ["demo"]
        case .spedSlowed: return ["spedup", "slowed", "reverb"]
        default: return []
        }
    }
}

/// Version tags of a title ("live", "remix"…), from `titleKey`.
func versionTags(_ title: String) -> Set<String> {
    let k = titleKey(title)
    guard let h = k.firstIndex(of: "#") else { return [] }
    return Set(k[k.index(after: h)...].split(separator: "+").map(String.init))
}

private let liveAlbum = try! NSRegularExpression(pattern: "^live (at|in|from|on)\\b|[\\(\\[]live\\b| - live\\b|\\blive$|\\(unplugged\\)|\\bmtv unplugged\\b")

/// An album recorded live ("Live at Wembley", "Name (Live)", "MTV Unplugged").
func isLiveAlbum(_ album: String) -> Bool {
    let a = fold(album)
    return liveAlbum.firstMatch(in: a, range: NSRange(location: 0, length: (a as NSString).length)) != nil
}

/// The songs in a collection, in the order the collection shows them.
func collectionTracks(_ c: SongCollection, _ tracks: [LibTrack], now: Date = Date()) -> [LibTrack] {
    let byTitle = { (a: LibTrack, b: LibTrack) in (a.artist.lowercased(), a.title.lowercased()) < (b.artist.lowercased(), b.title.lowercased()) }
    switch c {
    case .loved:
        return tracks.filter(\.favorited).sorted(by: byTitle)
    case .recent:
        let since = now.addingTimeInterval(-30 * 86400)
        return tracks.filter { ($0.added ?? .distantPast) >= since }.sorted { ($0.added ?? .distantPast) > ($1.added ?? .distantPast) }
    case .neverPlayed:
        return tracks.filter { $0.plays == 0 && !$0.broken }.sorted { ($0.added ?? .distantFuture) < ($1.added ?? .distantFuture) }
    default:
        let tags = c.tags
        return tracks.filter { t in
            !versionTags(t.title).isDisjoint(with: tags) || (c == .live && isLiveAlbum(t.album))
        }.sorted(by: byTitle)
    }
}

/// A whole album, chosen at random from the albums of `candidates`, with every song of it in
/// `library` in disc and track order (to play it start to finish). Nil when there's none.
func randomAlbum<G: RandomNumberGenerator>(from candidates: [LibTrack], library: [LibTrack], using rng: inout G) -> [LibTrack]? {
    var keys: [String] = []
    var seen = Set<String>()
    for t in candidates where !t.album.isEmpty && !t.broken && seen.insert(albumKey(t)).inserted { keys.append(albumKey(t)) }
    guard let k = keys.randomElement(using: &rng) else { return nil }
    return library.filter { albumKey($0) == k && !$0.broken }
        .sorted { ($0.discNo, $0.trackNo, $0.title) < ($1.discNo, $1.trackNo, $1.title) }
}

// MARK: - Editing details

enum TrackField: String, CaseIterable, Codable {
    case title, artist, album, albumArtist, genre, year
    /// The property in Music's dictionary.
    var property: String {
        switch self {
        case .title: return "name"
        case .albumArtist: return "album artist"
        default: return rawValue
        }
    }
    var label: String {
        switch self {
        case .title: return "Title"
        case .artist: return "Artist"
        case .album: return "Album"
        case .albumArtist: return "Album artist"
        case .genre: return "Genre"
        case .year: return "Year"
        }
    }
}

struct FieldChange: Equatable, Codable {
    let field: TrackField
    let value: String
}

/// One song's new values (what the edit sheet shows).
struct TrackEdit: Equatable {
    var title = "", artist = "", album = "", albumArtist = "", genre = "", year = ""

    init() {}
    init(_ t: LibTrack) {
        title = t.title; artist = t.artist; album = t.album; albumArtist = t.albumArtist
        genre = t.genre; year = t.year > 0 ? String(t.year) : ""
    }

    func value(_ f: TrackField) -> String {
        switch f {
        case .title: return title
        case .artist: return artist
        case .album: return album
        case .albumArtist: return albumArtist
        case .genre: return genre
        case .year: return year
        }
    }
}

/// What actually changes between a song and an edit: trimmed values that differ. A song can't lose
/// its title; a year must be a number between 1000 and 2999 (or empty for none, sent as 0).
func editChanges(_ t: LibTrack, _ e: TrackEdit) -> [FieldChange] {
    let old = TrackEdit(t)
    var out: [FieldChange] = []
    for f in TrackField.allCases {
        let v = e.value(f).trimmingCharacters(in: .whitespacesAndNewlines)
        guard v != old.value(f) else { continue }
        if f == .title && v.isEmpty { continue }
        if f == .year {
            if v.isEmpty { out.append(FieldChange(field: f, value: "0")); continue }
            guard let y = Int(v), (1000...2999).contains(y) else { continue }
        }
        out.append(FieldChange(field: f, value: v))
    }
    return out
}

/// The values to put back to undo `changes` on `t`.
func undoChanges(_ t: LibTrack, _ changes: [FieldChange]) -> [FieldChange] {
    let old = TrackEdit(t)
    return changes.map { c in
        let v = old.value(c.field)
        return FieldChange(field: c.field, value: c.field == .year && v.isEmpty ? "0" : v)
    }
}

/// One song's edit, for a script and its undo.
struct TrackChanges: Equatable, Codable {
    let id: String
    let changes: [FieldChange]
}

/// A song's details from the iTunes Search API.
struct FoundDetails: Equatable {
    var year = 0
    var genre = ""
    var artworkURL: URL?
}

/// The best iTunes Search result for a song: same title (versions kept apart) and an artist in
/// common, preferring the same album. Year from its release date, its genre, a 1000 px cover.
func pickITunesDetails(_ results: [[String: Any]], title: String, artist: String, album: String) -> FoundDetails? {
    let tk = titleKey(title), ak = artistKeys(artist), base = albumBase(album)
    func artistOK(_ r: [String: Any]) -> Bool { ak.isEmpty || !artistKeys(r["artistName"] as? String ?? "").isDisjoint(with: ak) }
    let same = results.filter { titleKey($0["trackName"] as? String ?? "") == tk && artistOK($0) }
    guard let r = same.first(where: { !base.isEmpty && albumBase($0["collectionName"] as? String ?? "") == base }) ?? same.first else { return nil }
    var d = FoundDetails()
    if let date = r["releaseDate"] as? String, let y = Int(date.prefix(4)), (1000...2999).contains(y) { d.year = y }
    d.genre = (r["primaryGenreName"] as? String ?? "").trimmingCharacters(in: .whitespaces)
    if let s = r["artworkUrl100"] as? String { d.artworkURL = URL(string: s.replacingOccurrences(of: "100x100bb", with: "1000x1000bb")) }
    return d
}

/// What to fill in for a song: only the blanks (a year or genre you set yourself is never replaced).
func fillBlanks(_ t: LibTrack, _ d: FoundDetails) -> [FieldChange] {
    var out: [FieldChange] = []
    if t.year == 0 && d.year > 0 { out.append(FieldChange(field: .year, value: String(d.year))) }
    if t.genre.isEmpty && !d.genre.isEmpty { out.append(FieldChange(field: .genre, value: d.genre)) }
    return out
}

// MARK: - The index on disk

/// Everything the window and the notch need, saved after each full read of Music so the next
/// launch shows it at once (then reads Music again in the background).
struct IndexSnapshot: Codable, Equatable {
    static let currentVersion = 1
    var version = IndexSnapshot.currentVersion
    var savedAt = Date()
    var songs: [Song] = []
    var library: [LibTrack] = []
    var playlists: [String] = []
    var smart: [String] = []
    var folders: [PlaylistFolder] = []
    var playlistFolder: [String: String] = [:]
    var playlistIDs: [String: String] = [:]
    var playlistDuration: [String: Double] = [:]
    var uniqueCount = 0
    var signature: String?
}

func saveSnapshot(_ s: IndexSnapshot, to url: URL) throws {
    try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    try JSONEncoder().encode(s).write(to: url, options: .atomic)
}

/// The saved index, or nil if there's none, it's damaged, or it's from another version.
func loadSnapshot(from url: URL) -> IndexSnapshot? {
    guard let d = try? Data(contentsOf: url), let s = try? JSONDecoder().decode(IndexSnapshot.self, from: d),
          s.version == IndexSnapshot.currentVersion else { return nil }
    return s
}

// MARK: - What Playlisted changed

/// One thing Playlisted did to the library (History › Changes).
struct ChangeRecord: Codable, Identifiable, Equatable {
    var id = UUID().uuidString
    let text: String
    var when = Date()
}

/// A History › Changes row: something you did through Playlisted, or an album Music changed.
struct ChangeLine: Identifiable, Equatable {
    let id: String
    let text: String
    let when: Date
    let byMusic: Bool
}

/// Your changes and Music's in one list, newest first.
func changeLines(mine: [ChangeRecord], music: [AlbumChange]) -> [ChangeLine] {
    (mine.map { ChangeLine(id: $0.id, text: $0.text, when: $0.when, byMusic: false) }
        + music.map { ChangeLine(id: "music-" + $0.id, text: "“\($0.title)” moved from “\($0.from)” to “\($0.to)”", when: $0.when, byMusic: true) })
        .sorted { $0.when > $1.when }
}
