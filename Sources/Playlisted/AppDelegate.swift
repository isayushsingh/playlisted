//
//  AppDelegate.swift
//  Playlisted
//
//  Menu-bar icon and panel, first-run welcome, and switching between island and menu bar.
//

import AppKit
import SwiftUI
import Combine

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    let panel = FloatingPanel()
    let model = Model()
    lazy var notch = NotchController(model: model)
    lazy var discs = DiscController(model: model)
    lazy var window = AppWindowController(model: model) { [weak self] in self?.discs.history.entries ?? [] }
    var host: NSHostingController<RootView>!
    var bag: AnyCancellable?
    var clickMonitor: Any?
    var keyMonitor: Any?
    var syncTimer: Timer?
    var resizeObserver: Any?
    var topY: CGFloat = 0
    var welcome: NSWindow?
    var appliedMode: DisplayMode?
    var screenObserver: Any?
    var anchorX: CGFloat = 0

    func applicationDidFinishLaunching(_ n: Notification) {
        host = NSHostingController(rootView: RootView(m: model))
        host.sizingOptions = .preferredContentSize
        host.view.wantsLayer = true
        host.view.layer?.backgroundColor = .clear
        panel.contentViewController = host

        resizeObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.didResizeNotification, object: panel, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.reposition() }
        }
        if let b = item.button {
            b.target = self
            b.action = #selector(toggle(_:))
            b.imagePosition = .imageOnly
        }
        bag = model.objectWillChange.sink { [weak self] _ in
            DispatchQueue.main.async {
                guard let self else { return }
                self.updateBar()
                self.notch.modelChanged()
                self.discs.modelChanged()
                if self.model.displayMode != self.appliedMode { self.applyMode() }
            }
        }
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in MainActor.assumeIsolated { self?.applyMode() } }
        model.onFullScreen = { [weak self] in
            guard let self else { return }
            if self.panel.isVisible { self.hide() }
            self.notch.collapse()
            self.discs.open()
        }
        model.onTour = { [weak self] in self?.showWelcome() }
        model.onWindow = { [weak self] section in
            guard let self else { return }
            if self.panel.isVisible { self.hide() }
            self.notch.collapse()
            self.window.show(section)
        }
        NSApp.mainMenu = mainMenu()
        model.applyArt(nil)
        updateBar()
        if model.displayMode == nil {
            item.isVisible = false
            showWelcome()
        } else {
            applyMode()
            model.start()
        }
    }

    /// The app's menus. Only seen while the Playlisted window is open (the app has a Dock icon then);
    /// they also give ⌘Q, ⌘W and copy / paste in the window's search fields.
    func mainMenu() -> NSMenu {
        let bar = NSMenu()
        func menu(_ title: String, _ items: [NSMenuItem]) {
            let m = NSMenu(title: title)
            items.forEach(m.addItem)
            let top = NSMenuItem(title: title, action: nil, keyEquivalent: "")
            top.submenu = m
            bar.addItem(top)
        }
        func item(_ title: String, _ action: Selector?, _ key: String = "", target: AnyObject? = nil) -> NSMenuItem {
            let it = NSMenuItem(title: title, action: action, keyEquivalent: key)
            it.target = target
            return it
        }
        menu("Playlisted", [
            item("About Playlisted", #selector(NSApplication.orderFrontStandardAboutPanel(_:))),
            .separator(),
            item("Settings…", #selector(openSettings), ",", target: self),
            .separator(),
            item("Hide Playlisted", #selector(NSApplication.hide(_:)), "h"),
            item("Quit Playlisted", #selector(NSApplication.terminate(_:)), "q"),
        ])
        menu("Edit", [
            item("Undo", Selector(("undo:")), "z"),
            item("Redo", Selector(("redo:")), "Z"),
            .separator(),
            item("Cut", #selector(NSText.cut(_:)), "x"),
            item("Copy", #selector(NSText.copy(_:)), "c"),
            item("Paste", #selector(NSText.paste(_:)), "v"),
            item("Select All", #selector(NSText.selectAll(_:)), "a"),
        ])
        menu("Window", [
            item("Close", #selector(NSWindow.performClose(_:)), "w"),
            item("Minimize", #selector(NSWindow.performMiniaturize(_:)), "m"),
        ])
        return bar
    }

    @objc func openSettings() { window.show(.settings) }

    /// Island when chosen (around the real notch, or a pretend one on screens without it);
    /// otherwise the menu-bar icon.
    func applyMode() {
        guard let mode = model.displayMode else { return }
        appliedMode = mode
        let island = mode == .island
        item.isVisible = !island
        if island && panel.isVisible { hide() }
        notch.setEnabled(island)
    }

    // MARK: First run

    /// The first-run tour (also Settings › Show the tour, with the mode already chosen).
    func showWelcome() {
        if let w = welcome { NSApp.activate(ignoringOtherApps: true); w.makeKeyAndOrderFront(nil); return }
        let view = WelcomeView(notch: hasNotch(), current: model.displayMode) { [weak self] choice, open, section in
            self?.finishWelcome(choice, open: open, section: section)
        }
        let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 720, height: 580), styleMask: [.titled, .closable, .fullSizeContentView],
                         backing: .buffered, defer: false)
        w.titlebarAppearsTransparent = true
        w.titleVisibility = .hidden
        w.title = "Welcome to Playlisted"
        w.isMovableByWindowBackground = true
        w.backgroundColor = Paper.nsBackground
        let hc = NSHostingController(rootView: view)
        hc.sizingOptions = []
        w.contentViewController = hc
        w.setContentSize(NSSize(width: 720, height: 580))
        w.isReleasedWhenClosed = false
        w.delegate = self
        w.center()
        welcome = w
        NSApp.activate(ignoringOtherApps: true)
        w.makeKeyAndOrderFront(nil)
    }

    func finishWelcome(_ choice: DisplayMode, closing: Bool = false, open: Bool = false, section: WindowSection? = nil) {
        guard let w = welcome else { return }
        welcome = nil
        w.delegate = nil
        if !closing { w.close() }
        let first = model.displayMode == nil
        model.displayMode = choice
        applyMode()
        if first { model.start() }   // first Music access → the Automation prompt appears now
        if open { window.show(section) }
    }

    /// Closing the tour counts as accepting the default (or keeping the mode, when replayed).
    func windowWillClose(_ n: Notification) {
        if (n.object as? NSWindow) === welcome {
            finishWelcome(model.displayMode ?? .island, closing: true)
        }
    }

    func updateBar() {
        guard let b = item.button else { return }
        var badge: String? = nil
        if model.nowTitle != nil && model.updated != nil {
            let n = model.hits.count
            badge = n > 0 ? (n > 9 ? "9+" : "\(n)") : "+"
        }
        b.image = barIcon(badge: badge)
        let n = model.hits.count
        b.toolTip = badge == nil ? "Playlisted"
            : (n == 0 ? "Not in your playlists" : "In \(n) playlist\(n == 1 ? "" : "s")")
    }

    /// Template image: the Playlisted mark with a cut-out badge ("+", a count, or none).
    func barIcon(badge: String?) -> NSImage {
        let size = NSSize(width: badge == nil ? 18 : 26, height: 18)
        let img = NSImage(size: size, flipped: false) { _ in
            guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
            Groove.draw(in: CGRect(x: 1, y: 1, width: 16, height: 16), ctx: ctx, color: NSColor.black.cgColor)
            if let badge {
                let d: CGFloat = 12
                let r = NSRect(x: size.width - d, y: size.height - d, width: d, height: d)
                // clear a thin ring so the badge floats off the note
                ctx.setBlendMode(.clear)
                ctx.fillEllipse(in: r.insetBy(dx: -1.6, dy: -1.6))
                ctx.setBlendMode(.normal)
                ctx.setFillColor(NSColor.black.cgColor)
                ctx.fillEllipse(in: r)
                // knock the label out of the badge
                ctx.setBlendMode(.destinationOut)
                let fontSize: CGFloat = badge == "+" ? 11 : (badge.count > 1 ? 7 : 8.5)
                let str = NSAttributedString(string: badge, attributes: [
                    .font: NSFont.systemFont(ofSize: fontSize, weight: .heavy),
                    .foregroundColor: NSColor.black])
                let ts = str.size()
                str.draw(at: NSPoint(x: r.midX - ts.width / 2, y: r.midY - ts.height / 2 + (badge == "+" ? 0.5 : 0)))
                ctx.setBlendMode(.normal)
            }
            return true
        }
        img.isTemplate = true
        return img
    }

    func reposition() {
        let f = panel.frame
        panel.setFrameOrigin(NSPoint(x: anchorX, y: topY - f.height))
        panel.invalidateShadow()
    }

    @objc func toggle(_ sender: Any?) {
        panel.isVisible ? hide() : show()
    }

    func show() {
        guard let b = item.button, let bw = b.window else { return }
        model.willShow()
        let r = bw.convertToScreen(b.convert(b.bounds, to: nil))
        let screen = (bw.screen ?? NSScreen.main)?.visibleFrame ?? .zero
        let size = host.view.fittingSize
        panel.setContentSize(size)
        topY = r.minY - 6
        anchorX = min(max(r.midX - size.width / 2, screen.minX + 8), screen.maxX - size.width - 8)
        reposition()

        panel.alphaValue = 0
        panel.orderFrontRegardless()
        panel.makeKey()
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.18
            panel.animator().alphaValue = 1
        }
        syncTimer?.invalidate()
        syncTimer = Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.model.syncPlayback() }
        }
        clickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            MainActor.assumeIsolated { self?.hide() }
        }
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] e in
            let escape: UInt16 = 53
            // Esc closes the panel unless a text field (the playlist search) wants it first.
            if e.keyCode == escape, !(NSApp.keyWindow?.firstResponder is NSText) {
                MainActor.assumeIsolated { self?.hide() }
                return nil
            }
            return e
        }
    }

    func hide() {
        syncTimer?.invalidate(); syncTimer = nil
        if let m = clickMonitor { NSEvent.removeMonitor(m); clickMonitor = nil }
        if let m = keyMonitor { NSEvent.removeMonitor(m); keyMonitor = nil }
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.12
            panel.animator().alphaValue = 0
        }, completionHandler: { [weak self] in
            MainActor.assumeIsolated { self?.panel.orderOut(nil) }
        })
    }
}
