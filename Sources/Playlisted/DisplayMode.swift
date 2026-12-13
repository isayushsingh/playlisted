//
//  DisplayMode.swift
//  Playlisted
//
//  Where the UI lives: the notch (Dynamic Island style) or the menu bar.
//

import AppKit

/// Stored in UserDefaults under "displayMode".
enum DisplayMode: String, CaseIterable {
    case island, menuBar
    var title: String { self == .island ? "Dynamic Island" : "Menu Bar" }
}

/// The built-in display with a camera notch, if any (none in clamshell mode or on older Macs).
@MainActor func notchScreen() -> NSScreen? {
    NSScreen.screens.first { $0.safeAreaInsets.top > 0 && $0.auxiliaryTopLeftArea != nil }
}

@MainActor func hasNotch() -> Bool { notchScreen() != nil }

/// Where the island sits: around the real notch, or, on a screen without one (an external
/// monitor, a closed lid, an iMac), around a pretend notch at the top centre of the main display.
struct IslandPlacement: Equatable {
    var notchW: CGFloat
    var notchH: CGFloat
    var midX: CGFloat
    var topY: CGFloat
    /// True for the pretend notch: drawn by us, so it hides with the menu bar in full-screen apps.
    var virtual: Bool
    /// The screen it's on (AppKit coordinates).
    var screen: CGRect = .zero
}

/// Width of the pretend notch: about a real one's (≈185–200 pt).
let virtualNotchW: CGFloat = 190

/// Height of the pretend notch, like a real one's (32–38 pt). A monitor's menu bar is only ~24 pt,
/// which would leave the artwork 10 pt tall, so the pill hangs a little below it instead.
let virtualNotchMinH: CGFloat = 32

/// A pretend notch centred at the top of a screen, at least as tall as its menu bar.
/// `menuBarH` is 0 when the menu bar hides automatically.
func virtualPlacement(frame: CGRect, menuBarH: CGFloat) -> IslandPlacement {
    IslandPlacement(notchW: virtualNotchW, notchH: max(menuBarH, virtualNotchMinH).rounded(),
                    midX: frame.midX, topY: frame.maxY, virtual: true, screen: frame)
}

/// The real notch if there is one, else a pretend notch on the screen with the menu bar.
@MainActor func islandPlacement() -> IslandPlacement? {
    if let s = notchScreen() {
        let left = s.auxiliaryTopLeftArea ?? .zero
        let right = s.auxiliaryTopRightArea ?? .zero
        let w = s.frame.width - left.width - right.width
        return IslandPlacement(notchW: w, notchH: s.safeAreaInsets.top,
                               midX: s.frame.minX + left.width + w / 2, topY: s.frame.maxY, virtual: false, screen: s.frame)
    }
    // The first screen is the one that holds the menu bar.
    guard let s = NSScreen.screens.first else { return nil }
    return virtualPlacement(frame: s.frame, menuBarH: s.frame.maxY - s.visibleFrame.maxY)
}

// MARK: Is the menu bar hidden?

/// AppKit screen rect (origin bottom-left of the main screen) → CoreGraphics window-list rect
/// (origin top-left of the main screen).
func cgRect(_ r: CGRect, mainHeight: CGFloat) -> CGRect {
    CGRect(x: r.minX, y: mainHeight - r.maxY, width: r.width, height: r.height)
}

/// True if any ordinary window (layer 0, not ours) exactly covers the screen: that's an app in
/// full screen, where the menu bar slides away. Uses only window bounds, which need no permission.
func fullScreenWindow(covering screen: CGRect, in windows: [[String: Any]], mainHeight: CGFloat, excluding pid: pid_t) -> Bool {
    let target = cgRect(screen, mainHeight: mainHeight)
    for w in windows {
        guard (w[kCGWindowLayer as String] as? Int) == 0,
              (w[kCGWindowOwnerPID as String] as? pid_t) != pid,
              let b = w[kCGWindowBounds as String] as? NSDictionary,
              let r = CGRect(dictionaryRepresentation: b) else { continue }
        if abs(r.minX - target.minX) < 1, abs(r.minY - target.minY) < 1,
           abs(r.width - target.width) < 1, abs(r.height - target.height) < 1 { return true }
    }
    return false
}

/// Whether the menu bar is hidden on this screen right now: an app is in full screen there, or
/// the menu bar is set to hide automatically.
@MainActor func menuBarHidden(on screen: CGRect) -> Bool {
    if let s = NSScreen.screens.first(where: { $0.frame == screen }), s.frame.maxY - s.visibleFrame.maxY < 1 { return true }
    guard let main = NSScreen.screens.first,
          let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]]
    else { return false }
    return fullScreenWindow(covering: screen, in: list, mainHeight: main.frame.height,
                            excluding: ProcessInfo.processInfo.processIdentifier)
}
