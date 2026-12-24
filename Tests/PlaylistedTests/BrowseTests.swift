import XCTest
@testable import Playlisted

final class BrowseTests: XCTestCase {
    private func t(_ id: String, _ title: String, _ artist: String, album: String, albumArtist: String = "",
                   genre: String, year: Int, track: Int = 1, disc: Int = 1) -> LibTrack {
        var x = LibTrack(id: id, cls: "shared track", cloud: "subscription", plays: 0, lastPlayed: nil, added: nil,
                         title: title, artist: artist, album: album, albumArtist: albumArtist,
                         tkey: titleKey(title), akeys: artistKeys(artist))
        x.genre = genre; x.year = year; x.trackNo = track; x.discNo = disc
        return x
    }

    private lazy var lib = [
        t("1", "Ocean Drive", "Saltwater", album: "Coastlines", genre: "Electronic", year: 2021, track: 2),
        t("2", "Low Tide", "Saltwater", album: "Coastlines", genre: "Electronic", year: 2021, track: 1),
        t("3", "Night Swim", "Maple & Moth feat. Juniper Coast", album: "Small Rooms", albumArtist: "Maple & Moth", genre: "Folk", year: 2016, track: 6),
        t("4", "Sunday Reset", "Maple & Moth", album: "Small Rooms", albumArtist: "Maple & Moth", genre: "Folk", year: 2016, track: 4),
        t("5", "Static Bloom", "Juniper Coast", album: "Static Bloom", genre: "Indie Pop", year: 2019),
        t("6", "Greatest", "Saltwater", album: "Greatest Hits", genre: "Electronic", year: 1999),
        t("7", "Greatest", "Juniper Coast", album: "Greatest Hits", genre: "", year: 0),
    ]

    func testParsesGenreYearAndLength() {
        let lib = parseLibrary("L\tAAA\tshared track\tsubscription\t3\t\t\tOne\tX\tAlb\tX\ttrue\t4\t2\tJazz \t1959\t327")
        XCTAssertEqual(lib.count, 1)
        XCTAssertEqual(lib[0].genre, "Jazz")
        XCTAssertEqual(lib[0].year, 1959)
        XCTAssertEqual(lib[0].duration, 327)
        XCTAssertEqual(lib[0].trackNo, 4)
    }

    func testColumnsNarrowLeftToRight() {
        let r = browse(lib, BrowseFilter(genre: "electronic"))
        XCTAssertEqual(r.genres.map(\.name), ["Electronic", "Folk", "Indie Pop", "No genre"])
        XCTAssertEqual(r.artists.map(\.name), ["Saltwater"])
        XCTAssertEqual(Set(r.albums.map(\.name)), ["Coastlines", "Greatest Hits"])
        XCTAssertEqual(r.songs.count, 3)
    }

    func testAlbumArtistGroupsFeaturedSongs() {
        let r = browse(lib, BrowseFilter(genre: "folk"))
        XCTAssertEqual(r.artists.map(\.name), ["Maple & Moth"])
        XCTAssertEqual(r.artists[0].count, 2)
    }

    func testSameAlbumNameByTwoArtistsStaysApart() {
        let r = browse(lib, BrowseFilter())
        XCTAssertEqual(r.albums.filter { $0.name == "Greatest Hits" }.count, 2)
    }

    func testOneAlbumIsInTrackOrderAndArtistAlbumsByYear() {
        let r = browse(lib, BrowseFilter(artist: "saltwater", album: "saltwater|coastlines"))
        XCTAssertEqual(r.songs.map(\.title), ["Low Tide", "Ocean Drive"])
        XCTAssertEqual(r.albums.map(\.name), ["Greatest Hits", "Coastlines"])   // 1999 before 2021
        XCTAssertEqual(r.albums[1].detail, "2021")
    }

    func testStalePicksAreDropped() {
        // Saltwater isn't in Folk: the artist and album picks go, the genre stays.
        let r = browse(lib, BrowseFilter(genre: "folk", artist: "saltwater", album: "saltwater|coastlines"))
        XCTAssertEqual(r.filter, BrowseFilter(genre: "folk"))
        XCTAssertEqual(r.songs.count, 2)
    }

    func testSearchAndDecadeFilterEveryColumn() {
        var r = browse(lib, BrowseFilter(query: "tide"))
        XCTAssertEqual(r.genres.map(\.name), ["Electronic"])
        XCTAssertEqual(r.songs.map(\.id), ["2"])
        r = browse(lib, BrowseFilter(query: "maple swim"))
        XCTAssertEqual(r.songs.map(\.id), ["3"])
        r = browse(lib, BrowseFilter(decade: 2010))
        XCTAssertEqual(Set(r.songs.map(\.id)), ["3", "4", "5"])
        XCTAssertEqual(r.decades, [1990, 2010, 2020])
        r = browse(lib, BrowseFilter(decade: 1970))   // not in the library → All
        XCTAssertNil(r.filter.decade)
    }

    func testAlbumYearIsTheMostCommon() {
        let ts = [t("a", "A", "X", album: "R", genre: "", year: 1975), t("b", "B", "X", album: "R", genre: "", year: 1975),
                  t("c", "C", "X", album: "R", genre: "", year: 2011)]
        XCTAssertEqual(albumYear(ts), 1975)
        XCTAssertEqual(albumYear([]), 0)
    }
}
