//
//  Lyrics.swift
//  Playlisted
//
//  Time-synced lyrics from LRCLIB (https://lrclib.net), a free, open, community lyrics
//  database: no account or key. Only title, artist and duration are sent, and only when
//  the user turns lyrics on.
//

import Foundation

struct LyricLine: Equatable {
    let time: Double     // seconds from the start of the song
    let text: String     // empty = instrumental gap
}

enum LyricsState: Equatable {
    case off, loading, synced([LyricLine]), instrumental, notFound
}

/// Parses LRC ("[mm:ss.xx] text"; a line may carry several timestamps), sorted by time.
func parseLRC(_ lrc: String) -> [LyricLine] {
    var out: [LyricLine] = []
    for raw in lrc.split(whereSeparator: \.isNewline) {
        var rest = Substring(raw)
        var times: [Double] = []
        while rest.hasPrefix("["), let close = rest.firstIndex(of: "]") {
            let tag = rest[rest.index(after: rest.startIndex)..<close]
            let parts = tag.split(separator: ":")
            if parts.count == 2, let m = Double(parts[0]), let s = Double(parts[1]) {
                times.append(m * 60 + s)
            }
            rest = rest[rest.index(after: close)...]
        }
        let text = rest.trimmingCharacters(in: .whitespaces)
        for t in times { out.append(LyricLine(time: t, text: text)) }
    }
    return out.sorted { $0.time < $1.time }
}

/// Index of the line playing at `t` (nil before the first line).
func lyricIndex(_ lines: [LyricLine], at t: Double) -> Int? {
    var lo = 0, hi = lines.count - 1, found: Int? = nil
    while lo <= hi {
        let mid = (lo + hi) / 2
        if lines[mid].time <= t { found = mid; lo = mid + 1 } else { hi = mid - 1 }
    }
    return found
}

/// Blocking: call off the main thread. Picks the synced version whose length is closest
/// to the playing track (LRCLIB often has several versions of one song).
/// Returns nil when LRCLIB couldn't be reached (so the caller can retry later).
func fetchLyrics(title: String, artist: String, duration: Double) -> LyricsState? {
    var reached = false
    // Music titles often carry "(feat. …)" / "- Remastered": search with the bare title too.
    var bare = title.replacingOccurrences(of: "\\s*[\\(\\[][^\\)\\]]*[\\)\\]]", with: "", options: .regularExpression)
    if let r = bare.range(of: " - ") { bare = String(bare[..<r.lowerBound]) }
    bare = bare.trimmingCharacters(in: .whitespaces)
    let firstArtist = artist.components(separatedBy: CharacterSet(charactersIn: ",&"))
        .first?.trimmingCharacters(in: .whitespaces) ?? artist
    var tried = Set<String>()
    for (t, a) in [(title, artist), (bare, firstArtist), (bare, "")] {
        let key = t + "|" + a
        guard !t.isEmpty, tried.insert(key).inserted else { continue }
        guard let results = lrclibSearch(track: t, artist: a) else { continue }
        reached = true
        if results.isEmpty { continue }
        let ak = artistKeys(artist)
        // Searches without an artist can return other artists' songs: keep only matching ones.
        let candidates = results.filter {
            !a.isEmpty || ak.isEmpty || !artistKeys($0["artistName"] as? String ?? "").isDisjoint(with: ak)
        }
        if candidates.contains(where: { ($0["instrumental"] as? Bool) == true }),
           !candidates.contains(where: { ($0["syncedLyrics"] as? String)?.isEmpty == false }) {
            return .instrumental
        }
        let synced = candidates.filter { ($0["syncedLyrics"] as? String)?.isEmpty == false }
        let best = synced.min { lhs, rhs in
            abs(((lhs["duration"] as? Double) ?? 0) - duration) < abs(((rhs["duration"] as? Double) ?? 0) - duration)
        }
        if let best, let lrc = best["syncedLyrics"] as? String {
            // A version more than 15 s off would be badly out of time: keep looking.
            if duration > 0, let d = best["duration"] as? Double, abs(d - duration) > 15 { continue }
            let lines = parseLRC(lrc)
            if !lines.isEmpty { return .synced(lines) }
        }
    }
    return reached ? .notFound : nil
}

private func lrclibSearch(track: String, artist: String) -> [[String: Any]]? {
    var comps = URLComponents(string: "https://lrclib.net/api/search")!
    comps.queryItems = [URLQueryItem(name: "track_name", value: track)]
    if !artist.isEmpty { comps.queryItems?.append(URLQueryItem(name: "artist_name", value: artist)) }
    guard let url = comps.url else { return nil }
    return httpGetJSON(url) as? [[String: Any]]
}
