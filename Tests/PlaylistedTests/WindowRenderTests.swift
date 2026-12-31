import XCTest
import SwiftUI
@testable import Playlisted

/// Renders the Playlisted window with made-up songs to PNGs, to look at the design without
/// opening the app. Opt-in: PLAYLISTED_RENDER=/some/folder swift test --filter WindowRenderTests
@MainActor
final class WindowRenderTests: XCTestCase {
    static let songs: [(String, String, String, Int)] = [
        ("Midnight Static", "Juniper Coast", "Static Bloom", 1), ("Midnight Static", "Juniper Coast", "Midnight Static - Single", 1),
        ("Paper Lanterns", "The Velvet Hours", "Paper Lanterns", 3), ("Paper Lanterns", "The Velvet Hours", "Lanterns (Deluxe Edition)", 3),
        ("Paper Lanterns", "The Velvet Hours", "Live at the Roundhouse", 3), ("Ocean Drive", "Saltwater", "Coastlines", 2),
        ("Golden Hour Drive", "Saltwater", "Coastlines", 5), ("Golden Hour Drive", "Saltwater", "Golden Hour Drive - Single", 1),
        ("Static Bloom", "Juniper Coast", "Static Bloom", 2), ("Sunday Reset", "Maple & Moth", "Small Rooms", 4),
        ("Night Swim", "Maple & Moth feat. Juniper Coast", "Small Rooms", 6), ("Glass Harbour", "Saltwater", "Coastlines", 7),
        ("Velvet Morning", "The Velvet Hours", "Lanterns (Deluxe Edition)", 1), ("Low Tide", "Saltwater", "Coastlines", 8),
        ("Sea Glass", "Saltwater", "Coastlines", 3),
    ]

    static let genres = ["Juniper Coast": "Indie Pop", "The Velvet Hours": "Alternative", "Saltwater": "Electronic", "Maple & Moth": "Folk"]
    static let years = ["Static Bloom": 2019, "Midnight Static - Single": 2018, "Paper Lanterns": 2011, "Lanterns (Deluxe Edition)": 2012,
                        "Live at the Roundhouse": 2014, "Coastlines": 2021, "Golden Hour Drive - Single": 2020, "Small Rooms": 2016]

    func model() -> Model {
        let m = Model()
        var lib: [LibTrack] = []
        for (i, s) in Self.songs.enumerated() {
            var t = LibTrack(id: String(format: "ID%02d", i), cls: "shared track", cloud: i == 4 ? "no longer available" : "subscription",
                             plays: (i * 7) % 23, lastPlayed: Date().addingTimeInterval(Double(-i) * 86400 * 3), added: nil,
                             title: s.0, artist: s.1, album: s.2, albumArtist: "", tkey: titleKey(s.0), akeys: artistKeys(s.1))
            t.trackNo = s.3; t.discNo = 1; t.favorited = i % 3 == 0; t.onMac = i > 8
            t.genre = Self.genres[s.1.components(separatedBy: " feat.")[0]] ?? ""
            t.year = Self.years[s.2] ?? 0
            t.duration = 150 + Int(fnv(s.0) % 140)   // the same song is the same length on every album (Several copies)
            lib.append(t)
        }
        // One of your own files that has gone missing, with no year or genre (File missing, Details).
        var own = LibTrack(id: "OWN1", cls: "file track", cloud: "ineligible", plays: 0, lastPlayed: nil, added: Date().addingTimeInterval(-86400 * 3),
                           title: "Harbour Demo", artist: "Saltwater", album: "Basement Tapes", albumArtist: "", tkey: titleKey("Harbour Demo"), akeys: artistKeys("Saltwater"))
        own.duration = 188
        lib.append(own)
        m.setLibrary(lib)
        m.foundDetails = ["OWN1": FoundDetails(year: 2019, genre: "Electronic", artworkURL: nil)]
        m.missingArtwork = ["OWN1"]
        m.changeLog = [ChangeRecord(id: "C1", text: "Kept one copy of “Golden Hour Drive”", when: Date().addingTimeInterval(-3600 * 3)),
                       ChangeRecord(id: "C2", text: "Added 3 songs to “gym”", when: Date().addingTimeInterval(-86400 * 2))]
        m.lastEdit = DetailsUndo(label: "Year of “Harbour Demo”", edits: [])
        let lists = ["late night drives", "chill vibes only", "running 5k", "gym", "sunday morning"]
        var entries: [Song] = []
        for (i, t) in lib.enumerated() where i % 2 == 0 || i > 8 {
            for p in lists where (i + p.count) % 3 == 0 || p == "late night drives" && i < 6 {
                entries.append(Song(id: t.id, title: t.title, artist: t.artist, playlist: p, playlistID: "P" + p,
                                    added: Date().addingTimeInterval(Double(-(i * 5 + p.count)) * 86400), tkey: t.tkey, akeys: t.akeys,
                                    duration: Double(150 + (i * 37) % 140)))
            }
        }
        // A friend's song in a collaborative playlist: not in the library.
        entries.append(Song(id: "F1", title: "Harbour Lights", artist: "Saltwater", playlist: "late night drives", playlistID: "Plate night drives",
                            added: Date().addingTimeInterval(-3600 * 5), tkey: titleKey("Harbour Lights"), akeys: artistKeys("Saltwater"), duration: 214))
        // The same song twice in "gym" (Repeats).
        if let g = entries.first(where: { $0.playlist == "gym" }) { entries.append(g) }
        m.index(entries)
        m.playlistDuration = Dictionary(grouping: entries, by: \.playlist).mapValues { $0.reduce(0) { $0 + $1.duration } }
        m.allPlaylists = lists
        m.playlistIDs = Dictionary(uniqueKeysWithValues: lists.map { ($0, "P" + $0) })
        m.folders = [PlaylistFolder(id: "F1", name: "Workout", parentID: "")]
        m.playlistFolder = ["running 5k": "F1", "gym": "F1"]
        m.pinned = ["late night drives"]
        m.removedSongs = [RemovedSong(id: "X1", title: "Harbour Lights", artist: "Saltwater", album: "Coastlines", playlists: ["gym", "late night drives"], when: Date().addingTimeInterval(-7200))]
        m.albumChanges = [AlbumChange(id: "ID06", title: "Golden Hour Drive", artist: "Saltwater", from: "Coastlines", to: "Coastlines (Deluxe)", when: Date().addingTimeInterval(-86400))]
        m.updated = Date()
        // A made-up song playing, so the playing row, the turning record and its progress ring show.
        m.nowTitle = "Low Tide"; m.nowArtist = "Saltwater"; m.nowID = "ID13"
        m.isPlaying = true; m.duration = 210; m.basePosition = 84; m.stamp = Date()
        return m
    }

    func fnv(_ s: String) -> UInt32 { var h: UInt32 = 2166136261; for b in s.utf8 { h = (h ^ UInt32(b)) &* 16777619 }; return h }

    /// A made-up cover: a gradient, a sun and a horizon, coloured from the album name. Never real art.
    static func cover(_ seed: String) -> NSImage {
        var h: UInt32 = 2166136261
        for b in seed.utf8 { h = (h ^ UInt32(b)) &* 16777619 }
        let hue = CGFloat(h % 360) / 360, style = Int(h / 360 % 3)
        return NSImage(size: NSSize(width: 160, height: 160), flipped: false) { r in
            NSGradient(colors: [NSColor(hue: hue, saturation: 0.55, brightness: 0.95, alpha: 1),
                                NSColor(hue: (hue + 0.12).truncatingRemainder(dividingBy: 1), saturation: 0.8, brightness: 0.45, alpha: 1)])!
                .draw(in: r, angle: -90)
            NSColor(white: 1, alpha: 0.85).setFill()
            switch style {
            case 0: NSBezierPath(ovalIn: NSRect(x: 50, y: 62, width: 60, height: 60)).fill()
            case 1: for i in 0..<5 { NSBezierPath(rect: NSRect(x: 0, y: 20 + i * 14, width: 160, height: 5)).fill() }
            default: NSBezierPath(ovalIn: NSRect(x: 20, y: 20, width: 120, height: 120)).stroke(); NSBezierPath(ovalIn: NSRect(x: 70, y: 70, width: 20, height: 20)).fill()
            }
            NSColor(white: 0, alpha: 0.35).setFill()
            NSBezierPath(rect: NSRect(x: 0, y: 0, width: 160, height: 44)).fill()
            return true
        }
    }

    func testRenderWindow() throws {
        guard let dir = ProcessInfo.processInfo.environment["PLAYLISTED_RENDER"] else { throw XCTSkip("set PLAYLISTED_RENDER") }
        _ = NSApplication.shared
        let m = model()
        ArtStore.shared.offline = true
        for t in m.library { ArtStore.shared.preload(albumKey(t), Self.cover(t.album + t.artist)) }
        let played = [("Golden Hour Drive", "Saltwater"), ("Night Swim", "Maple & Moth feat. Juniper Coast"), ("Harbour Lights", "Saltwater"),
                      ("Paper Lanterns", "The Velvet Hours"), ("Sunday Reset", "Maple & Moth"), ("Midnight Static", "Juniper Coast")]
        let entries = played.enumerated().map { DiscEntry(id: $0.offset, key: $0.element.0 + $0.element.1, title: $0.element.0, artist: $0.element.1, art: nil) }
        let history = { entries }
        // "playlist" = the Playlists page opened on one playlist (its details).
        let sections: [(WindowSection, String)] = [(.overview, "overview"), (.repeats, "repeats"), (.details, "details"),
            (.broken, "missing"), (.collections, "collections"), (.compare, "compare"), (.history, "changes"), (.copies, "copies"), (.splits, "splits"), (.broken, "broken"), (.removed, "removed"),
            (.changed, "changed"), (.artists, "artists"), (.genres, "genres"), (.playlists, "playlists"), (.playlists, "playlist"), (.onMac, "onMac"),
            (.history, "history"), (.settings, "settings")]
        for dark in [true, false] {
            for (s, file) in sections {
                let nav = WindowNav(); nav.section = s
                if file == "genres" { nav.browse = BrowseFilter(genre: "electronic", artist: "saltwater", album: "saltwater|coastlines") }
                if file == "playlist" { nav.playlist = "late night drives" }
                if file == "missing" { nav.missingFirst = true }
                if file == "changes" { nav.changesFirst = true }
                if file == "collections" { nav.collection = .live }
                if file == "compare" { nav.compare = ("late night drives", "gym") }
                let w = makeAppWindow(m: m, nav: nav, history: history)
                w.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
                w.setFrameOrigin(NSPoint(x: -20000, y: -20000))   // off every screen: never flashes up
                w.orderFront(nil)
                for _ in 0..<6 { RunLoop.main.run(until: Date().addingTimeInterval(0.15)) }
                // A real window capture (vibrancy, the sidebar) when allowed, else an offscreen draw.
                var png: Data?
                if let cg = CGWindowListCreateImage(.null, .optionIncludingWindow, CGWindowID(w.windowNumber), [.boundsIgnoreFraming, .bestResolution]) {
                    png = NSBitmapImageRep(cgImage: cg).representation(using: .png, properties: [:])
                }
                if png == nil {
                    let view = w.contentView!.superview!
                    guard let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { continue }
                    view.cacheDisplay(in: view.bounds, to: rep)
                    png = rep.representation(using: .png, properties: [:])
                }
                try png!.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(file)-\(dark ? "dark" : "light").png"))
                w.orderOut(nil)
            }
        }
    }

    /// The first-run tour, every step, light and dark (tour-<step>-<mode>.png).
    func testRenderTour() throws {
        guard let dir = ProcessInfo.processInfo.environment["PLAYLISTED_RENDER"] else { throw XCTSkip("set PLAYLISTED_RENDER") }
        _ = NSApplication.shared
        for dark in [true, false] {
            for step in 0...WelcomeView.titles.count {   // the extra one = step 2 with the notch open
                var view = WelcomeView(notch: true, current: nil, step: step == WelcomeView.titles.count ? 1 : step, section: step == 4 ? .artists : nil) { _, _, _ in }
                view.notchOpen = step == WelcomeView.titles.count
                let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 720, height: 580), styleMask: [.titled, .closable, .fullSizeContentView],
                                 backing: .buffered, defer: false)
                w.titlebarAppearsTransparent = true
                w.titleVisibility = .hidden
                w.isReleasedWhenClosed = false
                let hc = NSHostingController(rootView: view)
                hc.sizingOptions = []
                w.contentViewController = hc
                w.setContentSize(NSSize(width: 720, height: 580))
                w.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
                w.setFrameOrigin(NSPoint(x: -20000, y: -20000))
                w.orderFront(nil)
                for _ in 0..<6 { RunLoop.main.run(until: Date().addingTimeInterval(0.15)) }
                guard let cg = CGWindowListCreateImage(.null, .optionIncludingWindow, CGWindowID(w.windowNumber), [.boundsIgnoreFraming, .bestResolution]),
                      let png = NSBitmapImageRep(cgImage: cg).representation(using: .png, properties: [:]) else { continue }
                try png.write(to: URL(fileURLWithPath: dir).appendingPathComponent("tour-\(step + 1)-\(dark ? "dark" : "light").png"))
                w.orderOut(nil)
            }
        }
    }
}
