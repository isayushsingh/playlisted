import XCTest
@testable import Playlisted

final class PlaylistDetailsTests: XCTestCase {
    func song(_ id: String, _ title: String, _ artist: String, _ secs: Double, added: Date? = nil) -> Song {
        Song(id: id, title: title, artist: artist, playlist: "p", playlistID: "P1", added: added,
             tkey: titleKey(title), akeys: artistKeys(artist), duration: secs)
    }

    func testFmtLength() {
        XCTAssertEqual(fmtLength(0), "0 min")
        XCTAssertEqual(fmtLength(20), "< 1 min")
        XCTAssertEqual(fmtLength(42 * 60), "42 min")
        XCTAssertEqual(fmtLength(3600), "1 hr")
        XCTAssertEqual(fmtLength(8 * 3600 + 41 * 60 + 10), "8 hr 41 min")
        XCTAssertEqual(fmtLength(78384), "21 hr 46 min")
    }

    func testPlaylistStats() {
        var a = LibTrack(id: "A", cls: "file track", cloud: "matched", plays: 1, lastPlayed: nil, added: nil,
                         title: "Ocean Drive", artist: "Saltwater", album: "Coastlines", albumArtist: "",
                         tkey: titleKey("Ocean Drive"), akeys: artistKeys("Saltwater"))
        a.onMac = true
        let new = Date(), old = new.addingTimeInterval(-86400 * 30)
        let entries = [song("A", "Ocean Drive", "Saltwater", 180, added: old),
                       song("B", "Night Swim", "Maple & Moth feat. Juniper Coast", 200, added: new),
                       song("C", "Low Tide", "saltwater", 100)]
        let s = playlistStats(entries, library: [a])
        XCTAssertEqual(s.songs, 3)
        XCTAssertEqual(s.seconds, 480)                    // summed when Music's total is unknown
        XCTAssertEqual(s.artists, 2)                      // Saltwater (any case) and Maple & Moth
        XCTAssertEqual(s.notInLibrary, 2)
        XCTAssertEqual(s.onMac, 1)
        XCTAssertEqual(s.lastAdded, new)
        XCTAssertEqual(playlistStats(entries, library: [a], musicLength: 999).seconds, 999)   // Music's own total wins
        XCTAssertEqual(playlistStats([], library: []), PlaylistStats())
    }

    func testPickArtistLink() {
        let results: [[String: Any]] = [
            ["artistName": "Ron Carter", "artistLinkUrl": "https://music.apple.com/us/artist/ron-carter/1723869846?uo=4", "primaryGenreName": "Country"],
            ["artistName": "Ron Carter Duo", "artistLinkUrl": "https://music.apple.com/us/artist/ron-carter-duo/2990781?uo=4", "primaryGenreName": "Jazz"],
            ["artistName": "Ron Carter", "artistLinkUrl": "https://music.apple.com/us/artist/ron-carter/44773?uo=4", "primaryGenreName": "Jazz"],
        ]
        // Same genre as the playing song wins among exact name matches.
        XCTAssertEqual(pickArtistLink(results, name: "Ron Carter", genre: "Jazz")?.absoluteString, "music://music.apple.com/us/artist/ron-carter/44773")
        // Unknown genre: Apple's first exact match.
        XCTAssertEqual(pickArtistLink(results, name: "ron carter", genre: "")?.absoluteString, "music://music.apple.com/us/artist/ron-carter/1723869846")
        // No exact match (only "Ron Carter Duo" style names): nothing, so the caller searches instead.
        XCTAssertNil(pickArtistLink(results, name: "Ron Cart", genre: "Jazz"))
        XCTAssertNil(pickArtistLink([["artistName": "X", "artistLinkUrl": "https://evil.example/x"]], name: "X", genre: ""))
        XCTAssertEqual(musicSearchURL("Bill Evans & Jim Hall")?.absoluteString, "music://music.apple.com/search?term=Bill%20Evans%20%26%20Jim%20Hall")
    }

    func testSortPlaylists() {
        let names = ["gym", "Chill", "road trip"]
        let sizes = ["gym": 10, "Chill": 40, "road trip": 25]
        let lengths: [String: Double] = ["gym": 9000, "Chill": 3000, "road trip": 5000]
        let now = Date()
        let songs = [song("A", "x", "y", 1, added: now.addingTimeInterval(-50)), song("B", "x", "y", 1, added: now)]
            .enumerated().map { i, s in Song(id: s.id, title: s.title, artist: s.artist, playlist: i == 0 ? "gym" : "road trip", playlistID: "P",
                                             added: s.added, tkey: s.tkey, akeys: s.akeys) }
        XCTAssertEqual(sortPlaylists(names, by: .music, sizes: sizes, lengths: lengths, songs: songs), names)
        XCTAssertEqual(sortPlaylists(names, by: .name, sizes: sizes, lengths: lengths, songs: songs), ["Chill", "gym", "road trip"])
        XCTAssertEqual(sortPlaylists(names, by: .songs, sizes: sizes, lengths: lengths, songs: songs), ["Chill", "road trip", "gym"])
        XCTAssertEqual(sortPlaylists(names, by: .length, sizes: sizes, lengths: lengths, songs: songs), ["gym", "road trip", "Chill"])
        XCTAssertEqual(sortPlaylists(names, by: .recent, sizes: sizes, lengths: lengths, songs: songs), ["road trip", "gym", "Chill"])
    }
}
