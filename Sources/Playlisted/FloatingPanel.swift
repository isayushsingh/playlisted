//
//  FloatingPanel.swift
//  Playlisted
//
//  Borderless rounded panel that drops from the menu-bar icon (sized to its content on show).
//

import AppKit

final class FloatingPanel: NSPanel {
    init() {
        super.init(contentRect: NSRect(x: 0, y: 0, width: W, height: 300),
                   styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isFloatingPanel = true
        level = .statusBar
        backgroundColor = .clear
        isOpaque = false
        hasShadow = true
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        isReleasedWhenClosed = false
    }
    override var canBecomeKey: Bool { true }
}
