import XCTest
@testable import Playlisted

/// The library tools' logic: parsing the scan, copies of one song, split albums, pins,
/// "back to where you were" and credits parsing. No Music needed.
final class LibraryToolsTests: XCTestCase {
    private func t(_ id: String, _ title: String, _ artist: String, album: String = "Album",
                   albumArtist: String = "", plays: Int = 0, cloud: String = "subscription",
                   cls: String = "shared track", added: String = "2025-01-01T10:00:00") -> LibTrack {
        LibTrack(id: id, cls: cls, cloud: cloud, plays: plays, lastPlayed: nil, added: parseLocalISO(added),
                 title: title, artist: artist, album: album, albumArtist: albumArtist,
                 tkey: titleKey(title), akeys: artistKeys(artist))
    }

    func testParseLibrary() {
        let out = """
        L\tAAA\tshared track\tsubscription\t18\t2025-04-23T11:26:59\t2024-01-02T03:04:05\tEnna Sona\tA.R. Rahman\tOK Jaanu\tA.R. Rahman
        L\tBBB\tfile track\terror\t0\t\t\tDemo\tMe\t\t
        junk line
        """
        let lib = parseLibrary(out)
        XCTAssertEqual(lib.count, 2)
        XCTAssertEqual(lib[0].plays, 18)
        XCTAssertNotNil(lib[0].lastPlayed)
        XCTAssertEqual(lib[0].album, "OK Jaanu")
        XCTAssertNil(lib[1].lastPlayed)
        XCTAssertEqual(lib[1].album, "")
    }

    func testBrokenAndSingle() {
        XCTAssertTrue(t("1", "x", "y", cloud: "no longer available").broken)
        XCTAssertTrue(t("1", "x", "y", cloud: "error").broken)                         // Apple Music copy
        XCTAssertFalse(t("1", "x", "y", cloud: "error", cls: "file track").broken)     // your own file still plays
        XCTAssertFalse(t("1", "x", "y", cloud: "matched").broken)
        XCTAssertTrue(t("1", "x", "y", album: "Song - Single").isSingle)
        XCTAssertTrue(t("1", "x", "y", album: "Name - EP").isSingle)
        XCTAssertFalse(t("1", "x", "y", album: "Single Ladies").isSingle)
    }

    func testDuplicateGroupsClusterByArtistAndKeepTheBestFirst() {
        let lib = [
            t("single", "Midnight Static", "Juniper Coast", album: "Midnight Static - Single", plays: 40),
            t("album", "Midnight Static (Remastered)", "Juniper Coast", album: "Night Drives", plays: 3),
            t("live", "Midnight Static (Live)", "Juniper Coast", album: "Live"),          // different song
            t("cover", "Midnight Static", "Someone Else", album: "Covers"),               // different artist
            t("solo", "Ocean Drive", "Saltwater"),
        ]
        let groups = duplicateGroups(lib) { id in id == "album" ? 2 : 0 }
        XCTAssertEqual(groups.count, 1)
        XCTAssertEqual(groups[0].tracks.map(\.id), ["album", "single"])   // in 2 playlists beats more plays
        XCTAssertTrue(groups[0].singleOnAlbum)
    }

    func testVersionsAreNotCopies() {
        func len(_ x: LibTrack, _ d: Int) -> LibTrack { var x = x; x.duration = d; return x }
        let lib = [
            t("r1", "Midnight Static (Tide Remix)", "Juniper Coast"),
            t("r2", "Midnight Static (Harbour Remix)", "Juniper Coast"),
            t("l1", "Midnight Static (Live at the Roundhouse)", "Juniper Coast"),
            t("l2", "Midnight Static (Live) - Glasgow", "Juniper Coast"),
            t("alt", "Midnight Static - Alternate Version", "Juniper Coast"),
            t("ext", "Midnight Static (Extended Mix)", "Juniper Coast"),
            len(t("a", "Midnight Static", "Juniper Coast"), 214),
            len(t("b", "Midnight Static (feat. Saltwater) [Remastered 2019]", "Juniper Coast"), 215),
            len(t("edit", "Midnight Static", "Juniper Coast", album: "Radio Hits"), 182),   // a shorter edit, same title
        ]
        let g = duplicateGroups(lib) { _ in 0 }
        XCTAssertEqual(g.count, 1)
        XCTAssertEqual(Set(g[0].tracks.map(\.id)), ["a", "b"])
        XCTAssertNotEqual(copyKey("Song (Tide Remix)"), copyKey("Song (Harbour Remix)"))
        XCTAssertEqual(copyKey("Song (feat. X) - Remastered 2011"), copyKey("Song"))
        XCTAssertEqual(copyKey("Song (From “A Film”)"), copyKey("Song"))
        XCTAssertNotEqual(copyKey("Song (Without You)"), copyKey("Song"))
        XCTAssertNotEqual(copyKey("Song – Live"), copyKey("Song"))
    }

    @MainActor func testTidyMessages() {
        let err = "execution error: Couldn’t update “stoopid”: Music got an error: Can’t make some data into the expected type. (-1700) (9011)"
        XCTAssertEqual(Model.tidyErrorText(err),
                       "Couldn’t update “stoopid”: Music got an error: Can’t make some data into the expected type. (-1700). No songs were deleted from your library.")
        XCTAssertTrue(Model.tidyCountsOf("3\t2\t1\n") == (3, 1))
        XCTAssertTrue(Model.tidyCountsOf("3\t2") == (3, 0))   // older two-field answer
    }

    func testKeepPrefersPlayableThenAlbumThenPlays() {
        let lib = [
            t("broken", "Pasoori", "Ali Sethi", album: "Pasoori", plays: 99, cloud: "no longer available"),
            t("single", "Pasoori", "Ali Sethi & Shae Gill", album: "Pasoori - Single", plays: 5),
            t("album", "Pasoori", "Ali Sethi", album: "Coke Studio 14", plays: 1),
        ]
        let g = duplicateGroups(lib) { _ in 0 }
        XCTAssertEqual(g.first?.tracks.map(\.id), ["album", "single", "broken"])
    }

    func testAlbumBase() {
        XCTAssertEqual(albumBase("Night Drives (Deluxe Edition)"), "night drives")
        XCTAssertEqual(albumBase("Night Drives [Remastered 2011]"), "night drives")
        XCTAssertEqual(albumBase("Night Drives - Expanded Edition"), "night drives")
        XCTAssertEqual(albumBase("Night Drives (10th Anniversary) [Bonus Track Version]"), "night drives")
        // Not edition notes: these stay different albums.
        XCTAssertEqual(albumBase("Highway (Original Motion Picture Soundtrack)"), "highway (original motion picture soundtrack)")
        XCTAssertEqual(albumBase("Night Drives (Live)"), "night drives (live)")
    }

    func testSplitAlbums() {
        let lib = [
            t("1", "One", "Juniper Coast", album: "Night Drives", albumArtist: "Juniper Coast"),
            t("2", "Two", "Juniper Coast", album: "Night Drives", albumArtist: "Juniper Coast"),
            t("3", "Three", "Juniper Coast", album: "Night Drives (Deluxe)", albumArtist: "Juniper Coast"),
            t("4", "Four", "Juniper Coast", album: "Night Drives - Single", albumArtist: "Juniper Coast"),   // singles skipped
            t("5", "Five", "Saltwater", album: "Night Drives (Deluxe)", albumArtist: "Saltwater"),          // other artist
            t("6", "Six", "Juniper Coast", album: "Night Drives (Live)", albumArtist: "Juniper Coast"),     // a different album
        ]
        let s = splitAlbums(lib)
        XCTAssertEqual(s.count, 1)
        XCTAssertEqual(s[0].target, "Night Drives")
        XCTAssertEqual(s[0].toMove.map(\.id), ["3"])
    }

    func testPinFirst() {
        XCTAssertEqual(pinFirst(["a", "b", "c", "d"], pins: ["c", "gone", "a"]), ["c", "a", "b", "d"])
        XCTAssertEqual(pinFirst(["b", "d"], pins: ["c", "a"]), ["b", "d"])   // filtered list without pins
    }

    func testPlayContextAndResumeOffer() {
        let ctx = PlayContext("P1\tlate night drives\tuser playlist\t40\t12\tPaper Lanterns")
        XCTAssertEqual(ctx?.index, 12)
        XCTAssertEqual(ctx?.isPlaylist, true)
        XCTAssertNil(PlayContext(""))
        let album = PlayContext("\t\t\t\t3\tOcean Drive")     // an album from search: no playlist
        XCTAssertEqual(album?.isPlaylist, false)
        XCTAssertTrue(shouldOfferResume(from: ctx, to: album))
        XCTAssertFalse(shouldOfferResume(from: ctx, to: ctx))                                         // same playlist
        let last = PlayContext(playlistID: "P1", playlist: "x", cls: "user playlist", count: 40, index: 40, title: "t")
        XCTAssertFalse(shouldOfferResume(from: last, to: album))                                      // it had ended
        let radio = PlayContext(playlistID: "R", playlist: "Radio", cls: "radio tuner playlist", count: 0, index: 1, title: "t")
        XCTAssertFalse(shouldOfferResume(from: radio, to: album))                                     // not a playlist
    }

    func testComposerAndBareTitle() {
        XCTAssertEqual(composerNames("Max Martin, Oscar Holter & The Weeknd"), ["Max Martin", "Oscar Holter", "The Weeknd"])
        XCTAssertEqual(composerNames("A/B"), ["A", "B"])
        XCTAssertEqual(composerNames(""), [])
        XCTAssertEqual(bareTitle("Loca (feat. El Cata) - Remastered"), "Loca")
    }

    func testPickRecordingByTitleArtistAndLength() {
        let json: [String: Any] = ["recordings": [
            ["id": "cover", "title": "Paper Lanterns", "length": 192000.0, "artist-credit": [["name": "Someone"]]],
            ["id": "live", "title": "Paper Lanterns (Live)", "length": 192000.0, "artist-credit": [["name": "The Velvet Hours"]]],
            ["id": "long", "title": "Paper Lanterns", "length": 260000.0, "artist-credit": [["name": "The Velvet Hours"]]],
            ["id": "right", "title": "Paper Lanterns", "length": 193000.0, "artist-credit": [["name": "The Velvet Hours"]]],
        ]]
        XCTAssertEqual(pickRecording(json, title: "Paper Lanterns", artist: "The Velvet Hours", duration: 192), "right")
        XCTAssertNil(pickRecording(json, title: "Paper Lanterns", artist: "Nobody", duration: 192))
    }

    func testParseMBCredits() {
        let json: [String: Any] = ["relations": [
            ["type": "producer", "artist": ["name": "Roy Thomas Baker"]],
            ["type": "mix", "artist": ["name": "Elliot Scheiner"]],
            ["type": "instrument", "attributes": ["guitar"], "artist": ["name": "Brian May"]],
            ["type": "instrument", "attributes": ["guitar"], "artist": ["name": "Brian May"]],      // repeated
            ["type": "performance", "work": ["relations": [
                ["type": "composer", "artist": ["name": "Freddie Mercury"]],
                ["type": "lyricist", "artist": ["name": "Freddie Mercury"]],
            ]]],
        ]]
        let c = parseMBCredits(json)
        XCTAssertEqual(c.writers, ["Freddie Mercury"])
        XCTAssertEqual(c.producers, ["Roy Thomas Baker"])
        XCTAssertEqual(c.others, [Credits.Role(role: "Mixed by", names: ["Elliot Scheiner"]),
                                  Credits.Role(role: "Guitar", names: ["Brian May"])])
    }

    // MARK: - Window: artists and copies

    func testArtistNames() {
        XCTAssertEqual(artistNames("Daft Punk"), ["Daft Punk"])
        XCTAssertEqual(artistNames("Calvin Harris, Dua Lipa"), ["Calvin Harris", "Dua Lipa"])
        XCTAssertEqual(artistNames("Drake feat. Rihanna & Future"), ["Drake", "Rihanna", "Future"])
        XCTAssertEqual(artistNames("A.R. Rahman (ft. Shreya Ghoshal)"), ["A.R. Rahman", "Shreya Ghoshal"])
        // "&" in a main name is part of the name (duos), not a split.
        XCTAssertEqual(artistNames("Simon & Garfunkel"), ["Simon & Garfunkel"])
        XCTAssertEqual(artistNames("Dua Lipa, dua lipa"), ["Dua Lipa"])
    }

    func testLibraryArtists() {
        let lib = [t("1", "Zed", "Dua Lipa", album: "B"), t("2", "Alpha", "Calvin Harris, Dua Lipa", album: "A"),
                   t("3", "Song", "adele")]
        let g = libraryArtists(lib)
        XCTAssertEqual(g.map(\.name), ["adele", "Calvin Harris", "Dua Lipa"])
        XCTAssertEqual(g.last?.tracks.map(\.id), ["2", "1"])   // by album, then title
    }

    func testLibraryCopies() {
        let lib = [t("1", "Pasoori", "Ali Sethi", cloud: "no longer available"),
                   t("2", "Pasoori", "Ali Sethi & Shae Gill"), t("3", "Pasoori (Acoustic)", "Ali Sethi"),
                   t("4", "Other", "Ali Sethi")]
        XCTAssertEqual(libraryCopies(title: "Pasoori", artist: "Ali Sethi", in: lib).map(\.id), ["2", "1"])
    }
}
