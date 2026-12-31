//
//  IntegrationTests.swift
//  Checks against the real system, without touching the user's music:
//   - every AppleScript the app sends compiles against Music's dictionary (osacompile);
//   - the app bundle settings that have bitten before (Info.plist, the icon package).
//  LiveMusicTests read from the real Music app, read-only, and only run when asked:
//   PLAYLISTED_LIVE_TESTS=1 swift test --filter LiveMusicTests
//

import XCTest
@testable import Playlisted

private let repo = URL(fileURLWithPath: #filePath)
    .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

final class AppleScriptCompileTests: XCTestCase {
    /// Compiles without running; fails with osacompile's message on a syntax or terminology error.
    private func assertCompiles(_ source: String, _ name: String, file: StaticString = #filePath, line: UInt = #line) throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("playlisted-osa-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let src = dir.appendingPathComponent("s.applescript")
        try source.write(to: src, atomically: true, encoding: .utf8)
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/osacompile")
        p.arguments = ["-o", dir.appendingPathComponent("s.scpt").path, src.path]
        let err = Pipe()
        p.standardError = err
        try p.run()
        p.waitUntilExit()
        let msg = String(data: err.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
        XCTAssertEqual(p.terminationStatus, 0, "\(name) doesn't compile: \(msg)", file: file, line: line)
    }

    func testLibraryScript() throws {
        try assertCompiles(libraryScript(), "libraryScript")
        try assertCompiles(libraryScript(includeSmart: true), "libraryScript (smart)")
    }
    /// Background scripts must never start Music (it came back after the owner quit it, 24 Dec 2026).
    func testBackgroundScriptsOnlyRunWhileMusicIsOpen() throws {
        for (name, src) in [("libraryScript", libraryScript()), ("libraryTracksScript", libraryTracksScript),
                            ("signature", playlistsSignatureScript), ("inLibrary", inLibraryScript(title: "A", artist: "B", id: "C"))] {
            let wrapped = onlyIfMusicRunning(src)
            XCTAssertTrue(wrapped.hasPrefix("if application id \"com.apple.Music\" is running then"), name)
            try assertCompiles(wrapped, name + " (guarded)")
        }
        // Not about Music, or has handlers (can't sit inside an if): left as is.
        XCTAssertEqual(onlyIfMusicRunning("return 1"), "return 1")
        let handler = "on f()\nreturn 1\nend f\ntell application \"Music\" to f()"
        XCTAssertEqual(onlyIfMusicRunning(handler), handler)
    }

    func testFavoriteScript() throws {
        try assertCompiles(favoriteScript(title: "It’s \"x\"", artist: "A & B", id: "AAA", on: true), "favoriteScript on")
        try assertCompiles(favoriteScript(title: "x", artist: "y", id: nil, on: false), "favoriteScript off")
        XCTAssertTrue(parseInLibrary("1\ttrue") == (true, true))
        XCTAssertTrue(parseInLibrary("1\tfalse") == (true, false))
        XCTAssertTrue(parseInLibrary("0") == (false, false))
        XCTAssertTrue(parseInLibrary("") == (false, false))
    }

    func testSignatureScript() throws { try assertCompiles(playlistsSignatureScript, "playlistsSignatureScript") }

    func testLibraryToolScripts() throws {
        let odd = "Don't \"Stop\" \\ me"
        try assertCompiles(libraryTracksScript, "libraryTracksScript")
        try assertCompiles(keepOneScript(keep: "AAA", others: ["BBB", "CCC"]), "keepOneScript")
        try assertCompiles(replaceBrokenScript(expected: odd, broken: ["AAA"]), "replaceBrokenScript")
        try assertCompiles(mergeAlbumScript(trackIDs: ["AAA", "BBB"], album: odd), "mergeAlbumScript")
        try assertCompiles(playPlaylistScript("Ayush’s \"mix\""), "playPlaylistScript")
        try assertCompiles(playLibrarySongScript(title: odd, artist: "A & B"), "playLibrarySongScript")
        try assertCompiles(revealCurrentScript, "revealCurrentScript")
        try assertCompiles(playContextScript, "playContextScript")
        try assertCompiles(resumeScript(playlistID: "0123ABCD", index: 12, title: odd), "resumeScript")
        try assertCompiles(addLibraryTrackScript(trackID: "AAA", playlist: "Ayush’s \"mix\" \\ x"), "addLibraryTrackScript")
        try assertCompiles(revealTrackScript(trackID: "AAA"), "revealTrackScript")
        try assertCompiles(artBatchScript([("AAA", "/tmp/it's \"a\".raw")]), "artBatchScript")
        try assertCompiles(newGroupScript(name: odd, playlistID: "AAA"), "newGroupScript")
        try assertCompiles(moveToGroupScript(playlistID: "AAA", folderID: "BBB"), "moveToGroupScript")
        try assertCompiles(playGroupScript(folderID: "BBB", shuffle: true), "playGroupScript")
        try assertCompiles(revealPlaylistScript(id: "BBB"), "revealPlaylistScript")
        try assertCompiles(albumShuffleScript(trackIDs: ["AAA", "BBB"]), "albumShuffleScript")
        try assertCompiles(albumShuffleScript(trackIDs: [], name: odd, play: false), "albumShuffleScript (empty)")
    }
    func testNextTrackScript() throws { try assertCompiles(nextTrackScript, "nextTrackScript") }

    /// The 1.11 scripts, with awkward names and every kind of field.
    func testCompanionScripts() throws {
        let odd = "Don't \"Stop\" \\ me"
        try assertCompiles(helperPlaylistScript(trackIDs: ["AAA", "BBB"], name: spreadShuffleName, note: spreadShuffleNote), "helperPlaylistScript")
        try assertCompiles(helperPlaylistScript(trackIDs: [], name: odd, note: odd, play: false), "helperPlaylistScript (empty)")
        try assertCompiles(addTracksScript(trackIDs: ["AAA", "BBB"], playlistID: "0123ABCD", playlistName: "Ayush’s \"mix\""), "addTracksScript")
        try assertCompiles(addTracksScript(trackIDs: [], playlistID: "", playlistName: odd), "addTracksScript (no id)")
        try assertCompiles(relinkScript(trackID: "AAA", path: "/Users/x/Music/it's \"a\" song.m4a"), "relinkScript")
        let every = TrackField.allCases.map { FieldChange(field: $0, value: $0 == .year ? "2016" : odd) }
        try assertCompiles(editTracksScript([TrackChanges(id: "AAA", changes: every), TrackChanges(id: "BBB", changes: [FieldChange(field: .year, value: "0")])]),
                           "editTracksScript")
        try assertCompiles(editTracksScript([]), "editTracksScript (nothing)")
        try assertCompiles(missingArtworkScript, "missingArtworkScript")
        try assertCompiles(setArtworkScript(trackID: "AAA", path: "/tmp/it's \"a\".jpg"), "setArtworkScript")
        // Read-only background checks stay safe when Music is closed.
        try assertCompiles(onlyIfMusicRunning(missingArtworkScript), "missingArtworkScript (guarded)")
        XCTAssertTrue(onlyIfMusicRunning(missingArtworkScript).hasPrefix("if application id"))
    }

    /// Year is written as a number, everything else as a quoted string, to the right property.
    func testEditScriptWritesTheRightProperties() {
        let s = editTracksScript([TrackChanges(id: "AAA", changes: [FieldChange(field: .year, value: "2016"), FieldChange(field: .albumArtist, value: "A \"B\""),
                                                                   FieldChange(field: .title, value: "x")])])
        XCTAssertTrue(s.contains("set year of t to 2016\n"))
        XCTAssertTrue(s.contains("set album artist of t to \"A \\\"B\\\"\""))
        XCTAssertTrue(s.contains("set name of t to \"x\""))
        XCTAssertTrue(s.contains("persistent ID is \"AAA\""))
        XCTAssertTrue(editTracksScript([TrackChanges(id: "A", changes: [FieldChange(field: .year, value: "abc")])]).contains("set year of t to 0"))
    }

    func testAddScriptWithAwkwardNames() throws {
        try assertCompiles(addCurrentTrackScript(to: "Ayush’s \"best\" \\ mix", expected: "Don't \"Stop\""), "addCurrentTrackScript")
    }

    func testRemoveScript() throws {
        try assertCompiles(removeTracksScript(playlistID: "0123ABCD", playlistName: "late \"night\"", trackIDs: ["AAA", "BBB"]),
                           "removeTracksScript")
        try assertCompiles(removeTracksScript(playlistID: "", playlistName: "x", trackIDs: ["AAA"]), "removeTracksScript (no id)")
        try assertCompiles(inLibraryScript(title: "Don't \"Stop\" \\ me", artist: "A & B", id: "0123ABCD"), "inLibraryScript")
        try assertCompiles(inLibraryScript(title: "x", artist: "", id: nil), "inLibraryScript (no id)")
        try assertCompiles(removeExtraCopiesScript(playlistID: "0123ABCD", playlistName: "Ayush’s \"mix\"", trackIDs: ["AAA", "BBB"]),
                           "removeExtraCopiesScript")
    }
}

final class BundleConfigTests: XCTestCase {
    private func plist() throws -> [String: Any] {
        let data = try Data(contentsOf: repo.appendingPathComponent("Resources/Info.plist"))
        return try XCTUnwrap(PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any])
    }

    func testInfoPlist() throws {
        let p = try plist()
        XCTAssertEqual(p["CFBundleIdentifier"] as? String, "io.github.playlisted")
        XCTAssertEqual(p["LSUIElement"] as? Bool, true, "menu-bar app: no Dock icon")
        XCTAssertEqual(p["LSMinimumSystemVersion"] as? String, "13.0")
        XCTAssertEqual(p["CFBundleIconName"] as? String, "AppIcon", "needed for the light/dark icon")
        // Without this the Automation prompt never appears and nothing can talk to Music.
        let why = try XCTUnwrap(p["NSAppleEventsUsageDescription"] as? String)
        XCTAssertFalse(why.isEmpty)
    }

    func testVersionLooksRight() throws {
        let p = try plist()
        let v = try XCTUnwrap(p["CFBundleShortVersionString"] as? String)
        XCTAssertNotNil(v.range(of: #"^\d+\.\d+(\.\d+)?$"#, options: .regularExpression), v)
        XCTAssertNotNil(Int(try XCTUnwrap(p["CFBundleVersion"] as? String)))
    }

    /// A plain "image-name" key overrides the light/dark specializations (dark icon silently lost).
    func testIconPackageKeepsLightAndDark() throws {
        let url = repo.appendingPathComponent("Resources/AppIcon.icon/icon.json")
        let text = try String(contentsOf: url, encoding: .utf8)
        XCTAssertFalse(text.contains("\"image-name\""), "remove the plain image-name key from icon.json")
        XCTAssertTrue(text.contains("image-name-specializations"))
        for name in ["light.png", "dark.png"] {
            XCTAssertTrue(FileManager.default.fileExists(atPath: repo.appendingPathComponent("Resources/AppIcon.icon/Assets/\(name)").path), name)
        }
    }
}

/// Read-only checks against the real Music app. Opt-in: they need Music running and the
/// Automation permission for whatever runs the tests.
final class LiveMusicTests: XCTestCase {
    override func setUpWithError() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["PLAYLISTED_LIVE_TESTS"] == "1",
                          "set PLAYLISTED_LIVE_TESTS=1 to run against the real Music app")
        try XCTSkipUnless(musicRunning(), "open Music first")
    }

    func testLibraryScanParses() {
        let r = osa(libraryScript())
        XCTAssertTrue(r.ok, r.err)
        let lines = r.out.split(separator: "\n")
        let playlists = lines.filter { $0.hasPrefix("P\t") }
        let tracks = lines.filter { $0.hasPrefix("T\t") }
        XCTAssertFalse(playlists.isEmpty, "no playlists read")
        for t in tracks.prefix(50) {
            let f = t.split(separator: "\t", maxSplits: 6, omittingEmptySubsequences: false)
            XCTAssertEqual(f.count, 7, String(t))
            XCTAssertNotNil(Double(f[6]), "length: " + String(t))
        }
        // Every playlist's length in seconds, as Music adds it up.
        for p in playlists {
            let f = p.split(separator: "\t", omittingEmptySubsequences: false)
            XCTAssertEqual(f.count, 5, String(p))
            XCTAssertNotNil(Double(f[4]), "length: " + String(p))
        }
    }

    /// Keep one's playlist rebuild on a throwaway playlist "Playlisted test" (deleted after):
    /// [A, B, C] with B replaced by D gives [A, D, C]; when Music refuses to add an entry again,
    /// what was added is taken off and D goes to the end: [A, C, D]. Never touches the library.
    func testRebuildInPlaceAndFallback() throws {
        func run(_ handler: String) -> String {
            let r = osa("""
            \(handler)
            tell application "Music"
                set src to (every track of library playlist 1 whose cloud status is subscription)
                if (count of src) < 4 then error "need 4 songs" number 9999
                set {a, b, c, d} to {item 1 of src, item 2 of src, item 3 of src, item 4 of src}
                set p to make new user playlist with properties {name:"Playlisted test"}
                try
                    duplicate a to p
                    duplicate b to p
                    duplicate c to p
                    set r to my rebuildPlaylist(p, {persistent ID of b}, d, persistent ID of d)
                    set ids to persistent ID of every track of p
                    set want to {persistent ID of a, persistent ID of d, persistent ID of c}
                    set wantEnd to {persistent ID of a, persistent ID of c, persistent ID of d}
                    delete p
                on error m number n
                    delete p
                    error m number n
                end try
                if ids is want then return (r as text) & " in place"
                if ids is wantEnd then return (r as text) & " at end"
                return (r as text) & " wrong order"
            end tell
            """)
            return r.ok ? r.out : "error: " + r.err
        }
        XCTAssertEqual(run(rebuildHandler), "1 in place")
        let refusing = rebuildHandler.replacingOccurrences(of: "duplicate (track i of p) to p",
                                                           with: "error \"refused\" number -10006")
        XCTAssertNotEqual(refusing, rebuildHandler)
        XCTAssertEqual(run(refusing), "2 at end")
        XCTAssertEqual(osa("tell application \"Music\" to count (every user playlist whose name is \"Playlisted test\")").out, "0")
    }

    /// The library scan gives 17 fields (genre, year, seconds at the end) and stays quick.
    func testLibraryTracksScanHasGenreYearLength() {
        let start = Date()
        let r = osa(libraryTracksScript)
        XCTAssertTrue(r.ok, r.err)
        XCTAssertLessThan(Date().timeIntervalSince(start), 10)
        let lines = r.out.split(separator: "\n").filter { $0.hasPrefix("L\t") }
        XCTAssertFalse(lines.isEmpty)
        for l in lines.prefix(50) {
            XCTAssertEqual(l.split(separator: "\t", omittingEmptySubsequences: false).count, 17, String(l))
        }
        let lib = parseLibrary(r.out)
        XCTAssertEqual(lib.count, lines.count)
        XCTAssertTrue(lib.contains { !$0.genre.isEmpty && $0.year > 0 && $0.duration > 0 })
    }

    /// Reads the ♥ of the first favourited song, then sets it to favourited again (no change).
    func testFavoriteReadAndNoOpWrite() throws {
        let q = osa("tell application \"Music\"\nset t to (first track of library playlist 1 whose favorited is true)\nreturn (name of t) & tab & (artist of t) & tab & (persistent ID of t)\nend tell")
        guard q.ok, case let f = q.out.split(separator: "\t").map(String.init), f.count == 3 else { throw XCTSkip("no favourited song") }
        XCTAssertTrue(parseInLibrary(osa(inLibraryScript(title: f[0], artist: f[1], id: f[2])).out) == (true, true))
        let w = osa(favoriteScript(title: f[0], artist: f[1], id: f[2], on: true))
        XCTAssertTrue(w.ok, w.err)
        XCTAssertGreaterThan(Int(w.out) ?? 0, 0)
        XCTAssertTrue(parseInLibrary(osa(inLibraryScript(title: f[0], artist: f[1], id: f[2])).out) == (true, true))
    }

    /// Covers check: read-only; every ID it gives is one of your own files in the library.
    func testMissingArtworkCheck() {
        let r = osa(missingArtworkScript)
        XCTAssertTrue(r.ok, r.err)
        let ids = Set(r.out.split(separator: "\n").map(String.init))
        let files = Set(parseLibrary(osa(libraryTracksScript).out).filter { $0.cls == "file track" }.map(\.id))
        XCTAssertTrue(ids.isSubset(of: files), "\(ids.subtracting(files))")
    }

    /// Writes a song's genre back unchanged (no change to the library) and checks Music took it.
    func testEditNoOpWrite() throws {
        let q = osa("tell application \"Music\"\nset t to (first track of library playlist 1 whose cloud status is subscription)\nreturn (persistent ID of t) & tab & (genre of t)\nend tell")
        guard q.ok, case let f = q.out.components(separatedBy: "\t"), f.count == 2 else { throw XCTSkip("no Apple Music song") }
        let w = osa(editTracksScript([TrackChanges(id: f[0], changes: [FieldChange(field: .genre, value: f[1])])]))
        XCTAssertTrue(w.ok, w.err)
        XCTAssertEqual(w.out, "1")
        let again = osa("tell application \"Music\" to get genre of (first track of library playlist 1 whose persistent ID is \(asLiteral(f[0])))")
        XCTAssertEqual(again.out, f[1])
    }

    /// Adding what a playlist is missing, and Playlisted's own shuffle playlist, on a throwaway
    /// playlist "Playlisted test" (deleted after). Never plays, never touches the library.
    func testAddTracksAndHelperPlaylist() throws {
        let src = osa("tell application \"Music\"\nset s to (every track of library playlist 1 whose cloud status is subscription)\nif (count of s) < 2 then return \"\"\nreturn (persistent ID of item 1 of s) & tab & (persistent ID of item 2 of s)\nend tell")
        let ids = src.out.components(separatedBy: "\t")
        guard src.ok, ids.count == 2 else { throw XCTSkip("need 2 Apple Music songs") }
        let name = "Playlisted test"
        // The helper playlist: made with the songs in order, not played.
        let made = osa(helperPlaylistScript(trackIDs: ids, name: name, note: "Playlisted test note", play: false))
        XCTAssertTrue(made.ok, made.err)
        XCTAssertEqual(made.out, "2")
        let order = osa("tell application \"Music\" to get persistent ID of every track of (first user playlist whose name is \"\(name)\")")
        XCTAssertEqual(order.out, ids.joined(separator: ", "))
        // Made again: the old one (same note) is replaced, not kept.
        XCTAssertTrue(osa(helperPlaylistScript(trackIDs: [ids[0]], name: name, note: "Playlisted test note", play: false)).ok)
        XCTAssertEqual(osa("tell application \"Music\" to count (every user playlist whose name is \"\(name)\")").out, "1")
        // Adding: the one it has is skipped, the other goes in; a second time, both are skipped.
        XCTAssertEqual(osa(addTracksScript(trackIDs: ids, playlistID: "", playlistName: name)).out, "1\t1")
        XCTAssertEqual(osa(addTracksScript(trackIDs: ids, playlistID: "", playlistName: name)).out, "0\t2")
        _ = osa("tell application \"Music\" to delete (every user playlist whose name is \"\(name)\")")
        XCTAssertEqual(osa("tell application \"Music\" to count (every user playlist whose name is \"\(name)\")").out, "0")
    }

    func testSignatureIsStableBetweenReads() {
        let a = osa(playlistsSignatureScript), b = osa(playlistsSignatureScript)
        XCTAssertTrue(a.ok, a.err)
        XCTAssertEqual(a.out, b.out)
    }

    func testNextTrackRuns() {
        let r = osa(nextTrackScript)
        XCTAssertTrue(r.ok, r.err)
        XCTAssert(r.out.isEmpty || r.out.split(separator: "\t", omittingEmptySubsequences: false).count == 2, r.out)
    }
}
