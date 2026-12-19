//
//  NotchController.swift
//  Playlisted
//
//  Dynamic-Island-style UI around the MacBook notch: a black shape that merges with the
//  notch, shows art + saved badge beside it, peeks on song change and expands on hover.
//

import AppKit
import Combine
import SwiftUI

@MainActor
final class NotchVM: ObservableObject {
    enum Mode { case collapsed, peek, expanded }
    enum Page { case main, add, credits }
    @Published var mode: Mode = .collapsed
    @Published var page: Page = .main
    @Published var notchW: CGFloat = 200
    @Published var notchH: CGFloat = 32
    /// Size of the black shape as laid out by SwiftUI (used for hover hit-testing).
    var shapeSize: CGSize = .zero
}

/// Borderless, click-through-when-collapsed window pinned above the menu bar.
final class NotchWindow: NSPanel {
    init() {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: false)
        isFloatingPanel = true
        level = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue + 3)
        backgroundColor = .clear
        isOpaque = false
        hasShadow = false
        ignoresMouseEvents = true
        acceptsMouseMovedEvents = true
        collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        isReleasedWhenClosed = false
    }
    /// Keyboard focus only while the add list (with its search box) is open: the island opens
    /// on hover and must not steal typing otherwise.
    var allowKey = false
    override var canBecomeKey: Bool { allowKey }
    override var canBecomeMain: Bool { false }
    // Allow sitting over the menu bar.
    override func constrainFrameRect(_ r: NSRect, to s: NSScreen?) -> NSRect { r }
}

/// Invisible, off-screen panel that takes keyboard focus for an instant so the island can
/// give it up without hiding (hiding it to drop focus made the island blink).
final class KeySinkPanel: NSPanel {
    init() {
        super.init(contentRect: NSRect(x: -10_000, y: -10_000, width: 1, height: 1),
                   styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        alphaValue = 0
        ignoresMouseEvents = true
        isReleasedWhenClosed = false
    }
    override var canBecomeKey: Bool { true }
}

/// Buttons work on the first click even though the window never becomes key.
final class FirstMouseHostingView<V: View>: NSHostingView<V> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

@MainActor
final class NotchController {
    let m: Model
    let vm = NotchVM()
    var window: NotchWindow?
    var enabled = false
    var monitors: [Any] = []
    var observers: [Any] = []
    var pendingExpand: DispatchWorkItem?
    var peekEnd: DispatchWorkItem?
    var syncTimer: Timer?
    /// Polls the pointer while expanded: mouse-moved events stop arriving once the pointer is
    /// over our (never-key) window, so events alone can't tell when it leaves.
    var trackTimer: Timer?
    var lastInside = Date()
    var expandedAt = Date()
    var menuOpen = false
    var lastSong: String?
    var pageSub: AnyCancellable?
    lazy var keySink = KeySinkPanel()
    var resignObserver: Any?
    var midX: CGFloat = 0
    var topY: CGFloat = 0
    /// The pretend notch (no camera notch) follows the menu bar: hidden while the menu bar is
    /// (full-screen apps, auto-hide), back while the pointer is at the top edge.
    var isVirtual = false
    var screenFrame: CGRect = .zero
    var hiddenWithMenuBar = false
    var revealed = false
    /// Watches the pointer while a full-screen app hides the pretend notch: macOS doesn't reliably
    /// send mouse-moved events to other apps at the top edge of a full-screen Space.
    var revealTimer: Timer?
    var spaceObservers: [Any] = []
    /// Room for the largest expanded shape plus its shadow.
    let winSize = NSSize(width: NW + 140, height: 680)

    init(model: Model) { m = model }

    func setEnabled(_ on: Bool) {
        if on == enabled { if on { layoutOnScreen() }; return }
        enabled = on
        if on {
            layoutOnScreen()
            let mask: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDragged]
            if let g = NSEvent.addGlobalMonitorForEvents(matching: mask, handler: { [weak self] _ in
                MainActor.assumeIsolated { self?.mouseMoved(NSEvent.mouseLocation) }
            }) { monitors.append(g) }
            if let l = NSEvent.addLocalMonitorForEvents(matching: mask, handler: { [weak self] e in
                MainActor.assumeIsolated { self?.mouseMoved(NSEvent.mouseLocation) }
                return e
            }) { monitors.append(l) }
            let nc = NotificationCenter.default
            observers.append(nc.addObserver(forName: NSMenu.didBeginTrackingNotification, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.menuOpen = true }
            })
            observers.append(nc.addObserver(forName: NSMenu.didEndTrackingNotification, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.menuOpen = false; self?.lastInside = Date() }
            })
            // Entering or leaving a full-screen app switches Space; switching apps can too.
            let ws = NSWorkspace.shared.notificationCenter
            for name in [NSWorkspace.activeSpaceDidChangeNotification, NSWorkspace.didActivateApplicationNotification] {
                spaceObservers.append(ws.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                    MainActor.assumeIsolated { self?.scheduleMenuBarCheck() }
                })
            }
        } else {
            collapse()
            monitors.forEach(NSEvent.removeMonitor); monitors = []
            observers.forEach(NotificationCenter.default.removeObserver); observers = []
            spaceObservers.forEach(NSWorkspace.shared.notificationCenter.removeObserver); spaceObservers = []
            revealTimer?.invalidate(); revealTimer = nil
            hiddenWithMenuBar = false; revealed = false
            window?.orderOut(nil)
        }
    }

    func layoutOnScreen() {
        guard enabled, let p = islandPlacement() else {
            window?.orderOut(nil)
            return
        }
        vm.notchW = p.notchW
        vm.notchH = p.notchH
        midX = p.midX
        topY = p.topY
        isVirtual = p.virtual
        screenFrame = p.screen
        if window == nil {
            let w = NotchWindow()
            let host = FirstMouseHostingView(rootView: NotchView(m: m, vm: vm))
            host.wantsLayer = true
            host.layer?.backgroundColor = .clear
            w.contentView = host
            window = w
            // Take focus for the search box when the add list opens; give it back when it closes.
            pageSub = vm.$page.dropFirst().removeDuplicates().sink { [weak self] page in
                DispatchQueue.main.async { page == .add ? self?.takeKey() : self?.dropKey() }
            }
            // Clicking another app while searching: let go and close.
            resignObserver = NotificationCenter.default.addObserver(
                forName: NSWindow.didResignKeyNotification, object: w, queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated {
                    guard let self, self.vm.mode == .expanded else { return }
                    if !self.shapeRect.insetBy(dx: -12, dy: -12).contains(NSEvent.mouseLocation) { self.collapse() }
                }
            }
        }
        window?.setFrame(NSRect(x: midX - winSize.width / 2, y: topY - winSize.height,
                                width: winSize.width, height: winSize.height), display: true)
        updateMenuBarHidden()
    }

    // MARK: Pretend notch follows the menu bar

    /// The window list can lag a Space switch, so look now and twice more shortly after.
    func scheduleMenuBarCheck() {
        updateMenuBarHidden()
        for d in [0.35, 1.0] {
            DispatchQueue.main.asyncAfter(deadline: .now() + d) { [weak self] in self?.updateMenuBarHidden() }
        }
    }

    /// A real notch is always there, so its island always shows. The pretend one hides while the
    /// menu bar is hidden, unless the pointer has revealed it at the top edge.
    func updateMenuBarHidden() {
        guard enabled, window != nil else { return }
        hiddenWithMenuBar = isVirtual && menuBarHidden(on: screenFrame)
        if !hiddenWithMenuBar { revealed = false }
        setShown(!hiddenWithMenuBar || revealed)
        if hiddenWithMenuBar, revealTimer == nil {
            revealTimer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated { self?.pollPointer() }
            }
        } else if !hiddenWithMenuBar {
            revealTimer?.invalidate(); revealTimer = nil
        }
    }

    /// Does what a mouse-moved event would (reveal, hide, hover), from the pointer's position.
    func pollPointer() {
        guard enabled, hiddenWithMenuBar else { return }
        mouseMoved(NSEvent.mouseLocation)
    }

    /// Hides by making the window transparent, never by ordering it out: a window ordered back in
    /// while a full-screen app is active lands on the desktop Space, not over the app. Staying on
    /// screen keeps it on every Space (canJoinAllSpaces + fullScreenAuxiliary).
    func setShown(_ on: Bool) {
        guard let w = window else { return }
        if !w.isVisible { w.orderFrontRegardless() }
        if !on && vm.mode != .collapsed { collapse() }
        let a: CGFloat = on ? 1 : 0
        guard w.alphaValue != a else { return }
        NSAnimationContext.runAnimationGroup { c in
            c.duration = 0.15
            w.animator().alphaValue = a
        }
    }

    /// The island is visible (not tucked away with the menu bar of a full-screen app).
    var shown: Bool { window?.isVisible == true && (!hiddenWithMenuBar || revealed) }

    /// While hidden with the menu bar: show when the pointer reaches the top edge (as the menu bar
    /// does), hide again once it moves well below the island.
    /// Returns true if the pointer should be ignored for hovering.
    func revealAtTopEdge(_ p: NSPoint) -> Bool {
        guard hiddenWithMenuBar else { return false }
        let onScreen = p.x >= screenFrame.minX && p.x <= screenFrame.maxX
        if !revealed {
            guard onScreen, p.y >= topY - 3 else { return true }
            revealed = true
            setShown(true)
            return false
        }
        if vm.mode == .collapsed && (!onScreen || p.y < topY - vm.notchH - 60) {
            revealed = false
            setShown(false)
            return true
        }
        return false
    }

    // MARK: Hover

    /// Screen rect of the notch plus the ears beside it.
    var collapsedRect: NSRect {
        let w = vm.notchW + 2 * earWidth(vm.notchH)
        return NSRect(x: midX - w / 2, y: topY - vm.notchH, width: w, height: vm.notchH + 2)
    }

    /// Screen rect of the black shape as currently laid out. While expanded it is never smaller
    /// than a sane minimum, in case SwiftUI hasn't reported the new size yet.
    var shapeRect: NSRect {
        var s = vm.shapeSize
        if vm.mode == .expanded {
            s.width = max(s.width, NW + 28)
            s.height = max(s.height, vm.notchH + 130)
        }
        return NSRect(x: midX - s.width / 2, y: topY - s.height, width: s.width, height: s.height + 2)
    }

    /// Only opens the island; closing is handled by `track()` while expanded.
    func mouseMoved(_ p: NSPoint) {
        guard enabled, vm.mode != .expanded else { return }
        if revealAtTopEdge(p) { return }
        let inside = collapsedRect.contains(p) || (vm.mode == .peek && shapeRect.contains(p))
        if inside {
            guard pendingExpand == nil else { return }
            let w = DispatchWorkItem { [weak self] in
                MainActor.assumeIsolated {
                    guard let self else { return }
                    self.pendingExpand = nil
                    let q = NSEvent.mouseLocation
                    if self.collapsedRect.contains(q) || (self.vm.mode == .peek && self.shapeRect.contains(q)) { self.expand() }
                }
            }
            pendingExpand = w
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.12, execute: w)
        } else {
            pendingExpand?.cancel(); pendingExpand = nil
        }
    }

    func track() {
        guard vm.mode == .expanded else { return }
        let p = NSEvent.mouseLocation
        let now = Date()
        if menuOpen || window?.isKeyWindow == true || shapeRect.insetBy(dx: -12, dy: -12).contains(p) || collapsedRect.contains(p)
            || now.timeIntervalSince(expandedAt) < 0.6 {   // grace while the shape grows
            lastInside = now
        } else if now.timeIntervalSince(lastInside) > 0.4 {
            collapse()
        }
    }

    func expand() {
        guard vm.mode != .expanded else { return }
        peekEnd?.cancel()
        m.willShow()
        vm.page = .main
        vm.mode = .expanded
        expandedAt = Date()
        lastInside = Date()
        window?.ignoresMouseEvents = false
        syncTimer?.invalidate()
        syncTimer = Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.m.syncPlayback() }
        }
        trackTimer?.invalidate()
        let t = Timer(timeInterval: 0.08, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.track() }
        }
        RunLoop.main.add(t, forMode: .common)
        trackTimer = t
    }

    func takeKey() {
        guard vm.mode == .expanded, let w = window else { return }
        w.allowKey = true
        w.makeKey()
    }

    /// Give keyboard focus back to whatever app had it.
    func dropKey() {
        guard let w = window else { return }
        w.allowKey = false
        if w.isKeyWindow {
            // Pass focus to the invisible sink and close it: the island itself can't be key any
            // more, so focus goes back to the app that had it, and the island never blinks.
            keySink.orderFrontRegardless()
            keySink.makeKey()
            keySink.orderOut(nil)
        }
    }

    func collapse() {
        dropKey()
        syncTimer?.invalidate(); syncTimer = nil
        trackTimer?.invalidate(); trackTimer = nil
        window?.ignoresMouseEvents = true
        vm.mode = .collapsed
        vm.page = .main
        // Closing over a full-screen app: tuck the pretend notch away again with the menu bar.
        if hiddenWithMenuBar, revealed, NSEvent.mouseLocation.y < topY - vm.notchH - 4 {
            revealed = false
            setShown(false)
        }
    }

    // MARK: Peek on song change

    func modelChanged() {
        let key = m.nowTitle.map { $0 + "|" + m.nowArtist }
        guard key != lastSong else { return }
        lastSong = key
        // Never leave the add list open for a song other than the one it was opened for.
        if vm.page == .add { vm.page = .main }
        guard enabled, key != nil, vm.mode == .collapsed, shown else { return }
        vm.mode = .peek
        peekEnd?.cancel()
        let w = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated {
                if self?.vm.mode == .peek { self?.vm.mode = .collapsed }
            }
        }
        peekEnd = w
        DispatchQueue.main.asyncAfter(deadline: .now() + 3.5, execute: w)
    }
}

/// Width of the "ear" beside the notch that holds the art / badge.
func earWidth(_ notchH: CGFloat) -> CGFloat { notchH + 4 }
