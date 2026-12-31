//
//  AppWindow.swift
//  Playlisted
//
//  The Playlisted window: the notch stays the everyday part (and the only player); this window
//  holds what doesn't fit in a glance. Editorial look (Editorial.swift): a paper sidebar with a
//  numbered index, big condensed mastheads, covers on every row.
//  - Tidy up: at a glance, several copies, repeats in a playlist, split albums, won't play (greyed out
//    or file missing), fix details, removed songs, changed by Music (LibrarySection.swift,
//    CompanionPanes.swift)
//  - Browse: artists, genres › artists › albums (GenreBrowser.swift), collections, playlists and
//    groups, compare two playlists, on this Mac, history; Settings (BrowsePanes.swift, CompanionPanes.swift)
//  The app gets a Dock icon while the window is open and goes back to living in the notch when
//  it closes.
//

import AppKit
import SwiftUI

enum WindowSection: String, Hashable, CaseIterable {
    case overview, copies, repeats, splits, broken, details, removed, changed
    case artists, genres, collections, playlists, compare, onMac, history
    case settings

    /// Its number in the sidebar (01…16).
    var number: Int { (Self.allCases.firstIndex(of: self) ?? 0) + 1 }
    var group: String { self == .settings ? "Settings" : (number <= WindowSection.changed.number ? "Tidy up" : "Browse") }
    /// "Tidy up · 03", over each page's title.
    var kicker: String { group + " · " + String(format: "%02d", number) }

    var title: String {
        switch self {
        case .overview: return "At a glance"
        case .copies: return "Several copies"
        case .repeats: return "Repeats"
        case .splits: return "Split albums"
        case .broken: return "Won’t play"
        case .details: return "Fix details"
        case .removed: return "Removed songs"
        case .changed: return "Changed by Music"
        case .artists: return "Artists"
        case .genres: return "Genres"
        case .collections: return "Collections"
        case .playlists: return "Playlists"
        case .compare: return "Compare"
        case .onMac: return "On this Mac"
        case .history: return "History"
        case .settings: return "Settings"
        }
    }
}

final class WindowNav: ObservableObject {
    @Published var section: WindowSection = .overview
    /// A playlist to open on the Playlists page (its details) when the page appears.
    var playlist: String?
    /// Where the Genres page starts (a genre, artist or album picked).
    var browse: BrowseFilter?
    /// The collection the Collections page opens on.
    var collection: SongCollection?
    /// The two playlists the Compare page starts with.
    var compare: (String?, String?) = (nil, nil)
    /// Open Won’t play on its “File missing” tab.
    var missingFirst = false
    /// History opens on Changes instead of Plays.
    var changesFirst = false

    /// Goes to a section (from an overview tile).
    func go(_ s: WindowSection, collection: SongCollection? = nil, missing: Bool = false) {
        self.collection = collection
        missingFirst = missing
        section = s
    }
}

@MainActor
final class AppWindowController: NSObject, NSWindowDelegate {
    let m: Model
    let history: () -> [DiscEntry]
    private let nav = WindowNav()
    private var window: NSWindow?

    init(model: Model, history: @escaping () -> [DiscEntry]) {
        m = model
        self.history = history
    }

    /// Opens the window, on `section` if given (else where it was left).
    func show(_ section: WindowSection? = nil) {
        if let section { nav.section = section }
        if window == nil {
            let w = makeAppWindow(m: m, nav: nav, history: history)
            w.isReleasedWhenClosed = false
            w.delegate = self
            w.setFrameAutosaveName("PlaylistedWindow")
            if !w.setFrameUsingName("PlaylistedWindow") { w.center() }
            window = w
        }
        NSApp.setActivationPolicy(.regular)        // a Dock icon and ⌘-Tab while the window is open
        m.refresh(queueIfBusy: true)
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }

    func windowWillClose(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
    }
}

/// The window and its SwiftUI content (shared with the render test).
@MainActor func makeAppWindow(m: Model, nav: WindowNav, history: @escaping () -> [DiscEntry]) -> NSWindow {
    let host = NSHostingController(rootView: AppWindowView(m: m, nav: nav, history: history))
    // Don't let SwiftUI size the window from its content: a long list would make it as tall as
    // the list and push everything off the top.
    host.sizingOptions = []
    let w = NSWindow(contentViewController: host)
    w.styleMask = [.titled, .closable, .resizable, .miniaturizable, .fullSizeContentView]
    w.title = "Playlisted"
    w.titleVisibility = .hidden
    w.titlebarAppearsTransparent = true
    w.backgroundColor = Paper.nsBackground
    w.minSize = NSSize(width: 920, height: 580)
    w.setContentSize(NSSize(width: 1120, height: 740))
    return w
}

// MARK: - Root

struct AppWindowView: View {
    @Environment(\.colorScheme) var scheme
    @ObservedObject var m: Model
    @ObservedObject var nav: WindowNav
    let history: () -> [DiscEntry]

    var body: some View {
        let p = Paper(scheme)
        HStack(spacing: 0) {
            Sidebar(m: m, nav: nav)
            Rectangle().fill(p.line).frame(width: 1)
            detail
                .id(nav.section)
                .transition(.opacity.combined(with: .offset(y: 6)))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .animation(.easeOut(duration: 0.22), value: nav.section)
        .background(p.bg)
        .sheet(item: $m.editingTrack) { t in
            EditDetailsSheet(m: m, t: t).environment(\.paper, p)
        }
        .ignoresSafeArea()
        .environment(\.paper, p)
        .tint(Paper.accent)
        .frame(minWidth: 920, minHeight: 580)
    }

    @ViewBuilder var detail: some View {
        switch nav.section {
        case .overview: OverviewPane(m: m, nav: nav)
        case .copies: CopiesPane(m: m)
        case .repeats: RepeatsPane(m: m)
        case .splits: SplitsPane(m: m)
        case .broken: BrokenPane(m: m, missing: nav.missingFirst)
        case .details: DetailsPane(m: m)
        case .removed: RemovedPane(m: m)
        case .changed: ChangedPane(m: m)
        case .artists: ArtistsPane(m: m)
        case .genres: GenresPane(m: m, start: nav.browse)
        case .collections: CollectionsPane(m: m, start: nav.collection)
        case .playlists: PlaylistsPane(m: m, open: nav.playlist)
        case .compare: ComparePane(m: m, a: nav.compare.0, b: nav.compare.1)
        case .onMac: OnMacPane(m: m)
        case .history: HistoryPane(m: m, entries: history(), changes: nav.changesFirst)
        case .settings: SettingsPane(m: m)
        }
    }
}

// MARK: - Sidebar

struct Sidebar: View {
    @Environment(\.paper) var p
    @ObservedObject var m: Model
    @ObservedObject var nav: WindowNav

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                GrooveMark(color: p.ink).frame(width: 20, height: 20)
                Text("playlisted").font(.system(size: 21, weight: .heavy)).tracking(-1).foregroundStyle(p.ink)
            }
            .padding(.top, 52).padding(.bottom, 22)

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 0) {
                    Mono("Tidy up", size: 9.5, color: p.faint).padding(.bottom, 6)
                    item(.overview)
                    item(.copies, m.duplicates.count)
                    item(.repeats, m.repeats.count)
                    item(.splits, m.splits.count)
                    item(.broken, m.stats.broken + m.stats.fileMissing)
                    item(.details)
                    item(.removed, m.removedSongs.count)
                    item(.changed, m.albumChanges.count)

                    Mono("Browse", size: 9.5, color: p.faint).padding(.top, 18).padding(.bottom, 6)
                    ForEach([WindowSection.artists, .genres, .collections, .playlists, .compare, .onMac, .history], id: \.self) { item($0) }
                }
            }
            Spacer(minLength: 12)
            item(.settings)
            NowPlayingNote(m: m).padding(.top, 14).padding(.bottom, 22)
        }
        .padding(.horizontal, 22)
        .frame(width: 230)
    }

    func item(_ s: WindowSection, _ count: Int = 0) -> some View {
        SidebarItem(n: s.number, title: s.title, count: count, on: nav.section == s) { nav.go(s) }
    }
}

struct SidebarItem: View {
    @Environment(\.paper) var p
    let n: Int
    let title: String
    let count: Int
    let on: Bool
    let action: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Text(String(format: "%02d", n)).font(.mono(9.5)).foregroundStyle(on ? Paper.accent : p.faint).frame(width: 18, alignment: .leading)
                Text(title).font(.system(size: 13, weight: on ? .semibold : .regular)).foregroundStyle(on ? p.ink : p.sub)
                Spacer()
                if count > 0 { Text("\(count)").font(.mono(10)).foregroundStyle(on ? p.ink : p.faint) }
            }
            .padding(.vertical, 5).padding(.horizontal, 8)
            .background(RoundedRectangle(cornerRadius: 6).fill(on ? p.ink.opacity(0.07) : (hover ? p.ink.opacity(0.035) : Color.clear)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.horizontal, -8)
        .onHover { hover = $0 }
    }
}

/// What's playing, as a small printed note (the controls live in the notch).
struct NowPlayingNote: View {
    @Environment(\.paper) var p
    @ObservedObject var m: Model
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Rule()
            HStack(spacing: 6) {
                Mono(m.nowTitle == nil ? "Nothing playing" : (m.isPlaying ? "Now playing" : "Paused"), size: 9, color: m.isPlaying ? Paper.accent : p.faint)
                if m.nowTitle != nil && m.isPlaying { Equalizer(playing: true, tint: Paper.accent).scaleEffect(0.8) }
            }
            if let t = m.nowTitle {
                HStack(spacing: 10) {
                    // A tiny record: the cover as its label, turning while it plays.
                    ZStack {
                        Circle().fill(Color(white: 0.06))
                        Spin(on: m.isPlaying, period: 5) {
                            Group {
                                if let a = m.artwork {
                                    Image(nsImage: a).resizable().aspectRatio(contentMode: .fill)
                                } else {
                                    Cover(key: "#now" + t, trackID: nil, size: 22, seed: t)
                                }
                            }
                            .frame(width: 22, height: 22).clipShape(Circle())
                        }
                        Circle().fill(p.bg).frame(width: 3.5, height: 3.5)
                    }
                    .frame(width: 34, height: 34)
                    .shadow(color: .black.opacity(0.25), radius: 3, y: 1.5)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(t).font(.system(size: 12, weight: .semibold)).foregroundStyle(p.ink).lineLimit(1)
                        Mono(m.nowArtist, size: 9)
                    }
                }
            }
        }
    }
}

// MARK: - Page

/// A section: masthead, content, footer.
struct Page<Trailing: View, Content: View>: View {
    @ObservedObject var m: Model
    let kicker: String
    let title: String
    let line: String
    var footer = true
    @ViewBuilder var trailing: Trailing
    @ViewBuilder var content: Content

    var body: some View {
        VStack(spacing: 0) {
            Masthead(kicker: kicker, title: title, line: line) { trailing }
            Rule().padding(.horizontal, 36)
            content.frame(maxWidth: .infinity, maxHeight: .infinity)
            if footer { Footer(m: m) }
        }
    }
}

extension Page where Trailing == EmptyView {
    init(m: Model, kicker: String, title: String, line: String, footer: Bool = true, @ViewBuilder content: () -> Content) {
        self.init(m: m, kicker: kicker, title: title, line: line, footer: footer, trailing: { EmptyView() }, content: content)
    }
}

/// Shown instead of a list until Music has been read.
@MainActor @ViewBuilder func libraryGate<Content: View>(_ m: Model, @ViewBuilder content: () -> Content) -> some View {
    if !musicRunning() && m.library.isEmpty {
        Blank(title: "Music isn’t open", text: "Open Music, then click ⟳ at the bottom right.")
    } else if m.library.isEmpty {
        VStack(spacing: 12) { ProgressView(); Mono("Reading your library") }.frame(maxWidth: .infinity, maxHeight: .infinity)
    } else {
        content()
    }
}

/// A scrolling column of song rows with the column labels on top.
struct SongList: View {
    @ObservedObject var m: Model
    let tracks: [LibTrack]
    var showArtist = true
    var body: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                SongHeader().padding(.top, 16)
                ForEach(Array(tracks.enumerated()), id: \.element.id) { i, t in
                    SongLine(m: m, index: i + 1, t: t, showArtist: showArtist)
                }
            }
            .padding(.horizontal, 26).padding(.bottom, 24)
        }
    }
}
