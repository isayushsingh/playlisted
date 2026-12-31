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

    func testPastDiscsStepLeftEvenly() {
        let row = DiscRow()
        row.sync(history(4), dir: 0, animated: false)
        let xs = row.root.childNodes.filter { $0.opacity > 0.5 }.map(\.position.x).sorted()
        XCTAssertEqual(xs.count, 4)
        let gaps = zip(xs.dropFirst(), xs).map { $0 - $1 }
        // Past cases overlap like a fanned hand of cards; the playing one (last) has extra room
        // on its left for its open lid.
        XCTAssert(gaps.dropLast().allSatisfy { $0 > 4 && $0 < 12 }, "gaps \(gaps)")
        XCTAssertEqual(gaps[2] - DiscRow.lidRoom, gaps[1], accuracy: 2, "gaps \(gaps)")
        // Spacing shrinks a little with each step back, as the discs get smaller.
        XCTAssertLessThanOrEqual(gaps[0], gaps[1] + 0.001)
    }

    func testEmptyHistoryShowsNothing() {
        let row = DiscRow()
        row.sync(history(0), dir: 0, animated: false)
        XCTAssertEqual(visible(row), 0)
        XCTAssertNil(row.current)
        XCTAssertNil(row.currentMark())
    }

    func testNowPlayingMarkSitsUnderTheOpenCase() {
        let row = DiscRow()
        row.sync(history(3), dir: 0, animated: false)
        guard let mark = row.currentMark(), let cur = row.current else { return XCTFail("no mark") }
        XCTAssertTrue(cur.isOpen)
        XCTAssertEqual(visible(row), 3)
        // Under the case's centre: below the case's own position, and near it sideways.
        let c = cur.slot.convertPosition(SCNVector3Zero, to: nil)
        XCTAssertLessThan(mark.y, c.y - 3)
        XCTAssertLessThan(abs(mark.x - c.x), 3)
    }

    /// The full-screen window draws on SceneKit's own thread, where the row's actions run too.
    /// Rendering off the main thread here catches actions that assume the main actor (that crashed
    /// the app on opening the player, while main-thread renders of the README shots were fine).
    func testRowAnimatesOffTheMainThread() {
        let stage = DiscStage(dark: true)
        let row = DiscRow()
        stage.scene.rootNode.addChildNode(row.root)
        row.sync(history(5), dir: 0, animated: false)
        let r = SCNRenderer(device: MTLCreateSystemDefaultDevice(), options: nil)
        r.scene = stage.scene
        r.pointOfView = stage.camera
        r.isPlaying = true
        let done = expectation(description: "rendered")
        let box = UncheckedBox(r)
        DispatchQueue.global(qos: .userInitiated).async {
            for t in [0.0, 0.5, 2.0, 4.0] { _ = box.value.snapshot(atTime: t, with: CGSize(width: 64, height: 40), antialiasingMode: .none) }
            done.fulfill()
        }
        wait(for: [done], timeout: 20)
    }

    func testFallbackArtIsSquare() {
        let img = discFallbackArt(title: "Paper Lanterns", artist: "The Velvet Hours")
        XCTAssertEqual(img.size.width, img.size.height)
    }
}

/// Hands a SceneKit renderer to another thread in a test.
private final class UncheckedBox<T>: @unchecked Sendable {
    let value: T
    init(_ v: T) { value = v }
}
