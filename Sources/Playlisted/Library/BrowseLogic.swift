//
//  BrowseLogic.swift
//  Playlisted
//
//  The window's Genres › Artists › Albums browser, without UI: Music's old column browser, which
//  forum users miss (on Tahoe it no longer filters as you type). Each column only lists what the
//  columns to its left allow, and the search and decade narrow all of them.
//

import Foundation

/// Who an album belongs to: the album artist, else the song's artist.
func browseArtist(_ t: LibTrack) -> String {
    let a = t.albumArtist.trimmingCharacters(in: .whitespaces)
    return a.isEmpty ? t.artist : a
}

/// 1990 for 1994; nil when Music doesn't know the year.
func decadeOf(_ t: LibTrack) -> Int? { t.year > 0 ? t.year / 10 * 10 : nil }

func browseGenreKey(_ t: LibTrack) -> String { fold(t.genre) }
func browseArtistKey(_ t: LibTrack) -> String { fold(browseArtist(t)) }
/// Artist + album, so two "Greatest Hits" stay apart.
func browseAlbumKey(_ t: LibTrack) -> String { browseArtistKey(t) + "|" + fold(t.album) }

/// What the columns, the search box and the decade tabs are set to. nil = All.
struct BrowseFilter: Equatable {
    var genre: String?
    var artist: String?
    var album: String?
    var decade: Int?
    var query = ""
}

/// One row of a column.
struct BrowseItem: Identifiable, Equatable {
    let id: String
    let name: String
    let count: Int
    /// Albums: the artist (when no artist is picked) or the year.
    var detail = ""
    /// A song from it, for the cover.
    var sample: LibTrack?
}

struct BrowseResult: Equatable {
    var genres: [BrowseItem] = []
    var artists: [BrowseItem] = []
    var albums: [BrowseItem] = []
    var songs: [LibTrack] = []
    /// Every decade in the library, oldest first.
    var decades: [Int] = []
    /// The filter actually used: a pick that the columns to its left no longer list is dropped.
    var filter = BrowseFilter()
}

func browse(_ tracks: [LibTrack], _ f: BrowseFilter) -> BrowseResult {
    var r = BrowseResult()
    r.decades = Set(tracks.compactMap(decadeOf)).sorted()
    var f = f
    if let d = f.decade, !r.decades.contains(d) { f.decade = nil }

    let words = fold(f.query).split(separator: " ").map(String.init)
    let base = tracks.filter { t in
        (f.decade == nil || decadeOf(t) == f.decade)
            && (words.isEmpty || { let s = fold(t.title + " " + t.artist + " " + t.album + " " + t.genre); return words.allSatisfy { s.contains($0) } }())
    }

    r.genres = items(base, key: browseGenreKey) { $0.genre.isEmpty ? "No genre" : $0.genre }
    if let g = f.genre, !r.genres.contains(where: { $0.id == g }) { f.genre = nil }
    let inGenre = f.genre.map { g in base.filter { browseGenreKey($0) == g } } ?? base

    r.artists = items(inGenre, key: browseArtistKey) { browseArtist($0).isEmpty ? "Unknown artist" : browseArtist($0) }
    if let a = f.artist, !r.artists.contains(where: { $0.id == a }) { f.artist = nil }
    let byArtist = f.artist.map { a in inGenre.filter { browseArtistKey($0) == a } } ?? inGenre

    var albums = items(byArtist, key: browseAlbumKey) { $0.album.isEmpty ? "No album" : $0.album }
    let groups = Dictionary(grouping: byArtist, by: browseAlbumKey)
    albums = albums.map { a in
        var a = a
        let ts = groups[a.id] ?? []
        let y = albumYear(ts)
        a.detail = f.artist == nil ? browseArtist(ts[0]) : (y > 0 ? String(y) : "")
        return a
    }
    if f.artist != nil {
        // One artist: their albums oldest first, as a discography reads.
        albums.sort { (albumYear(groups[$0.id] ?? []), $0.name.lowercased()) < (albumYear(groups[$1.id] ?? []), $1.name.lowercased()) }
    }
    r.albums = albums
    if let al = f.album, !r.albums.contains(where: { $0.id == al }) { f.album = nil }

    if let al = f.album {
        r.songs = (groups[al] ?? []).sorted { ($0.discNo, $0.trackNo, $0.title) < ($1.discNo, $1.trackNo, $1.title) }
    } else {
        r.songs = byArtist.sorted {
            (fold(browseArtist($0)), fold($0.album), $0.discNo, $0.trackNo, fold($0.title))
                < (fold(browseArtist($1)), fold($1.album), $1.discNo, $1.trackNo, fold($1.title))
        }
    }
    r.filter = f
    return r
}

/// The year most of an album's songs give (a remaster's bonus track shouldn't move it), 0 if none.
func albumYear(_ ts: [LibTrack]) -> Int {
    let counts = Dictionary(grouping: ts.map(\.year).filter { $0 > 0 }, by: { $0 }).mapValues(\.count)
    return counts.max { ($0.value, -$0.key) < ($1.value, -$1.key) }?.key ?? 0
}

/// Distinct values of `key`, named after the first song with each, A–Z, with song counts.
private func items(_ ts: [LibTrack], key: (LibTrack) -> String, name: (LibTrack) -> String) -> [BrowseItem] {
    var order: [String] = []
    var first: [String: LibTrack] = [:]
    var count: [String: Int] = [:]
    for t in ts {
        let k = key(t)
        if first[k] == nil { first[k] = t; order.append(k) }
        count[k, default: 0] += 1
    }
    return order.map { BrowseItem(id: $0, name: name(first[$0]!), count: count[$0]!, sample: first[$0]) }
        .sorted { a, b in
            // "No genre" / "No album" go last.
            if a.id.isEmpty != b.id.isEmpty { return b.id.isEmpty }
            return a.name.localizedCaseInsensitiveCompare(b.name) == .orderedAscending
        }
}
