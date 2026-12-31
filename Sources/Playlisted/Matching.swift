//
//  Matching.swift
//  Playlisted
//
//  Song matching. A song playing from the library is matched by its persistent ID; streamed
//  songs fall back to title + artist, normalised so "Song (feat. X) - Remastered" still matches
//  "Song" while "Song (Live)" doesn't.
//

import Foundation

/// One track in one of the user's playlists.
struct Song: Equatable, Codable {
    let id: String            // Music's persistent ID (shared by the library copy and every playlist)
    let title: String
    let artist: String
    let playlist: String
    let playlistID: String
    var added: Date?          // when it appeared in this playlist (see AddedLog)
    let tkey: String          // normalised title, see titleKey
    let akeys: Set<String>    // normalised individual artists
    var duration: Double = 0  // seconds (0 = unknown)
}

/// Lowercased, with accents and width variants removed.
func fold(_ s: String) -> String {
    s.folding(options: [.diacriticInsensitive, .caseInsensitive, .widthInsensitive], locale: nil).lowercased()
}
/// Letters and digits only.
func alnum(_ s: String) -> String {
    s.replacingOccurrences(of: "[^\\p{L}\\p{N}]+", with: "", options: .regularExpression)
}
/// Words in a "(…)" or " - …" part that mean a different recording, with the tag they become.
private let versionWords: [(pattern: String, tag: String)] = [
    ("live", "live"), ("acoustic", "acoustic"), ("unplugged", "unplugged"), ("remix", "remix"),
    ("instrumental", "instrumental"), ("demo", "demo"), ("karaoke", "karaoke"),
    ("a ?cappella|acapella", "acapella"), ("sped.?up", "spedup"), ("slowed", "slowed"), ("reverb", "reverb"),
]
private let bracketed = try! NSRegularExpression(pattern: "[\\(\\[]([^\\)\\]]*)[\\)\\]]")

/// Title without "(feat. …)", "- Remastered", "(Radio Edit)" or punctuation. Version words such as
/// Live, Acoustic or Remix are kept as a tag, so "Song (Live)" and "Song" get different keys.
func titleKey(_ s: String) -> String {
    var t = fold(s)
    let ns = t as NSString
    var extras = bracketed.matches(in: t, range: NSRange(location: 0, length: ns.length))
        .map { ns.substring(with: $0.range(at: 1)) }
    t = bracketed.stringByReplacingMatches(in: t, range: NSRange(location: 0, length: ns.length), withTemplate: " ")
    if let r = t.range(of: " - ") {
        extras.append(String(t[r.upperBound...]))
        t = String(t[..<r.lowerBound])
    }
    let k = alnum(t)
    if k.isEmpty { return alnum(fold(s)) }
    let tags = Set(versionWords.filter { w in
        extras.contains { $0.range(of: "\\b(" + w.pattern + ")\\b", options: .regularExpression) != nil }
    }.map(\.tag))
    return tags.isEmpty ? k : k + "#" + tags.sorted().joined(separator: "+")
}
/// Individual artists, split on , & + / feat. ft. featuring with x and.
func artistKeys(_ s: String) -> Set<String> {
    let a = fold(s).replacingOccurrences(
        of: "\\s*(,|&|\\+|/|\\bfeat\\.?|\\bft\\.?|\\bfeaturing\\b|\\bwith\\b|\\bx\\b|\\band\\b)\\s*",
        with: "|", options: .regularExpression)
    return Set(a.split(separator: "|").map { alnum(String($0)) }.filter { !$0.isEmpty })
}
func clip(_ s: String, _ n: Int = 55) -> String { s.count > n ? String(s.prefix(n)) + "…" : s }
