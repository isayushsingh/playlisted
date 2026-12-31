//
//  Editorial.swift
//  Playlisted
//
//  The window's look, made to sit next to the black notch: printed-page editorial. Off-white
//  paper (ink black in dark mode), huge condensed headlines, mono uppercase labels, numbered rows
//  with album covers, hairline rules, one blue accent, a vinyl record for artists.
//

import AppKit
import SwiftUI

// MARK: - Paper and ink

struct Paper {
    let bg: Color
    let ink: Color
    let sub: Color
    let faint: Color
    let line: Color
    let card: Color
    let dark: Bool

    init(_ scheme: ColorScheme) {
        dark = scheme == .dark
        if dark {
            bg = Color(red: 0.055, green: 0.055, blue: 0.06)
            ink = Color(red: 0.95, green: 0.95, blue: 0.93)
            card = Color.white.opacity(0.045)
        } else {
            bg = Color(red: 0.957, green: 0.953, blue: 0.933)
            ink = Color(red: 0.07, green: 0.07, blue: 0.07)
            card = Color.white.opacity(0.75)
        }
        sub = ink.opacity(0.58)
        faint = ink.opacity(0.34)
        line = ink.opacity(0.12)
    }

    static let accent = Color.brand
    static let alert = Color(red: 0.86, green: 0.2, blue: 0.2)
    /// The copy that stays (Keep / Remove cards).
    static let keep = Color(red: 0.17, green: 0.62, blue: 0.36)

    /// The window background for AppKit (changes with the appearance).
    static let nsBackground = NSColor(name: nil) { a in
        a.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(red: 0.055, green: 0.055, blue: 0.06, alpha: 1)
            : NSColor(red: 0.957, green: 0.953, blue: 0.933, alpha: 1)
    }
}

private struct PaperKey: EnvironmentKey { static let defaultValue = Paper(.light) }
extension EnvironmentValues {
    var paper: Paper {
        get { self[PaperKey.self] }
        set { self[PaperKey.self] = newValue }
    }
}

extension Font {
    /// Huge condensed headline (page titles, artist names).
    static func display(_ size: CGFloat) -> Font { .system(size: size, weight: .heavy).width(.condensed) }
    static func mono(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font { .system(size: size, weight: weight, design: .monospaced) }
}

// MARK: - Type

/// Mono, uppercase, spaced out: labels, kickers, meta.
struct Mono: View {
    @Environment(\.paper) var p
    let text: String
    var size: CGFloat = 10.5
    var color: Color? = nil
    var weight: Font.Weight = .regular
    init(_ text: String, size: CGFloat = 10.5, color: Color? = nil, weight: Font.Weight = .regular) {
        self.text = text; self.size = size; self.color = color; self.weight = weight
    }
    var body: some View {
        Text(text.uppercased()).font(.mono(size, weight)).tracking(size * 0.06).foregroundStyle(color ?? p.sub).lineLimit(1)
    }
}

struct Rule: View {
    @Environment(\.paper) var p
    var strong = false
    var body: some View { Rectangle().fill(strong ? p.ink : p.line).frame(height: strong ? 1.5 : 1) }
}

/// Page header: kicker, a huge headline, a mono line under it, actions on the right.
struct Masthead<Trailing: View>: View {
    @Environment(\.paper) var p
    let kicker: String
    let title: String
    let line: String
    var size: CGFloat = 64
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(alignment: .bottom, spacing: 20) {
            VStack(alignment: .leading, spacing: 8) {
                Mono(kicker, color: Paper.accent, weight: .medium)
                Text(title.uppercased())
                    .font(.display(size)).tracking(-size * 0.035)
                    .foregroundStyle(p.ink)
                    .lineLimit(2).minimumScaleFactor(0.45)
                    .fixedSize(horizontal: false, vertical: true)
                Mono(line, size: 10.5)
            }
            Spacer(minLength: 12)
            trailing
        }
        .padding(.horizontal, 36).padding(.top, 46).padding(.bottom, 22)
    }
}

extension Masthead where Trailing == EmptyView {
    init(kicker: String, title: String, line: String, size: CGFloat = 64) {
        self.init(kicker: kicker, title: title, line: line, size: size) { EmptyView() }
    }
}

// MARK: - Controls

/// Black (or ink) capsule button with mono caps, like the reference's "VIEW MORE".
struct InkButton: View {
    @Environment(\.paper) var p
    @Environment(\.isEnabled) var enabled
    let title: String
    var symbol: String? = nil
    var filled = true
    var color: Color? = nil
    let action: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let symbol { Image(systemName: symbol).font(.system(size: 10, weight: .bold)) }
                Text(title.uppercased()).font(.mono(10.5, .semibold)).tracking(0.8)
            }
            .foregroundStyle(filled ? p.bg : (color ?? p.ink))
            .padding(.horizontal, 14).frame(height: 30)
            .background(Capsule().fill(filled ? (color ?? p.ink) : Color.clear))
            .overlay(Capsule().strokeBorder(filled ? Color.clear : (color ?? p.ink).opacity(0.35), lineWidth: 1))
            .opacity(enabled ? (hover ? 0.85 : 1) : 0.35)
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
    }
}

/// Two clicks: the second says exactly what happens, in red.
struct ConfirmButton: View {
    let title: String
    let confirm: String
    let action: () -> Void
    @State private var armed = false
    var body: some View {
        HStack(spacing: 8) {
            if armed {
                InkButton(title: "Cancel", filled: false) { armed = false }
                InkButton(title: confirm, color: Paper.alert) { armed = false; action() }
            } else {
                InkButton(title: title) { armed = true }
            }
        }
    }
}

/// Mono caps tabs with an underline under the chosen one.
struct TabStrip<T: Hashable>: View {
    @Environment(\.paper) var p
    let items: [(T, String)]
    @Binding var selection: T
    var body: some View {
        HStack(spacing: 22) {
            ForEach(items, id: \.0) { value, title in
                let on = value == selection
                Button { selection = value } label: {
                    VStack(spacing: 5) {
                        Text(title.uppercased()).font(.mono(10.5, on ? .semibold : .regular)).tracking(0.8)
                            .foregroundStyle(on ? p.ink : p.sub)
                        Rectangle().fill(on ? p.ink : Color.clear).frame(height: 1.5)
                    }
                    .fixedSize()
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }
}

/// Search with an underline instead of a box.
struct LineSearch: View {
    @Environment(\.paper) var p
    let prompt: String
    @Binding var text: String
    var body: some View {
        VStack(spacing: 4) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass").font(.system(size: 11)).foregroundStyle(p.faint)
                TextField("", text: $text, prompt: Text(prompt).foregroundColor(p.faint))
                    .textFieldStyle(.plain).font(.system(size: 12.5)).foregroundStyle(p.ink)
                if !text.isEmpty {
                    Button { text = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(p.faint) }.buttonStyle(.plain)
                }
            }
            Rectangle().fill(p.line).frame(height: 1)
        }
    }
}

struct Blank: View {
    @Environment(\.paper) var p
    let title: String
    var text: String = ""
    var body: some View {
        VStack(spacing: 10) {
            Text(title.uppercased()).font(.display(30)).tracking(-0.8).foregroundStyle(p.ink.opacity(0.2))
            if !text.isEmpty {
                Text(text).font(.system(size: 12.5)).foregroundStyle(p.sub).multilineTextAlignment(.center).frame(maxWidth: 380)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(40)
    }
}

/// The page's bottom line: what's happening, and ⟳.
struct Footer: View {
    @Environment(\.paper) var p
    @ObservedObject var m: Model
    var body: some View {
        VStack(spacing: 0) {
            Rule()
            HStack(spacing: 8) {
                if let b = m.tidyBusy {
                    ProgressView().controlSize(.mini)
                    Mono(b, color: p.ink)
                } else if let msg = m.tidyMessage {
                    Circle().fill(Paper.accent).frame(width: 6, height: 6)
                    Mono(msg, color: p.ink)
                } else if m.loading {
                    ProgressView().controlSize(.mini)
                    Mono("Reading your library")
                } else {
                    // Like a library app's status bar: how big the library is.
                    Mono(m.library.isEmpty ? "" : librarySummary(m.stats) + " · " + plural(m.allPlaylists.count, "playlist"), color: p.faint)
                        .help("Nothing in your library changes until you confirm")
                }
                Spacer()
                if let u = m.lastEdit, m.tidyBusy == nil {
                    TextAction(title: "Undo", color: Paper.accent) { m.undoLastEdit() }
                        .help("Put back: " + u.label)
                }
                Button { m.refresh(queueIfBusy: true, force: true) } label: {
                    Image(systemName: "arrow.clockwise").font(.system(size: 11, weight: .semibold)).foregroundStyle(p.sub)
                }
                .buttonStyle(.plain).help("Read the library again").disabled(m.loading || m.tidyBusy != nil)
            }
            .padding(.horizontal, 36).frame(height: 32)
        }
    }
}

// MARK: - Covers

/// An album cover from Music (via ArtStore), or a tinted placeholder.
struct Cover: View {
    @ObservedObject private var store = ArtStore.shared
    let key: String
    let trackID: String?
    var size: CGFloat = 38
    var radius: CGFloat = 3
    var seed: String = ""

    var body: some View {
        Group {
            if let img = store.images[key] {
                Image(nsImage: img).resizable().interpolation(.high).aspectRatio(contentMode: .fill)
            } else {
                let h = hueFor(seed.isEmpty ? key : seed)
                ZStack {
                    LinearGradient(colors: [Color(hue: h, saturation: 0.35, brightness: 0.75), Color(hue: h, saturation: 0.5, brightness: 0.45)],
                                   startPoint: .topLeading, endPoint: .bottomTrailing)
                    Image(systemName: "music.note").font(.system(size: size * 0.32, weight: .semibold)).foregroundStyle(.white.opacity(0.75))
                }
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
        .onAppear { if let trackID { store.request(key, trackID: trackID) } }
    }
}

extension Cover {
    init(_ t: LibTrack, size: CGFloat = 38, radius: CGFloat = 3) {
        self.init(key: albumKey(t), trackID: t.id, size: size, radius: radius, seed: t.album + t.artist)
    }
}

/// Four covers in a square (a playlist's look).
struct Mosaic: View {
    let tracks: [LibTrack]
    let size: CGFloat
    let seed: String
    var body: some View {
        let keys = distinctAlbums(tracks, 4)
        Group {
            if keys.count >= 4 {
                VStack(spacing: 0) {
                    HStack(spacing: 0) { Cover(keys[0], size: size / 2, radius: 0); Cover(keys[1], size: size / 2, radius: 0) }
                    HStack(spacing: 0) { Cover(keys[2], size: size / 2, radius: 0); Cover(keys[3], size: size / 2, radius: 0) }
                }
            } else if let k = keys.first {
                Cover(k, size: size, radius: 0)
            } else {
                Cover(key: "#" + seed, trackID: nil, size: size, radius: 0, seed: seed)
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
    }
}

func distinctAlbums(_ tracks: [LibTrack], _ n: Int) -> [LibTrack] {
    var seen = Set<String>()
    return Array(tracks.filter { seen.insert(albumKey($0)).inserted }.prefix(n))
}

/// A record: black grooves, a sheen, the cover as its label.
struct Vinyl: View {
    @Environment(\.paper) var p
    let label: LibTrack?
    let size: CGFloat
    var caption: String = ""
    /// Turns (33⅓ rpm feel, slowed down) while one of this record's songs plays.
    var spinning = false
    /// 0…1 of the playing song, drawn as a thin ring around the record (nil = no ring).
    var progress: Double?

    var body: some View {
        ZStack {
            Circle().fill(RadialGradient(colors: [Color(white: 0.13), Color(white: 0.03)], center: .center, startRadius: 0, endRadius: size / 2))
            ForEach(0..<22, id: \.self) { i in
                Circle().stroke(Color.white.opacity(i % 3 == 0 ? 0.05 : 0.025), lineWidth: 0.6)
                    .padding(size * 0.035 + CGFloat(i) * size * 0.0135)
            }
            // The light stays put while the record turns under it.
            Circle().fill(AngularGradient(colors: [.clear, .white.opacity(0.10), .clear, .clear, .white.opacity(0.07), .clear],
                                          center: .center, angle: .degrees(20)))
            Spin(on: spinning, period: 7) {
                ZStack {
                    if let label {
                        Cover(label, size: size * 0.36, radius: size * 0.18)
                    } else {
                        Circle().fill(p.bg).frame(width: size * 0.36, height: size * 0.36)
                    }
                    Circle().fill(p.bg).frame(width: size * 0.025, height: size * 0.025)
                }
            }
            if let progress {
                Circle().trim(from: 0, to: max(0.002, min(1, progress)))
                    .stroke(Paper.accent, style: StrokeStyle(lineWidth: max(2, size * 0.008), lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .padding(-size * 0.025)
                    .animation(.linear(duration: 1), value: progress)
            }
            if !caption.isEmpty {
                Text(caption.uppercased()).font(.mono(size * 0.03, .medium)).foregroundStyle(.white.opacity(0.85))
                    .lineLimit(1).frame(width: size * 0.26, alignment: .leading)
                    .offset(x: size * 0.33)
            }
        }
        .frame(width: size, height: size)
        .shadow(color: .black.opacity(p.dark ? 0.5 : 0.22), radius: 24, y: 12)
    }
}

/// Rotates its content continuously while `on` (smoothly picks up from where it stopped).
struct Spin<Content: View>: View {
    let on: Bool
    var period: Double = 6
    @ViewBuilder var content: Content
    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: !on)) { ctx in
            let a = on ? ctx.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: period) / period * 360 : 0
            content.rotationEffect(.degrees(a))
        }
    }
}

// MARK: - Song rows

/// One numbered row: № · cover · title / ALBUM · meta · playlists.
struct SongLine: View {
    @Environment(\.paper) var p
    @ObservedObject var m: Model
    let index: Int
    let t: LibTrack
    var showArtist = true
    @State private var hover = false

    var body: some View {
        let lists = m.playlists(of: t.id)
        let now = m.isNowPlaying(t)
        HStack(spacing: 14) {
            Group {
                if now { Equalizer(playing: m.isPlaying, tint: Paper.accent) }
                else { Text(String(format: "%02d", index)).font(.mono(10.5)).foregroundStyle(p.faint) }
            }
            .frame(width: 22, alignment: .leading)
            Cover(t)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(t.title).font(.system(size: 13, weight: .semibold)).foregroundStyle(now ? Paper.accent : p.ink).lineLimit(1)
                    if t.favorited { Image(systemName: "heart.fill").font(.system(size: 9)).foregroundStyle(Paper.alert) }
                    if t.broken { Mono("Won’t play", size: 9, color: .orange, weight: .semibold) }
                }
                Mono(showArtist ? [t.artist, t.album].filter { !$0.isEmpty }.joined(separator: " · ") : (t.album.isEmpty ? "—" : t.album), size: 9.5)
            }
            Spacer(minLength: 12)
            Mono(lists.isEmpty ? "—" : listText(lists), size: 9.5, color: lists.isEmpty ? p.faint : Paper.accent)
                .frame(width: 170, alignment: .leading)
                .help(lists.joined(separator: ", "))
            Text("\(t.plays)").font(.mono(10.5)).foregroundStyle(p.sub).frame(width: 36, alignment: .trailing)
                .help("\(t.plays) plays")
            if hover && !t.broken {
                Button { m.play(t) } label: { Image(systemName: "play.fill").font(.system(size: 10)).foregroundStyle(p.ink) }
                    .buttonStyle(.plain).frame(width: 16)
            } else {
                Color.clear.frame(width: 16)
            }
        }
        .padding(.horizontal, 10).padding(.vertical, 7)
        .background(RoundedRectangle(cornerRadius: 6).fill(now ? Paper.accent.opacity(0.08) : (hover ? p.ink.opacity(0.05) : Color.clear)))
        .contentShape(Rectangle())
        .onHover { hover = $0 }
        .onTapGesture(count: 2) { if !t.broken { m.play(t) } }
        .contextMenu { SongMenu(m: m, tracks: [t]) }
    }
}

/// Column labels over song rows.
struct SongHeader: View {
    var body: some View {
        HStack(spacing: 14) {
            Mono("№", size: 9).frame(width: 22, alignment: .leading)
            Mono("Title", size: 9).padding(.leading, 52)
            Spacer()
            Mono("Playlists", size: 9).frame(width: 170, alignment: .leading)
            Mono("Plays", size: 9).frame(width: 36, alignment: .trailing)
            Color.clear.frame(width: 16)
        }
        .padding(.horizontal, 10).padding(.bottom, 4)
    }
}

/// Right-click menu for library songs.
struct SongMenu: View {
    @ObservedObject var m: Model
    let tracks: [LibTrack]
    var body: some View {
        if let t = tracks.first {
            Button("Play “\(t.title)”") { m.play(t) }.disabled(t.broken)
            Menu("Add to Playlist") {
                let has = Set(m.playlists(of: t.id))
                ForEach(pinFirst(m.allPlaylists, pins: m.pinned), id: \.self) { p in
                    Button(has.contains(p) ? "✓ " + p : p) { m.add(t, to: p) }.disabled(has.contains(p))
                }
            }
            .disabled(m.tidyBusy != nil)
            Button("Edit Details…") { m.editingTrack = t }.disabled(m.tidyBusy != nil)
            Button("Show in Music") { m.reveal(t) }
        }
    }
}

func plural(_ n: Int, _ word: String, _ many: String? = nil) -> String {
    "\(n.formatted()) " + (n == 1 ? word : (many ?? word + "s"))
}

func listText(_ lists: [String]) -> String {
    lists.isEmpty ? "—" : lists.prefix(2).joined(separator: ", ") + (lists.count > 2 ? " +\(lists.count - 2)" : "")
}
