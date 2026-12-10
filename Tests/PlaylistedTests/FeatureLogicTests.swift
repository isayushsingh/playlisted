//
//  FeatureLogicTests.swift
//  Lyrics parsing and timing, dates added per playlist, and the playlist search.
//

import XCTest
@testable import Playlisted

final class LyricsTests: XCTestCase {
    func testParseLRCSortsAndExpandsRepeatedTimestamps() {
        let lines = parseLRC("""
        [ar: Someone]
        [00:12.50] Hello
        [00:15.00][01:00.00] Chorus
        [00:20.00]
        """)
        XCTAssertEqual(lines.map(\.time), [12.5, 15, 20, 60])
        XCTAssertEqual(lines.map(\.text), ["Hello", "Chorus", "", "Chorus"])
    }

    func testLyricIndexFindsTheLineBeingSung() {
        let lines = parseLRC("[00:10.00] a\n[00:20.00] b\n[00:30.00] c")
        XCTAssertNil(lyricIndex(lines, at: 5))
        XCTAssertEqual(lyricIndex(lines, at: 10), 0)
        XCTAssertEqual(lyricIndex(lines, at: 25), 1)
        XCTAssertEqual(lyricIndex(lines, at: 999), 2)
        XCTAssertNil(lyricIndex([], at: 10))
    }

    func testStripText() {
        let lines = parseLRC("[00:01.00] Line one\n[00:05.00]")
        XCTAssertEqual(LyricStrip.text(for: .synced(lines), line: 0), "Line one")
        XCTAssertEqual(LyricStrip.text(for: .synced(lines), line: 1), "♪")      // gap
        XCTAssertEqual(LyricStrip.text(for: .synced(lines), line: nil), "♪")    // intro
        XCTAssertEqual(LyricStrip.text(for: .notFound, line: nil), "No synced lyrics")
        XCTAssertEqual(LyricStrip.text(for: .instrumental, line: nil), "♪  Instrumental")
    }
}

final class AddedLogTests: XCTestCase {
    let day: TimeInterval = 86_400
    let t0 = Date(timeIntervalSince1970: 1_700_000_000)

    func testFirstScanUsesLibraryDates() {
        var log = AddedLog()
        let lib = t0.addingTimeInterval(-30 * day)
        let out = log.update(["p|1": lib, "p|2": nil], now: t0)
        XCTAssertEqual(out["p|1"], lib)
        XCTAssertEqual(out["p|2"], AddedLog.unknown)
    }

    func testLaterScansDateNewEntries() {
        var log = AddedLog()
        let old = t0.addingTimeInterval(-30 * day)
        _ = log.update(["p|1": old], now: t0)
        let t1 = t0.addingTimeInterval(day)
        let addedToLibraryJustNow = t0.addingTimeInterval(day / 2)
        let out = log.update(["p|1": old,                       // known: unchanged
                              "q|1": old,                       // old song put in another playlist: "now"
                              "p|2": addedToLibraryJustNow],    // new to the library too: its library date
                             now: t1)
        XCTAssertEqual(out["p|1"], old)
        XCTAssertEqual(out["q|1"], t1)
        XCTAssertEqual(out["p|2"], addedToLibraryJustNow)
    }

    func testRemovedEntriesAreForgotten() {
        var log = AddedLog()
        _ = log.update(["p|1": t0, "p|2": t0], now: t0)
        let out = log.update(["p|1": t0], now: t0.addingTimeInterval(day))
        XCTAssertNil(out["p|2"])
        XCTAssertNil(log.dates["p|2"])
    }

    func testEmptyScanDoesNotWipeTheLog() {
        var log = AddedLog()
        _ = log.update(["p|1": t0], now: t0)
        let out = log.update([:], now: t0.addingTimeInterval(day))
        XCTAssertEqual(out["p|1"], t0)
    }

    func testAddedLabel() {
        // Noon, so day arithmetic isn't thrown off by time zones or DST.
        let now = Calendar.current.date(bySettingHour: 12, minute: 0, second: 0, of: t0)!
        func ago(_ d: Int) -> Date { Calendar.current.date(byAdding: .day, value: -d, to: now)! }
        XCTAssertEqual(addedLabel(now, now: now), "today")
        XCTAssertEqual(addedLabel(ago(1), now: now), "yesterday")
        XCTAssertEqual(addedLabel(ago(3), now: now), "3 days ago")
        XCTAssertEqual(addedLabel(ago(10), now: now), "1 week ago")
        XCTAssertEqual(addedLabel(ago(20), now: now), "2 weeks ago")
        XCTAssertNotNil(addedLabel(ago(400), now: now))
        XCTAssertNil(addedLabel(nil, now: now))
        XCTAssertNil(addedLabel(AddedLog.unknown, now: now))
    }
}

final class PlaylistSearchTests: XCTestCase {
    let names = ["road trip", "Chill Vibes", "Late night chill", "Ayush’s iPod", "café songs"]

    func testEmptyQueryListsAllSorted() {
        XCTAssertEqual(filterPlaylists(names, ""), ["Ayush’s iPod", "café songs", "Chill Vibes", "Late night chill", "road trip"])
    }

    func testPrefixMatchesComeFirst() {
        XCTAssertEqual(filterPlaylists(names, "chill"), ["Chill Vibes", "Late night chill"])
    }

    func testEveryWordMustMatchInAnyOrder() {
        XCTAssertEqual(filterPlaylists(names, "night late"), ["Late night chill"])
        XCTAssertEqual(filterPlaylists(names, "night vibes"), [])
    }

    func testStraightQuoteFindsCurlyAndAccentsAreIgnored() {
        XCTAssertEqual(filterPlaylists(names, "ayush's"), ["Ayush’s iPod"])
        XCTAssertEqual(filterPlaylists(names, "CAFE"), ["café songs"])
    }
}
