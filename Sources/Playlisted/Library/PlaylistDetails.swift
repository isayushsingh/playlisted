//
//  PlaylistDetails.swift
//  Playlisted
//
//  Two things Music hides (from Reddit): a playlist's size and length up top instead of at the bottom
//  of a long list, and credited musicians you can click through to their Apple Music page.
//

import AppKit
import Foundation

// MARK: - Playlist details

/// "8 hr 41 min", "42 min", "< 1 min".
func fmtLength(_ seconds: Double) -> String {
    let m = Int((seconds / 60).rounded())
    if seconds > 0 && m == 0 { return "< 1 min" }
    let h = m / 60, r = m % 60
    if h == 0 { return "\(r) min" }
    return r == 0 ? "\(h) hr" : "\(h) hr \(r) min"
}

struct PlaylistStats: Equatable {
    var songs = 0
    var seconds: Double = 0
    var artists = 0
    var notInLibrary = 0
    var onMac = 0
    var lastAdded: Date?
}

/// What a playlist holds, from its entries (in order) and the library. `musicLength` is Music's own
/// total (the playlist's `duration`), used when known so the number matches Music's.
func playlistStats(_ entries: [Song], library: [LibTrack], musicLength: Double? = nil) -> PlaylistStats {
    let lib = Dictionary(library.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
    var s = PlaylistStats()
    s.songs = entries.count
    let summed = entries.reduce(0) { $0 + $1.duration }
    s.seconds = (musicLength ?? 0) > 0 ? musicLength! : summed
    var artists = Set<String>()
    for e in entries {
        if let first = artistNames(e.artist).first { artists.insert(fold(first)) }
        if let t = lib[e.id] { if t.onMac { s.onMac += 1 } } else { s.notInLibrary += 1 }
        if let d = e.added, d > (s.lastAdded ?? .distantPast) { s.lastAdded = d }
    }
    s.artists = artists.count
    return s
}

enum PlaylistSort: Int, CaseIterable {
    case music, name, songs, length, recent
    var title: String {
        switch self {
        case .music: return "As in Music"
        case .name: return "Name"
        case .songs: return "Most songs"
        case .length: return "Longest"
        case .recent: return "Recently added to"
        }
    }
}

/// Playlist names in the chosen order (Music itself can't reorder playlists; this view can).
func sortPlaylists(_ names: [String], by order: PlaylistSort, sizes: [String: Int], lengths: [String: Double], songs: [Song]) -> [String] {
    switch order {
    case .music: return names
    case .name: return names.sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    case .songs: return names.sorted { (sizes[$0] ?? 0, $1) > (sizes[$1] ?? 0, $0) }
    case .length: return names.sorted { (lengths[$0] ?? 0, $1) > (lengths[$1] ?? 0, $0) }
    case .recent:
        var last: [String: Date] = [:]
        for s in songs { if let d = s.added, d > (last[s.playlist] ?? .distantPast) { last[s.playlist] = d } }
        return names.sorted { (last[$0] ?? .distantPast, $1) > (last[$1] ?? .distantPast, $0) }
    }
}

// MARK: - Credits → artist pages

/// The Apple Music page for a credited name, from an iTunes Search (entity=musicArtist) answer:
/// only an exact name match (case/accents ignored); several people share a name ("Ron Carter" the
/// jazz bassist and a country singer), so one in the playing song's genre wins, else Apple's first.
/// Returned as a music:// link so it opens in the Music app.
func pickArtistLink(_ results: [[String: Any]], name: String, genre: String) -> URL? {
    let same = results.filter { fold(($0["artistName"] as? String) ?? "") == fold(name) && $0["artistLinkUrl"] is String }
    let g = fold(genre)
    let best = same.first { !g.isEmpty && fold(($0["primaryGenreName"] as? String) ?? "") == g } ?? same.first
    guard let link = best?["artistLinkUrl"] as? String, var c = URLComponents(string: link), c.host == "music.apple.com" else { return nil }
    c.scheme = "music"
    c.query = nil
    return c.url
}

func musicSearchURL(_ term: String) -> URL? {
    var c = URLComponents(string: "music://music.apple.com/search")!
    c.queryItems = [URLQueryItem(name: "term", value: term)]
    return c.url
}

extension Model {
    /// Opens a credited person's artist page in Music (found with the iTunes Search API: sends only the
    /// name), or Music's search for the name when there's no exact match or no network.
    func openArtist(_ name: String) {
        let region = Locale.current.region?.identifier ?? "US"
        let genre = nowGenre
        DispatchQueue.global(qos: .userInitiated).async {
            var url: URL?
            for country in Array(Set([region, "US"])).sorted(by: { a, _ in a == region }) where url == nil {
                var c = URLComponents(string: "https://itunes.apple.com/search")!
                c.queryItems = [URLQueryItem(name: "term", value: name), URLQueryItem(name: "entity", value: "musicArtist"),
                                URLQueryItem(name: "limit", value: "10"), URLQueryItem(name: "country", value: country)]
                if let u = c.url, let json = httpGetJSON(u) as? [String: Any], let results = json["results"] as? [[String: Any]] {
                    url = pickArtistLink(results, name: name, genre: genre)
                }
            }
            let target = url ?? musicSearchURL(name)
            DispatchQueue.main.async { if let target { NSWorkspace.shared.open(target) } }
        }
    }
}
