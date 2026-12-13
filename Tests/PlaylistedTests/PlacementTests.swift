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
}
