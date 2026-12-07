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
