//
//  DiscTests.swift
//  The full-screen player: song history (forward, back, limit, saving) and the disc row
//  built from it in SceneKit (no window needed).
//

import XCTest
import SceneKit
@testable import Playlisted

final class DiscHistoryTests: XCTestCase {
    var defaults: UserDefaults!
    let suite = "PlaylistedTests.DiscHistory"

    override func setUp() {
        defaults = UserDefaults(suiteName: suite)
        defaults.removePersistentDomain(forName: suite)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suite)
    }

    private func history() -> DiscHistory {
        var h = DiscHistory()
        h.defaults = defaults
        return h
    }

    func testNewSongsMoveForward() {
        var h = history()
        XCTAssertEqual(h.show(title: "A", artist: "x", art: nil), 1)
        XCTAssertEqual(h.show(title: "B", artist: "x", art: nil), 1)
        XCTAssertEqual(h.entries.map(\.title), ["A", "B"])
        XCTAssertEqual(h.cur, 1)
    }

    func testSameSongDoesNothing() {
        var h = history()
        _ = h.show(title: "A", artist: "x", art: nil)
        XCTAssertEqual(h.show(title: "A", artist: "x", art: nil), 0)
        XCTAssertEqual(h.entries.count, 1)
    }

    func testSameTitleDifferentArtistIsANewSong() {
        var h = history()
        _ = h.show(title: "Hello", artist: "Adele", art: nil)
        XCTAssertEqual(h.show(title: "Hello", artist: "Lionel Richie", art: nil), 1)
        XCTAssertEqual(h.entries.count, 2)
    }

    func testGoingBackAndForwardReusesEntries() {
        var h = history()
        _ = h.show(title: "A", artist: "x", art: nil)
        _ = h.show(title: "B", artist: "x", art: nil)
        XCTAssertEqual(h.show(title: "A", artist: "x", art: nil), -1)   // ⏮
        XCTAssertEqual(h.cur, 0)
        XCTAssertEqual(h.show(title: "B", artist: "x", art: nil), 1)    // ⏭ back to B
        XCTAssertEqual(h.entries.map(\.title), ["A", "B"])
        XCTAssertEqual(h.cur, 1)
    }

    func testNewSongAfterGoingBackDropsTheOldFuture() {
        var h = history()
        _ = h.show(title: "A", artist: "x", art: nil)
        _ = h.show(title: "B", artist: "x", art: nil)
        _ = h.show(title: "A", artist: "x", art: nil)
        _ = h.show(title: "C", artist: "x", art: nil)
        XCTAssertEqual(h.entries.map(\.title), ["A", "C"])
    }

    func testKeepsOnlyTheLatestSongs() {
        var h = history()
        for i in 0..<(DiscHistory.limit + 5) { _ = h.show(title: "S\(i)", artist: "x", art: nil) }
        XCTAssertEqual(h.entries.count, DiscHistory.limit)
        XCTAssertEqual(h.entries.last?.title, "S\(DiscHistory.limit + 4)")
        XCTAssertEqual(h.cur, DiscHistory.limit - 1)
    }

    func testSavedAndRestoredWithoutArtwork() {
        var h = history()
        let art = NSImage(size: NSSize(width: 4, height: 4))
        _ = h.show(title: "A", artist: "x", art: art)
        _ = h.show(title: "B", artist: "y", art: art)
        _ = h.show(title: "A", artist: "x", art: nil)                   // back: cur 0
        let r = DiscHistory.load(from: defaults)
        XCTAssertEqual(r.entries.map(\.title), ["A", "B"])
        XCTAssertEqual(r.entries.map(\.artist), ["x", "y"])
        XCTAssertEqual(r.cur, 0)
        XCTAssertTrue(r.entries.allSatisfy { $0.art == nil })
    }

    func testLoadingNothingGivesAnEmptyHistory() {
        let r = DiscHistory.load(from: defaults)
        XCTAssertTrue(r.entries.isEmpty)
        XCTAssertEqual(r.cur, -1)
    }

    func testSetArtByID() {
        var h = history()
        _ = h.show(title: "A", artist: "x", art: nil)
        let art = NSImage(size: NSSize(width: 4, height: 4))
        h.setArt(art, id: h.entries[0].id)
        XCTAssertTrue(h.entries[0].art === art)
    }
}

@MainActor
final class DiscRowTests: XCTestCase {
    var defaults: UserDefaults!
    let suite = "PlaylistedTests.DiscRow"

    override func setUp() {
        defaults = UserDefaults(suiteName: suite)
        defaults.removePersistentDomain(forName: suite)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suite)
    }

    private func history(_ n: Int) -> DiscHistory {
        var h = DiscHistory()
        h.defaults = defaults
        for i in 0..<n { _ = h.show(title: "Song \(i)", artist: "Artist", art: nil) }
        return h
    }

    /// Discs that are on screen (hidden ones fade to 0 before they're removed).
    private func visible(_ row: DiscRow) -> Int {
        row.root.childNodes.filter { $0.opacity > 0.5 }.count
    }

    func testShowsThePlayingDiscAndUpToFourPastOnes() {
        let row = DiscRow()
        row.sync(history(2), dir: 0, animated: false)
        XCTAssertEqual(visible(row), 2)
        row.sync(history(9), dir: 0, animated: false)
        XCTAssertEqual(visible(row), DiscRow.keep + 1)
        XCTAssertNotNil(row.current)
    }

    func testNothingToTheRightOfThePlayingDisc() {
        let row = DiscRow()
        var h = history(3)
        row.sync(h, dir: 0, animated: false)                             // Song 0, 1, 2 on screen
        _ = h.show(title: "Song 1", artist: "Artist", art: nil)          // then ⏮ back one
        row.sync(h, dir: -1, animated: false)
        XCTAssertEqual(visible(row), 2)                                  // Song 0, Song 1; Song 2 hidden
        let playingX = row.current!.slot.position.x
        for n in row.root.childNodes where n.opacity > 0.5 {
            XCTAssertLessThanOrEqual(n.position.x, playingX + 0.001)
        }
    }

    func testPastDiscsStepLeftAndDownEvenly() {
        let row = DiscRow()
        row.sync(history(4), dir: 0, animated: false)
        let xs = row.root.childNodes.filter { $0.opacity > 0.5 }.map(\.position.x).sorted()
        XCTAssertEqual(xs.count, 4)
        let gaps = zip(xs.dropFirst(), xs).map { $0 - $1 }
        XCTAssert(gaps.allSatisfy { $0 > 5 && $0 < 12 }, "gaps \(gaps)")
        // Spacing shrinks a little with each step back, as the discs get smaller.
        XCTAssertLessThanOrEqual(gaps[0], gaps[2] + 0.001)
    }

    func testEmptyHistoryShowsNothing() {
        let row = DiscRow()
        row.sync(history(0), dir: 0, animated: false)
        XCTAssertEqual(visible(row), 0)
        XCTAssertNil(row.current)
        XCTAssertTrue(row.currentOutline().isEmpty)
    }

    func testOutlineOfThePlayingDisc() {
        let row = DiscRow()
        row.sync(history(1), dir: 0, animated: false)
        let pts = row.currentOutline(segments: 32)
        XCTAssertEqual(pts.count, 32)
        // A disc of radius 6 seen at a tilt: the outline spans roughly its diameter.
        let xs = pts.map(\.x)
        XCTAssertGreaterThan(xs.max()! - xs.min()!, 8)
    }

    func testFallbackArtIsSquare() {
        let img = discFallbackArt(title: "Paper Lanterns", artist: "The Velvet Hours")
        XCTAssertEqual(img.size.width, img.size.height)
    }
}
