//
//  MoreLogic.swift
//  Playlisted
//
//  Logic for the features from the second Reddit thread, kept free of UI and Music so it can be
//  tested: playlist groups (Music's folders), shuffle by album, what's on this Mac, songs that left
//  your playlists with the library copy, album changes made by Music, and the skip list.
//

import Foundation

// MARK: Groups (Music's playlist folders)

struct PlaylistFolder: Identifiable, Equatable, Hashable, Codable {
    let id: String          // persistent ID
    let name: String
    let parentID: String    // "" at the top level
}

// MARK: Shuffle by album

/// Album key: album artist (or artist) + album name. Songs with no album count as their own album.
func albumKey(_ t: LibTrack) -> String {
    t.album.isEmpty ? "#" + t.id : fold(t.albumArtist.isEmpty ? t.artist : t.albumArtist) + "|" + fold(t.album)
}

/// Whole albums in random order, each album's songs in disc and track order, like iTunes'
/// "Shuffle by album". Songs that won't play are left out. `maxAlbums` caps a long queue.
func albumShuffleOrder<G: RandomNumberGenerator>(_ tracks: [LibTrack], maxAlbums: Int? = nil, using rng: inout G) -> [LibTrack] {
    var groups: [String: [LibTrack]] = [:]
    var order: [String] = []
    for t in tracks where !t.broken {
        let k = albumKey(t)
        if groups[k] == nil { order.append(k) }
        groups[k, default: []].append(t)
    }
    order.shuffle(using: &rng)
    if let maxAlbums { order = Array(order.prefix(maxAlbums)) }
    return order.flatMap { k in
        groups[k]!.sorted { ($0.discNo, $0.trackNo, $0.title) < ($1.discNo, $1.trackNo, $1.title) }
    }
}

func albumShuffleOrder(_ tracks: [LibTrack], maxAlbums: Int? = nil) -> [LibTrack] {
    var g = SystemRandomNumberGenerator()
    return albumShuffleOrder(tracks, maxAlbums: maxAlbums, using: &g)
}

// MARK: On this Mac

struct LocalAlbum: Identifiable, Equatable {
    let id: String
    let name: String
    let artist: String
    let total: Int
    let local: Int
    var complete: Bool { local == total }
}

/// Albums with at least one song on this Mac: complete ones first, then by name.
func localAlbums(_ tracks: [LibTrack]) -> [LocalAlbum] {
    var groups: [String: [LibTrack]] = [:]
    for t in tracks where !t.album.isEmpty { groups[albumKey(t), default: []].append(t) }
    return groups.compactMap { k, ts in
        let n = ts.filter(\.onMac).count
        guard n > 0 else { return nil }
        let first = ts[0]
        return LocalAlbum(id: k, name: first.album, artist: first.albumArtist.isEmpty ? first.artist : first.albumArtist,
                          total: ts.count, local: n)
    }
    .sorted { ($0.complete ? 0 : 1, $0.name.lowercased()) < ($1.complete ? 0 : 1, $1.name.lowercased()) }
}

/// For each playlist: how many of its songs are on this Mac, out of how many.
func localPlaylistCounts(_ entries: [Song], onMac: Set<String>) -> [String: (local: Int, total: Int)] {
    var r: [String: (local: Int, total: Int)] = [:]
    for s in entries {
        var c = r[s.playlist] ?? (0, 0)
        c.total += 1
        if onMac.contains(s.id) { c.local += 1 }
        r[s.playlist] = c
    }
    return r
}

// MARK: Removed with the library copy

/// A song that disappeared from your playlists because it was deleted from your library
/// (Music removes it from every playlist too).
struct RemovedSong: Codable, Identifiable, Equatable {
    let id: String          // the old track's persistent ID
    let title: String
    let artist: String
    let album: String
    let playlists: [String]
    let when: Date
}

/// Songs that were in a playlist at the last scan and are now gone from the library *and* every
/// playlist. Not counted: another copy of the song is still in the library (Keep one, Replace),
/// playlists that were deleted themselves, or a scan that came back empty.
func detectRemoved(old oldEntries: [Song], new newEntries: [Song], oldLibrary: [LibTrack], newLibrary: [LibTrack],
                   playlists: [String], now: Date = Date()) -> [RemovedSong] {
    guard !oldLibrary.isEmpty, !newLibrary.isEmpty, !newEntries.isEmpty else { return [] }
    let stillThere = Set(newEntries.map(\.id)).union(newLibrary.map(\.id))
    let wasInLibrary = Dictionary(oldLibrary.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
    let live = Set(playlists)
    var byID: [String: [String]] = [:]
    for s in oldEntries where !stillThere.contains(s.id) && live.contains(s.playlist) {
        if !(byID[s.id]?.contains(s.playlist) ?? false) { byID[s.id, default: []].append(s.playlist) }
    }
    return byID.compactMap { id, lists in
        guard let t = wasInLibrary[id], !newLibrary.contains(where: { sameSong($0, t) }) else { return nil }
        return RemovedSong(id: id, title: t.title, artist: t.artist, album: t.album, playlists: lists, when: now)
    }
    .sorted { $0.title < $1.title }
}

/// The removed song that matches what's playing, if any.
func removedMatch(title: String, artist: String, in log: [RemovedSong]) -> RemovedSong? {
    let k = titleKey(title), a = artistKeys(artist)
    return log.first { titleKey($0.title) == k && !k.isEmpty && (a.isEmpty || !artistKeys($0.artist).isDisjoint(with: a)) }
}

// MARK: Album changed by Music

/// Music changed a song's album (re-matched it to another release), not you through Playlisted.
struct AlbumChange: Codable, Identifiable, Equatable {
    let id: String
    let title: String
    let artist: String
    let from: String
    let to: String
    let when: Date
}

/// Compares album names with the last scan's. New songs and songs that left are ignored.
func detectAlbumChanges(snapshot: [String: String], tracks: [LibTrack], now: Date = Date()) -> [AlbumChange] {
    guard !snapshot.isEmpty else { return [] }
    return tracks.compactMap { t in
        guard let was = snapshot[t.id], was != t.album else { return nil }
        return AlbumChange(id: t.id, title: t.title, artist: t.artist, from: was, to: t.album, when: now)
    }
}

/// Adds new records to a log, newest first, replacing older ones with the same id, capped.
func mergeLog<T: Identifiable>(_ log: [T], adding new: [T], limit: Int = 200) -> [T] where T.ID == String {
    let ids = Set(new.map(\.id))
    return Array((new + log.filter { !ids.contains($0.id) }).prefix(limit))
}

// MARK: Skip list

struct SkipRules: Codable, Equatable {
    var artists: [String] = []
    var genres: [String] = []
    /// Only skip songs that aren't in your library: radio, autoplay, recommendations.
    var onlyNotInLibrary = true

    var isEmpty: Bool { artists.isEmpty && genres.isEmpty }
}

/// Why a song should be skipped ("artist X" / "genre Y"), or nil.
func skipReason(artist: String, genre: String, rules: SkipRules) -> String? {
    let names = Set(artistNames(artist).map(fold))
    if let a = rules.artists.first(where: { names.contains(fold($0)) }) { return a }
    let g = fold(genre)
    if !g.isEmpty, let r = rules.genres.first(where: { fold($0) == g }) { return r }
    return nil
}
