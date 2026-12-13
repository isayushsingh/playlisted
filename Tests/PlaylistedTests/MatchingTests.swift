//
//  MatchingTests.swift
//  How the playing song is matched to playlist entries: title and artist normalising,
//  and Model.matches / hits (ID first, then title + artist).
//

import XCTest
@testable import Playlisted

final class TitleKeyTests: XCTestCase {
    func testPlainTitle() {
        XCTAssertEqual(titleKey("Let Her Go"), "lethergo")
    }

    func testFeaturingAndRemasterAreIgnored() {
        XCTAssertEqual(titleKey("Let Her Go (feat. Ed Sheeran)"), "lethergo")
        XCTAssertEqual(titleKey("Let Her Go - Remastered 2011"), "lethergo")
        XCTAssertEqual(titleKey("Let Her Go [Radio Edit]"), "lethergo")
    }

    func testVersionWordsMakeADifferentSong() {
        XCTAssertEqual(titleKey("Let Her Go (Acoustic)"), "lethergo#acoustic")
        XCTAssertEqual(titleKey("Song (Live at Wembley) - 2011 Remaster"), "song#live")
        XCTAssertEqual(titleKey("Song - Sped Up"), "song#spedup")
        XCTAssertNotEqual(titleKey("Let Her Go (Acoustic)"), titleKey("Let Her Go"))
    }

    func testSeveralVersionWordsAreSorted() {
        XCTAssertEqual(titleKey("Song (Remix) [Live]"), "song#live+remix")
    }

    func testAccentsCaseAndPunctuation() {
        XCTAssertEqual(titleKey("Café Del Mar!"), titleKey("cafe del mar"))
        XCTAssertEqual(titleKey("Don’t Stop Me Now"), titleKey("Dont Stop Me Now"))
    }

    func testTitleThatIsOnlyBracketsKeepsItsText() {
        XCTAssertEqual(titleKey("(Intro)"), "intro")
    }
}

final class ArtistKeyTests: XCTestCase {
    func testSplitsOnCommonSeparators() {
        XCTAssertEqual(artistKeys("Calvin Harris feat. Dua Lipa & Young Thug"), ["calvinharris", "dualipa", "youngthug"])
        XCTAssertEqual(artistKeys("Simon & Garfunkel"), ["simon", "garfunkel"])
        XCTAssertEqual(artistKeys("A, B and C"), ["a", "b", "c"])
        XCTAssertEqual(artistKeys("Artist ft. Other"), ["artist", "other"])
    }

    func testEmpty() {
        XCTAssertTrue(artistKeys("").isEmpty)
    }
}

final class TextHelperTests: XCTestCase {
    func testFmtTime() {
        XCTAssertEqual(fmtTime(0), "0:00")
        XCTAssertEqual(fmtTime(65.9), "1:05")
        XCTAssertEqual(fmtTime(3600), "60:00")
        XCTAssertEqual(fmtTime(-1), "--:--")
        XCTAssertEqual(fmtTime(.nan), "--:--")
    }

    func testClip() {
        XCTAssertEqual(clip("short", 10), "short")
        XCTAssertEqual(clip("abcdefghijkl", 5), "abcde…")
    }

    func testAppleScriptLiteralEscapesQuotesAndBackslashes() {
        XCTAssertEqual(asLiteral("plain"), "\"plain\"")
        XCTAssertEqual(asLiteral("say \"hi\""), "\"say \\\"hi\\\"\"")
        XCTAssertEqual(asLiteral("a\\b"), "\"a\\\\b\"")
    }

    func testPersistentIDString() {
        XCTAssertEqual(persistentIDString(NSNumber(value: Int64(255))), "00000000000000FF")
        XCTAssertEqual(persistentIDString(NSNumber(value: Int64(-1))), "FFFFFFFFFFFFFFFF")
        XCTAssertNil(persistentIDString("not a number"))
    }

    func testParseLocalISO() {
        let d = parseLocalISO("2024-01-12T18:41:03")
        XCTAssertNotNil(d)
        let c = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: d!)
        XCTAssertEqual([c.year, c.month, c.day, c.hour, c.minute], [2024, 1, 12, 18, 41])
        XCTAssertNil(parseLocalISO(""))
        XCTAssertNil(parseLocalISO("missing value"))
    }

    func testHueIsStableAndInRange() {
        XCTAssertEqual(hueFor("Paper Lanterns"), hueFor("Paper Lanterns"))
        XCTAssert((0..<1).contains(hueFor("anything")))
    }
}

/// Model.matches: exact persistent ID first; streamed songs by title + a shared artist.
@MainActor
final class ModelMatchTests: XCTestCase {
    private func song(_ id: String, _ title: String, _ artist: String, in playlist: String) -> Song {
        Song(id: id, title: title, artist: artist, playlist: playlist, playlistID: "P-" + playlist,
             added: nil, tkey: titleKey(title), akeys: artistKeys(artist))
    }

    private func model(_ list: [Song]) -> Model {
        let m = Model()
        m.index(list)
        return m
    }

    func testCopiesCountsDuplicatesPerPlaylist() {
        let m = model([
            song("AAA", "Paper Lanterns", "The Velvet Hours", in: "gym"),
            song("AAA", "Paper Lanterns", "The Velvet Hours", in: "gym"),      // added twice
            song("AAA", "Paper Lanterns", "The Velvet Hours", in: "chill"),
            song("BBB", "Paper Lanterns (Live)", "The Velvet Hours", in: "chill"),
        ])
        m.nowTitle = "Paper Lanterns"
        m.nowArtist = "The Velvet Hours"
        m.nowID = "AAA"
        XCTAssertEqual(m.hits, ["gym", "chill"])          // each playlist listed once
        XCTAssertEqual(m.copies(in: "gym"), 2)
        XCTAssertEqual(m.copies(in: "chill"), 1)           // the live version isn't a copy
        m.nowID = nil                                       // streamed: matched by title + artist
        XCTAssertEqual(m.copies(in: "gym"), 2)
        XCTAssertEqual(m.copies(in: "chill"), 1)
    }

    func testStreamedSongMatchesByTitleAndArtist() {
        let m = model([
            song("1", "Let Her Go", "Passenger", in: "chill"),
            song("1", "Let Her Go", "Passenger", in: "road trip"),
            song("2", "Let Her Go (Acoustic)", "Passenger", in: "acoustic"),
            song("3", "Let Her Go", "Someone Else", in: "covers"),
        ])
        m.nowTitle = "Let Her Go (feat. Ed Sheeran)"
        m.nowArtist = "Passenger & Ed Sheeran"
        XCTAssertEqual(Set(m.hits), ["chill", "road trip"])
    }

    func testLibrarySongMatchesExactlyByID() {
        let m = model([
            song("AAA", "Bohemian Rhapsody", "Queen", in: "classics"),
            song("BBB", "Bohemian Rhapsody", "Queen", in: "live set"),   // e.g. a different recording
        ])
        m.nowTitle = "Bohemian Rhapsody"
        m.nowArtist = "Queen"
        m.nowID = "BBB"
        XCTAssertEqual(m.hits, ["live set"])
    }

    func testUnknownIDFallsBackToTitle() {
        let m = model([song("AAA", "Bohemian Rhapsody", "Queen", in: "classics")])
        m.nowTitle = "Bohemian Rhapsody"
        m.nowArtist = "Queen"
        m.nowID = "STREAMED-ID"
        XCTAssertEqual(m.hits, ["classics"])
    }

    func testHitsAreUniqueAndInLibraryOrder() {
        let m = model([
            song("1", "Song", "A", in: "b list"),
            song("1", "Song", "A", in: "a list"),
            song("1", "Song", "A", in: "b list"),
        ])
        m.nowTitle = "Song"; m.nowArtist = "A"
        XCTAssertEqual(m.hits, ["b list", "a list"])
    }

    func testNothingPlayingMatchesNothing() {
        let m = model([song("1", "Song", "A", in: "x")])
        m.nowTitle = nil
        XCTAssertTrue(m.matches.isEmpty)
    }
}
