//
//  PlacementTests.swift
//  The pretend notch on screens without a camera notch (external monitors, closed lid, iMac).
//

import XCTest
@testable import Playlisted

final class PlacementTests: XCTestCase {
    func testCentredAtTopOfScreen() {
        let p = virtualPlacement(frame: CGRect(x: 0, y: 0, width: 2560, height: 1440), menuBarH: 24)
        XCTAssertEqual(p.midX, 1280)
        XCTAssertEqual(p.topY, 1440)
        XCTAssertEqual(p.notchW, virtualNotchW)
        XCTAssertTrue(p.virtual)
    }

    func testScreenNotAtOrigin() {
        // A main display placed right of and above another one in Displays settings.
        let p = virtualPlacement(frame: CGRect(x: 1512, y: 200, width: 1920, height: 1080), menuBarH: 24)
        XCTAssertEqual(p.midX, 1512 + 960)
        XCTAssertEqual(p.topY, 1280)
    }

    func testNeverShorterThanARealNotch() {
        // Monitor menu bar (24), auto-hidden menu bar (0), and a tall one.
        XCTAssertEqual(virtualPlacement(frame: .init(x: 0, y: 0, width: 1920, height: 1080), menuBarH: 24).notchH, virtualNotchMinH)
        XCTAssertEqual(virtualPlacement(frame: .init(x: 0, y: 0, width: 1920, height: 1080), menuBarH: 0).notchH, virtualNotchMinH)
        XCTAssertEqual(virtualPlacement(frame: .init(x: 0, y: 0, width: 1920, height: 1080), menuBarH: 37).notchH, 37)
    }

    func testArtworkGetsUsableSize() {
        // The collapsed island's thumbnail is notchH - 14.
        let p = virtualPlacement(frame: .init(x: 0, y: 0, width: 1920, height: 1080), menuBarH: 24)
        XCTAssertGreaterThanOrEqual(p.notchH - 14, 18)
    }

    // MARK: Full-screen detection (hides the pretend notch with the menu bar)

    private func win(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, layer: Int = 0, pid: Int32 = 42) -> [String: Any] {
        [kCGWindowLayer as String: layer, kCGWindowOwnerPID as String: pid,
         kCGWindowBounds as String: CGRect(x: x, y: y, width: w, height: h).dictionaryRepresentation]
    }
    let main = CGRect(x: 0, y: 0, width: 2560, height: 1440)

    func testFullScreenAppDetected() {
        XCTAssertTrue(fullScreenWindow(covering: main, in: [win(0, 0, 2560, 1440)], mainHeight: 1440, excluding: 1))
    }

    func testMaximisedWindowBelowMenuBarIsNotFullScreen() {
        // A zoomed window stops under the 30 pt menu bar.
        XCTAssertFalse(fullScreenWindow(covering: main, in: [win(0, 30, 2560, 1410)], mainHeight: 1440, excluding: 1))
    }

    func testIgnoresOwnWindowsAndOtherLayers() {
        let ws = [win(0, 0, 2560, 1440, pid: 1), win(0, 0, 2560, 1440, layer: 25)]
        XCTAssertFalse(fullScreenWindow(covering: main, in: ws, mainHeight: 1440, excluding: 1))
    }

    func testFullScreenOnOtherScreenDoesNotCount() {
        // Second display to the right; full screen there leaves the main display's menu bar alone.
        XCTAssertFalse(fullScreenWindow(covering: main, in: [win(2560, 0, 1920, 1080)], mainHeight: 1440, excluding: 1))
        // And the second display itself, placed lower (AppKit y 0…1080 → CG y 360…1440).
        let side = CGRect(x: 2560, y: 0, width: 1920, height: 1080)
        XCTAssertTrue(fullScreenWindow(covering: side, in: [win(2560, 360, 1920, 1080)], mainHeight: 1440, excluding: 1))
    }
}
