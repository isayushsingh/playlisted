import XCTest
@testable import Playlisted

/// The second batch of Reddit ideas: scan extras, shuffle by album, on this Mac, removed songs,
/// album changes, the skip list. No Music needed.
final class MoreFeatureTests: XCTestCase {
    private func t(_ id: String, _ title: String, _ artist: String, album: String = "Album", albumArtist: String = "",
                   disc: Int = 1, track: Int = 0, onMac: Bool = false, cloud: String = "subscription") -> LibTrack {
        var x = LibTrack(id: id, cls: "shared track", cloud: cloud, plays: 0, lastPlayed: nil, added: nil,
                         title: title, artist: artist, album: album, albumArtist: albumArtist,
                         tkey: titleKey(title), akeys: artistKeys(artist))
        x.discNo = disc; x.trackNo = track; x.onMac = onMac
        return x
    }
    private func s(_ id: String, _ title: String, _ artist: String, _ playlist: String) -> Song {
        Song(id: id, title: title, artist: artist, playlist: playlist, playlistID: "P-" + playlist,
             added: nil, tkey: titleKey(title), akeys: artistKeys(artist))
    }

    func testParseScanExtras() {
        let out = """
        D\tBBB
        L\tAAA\tshared track\tsubscription\t3\t\t\tOne\tX\tAlb\tX\ttrue\t4\t2
        L\tBBB\tfile track\tuploaded\t0\t\t\tTwo\tY\t\t\tfalse\t0\t0
        L\tCCC\tshared track\tsubscription\t0\t\t\tOld\tZ\tA\tZ
        """
        let lib = parseLibrary(out)
        XCTAssertEqual(lib.map(\.id), ["AAA", "BBB", "CCC"])
        XCTAssertTrue(lib[0].favorited)
        XCTAssertEqual(lib[0].trackNo, 4)
        XCTAssertEqual(lib[0].discNo, 2)
        XCTAssertFalse(lib[0].onMac)
        XCTAssertTrue(lib[1].onMac)
        XCTAssertFalse(lib[1].favorited)
        XCTAssertFalse(lib[2].favorited)   // the old 11-field format still parses
    }

    func testAlbumShuffleKeepsAlbumsTogetherInTrackOrder() {
        let lib = [t("a2", "A2", "X", album: "A", track: 2), t("b1", "B1", "Y", album: "B", track: 1),
                   t("a1", "A1", "X", album: "A", track: 1), t("a3", "A3", "X", album: "A", disc: 2, track: 1),
                   t("b2", "B2", "Y", album: "B", track: 2), t("bad", "Bad", "Y", album: "B", track: 3, cloud: "no longer available"),
                   t("c1", "C1", "Z", album: "C", track: 1)]
        for seed in 1...20 {
            var g = SeededRNG(seed: UInt64(seed))
            let ids = albumShuffleOrder(lib, using: &g).map(\.id)
            XCTAssertEqual(ids.count, 6)                     // the broken song is left out
            XCTAssertFalse(ids.contains("bad"))
            let a = ids.firstIndex(of: "a1")!
            XCTAssertEqual(Array(ids[a..<a + 3]), ["a1", "a2", "a3"])   // disc 2 after disc 1
            let b = ids.firstIndex(of: "b1")!
            XCTAssertEqual(ids[b + 1], "b2")
        }
        var g = SeededRNG(seed: 7)
        XCTAssertEqual(Set(albumShuffleOrder(lib, maxAlbums: 1, using: &g).map { $0.album }).count, 1)
        // Different seeds give different album orders.
        let orders = Set((1...20).map { seed -> String in
            var g = SeededRNG(seed: UInt64(seed)); return albumShuffleOrder(lib, using: &g).map(\.album).joined()
        })
        XCTAssertGreaterThan(orders.count, 1)
    }

    func testCompilationAlbumUsesAlbumArtist() {
        let a = t("1", "x", "Artist 1", album: "Hits", albumArtist: "Various Artists")
        let b = t("2", "y", "Artist 2", album: "Hits", albumArtist: "Various Artists")
        XCTAssertEqual(albumKey(a), albumKey(b))
        XCTAssertNotEqual(albumKey(t("3", "z", "Q", album: "")), albumKey(t("4", "w", "Q", album: "")))
    }

    func testLocalAlbumsAndPlaylists() {
        let lib = [t("1", "a", "X", album: "Full", onMac: true), t("2", "b", "X", album: "Full", onMac: true),
                   t("3", "c", "Y", album: "Half", onMac: true), t("4", "d", "Y", album: "Half"),
                   t("5", "e", "Z", album: "None")]
        let al = localAlbums(lib)
        XCTAssertEqual(al.map(\.name), ["Full", "Half"])
        XCTAssertTrue(al[0].complete)
        XCTAssertEqual(al[1].local, 1)
        XCTAssertEqual(al[1].total, 2)
        let c = localPlaylistCounts([s("1", "a", "X", "gym"), s("4", "d", "Y", "gym"), s("2", "b", "X", "run")], onMac: ["1", "2"])
        XCTAssertEqual(c["gym"]?.local, 1)
        XCTAssertEqual(c["gym"]?.total, 2)
        XCTAssertEqual(c["run"]?.local, 1)
    }

    func testDetectRemoved() {
        let oldLib = [t("1", "Gone", "X"), t("2", "Stays", "Y"), t("3", "Kept copy", "Z"), t("4", "Old single", "Z")]
        let old = [s("1", "Gone", "X", "gym"), s("1", "Gone", "X", "run"), s("2", "Stays", "Y", "gym"),
                   s("4", "Old single", "Z", "gym"), s("9", "In deleted list", "Q", "deleted")]
        // "Old single" was replaced by another copy of the same song (Keep one) → not removed.
        let newLib = [t("2", "Stays", "Y"), t("5", "Old single", "Z")]
        let new = [s("2", "Stays", "Y", "gym"), s("5", "Old single", "Z", "gym")]
        let r = detectRemoved(old: old, new: new, oldLibrary: oldLib, newLibrary: newLib, playlists: ["gym", "run"])
        XCTAssertEqual(r.map(\.id), ["1"])
        XCTAssertEqual(r.first?.playlists, ["gym", "run"])
        // An empty scan never counts as everything removed.
        XCTAssertTrue(detectRemoved(old: old, new: [], oldLibrary: oldLib, newLibrary: newLib, playlists: ["gym"]).isEmpty)
        XCTAssertTrue(detectRemoved(old: old, new: new, oldLibrary: [], newLibrary: newLib, playlists: ["gym"]).isEmpty)
        // Matching what's playing.
        let log = [RemovedSong(id: "1", title: "Gone", artist: "Saltwater", album: "", playlists: ["gym"], when: Date())]
        XCTAssertEqual(removedMatch(title: "Gone (feat. Juniper)", artist: "Saltwater & Juniper", in: log)?.id, "1")
        XCTAssertNil(removedMatch(title: "Gone (Live)", artist: "Saltwater", in: log))
        XCTAssertNil(removedMatch(title: "Gone", artist: "Someone Else", in: log))
    }

    func testAlbumChangesAndLog() {
        let snap = ["1": "Album", "2": "Other"]
        let ch = detectAlbumChanges(snapshot: snap, tracks: [t("1", "a", "X", album: "Album (Deluxe)"), t("2", "b", "Y", album: "Other"),
                                                             t("3", "new", "Z", album: "New")])
        XCTAssertEqual(ch.map(\.id), ["1"])
        XCTAssertEqual(ch.first?.from, "Album")
        XCTAssertEqual(ch.first?.to, "Album (Deluxe)")
        XCTAssertTrue(detectAlbumChanges(snapshot: [:], tracks: [t("1", "a", "X")]).isEmpty)   // first run only seeds
        let log = mergeLog([AlbumChange(id: "1", title: "", artist: "", from: "a", to: "b", when: Date()),
                            AlbumChange(id: "2", title: "", artist: "", from: "a", to: "b", when: Date())], adding: ch, limit: 2)
        XCTAssertEqual(log.map(\.id), ["1", "2"])
        XCTAssertEqual(log[0].to, "Album (Deluxe)")
    }

    func testSkipReason() {
        let rules = SkipRules(artists: ["Morgan Wallen"], genres: ["Country"])
        XCTAssertEqual(skipReason(artist: "Morgan Wallen", genre: "Pop", rules: rules), "Morgan Wallen")
        XCTAssertEqual(skipReason(artist: "Post Malone feat. Morgan Wallen", genre: "Pop", rules: rules), "Morgan Wallen")
        XCTAssertEqual(skipReason(artist: "Someone", genre: "country", rules: rules), "Country")
        XCTAssertNil(skipReason(artist: "Someone", genre: "Country Pop", rules: rules))
        XCTAssertNil(skipReason(artist: "Morgan", genre: "", rules: rules))
        XCTAssertTrue(SkipRules().isEmpty)
    }
}

/// Deterministic generator for shuffle tests (SplitMix64).
struct SeededRNG: RandomNumberGenerator {
    var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
}
