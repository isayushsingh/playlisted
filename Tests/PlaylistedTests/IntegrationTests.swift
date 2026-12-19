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
