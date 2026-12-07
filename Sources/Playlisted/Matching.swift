//
//  Matching.swift
//  Playlisted
//
//  Fuzzy song matching: normalises titles and artists so "Song (feat. X) - Remastered" still matches "Song".
//

import Foundation

/// One track in one of the user's playlists.
struct Song {
    let title: String
    let artist: String
    let playlist: String
    let tkey: String          // normalised title (no "(feat. …)", "- Remastered", punctuation)
    let akeys: Set<String>    // normalised individual artists
}

/// Lowercased, with accents and width variants removed.
func fold(_ s: String) -> String {
    s.folding(options: [.diacriticInsensitive, .caseInsensitive, .widthInsensitive], locale: nil).lowercased()
}
/// Letters and digits only.
func alnum(_ s: String) -> String {
    s.replacingOccurrences(of: "[^\\p{L}\\p{N}]+", with: "", options: .regularExpression)
}
/// Title without "(feat. …)", "[Live]", "- Remastered" or punctuation.
func titleKey(_ s: String) -> String {
    var t = fold(s)
    t = t.replacingOccurrences(of: "[\\(\\[][^\\)\\]]*[\\)\\]]", with: " ", options: .regularExpression)
    if let r = t.range(of: " - ") { t = String(t[..<r.lowerBound]) }
    let k = alnum(t)
    return k.isEmpty ? alnum(fold(s)) : k
}
/// Individual artists, split on , & + / feat. ft. featuring with x and.
func artistKeys(_ s: String) -> Set<String> {
    let a = fold(s).replacingOccurrences(
        of: "\\s*(,|&|\\+|/|\\bfeat\\.?|\\bft\\.?|\\bfeaturing\\b|\\bwith\\b|\\bx\\b|\\band\\b)\\s*",
        with: "|", options: .regularExpression)
    return Set(a.split(separator: "|").map { alnum(String($0)) }.filter { !$0.isEmpty })
}
func clip(_ s: String, _ n: Int = 55) -> String { s.count > n ? String(s.prefix(n)) + "…" : s }
