//
//  AddedLog.swift
//  Playlisted
//
//  When each song appeared in each playlist. Music only records when a song was added to the
//  library (the same date in every playlist), so Playlisted notes additions itself as it re-reads
//  the playlists. Songs that were already there the first time it ran get their library date.
//

import Foundation

struct AddedLog {
    /// "playlist id|track id" → date. `unknown` marks entries with no date to show.
    private(set) var dates: [String: Date] = [:]
    /// The last scan these dates come from; nil until the first one.
    private(set) var lastScan: Date?

    static let unknown = Date.distantPast
    static func key(playlistID: String, trackID: String) -> String { playlistID + "|" + trackID }

    private struct Stored: Codable { var lastScan: Date?; var dates: [String: Date] }
    private static let url = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("Playlisted", isDirectory: true)
        .appendingPathComponent("added-dates.json")

    static func load() -> AddedLog {
        guard let data = try? Data(contentsOf: url),
              let s = try? JSONDecoder().decode(Stored.self, from: data) else { return AddedLog() }
        return AddedLog(dates: s.dates, lastScan: s.lastScan)
    }

    func save() {
        guard let data = try? JSONEncoder().encode(Stored(lastScan: lastScan, dates: dates)) else { return }
        try? FileManager.default.createDirectory(at: Self.url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: Self.url, options: .atomic)
    }

    /// Takes a full scan (entry key → the song's library date) and returns the date for each entry.
    mutating func update(_ scan: [String: Date?], now: Date = Date()) -> [String: Date] {
        // An empty scan while we know of songs is more likely Music still loading than every
        // playlist being emptied; keep what we have.
        if scan.isEmpty && !dates.isEmpty { return dates }
        var next: [String: Date] = [:]
        for (key, library) in scan {
            if let known = dates[key] {
                next[key] = known
            } else if let last = lastScan {
                // New since the last scan. If the song also joined the library after that scan,
                // it was added in one go and the library date is exact; otherwise use "now".
                if let library, library > last { next[key] = library } else { next[key] = now }
            } else {
                next[key] = library ?? Self.unknown
            }
        }
        dates = next          // songs taken out are forgotten, so adding one back counts as new
        lastScan = now
        return next
    }
}

/// "today", "yesterday", "3 days ago", "2 weeks ago", then "12 Sep" or "Sep 2022".
func addedLabel(_ d: Date?, now: Date = Date()) -> String? {
    guard let d, d > AddedLog.unknown else { return nil }
    let cal = Calendar.current
    let days = cal.dateComponents([.day], from: cal.startOfDay(for: d), to: cal.startOfDay(for: now)).day ?? 0
    switch days {
    case ..<1: return "today"
    case 1: return "yesterday"
    case 2..<7: return "\(days) days ago"
    case 7..<28: return days < 14 ? "1 week ago" : "\(days / 7) weeks ago"
    default:
        let f = DateFormatter()
        f.setLocalizedDateFormatFromTemplate(cal.isDate(d, equalTo: now, toGranularity: .year) ? "d MMM" : "MMM yyyy")
        return f.string(from: d)
    }
}
