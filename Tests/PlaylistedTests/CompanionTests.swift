import XCTest
@testable import Playlisted

/// The 1.11 features: shuffle with artists apart, repeats in a playlist, comparing playlists,
/// library counts, missing files, collections, editing and filling details, the saved index and
/// the change log. No Music needed.
final class CompanionTests: XCTestCase {
    private func t(_ id: String, _ title: String, _ artist: String, album: String = "Album", albumArtist: String = "",
                   cls: String = "shared track", cloud: String = "subscription", plays: Int = 0, onMac: Bool = false,
                   added: Date? = nil, year: Int = 0, genre: String = "", duration: Int = 200, track: Int = 0, favorited: Bool = false) -> LibTrack {
        var x = LibTrack(id: id, cls: cls, cloud: cloud, plays: plays, lastPlayed: nil, added: added,
                         title: title, artist: artist, album: album, albumArtist: albumArtist,
                         tkey: titleKey(title), akeys: artistKeys(artist))
        x.onMac = onMac; x.year = year; x.genre = genre; x.duration = duration; x.trackNo = track; x.discNo = 1; x.favorited = favorited
        return x
    }
    private func s(_ id: String, _ title: String, _ artist: String, _ playlist: String, duration: Double = 200) -> Song {
        Song(id: id, title: title, artist: artist, playlist: playlist, playlistID: "P-" + playlist,
             added: nil, tkey: titleKey(title), akeys: artistKeys(artist), duration: duration)
    }

    // MARK: Shuffle with artists apart

    private func band(_ artists: [String], songs: Int) -> [LibTrack] {
        artists.flatMap { a in (1...songs).map { i in t("\(a)\(i)", "\(a) song \(i)", a, album: "\(a) album \(i)") } }
    }

    func testSpreadKeepsArtistsApartWhenItCan() {
        let lib = band(["Juniper Coast", "Saltwater", "Maple & Moth", "The Velvet Hours"], songs: 5)
        for seed in 1...20 {
            var g = SeededRNG(seed: UInt64(seed))
            let order = spreadShuffleOrder(lib, artistGap: 3, albumGap: 0, using: &g)
            XCTAssertEqual(order.count, lib.count, "every song once")
            XCTAssertEqual(Set(order.map(\.id)), Set(lib.map(\.id)))
            XCTAssertEqual(artistClashes(order, gap: 3), 0, "seed \(seed): same artist within 3 songs")
        }
    }

    func testSpreadIsRandomButRepeatable() {
        let lib = band(["A", "B", "C"], songs: 4)
        func run(_ seed: UInt64) -> [String] { var g = SeededRNG(seed: seed); return spreadShuffleOrder(lib, using: &g).map(\.id) }
        XCTAssertEqual(run(7), run(7))
        XCTAssertNotEqual(run(7), run(8))
    }

    func testSpreadLeavesOutBrokenAndDuplicatesAndCopesWhenItCant() {
        var lib = band(["Solo"], songs: 4) + [t("X1", "Other", "Someone")]
        lib.append(lib[0])                                            // the same song twice
        lib.append(t("B1", "Gone", "Ghost", cloud: "no longer available"))
        var g = SeededRNG(seed: 3)
        let order = spreadShuffleOrder(lib, using: &g)
        XCTAssertEqual(order.count, 5, "broken and repeated songs are left out")
        XCTAssertFalse(order.contains { $0.id == "B1" })
        // One artist with 4 of 5 songs can't be spread: "Other" still goes somewhere in the middle.
        XCTAssertNotEqual(order.first?.id, "X1")
        XCTAssertNotEqual(order.last?.id, "X1")
    }

    func testFeaturedArtistsCountForSpacing() {
        XCTAssertEqual(spreadArtists(t("1", "x", "Maple & Moth feat. Juniper Coast")), ["maplemoth", "junipercoast"])
        let a = t("1", "x", "Juniper Coast"), b = t("2", "y", "Maple & Moth feat. Juniper Coast"), c = t("3", "z", "Saltwater")
        XCTAssertEqual(artistClashes([a, b, c]), 1)
        XCTAssertEqual(artistClashes([a, c, b]), 0)
    }

    // MARK: Repeats in a playlist

    func testRepeatsFindTheSameSongTwiceAndKeepTheFirst() {
        let songs = [s("A", "Sea Glass", "Saltwater", "gym"), s("B", "Low Tide", "Saltwater", "gym"),
                     s("A", "Sea Glass", "Saltwater", "gym"), s("C", "Sea Glass", "Saltwater", "gym"),   // another library copy
                     s("A", "Sea Glass", "Saltwater", "chill")]
        let r = playlistRepeats(songs)
        XCTAssertEqual(r.count, 1, "chill has it once")
        XCTAssertEqual(r[0].playlist, "gym")
        XCTAssertEqual(r[0].entries.map(\.position), [1, 3, 4])
        XCTAssertEqual(r[0].keep.position, 1)
        XCTAssertEqual(r[0].extras.count, 2)
        XCTAssertEqual(r[0].trackIDs, ["A", "C"])
    }

    func testVersionsAreNotRepeats() {
        let songs = [s("A", "Night Swim", "Maple & Moth", "p"), s("B", "Night Swim (Live)", "Maple & Moth", "p"),
                     s("C", "Night Swim (Tiësto Remix)", "Maple & Moth", "p"), s("D", "Night Swim (Other Remix)", "Maple & Moth", "p"),
                     s("E", "Night Swim", "Someone Else", "p"), s("F", "Night Swim", "Maple & Moth", "p", duration: 320),
                     s("G", "Night Swim (feat. Juniper Coast)", "Maple & Moth", "p")]
        let r = playlistRepeats(songs)
        XCTAssertEqual(r.count, 1)
        XCTAssertEqual(r[0].entries.map(\.song.id), ["A", "G"], "feat. doesn't make another recording; other lengths, artists and versions do")
    }

    func testRepeatsSkipSmartPlaylists() {
        let songs = [s("A", "x", "y", "Recently Played"), s("A", "x", "y", "Recently Played")]
        XCTAssertEqual(playlistRepeats(songs).count, 1)
        XCTAssertTrue(playlistRepeats(songs, skip: ["Recently Played"]).isEmpty)
    }

    // MARK: Compare

    func testComparePlaylists() {
        let a = [s("1", "Sea Glass", "Saltwater", "A"), s("2", "Low Tide", "Saltwater", "A"), s("2", "Low Tide", "Saltwater", "A"),
                 s("3", "Night Swim (Live)", "Maple & Moth", "A")]
        let b = [s("9", "Sea Glass", "Saltwater", "B"), s("4", "Night Swim", "Maple & Moth", "B"), s("5", "Velvet Morning", "The Velvet Hours", "B")]
        let c = comparePlaylists(a, b)
        XCTAssertEqual(c.both.map(\.id), ["1"], "same title and artist count as the same song, whatever copy")
        XCTAssertEqual(c.onlyA.map(\.id), ["2", "3"], "listed once; a live version isn't the studio one")
        XCTAssertEqual(c.onlyB.map(\.id), ["4", "5"])
        XCTAssertEqual(comparePlaylists([], b).onlyB.count, 3)
    }

    func testAddCounts() {
        XCTAssertTrue(addCountsOf("3\t1\n") == (3, 1))
        XCTAssertTrue(addCountsOf("2") == (2, 0))
        XCTAssertTrue(addCountsOf("") == (0, 0))
    }

    // MARK: At a glance

    func testLibraryStatsAndSummary() {
        let lib = [t("1", "a", "Saltwater", album: "Coastlines", plays: 3, onMac: true, year: 2021, genre: "Electronic", duration: 3600, favorited: true),
                   t("2", "b", "Saltwater feat. Juniper Coast", album: "Coastlines", duration: 3600),
                   t("3", "c", "Me", album: "", cls: "file track", cloud: "uploaded", plays: 1, onMac: true, duration: 1800),
                   t("4", "d", "Me", album: "Demos", cls: "file track", cloud: "ineligible", duration: 1800),
                   t("5", "e", "Old", album: "Gone", cloud: "no longer available", duration: 0),
                   t("6", "f", "Store", album: "Bought", cloud: "purchased", plays: 2, year: 1999, genre: "Pop", duration: 7200)]
        let st = libraryStats(lib)
        XCTAssertEqual(st.songs, 6)
        XCTAssertEqual(st.albums, 4, "Coastlines, Demos, Gone, Bought; no album doesn't count")
        XCTAssertEqual(st.artists, 4, "Saltwater (featured songs under the main artist), Me, Old, Store")
        XCTAssertEqual(st.seconds, 18000)
        XCTAssertEqual(st.appleMusic, 2)
        XCTAssertEqual(st.purchased, 1)
        XCTAssertEqual(st.ownFiles, 2)
        XCTAssertEqual(st.onMac, 2)
        XCTAssertEqual(st.favourites, 1)
        XCTAssertEqual(st.neverPlayed, 2, "song 2 and 4; the broken one doesn't count")
        XCTAssertEqual(st.noYear, 4)
        XCTAssertEqual(st.noGenre, 4)
        XCTAssertEqual(st.broken, 1)
        XCTAssertEqual(st.fileMissing, 1, "the ineligible file that isn't on this Mac")
        XCTAssertEqual(librarySummary(st), "6 songs · 5 hr · 4 artists · 4 albums")
    }

    func testSpans() {
        XCTAssertEqual(fmtSpan(0), "0 min")
        XCTAssertEqual(fmtSpan(42 * 60), "42 min")
        XCTAssertEqual(fmtSpan(14 * 3600 + 600), "14 hr")
        XCTAssertEqual(fmtSpan(Int(5.6 * 86400)), "5.6 days")
    }

    // MARK: Missing files

    func testFileMissingOnlyForOwnFilesNotInICloud() {
        XCTAssertTrue(t("1", "x", "y", cls: "file track", cloud: "ineligible").fileMissing)
        XCTAssertTrue(t("1", "x", "y", cls: "file track", cloud: "error").fileMissing)
        XCTAssertFalse(t("1", "x", "y", cls: "file track", cloud: "ineligible", onMac: true).fileMissing, "the file is there")
        XCTAssertFalse(t("1", "x", "y", cls: "file track", cloud: "matched").fileMissing, "in iCloud: Music downloads it again")
        XCTAssertFalse(t("1", "x", "y", cls: "shared track", cloud: "subscription").fileMissing)
    }

    func testRelinkCandidates() {
        let paths = ["/Music/Saltwater/Coastlines/03 Low Tide.m4a", "/Music/Other/Low Tide.mp3", "/Music/Low Tide (cover art).jpg",
                     "/Music/Saltwater/Coastlines/04 Sea Glass.m4a", "/Downloads/low_tide-final.MP3"]
        let c = relinkCandidates(title: "Low Tide", artist: "Saltwater", paths: paths)
        XCTAssertEqual(c.first, "/Music/Saltwater/Coastlines/03 Low Tide.m4a", "the artist's folder wins")
        XCTAssertFalse(c.contains("/Music/Low Tide (cover art).jpg"), "only audio files")
        XCTAssertFalse(c.contains { $0.contains("Sea Glass") })
        XCTAssertEqual(Set(c), ["/Music/Saltwater/Coastlines/03 Low Tide.m4a", "/Music/Other/Low Tide.mp3", "/Downloads/low_tide-final.MP3"])
        XCTAssertEqual(bestRelink(title: "Low Tide", artist: "Saltwater", paths: paths), "/Music/Saltwater/Coastlines/03 Low Tide.m4a")
        XCTAssertNil(bestRelink(title: "Low Tide", artist: "Saltwater", paths: ["/a/Low Tide.mp3", "/b/Low Tide.m4a"]), "a tie: the user picks")
        XCTAssertTrue(relinkCandidates(title: "x", artist: "", paths: ["/x.mp3"]).isEmpty, "too short to match")
        XCTAssertEqual(relinkCandidates(title: "Night Swim (Live)", artist: "", paths: ["/a/Night Swim.mp3", "/a/Night Swim (Live).mp3"]).first,
                       "/a/Night Swim (Live).mp3", "the whole title beats the bare one")
    }

    func testAudioFilesUnderAFolder() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("playlisted-files-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir.appendingPathComponent("Artist/Album"), withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        for f in ["Artist/Album/01 One.m4a", "Artist/Album/cover.jpg", "Two.MP3", ".hidden.mp3"] {
            try Data().write(to: dir.appendingPathComponent(f))
        }
        let found = audioFiles(under: dir).map { URL(fileURLWithPath: $0).lastPathComponent }.sorted()
        XCTAssertEqual(found, ["01 One.m4a", "Two.MP3"])
    }

    // MARK: Collections

    func testVersionTagsAndLiveAlbums() {
        XCTAssertEqual(versionTags("Night Swim (Live at the Roundhouse)"), ["live"])
        XCTAssertEqual(versionTags("Night Swim - Acoustic Remix"), ["acoustic", "remix"])
        XCTAssertEqual(versionTags("Night Swim"), [])
        XCTAssertTrue(isLiveAlbum("Live at the Roundhouse"))
        XCTAssertTrue(isLiveAlbum("Small Rooms (Live)"))
        XCTAssertTrue(isLiveAlbum("MTV Unplugged"))
        XCTAssertFalse(isLiveAlbum("Live Laugh Love Forever"))
        XCTAssertFalse(isLiveAlbum("Coastlines"))
    }

    func testCollections() {
        let now = Date()
        let lib = [t("1", "Night Swim (Live)", "Maple & Moth", plays: 4),
                   t("2", "Paper Lanterns", "The Velvet Hours", album: "Live at the Roundhouse", plays: 1),
                   t("3", "Sea Glass (Tiësto Remix)", "Saltwater", plays: 0, added: now.addingTimeInterval(-86400 * 400)),
                   t("4", "Low Tide (Slowed + Reverb)", "Saltwater", plays: 0, added: now.addingTimeInterval(-86400 * 2), favorited: true),
                   t("5", "Sunday Reset (Unplugged)", "Maple & Moth", plays: 2, added: now.addingTimeInterval(-86400 * 10)),
                   t("6", "Velvet Morning", "The Velvet Hours", cloud: "no longer available", plays: 0)]
        XCTAssertEqual(collectionTracks(.live, lib, now: now).map(\.id).sorted(), ["1", "2"], "live title or live album")
        XCTAssertEqual(collectionTracks(.acoustic, lib, now: now).map(\.id), ["5"])
        XCTAssertEqual(collectionTracks(.remixes, lib, now: now).map(\.id), ["3"])
        XCTAssertEqual(collectionTracks(.spedSlowed, lib, now: now).map(\.id), ["4"])
        XCTAssertEqual(collectionTracks(.loved, lib, now: now).map(\.id), ["4"])
        XCTAssertEqual(collectionTracks(.recent, lib, now: now).map(\.id), ["4", "5"], "last 30 days, newest first")
        XCTAssertEqual(collectionTracks(.neverPlayed, lib, now: now).map(\.id), ["3", "4"], "oldest first, broken left out")
    }

    func testRandomAlbumPlaysAWholeAlbumInOrder() {
        let lib = [t("1", "Sea Glass", "Saltwater", album: "Coastlines", track: 3), t("2", "Low Tide", "Saltwater", album: "Coastlines", track: 1),
                   t("3", "Ocean Drive", "Saltwater", album: "Coastlines", track: 2), t("4", "Night Swim", "Maple & Moth", album: "Small Rooms", track: 1),
                   t("5", "Loose", "Nobody", album: "")]
        var g = SeededRNG(seed: 1)
        let picked = randomAlbum(from: [lib[0], lib[4]], library: lib, using: &g)
        XCTAssertEqual(picked?.map(\.id), ["2", "3", "1"], "the whole album, in track order; songs with no album aren't albums")
        var g2 = SeededRNG(seed: 1)
        XCTAssertNil(randomAlbum(from: [lib[4]], library: lib, using: &g2))
    }

    // MARK: Editing details

    func testEditChanges() {
        let song = t("1", "Night Swim", "Maple & Moth", album: "Small Rooms", year: 2016, genre: "Folk")
        var e = TrackEdit(song)
        XCTAssertTrue(editChanges(song, e).isEmpty, "nothing changed")
        e.title = "  Night Swim (Live)  "
        e.genre = "Folk"
        e.year = "abc"
        XCTAssertEqual(editChanges(song, e), [FieldChange(field: .title, value: "Night Swim (Live)")], "trimmed; a bad year is ignored")
        e.title = "   "
        e.year = ""
        e.albumArtist = "Maple & Moth"
        XCTAssertEqual(editChanges(song, e), [FieldChange(field: .albumArtist, value: "Maple & Moth"), FieldChange(field: .year, value: "0")],
                       "a song can't lose its title; an empty year clears it")
        e.year = "1890"
        XCTAssertEqual(editChanges(song, e).last, FieldChange(field: .year, value: "1890"))
    }

    func testUndoPutsBackTheOldValues() {
        let song = t("1", "Night Swim", "Maple & Moth", album: "Small Rooms", year: 0, genre: "")
        let undo = undoChanges(song, [FieldChange(field: .year, value: "2016"), FieldChange(field: .genre, value: "Folk"), FieldChange(field: .album, value: "X")])
        XCTAssertEqual(undo, [FieldChange(field: .year, value: "0"), FieldChange(field: .genre, value: ""), FieldChange(field: .album, value: "Small Rooms")])
        XCTAssertEqual(TrackField.title.property, "name")
        XCTAssertEqual(TrackField.albumArtist.property, "album artist")
    }

    func testPickITunesDetails() {
        let results: [[String: Any]] = [
            ["trackName": "Night Swim (Live)", "artistName": "Maple & Moth", "collectionName": "Small Rooms", "releaseDate": "2018-01-01T08:00:00Z", "primaryGenreName": "Rock"],
            ["trackName": "Night Swim", "artistName": "Someone Else", "collectionName": "Small Rooms", "releaseDate": "2001-01-01T08:00:00Z", "primaryGenreName": "Jazz"],
            ["trackName": "Night Swim", "artistName": "Maple & Moth", "collectionName": "Night Swim - Single", "releaseDate": "2015-05-01T08:00:00Z",
             "primaryGenreName": "Singer/Songwriter", "artworkUrl100": "https://x.example/a/100x100bb.jpg"],
            ["trackName": "Night Swim", "artistName": "Maple & Moth", "collectionName": "Small Rooms (Deluxe Edition)", "releaseDate": "2016-03-04T08:00:00Z",
             "primaryGenreName": "Folk", "artworkUrl100": "https://x.example/b/100x100bb.jpg"],
        ]
        let d = pickITunesDetails(results, title: "Night Swim", artist: "Maple & Moth", album: "Small Rooms")
        XCTAssertEqual(d, FoundDetails(year: 2016, genre: "Folk", artworkURL: URL(string: "https://x.example/b/1000x1000bb.jpg")),
                       "same song, same album (any edition); not the live one or another artist's")
        XCTAssertEqual(pickITunesDetails(results, title: "Night Swim", artist: "Maple & Moth", album: "Elsewhere")?.year, 2015, "else the first right song")
        XCTAssertNil(pickITunesDetails(results, title: "Sea Glass", artist: "Saltwater", album: ""))
    }

    func testFillBlanksNeverReplacesYourValues() {
        let found = FoundDetails(year: 2016, genre: "Folk", artworkURL: nil)
        XCTAssertEqual(fillBlanks(t("1", "a", "b"), found), [FieldChange(field: .year, value: "2016"), FieldChange(field: .genre, value: "Folk")])
        XCTAssertEqual(fillBlanks(t("1", "a", "b", year: 1999), found), [FieldChange(field: .genre, value: "Folk")])
        XCTAssertTrue(fillBlanks(t("1", "a", "b", year: 1999, genre: "Pop"), found).isEmpty)
        XCTAssertTrue(fillBlanks(t("1", "a", "b"), FoundDetails()).isEmpty)
    }

    // MARK: The index on disk

    private func snapshot() -> IndexSnapshot {
        var snap = IndexSnapshot()
        snap.songs = [s("A", "Sea Glass", "Saltwater", "gym"), s("A", "Sea Glass", "Saltwater", "gym")]
        snap.library = [t("A", "Sea Glass", "Saltwater", album: "Coastlines", onMac: true, year: 2021, genre: "Electronic", favorited: true)]
        snap.playlists = ["gym"]
        snap.smart = ["Favourite Songs"]
        snap.folders = [PlaylistFolder(id: "F", name: "Workout", parentID: "")]
        snap.playlistFolder = ["gym": "F"]
        snap.playlistIDs = ["gym": "P-gym"]
        snap.playlistDuration = ["gym": 400]
        snap.uniqueCount = 1
        snap.signature = "sig"
        return snap
    }

    func testSnapshotRoundTrip() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("playlisted-\(UUID().uuidString)/index.json")
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let snap = snapshot()
        try saveSnapshot(snap, to: url)
        XCTAssertEqual(loadSnapshot(from: url), snap)
        // Another version, or a damaged file, is ignored.
        var old = snap
        old.version = 0
        try saveSnapshot(old, to: url)
        XCTAssertNil(loadSnapshot(from: url))
        try Data("{".utf8).write(to: url)
        XCTAssertNil(loadSnapshot(from: url))
        XCTAssertNil(loadSnapshot(from: url.appendingPathExtension("missing")))
    }

    @MainActor func testModelRestoresTheSavedIndex() throws {
        let saved = Model.indexURL
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("playlisted-\(UUID().uuidString)/index.json")
        Model.indexURL = url
        defer { Model.indexURL = saved; try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        try saveSnapshot(snapshot(), to: url)

        let m = Model()
        m.restoreIndex()
        XCTAssertEqual(m.allPlaylists, ["gym"])
        XCTAssertEqual(m.library.map(\.id), ["A"])
        XCTAssertEqual(m.byID["A"]?.count, 2)
        XCTAssertEqual(m.smartPlaylists, ["Favourite Songs"])
        XCTAssertEqual(m.playlistFolder["gym"], "F")
        XCTAssertEqual(m.playlistDuration["gym"], 400)
        XCTAssertEqual(m.lastSignature, "sig")
        XCTAssertNotNil(m.lastFullScan)
        XCTAssertEqual(m.stats.songs, 1, "counts are worked out from the restored library")
        XCTAssertEqual(m.repeats.count, 1, "and so are repeats")
        XCTAssertEqual(m.makeSnapshot().songs, snapshot().songs)

        // Once Music has been read, a saved index never replaces it.
        let m2 = Model()
        m2.setLibrary([t("Z", "Other", "Someone")])
        m2.restoreIndex()
        XCTAssertEqual(m2.library.map(\.id), ["Z"])
    }

    // MARK: Change log

    func testChangeLinesMergeYoursAndMusics() {
        let mine = [ChangeRecord(id: "1", text: "Kept one copy of “Sea Glass”", when: Date(timeIntervalSince1970: 300)),
                    ChangeRecord(id: "2", text: "Merged into “Coastlines”", when: Date(timeIntervalSince1970: 100))]
        let music = [AlbumChange(id: "T", title: "Low Tide", artist: "Saltwater", from: "Coastlines", to: "Coastlines (Deluxe)", when: Date(timeIntervalSince1970: 200))]
        let lines = changeLines(mine: mine, music: music)
        XCTAssertEqual(lines.map(\.id), ["1", "music-T", "2"], "newest first")
        XCTAssertEqual(lines.map(\.byMusic), [false, true, false])
        XCTAssertEqual(lines[1].text, "“Low Tide” moved from “Coastlines” to “Coastlines (Deluxe)”")
    }

    @MainActor func testModelWorksOutCountsAndRepeatsWhenRead() {
        let m = Model()
        m.setLibrary([t("A", "a", "x", cloud: "no longer available"), t("B", "b", "y")])
        XCTAssertEqual(m.stats.songs, 2)
        XCTAssertEqual(m.stats.broken, 1)
        m.smartPlaylists = ["Smart"]
        m.index([s("A", "a", "x", "gym"), s("A", "a", "x", "gym"), s("B", "b", "y", "Smart"), s("B", "b", "y", "Smart")])
        XCTAssertEqual(m.repeats.map(\.playlist), ["gym"], "smart playlists are left out")
    }

    func testSectionsAreNumberedInSidebarOrder() {
        XCTAssertEqual(WindowSection.overview.kicker, "Tidy up · 01")
        XCTAssertEqual(WindowSection.changed.kicker, "Tidy up · 08")
        XCTAssertEqual(WindowSection.artists.kicker, "Browse · 09")
        XCTAssertEqual(WindowSection.history.kicker, "Browse · 15")
        XCTAssertEqual(WindowSection.settings.kicker, "Settings · 16")
        XCTAssertEqual(Set(WindowSection.allCases.map(\.title)).count, WindowSection.allCases.count, "every page has its own name")
        XCTAssertEqual(tourSections.map(\.s), WindowSection.allCases, "the tour shows every page, in order")
    }

    func testHelperPlaylistsAreKnown() {
        XCTAssertTrue(helperPlaylistNames.contains(albumShuffleName))
        XCTAssertTrue(helperPlaylistNames.contains(spreadShuffleName))
        XCTAssertEqual(albumShuffleScript(trackIDs: ["A"]), helperPlaylistScript(trackIDs: ["A"], name: albumShuffleName, note: albumShuffleNote))
    }
}
