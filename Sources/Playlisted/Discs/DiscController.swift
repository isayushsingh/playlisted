//
//  DiscController.swift
//  Playlisted
//
//  The full-screen player: a borderless window over the whole display (menu bar and notch
//  included) with the disc row and the controls. Opened from the artwork or the ⋯ menu,
//  closed with Esc or ✕. The scene is built on open and thrown away on close, so the app
//  costs nothing extra while it's closed; only the list of recent songs is kept (and saved).
//

import AppKit
import SceneKit
import SwiftUI

/// Borderless windows can't become key by default; this one needs the keyboard (Esc, Space, ← →).
final class DiscWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

/// The next song in the playlist or album, when shuffle is off (Music doesn't share the
/// shuffle order or radio/autoplay queues). Empty output = unknown.
let nextTrackScript = """
tell application "Music"
    if shuffle enabled then return ""
    try
        set p to current playlist
        set i to index of current track
        if i < (count of tracks of p) then
            set t to track (i + 1) of p
            return (name of t) & tab & (artist of t)
        end if
    end try
    return ""
end tell
"""

@MainActor
final class DiscController: ObservableObject {
    let m: Model
    private(set) var history = DiscHistory.load()
    /// The next song ("Title · Artist") when Music says what it is; shown as text.
    @Published var upNext: String?
    private var lastKey: String?
    private weak var lastArt: NSImage?
    private var artRequested = Set<String>()

    private var window: DiscWindow?
    private(set) var view: SCNView?
    private var stage: DiscStage?
    private var row: DiscRow?
    private var keyMonitor: Any?
    private var syncTimer: Timer?
    private var ringWork: DispatchWorkItem?
    private var previousApp: NSRunningApplication?

    /// The hand-drawn circle around the playing disc, in view points (top-left origin).
    @Published var ring: [CGPoint] = []
    /// Bumped when the circle should draw itself again (a new song).
    @Published var ringDraw = 0
    @Published var ringVisible = false
    /// A short line at the bottom ("Not in your library").
    @Published var toast: String?
    private var toastWork: DispatchWorkItem?
    private var ringFor: String?

    @Published var dark = UserDefaults.standard.object(forKey: "discDark") as? Bool ?? true {
        didSet {
            UserDefaults.standard.set(dark, forKey: "discDark")
            stage?.apply(dark: dark)
            view?.backgroundColor = DiscStage.background(dark: dark)
            window?.backgroundColor = DiscStage.background(dark: dark)
        }
    }

    var isOpen: Bool { window != nil }

    init(model: Model) {
        m = model
        // Saved songs come back without art: it's fetched again when the player opens.
        lastKey = history.cur >= 0 ? history.entries[history.cur].key : nil
    }

    /// Called on every model change: records song changes (cheap) and updates the row if open.
    func modelChanged() {
        row?.playing = m.isPlaying
        guard let title = m.nowTitle else { return }
        let key = title + "|" + m.nowArtist
        if key != lastKey {
            lastKey = key
            lastArt = m.artwork
            let dir = history.show(title: title, artist: m.nowArtist, art: m.artwork)
            guard dir != 0 else { return }
            upNext = nil
            guard let row else { return }
            ringVisible = false
            row.sync(history, dir: dir, animated: true)
            fetchMissingArt()
            loadNext()
            scheduleRing()
        } else if m.artwork !== lastArt, let art = m.artwork {
            lastArt = art
            if history.cur >= 0, history.entries[history.cur].key == key {
                history.setArt(art, id: history.entries[history.cur].id)
            }
            row?.refreshArt(history)
        }
    }

    func toggle() { isOpen ? close() : open() }

    func open() {
        guard window == nil else { return }
        let mouse = NSEvent.mouseLocation
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(mouse) }) ?? NSScreen.main else { return }
        previousApp = NSWorkspace.shared.frontmostApplication
        m.willShow()
        modelChanged()
        if history.cur >= 0, let art = m.artwork, history.entries[history.cur].key == lastKey {
            history.setArt(art, id: history.entries[history.cur].id)
        }

        let stage = DiscStage(dark: dark)
        let row = DiscRow()
        stage.scene.rootNode.addChildNode(row.root)
        row.playing = m.isPlaying
        let v = SCNView(frame: NSRect(origin: .zero, size: screen.frame.size))
        v.scene = stage.scene
        v.pointOfView = stage.camera
        v.antialiasingMode = .multisampling4X
        v.preferredFramesPerSecond = 60
        v.rendersContinuously = false     // only draws while something moves
        v.backgroundColor = DiscStage.background(dark: dark)
        self.stage = stage; self.row = row; self.view = v
        row.sync(history, dir: 0, animated: false)

        let w = DiscWindow(contentRect: screen.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        w.level = .screenSaver
        w.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        w.isReleasedWhenClosed = false
        w.hasShadow = false
        w.backgroundColor = DiscStage.background(dark: dark)
        w.contentView = NSHostingView(rootView: DiscScreen(m: m, c: self))
        w.setFrame(screen.frame, display: true)
        w.alphaValue = 0
        window = w

        NSApp.activate(ignoringOtherApps: true)
        w.makeKeyAndOrderFront(nil)
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.35
            w.animator().alphaValue = 1
        }
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] e in
            let code = e.keyCode
            let handled = MainActor.assumeIsolated { self?.key(code) ?? false }
            return handled ? nil : e
        }
        syncTimer = Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.m.syncPlayback() }
        }
        ringFor = nil
        fetchMissingArt()
        loadNext()
        scheduleRing(after: 0.5)
    }

    private func key(_ code: UInt16) -> Bool {
        switch code {
        case 53: close()                      // Esc
        case 49: m.command(.playPause)        // Space
        case 123: m.command(.previous)        // ←
        case 124: m.command(.next)            // →
        default: return false
        }
        return true
    }

    func close() {
        guard let w = window else { return }
        window = nil
        if let k = keyMonitor { NSEvent.removeMonitor(k); keyMonitor = nil }
        syncTimer?.invalidate(); syncTimer = nil
        ringWork?.cancel()
        ringVisible = false
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.25
            w.animator().alphaValue = 0
        }, completionHandler: { [weak self] in
            MainActor.assumeIsolated {
                w.orderOut(nil)
                w.contentView = nil
                self?.view?.scene = nil
                self?.view = nil; self?.stage = nil; self?.row = nil
                if let app = self?.previousApp, app != NSRunningApplication.current { app.activate() }
                self?.previousApp = nil
            }
        })
    }

    /// A click on the scene: a past disc plays that song again, if it's in the library.
    func click(at p: CGPoint, in size: CGSize) {
        guard let view, let row else { return }
        // SwiftUI's origin is top-left; SceneKit's view uses AppKit's bottom-left.
        let hits = view.hitTest(CGPoint(x: p.x, y: size.height - p.y), options: [.searchMode: SCNHitTestSearchMode.closest.rawValue])
        guard let node = hits.first?.node, let id = row.entryID(for: node),
              let e = history.entries.first(where: { $0.id == id }),
              history.cur < 0 || history.entries[history.cur].id != id else { return }
        m.playFromLibrary(title: e.title, artist: e.artist) { [weak self] ok in
            if !ok { self?.say("“\(e.title)” isn’t in your library, so it can’t be played from here") }
        }
    }

    private func say(_ text: String) {
        toast = text
        toastWork?.cancel()
        let w = DispatchWorkItem { [weak self] in self?.toast = nil }
        toastWork = w
        DispatchQueue.main.asyncAfter(deadline: .now() + 3, execute: w)
    }

    /// The row leans a little toward the pointer, so the shine moves.
    func tilt(_ p: CGPoint, in size: CGSize) {
        guard let row, size.width > 0, size.height > 0 else { return }
        let dx = p.x / size.width - 0.5, dy = p.y / size.height - 0.5
        SCNTransaction.begin()
        SCNTransaction.animationDuration = 0.6
        row.root.eulerAngles = SCNVector3(dy * 0.08, dx * 0.1, 0)
        SCNTransaction.commit()
    }

    // MARK: Artwork for past and next songs

    /// Covers for the discs on screen that don't have one yet (e.g. songs from an earlier launch).
    private func fetchMissingArt() {
        guard isOpen else { return }
        let lo = max(0, history.cur - DiscRow.keep), hi = min(history.entries.count - 1, history.cur + 1)
        guard lo <= hi else { return }
        for e in history.entries[lo...hi] where e.art == nil {
            art(for: e.title, e.artist) { [weak self] img in
                guard let self else { return }
                self.history.setArt(img, id: e.id)
                self.row?.refreshArt(self.history)
            }
        }
    }

    /// Uses the model's cache, else Apple's public iTunes search (title + artist only).
    private func art(for title: String, _ artist: String, done: @escaping (NSImage) -> Void) {
        let key = title + "|" + artist
        if let c = m.artCache[key] { done(c); return }
        guard !artRequested.contains(key) else { return }
        artRequested.insert(key)
        let region = Locale.current.region?.identifier ?? "US"
        DispatchQueue.global(qos: .utility).async {
            var data: Data?
            for c in (region == "US" ? ["US"] : [region, "US"]) {
                if let d = itunesArt(title: title, artist: artist, country: c) { data = d; break }
            }
            DispatchQueue.main.async {
                self.artRequested.remove(key)
                guard let data, let img = NSImage(data: data) else { return }
                self.m.artCache[key] = img
                done(img)
            }
        }
    }

    /// Asks Music for the next song (shown as "Up next" text when known).
    private func loadNext() {
        guard isOpen, musicRunning() else { return }
        let playing = lastKey
        DispatchQueue.global(qos: .userInitiated).async {
            let r = osa(nextTrackScript)
            let f = r.out.components(separatedBy: "\t")
            DispatchQueue.main.async {
                guard self.isOpen, self.lastKey == playing else { return }
                let known = r.ok && f.count == 2 && !f[0].isEmpty
                self.upNext = known ? (f[1].isEmpty ? f[0] : f[0] + " · " + f[1]) : nil
            }
        }
    }

    // MARK: Hand-drawn circle

    /// Once the discs have settled, outline the playing one; a new song draws the circle again.
    private func scheduleRing(after delay: Double = 1.1) {
        ringWork?.cancel()
        let w = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated { self?.updateRing() }
        }
        ringWork = w
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: w)
    }

    private func updateRing() {
        guard let row, let view, history.cur >= 0 else { ringVisible = false; return }
        let h = view.bounds.height
        ring = row.currentOutline().map { p in
            let q = view.projectPoint(p)
            return CGPoint(x: q.x, y: h - q.y)
        }
        let key = history.entries[history.cur].key
        if key != ringFor { ringFor = key; ringDraw += 1 }
        ringVisible = true
    }
}
