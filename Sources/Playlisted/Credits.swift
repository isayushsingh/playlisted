//
//  Credits.swift
//  Playlisted
//
//  Song credits. "Written by" comes free from Music (the Composer field). Producers, engineers and
//  players come from MusicBrainz (musicbrainz.org, an open music database, no key), only when the
//  user turns on ⋯ › Song Credits: it sends the song's title and artist, like the lyrics lookup.
//

import Foundation

struct Credits: Equatable {
    var writers: [String] = []
    var producers: [String] = []
    /// Everything else, e.g. ("Mixed by", ["A"]), ("Guitar", ["B", "C"]).
    var others: [Role] = []

    struct Role: Equatable, Hashable { let role: String; let names: [String] }

    var isEmpty: Bool { writers.isEmpty && producers.isEmpty && others.isEmpty }
}

/// Music's Composer field ("A, B & C" or "A/B") as names.
func composerNames(_ s: String) -> [String] {
    s.components(separatedBy: CharacterSet(charactersIn: ",&/;"))
        .map { $0.trimmingCharacters(in: .whitespaces) }
        .filter { !$0.isEmpty }
}

/// The title without "(feat. …)", "[…]" and " - Remastered"-style tails (for searching).
func bareTitle(_ title: String) -> String {
    var bare = title.replacingOccurrences(of: "\\s*[\\(\\[][^\\)\\]]*[\\)\\]]", with: "", options: .regularExpression)
    if let r = bare.range(of: " - ") { bare = String(bare[..<r.lowerBound]) }
    return bare.trimmingCharacters(in: .whitespaces)
}

// MARK: MusicBrainz

/// Blocking: call off the main thread. Finds the recording (same title and an artist in common,
/// length closest to the playing song) and reads its credits. Returns nil if MusicBrainz couldn't
/// be reached, empty credits if it has nothing for the song.
func fetchCredits(title: String, artist: String, duration: Double) -> Credits? {
    guard let rec = mbFindRecording(title: title, artist: artist, duration: duration) else { return nil }
    guard let id = rec else { return Credits() }
    var comps = URLComponents(string: "https://musicbrainz.org/ws/2/recording/\(id)")!
    comps.queryItems = [URLQueryItem(name: "inc", value: "artist-rels+work-rels+work-level-rels"),
                        URLQueryItem(name: "fmt", value: "json")]
    guard let url = comps.url, let json = mbGet(url) as? [String: Any] else { return nil }
    return parseMBCredits(json)
}

/// MusicBrainz allows about one request a second: requests wait their turn, and one that's
/// refused (it often answers 503 "busy") is tried twice more, waiting longer each time.
private let mbLock = NSLock()
private var mbLast = Date.distantPast
private func mbGet(_ url: URL) -> Any? {
    for attempt in 0..<3 {
        mbLock.lock()
        let wait = mbLast.addingTimeInterval([1.1, 2, 3][attempt]).timeIntervalSinceNow
        if wait > 0 { Thread.sleep(forTimeInterval: wait) }
        mbLast = Date()
        mbLock.unlock()
        if let json = httpGetJSON(url) { return json }
    }
    return nil
}

/// The best recording's MBID; `.some(nil)` if there's no good match, nil if unreachable.
private func mbFindRecording(title: String, artist: String, duration: Double) -> String?? {
    let bare = bareTitle(title)
    func q(_ s: String) -> String { "\"" + s.replacingOccurrences(of: "\\", with: "").replacingOccurrences(of: "\"", with: "") + "\"" }
    let firstArtist = artist.components(separatedBy: CharacterSet(charactersIn: ",&"))
        .first?.trimmingCharacters(in: .whitespaces) ?? artist
    var comps = URLComponents(string: "https://musicbrainz.org/ws/2/recording")!
    comps.queryItems = [URLQueryItem(name: "query", value: "recording:\(q(bare)) AND artist:\(q(firstArtist))"),
                        URLQueryItem(name: "limit", value: "15"),
                        URLQueryItem(name: "fmt", value: "json")]
    guard let url = comps.url, let json = mbGet(url) as? [String: Any] else { return nil }
    return .some(pickRecording(json, title: title, artist: artist, duration: duration))
}

/// From a recording search: same title key, an artist in common, length within 15 s (closest
/// wins; recordings without a length only if nothing else fits).
func pickRecording(_ json: [String: Any], title: String, artist: String, duration: Double) -> String? {
    let recs = json["recordings"] as? [[String: Any]] ?? []
    // titleKey drops "(feat. …)" and "- Remastered" but keeps "Live", "Acoustic" etc.
    let tk = titleKey(title), ak = artistKeys(artist)
    let fitting = recs.filter { r in
        guard titleKey(r["title"] as? String ?? "") == tk else { return false }
        let names = (r["artist-credit"] as? [[String: Any]] ?? []).compactMap { $0["name"] as? String }
        let rk = artistKeys(names.joined(separator: ", "))
        return ak.isEmpty || rk.isEmpty || !rk.isDisjoint(with: ak)
    }
    func off(_ r: [String: Any]) -> Double? {
        guard duration > 0, let ms = r["length"] as? Double else { return nil }
        return abs(ms / 1000 - duration)
    }
    let timed = fitting.compactMap { r in off(r).map { (r, $0) } }.filter { $0.1 <= 15 }
    if let best = timed.min(by: { $0.1 < $1.1 }) { return best.0["id"] as? String }
    return fitting.first(where: { off($0) == nil })?["id"] as? String
}

/// Reads writers (from the song's work), producers and other artist credits of a recording.
func parseMBCredits(_ json: [String: Any]) -> Credits {
    var c = Credits()
    var other: [String: [String]] = [:]
    var order: [String] = []
    func add(_ role: String, _ name: String) {
        if other[role] == nil { other[role] = []; order.append(role) }
        if !other[role]!.contains(name) { other[role]!.append(name) }
    }
    let rels = json["relations"] as? [[String: Any]] ?? []
    for r in rels {
        let type = r["type"] as? String ?? ""
        if let work = r["work"] as? [String: Any], type == "performance" {
            for w in work["relations"] as? [[String: Any]] ?? [] {
                let wt = w["type"] as? String ?? ""
                guard ["composer", "lyricist", "writer"].contains(wt),
                      let name = (w["artist"] as? [String: Any])?["name"] as? String else { continue }
                if !c.writers.contains(name) { c.writers.append(name) }
            }
            continue
        }
        guard let name = (r["artist"] as? [String: Any])?["name"] as? String else { continue }
        let attrs = r["attributes"] as? [String] ?? []
        switch type {
        case "producer": if !c.producers.contains(name) { c.producers.append(name) }
        case "mix": add("Mixed by", name)
        case "mastering": add("Mastered by", name)
        case "engineer", "recording", "audio": add("Engineered by", name)
        case "instrument": add(attrs.first.map { $0.prefix(1).uppercased() + $0.dropFirst() } ?? "Instruments", name)
        case "vocal": add(attrs.first.map { $0.prefix(1).uppercased() + $0.dropFirst() } ?? "Vocals", name)
        case "programming": add("Programming", name)
        case "arranger", "orchestrator": add("Arranged by", name)
        default: break
        }
    }
    c.others = order.map { Credits.Role(role: $0, names: other[$0]!) }
    return c
}
