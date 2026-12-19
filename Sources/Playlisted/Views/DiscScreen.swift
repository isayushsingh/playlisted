//
//  DiscScreen.swift
//  Playlisted
//
//  What's drawn over the discs in the full-screen player: one column on the right with an
//  editorial info table (title, artist, album, the playlists it's in, when it was added, up next),
//  the lyric line, and the progress bar with ⏮ ⏯ ⏭; lyrics / light-dark / close buttons top-right,
//  and the hand-drawn circle around the playing disc. When the mouse rests,
//  the buttons and pointer hide and the controls dim, so it works as an idle screen.
//

import AppKit
import SceneKit
import SwiftUI

struct DiscScreen: View {
    @ObservedObject var m: Model
    @ObservedObject var c: DiscController
    @State private var awake = true
    @State private var sleep: DispatchWorkItem?

    private var ink: Color { c.dark ? .white : Color(white: 0.07) }

    var body: some View {
        GeometryReader { g in
            ZStack {
                if let v = c.view {
                    SceneHost(view: v)
                        // Click a past disc to play that song again (when it's in your library).
                        .onTapGesture(coordinateSpace: .local) { p in c.click(at: p, in: g.size) }
                }
                HandCircle(points: c.ring, ink: ink, draw: c.ringDraw)
                    .opacity(c.ringVisible ? 1 : 0)
                    .animation(.easeInOut(duration: c.ringVisible ? 0.3 : 0.15), value: c.ringVisible)
                    .allowsHitTesting(false)
                // Buttons along the top right; they hide when the mouse rests.
                VStack {
                    HStack(spacing: 8) {
                        Spacer()
                        RoundButton(symbol: m.showLyrics ? "quote.bubble.fill" : "quote.bubble", ink: ink,
                                    help: m.showLyrics ? "Hide lyrics" : "Show lyrics") { m.showLyrics.toggle() }
                        RoundButton(symbol: c.dark ? "sun.max" : "moon", ink: ink, help: c.dark ? "Light" : "Dark") {
                            withAnimation(.easeInOut(duration: 0.3)) { c.dark.toggle() }
                        }
                        RoundButton(symbol: "xmark", ink: ink, help: "Close (Esc)") { c.close() }
                    }
                    .opacity(awake ? 1 : 0)
                    Spacer()
                }
                .padding(.horizontal, 48)
                .padding(.top, 52)       // clear of the notch and menu-bar area
                if let t = c.toast {
                    VStack {
                        Spacer()
                        Text(t)
                            .font(.system(size: 14, weight: .medium, design: .serif))
                            .foregroundStyle(ink.opacity(0.75))
                            .padding(.bottom, 44)
                    }
                    .transition(.opacity)
                    .allowsHitTesting(false)
                }
                // Discs on the left two thirds; everything to read and touch in one column on the right.
                HStack(spacing: 0) {
                    Spacer(minLength: 0)
                    let colW = min(560, max(380, g.size.width * 0.24))
                    VStack(alignment: .leading, spacing: 0) {
                        DiscInfo(m: m, upNext: c.upNext, ink: ink, titleSize: colW * 0.105, openArtist: { c.close(); m.openArtist($0) })
                        if m.showLyrics && m.nowTitle != nil {
                            DiscLyric(m: m, ink: ink)
                                .padding(.top, 34)
                                .transition(.opacity)
                        }
                        DiscTransport(m: m, ink: ink, dark: c.dark)
                            .padding(.top, 34)
                            .opacity(awake ? 1 : 0.35)
                    }
                    .frame(width: colW)
                    .padding(.trailing, max(56, g.size.width * 0.06))
                }
                .frame(maxHeight: .infinity)
            }
            .contentShape(Rectangle())
            .onContinuousHover { phase in
                if case .active(let p) = phase {
                    c.tilt(p, in: g.size)
                    poke()
                }
            }
        }
        .ignoresSafeArea()
        .animation(.easeInOut(duration: 0.4), value: awake)
        .animation(.easeInOut(duration: 0.3), value: m.showLyrics)
        .animation(.easeInOut(duration: 0.3), value: c.toast)
        .onAppear { poke() }
    }

    /// Mouse moved: show everything, then fall asleep again after a few quiet seconds.
    private func poke() {
        if !awake { awake = true }
        sleep?.cancel()
        let w = DispatchWorkItem {
            awake = false
            NSCursor.setHiddenUntilMouseMoves(true)
        }
        sleep = w
        DispatchQueue.main.asyncAfter(deadline: .now() + 3, execute: w)
    }
}

/// Hosts the SceneKit view that the controller owns.
private struct SceneHost: NSViewRepresentable {
    let view: SCNView
    func makeNSView(context: Context) -> SCNView { view }
    func updateNSView(_ v: SCNView, context: Context) {}
}

// MARK: Info table (right column)

private struct DiscInfo: View {
    @ObservedObject var m: Model
    let upNext: String?
    let ink: Color
    let titleSize: CGFloat
    /// Credited names open their artist page in Music (the player closes first: it sits above every window).
    let openArtist: (String) -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text((m.nowTitle ?? "Nothing playing").uppercased())
                .font(.system(size: titleSize, weight: .regular, design: .serif))
                .tracking(-1)
                .lineLimit(2)
                .minimumScaleFactor(0.5)
                .foregroundStyle(ink)
                .padding(.bottom, 12)
                .id(m.nowTitle)
                .transition(.opacity)
            if m.nowTitle == nil {
                InfoRow(label: "Music", values: ["Play something to start"], ink: ink)
            } else {
                InfoRow(label: "Artist", values: [m.nowArtist], ink: ink)
                if !m.nowAlbum.isEmpty { InfoRow(label: "Album", values: [m.nowAlbum], ink: ink) }
                InfoRow(label: "Saved in", values: saved, ink: ink)
                if !m.writers.isEmpty { InfoRow(label: "Written by", values: [], ink: ink, names: m.writers, open: openArtist) }
                if let p = m.credits?.producers, !p.isEmpty {
                    InfoRow(label: "Produced by", values: [], ink: ink, names: p, open: openArtist)
                }
                if let lib = m.inLibrary {
                    InfoRow(label: "Library", values: [lib ? "In your library" : "Not in your library"], ink: ink)
                }
                if let first = m.hits.first, let added = m.addedText(in: first) {
                    InfoRow(label: "Added", values: [added], ink: ink)
                }
                if let upNext { InfoRow(label: "Up next", values: [upNext], ink: ink) }
            }
        }
        .animation(.easeInOut(duration: 0.35), value: m.nowTitle)
        .animation(.easeInOut(duration: 0.3), value: upNext)
    }

    private var saved: [String] {
        let h = m.hits
        if h.isEmpty { return [m.updated == nil ? "Checking…" : "Not saved yet"] }
        return h.count > 4 ? Array(h.prefix(3)) + ["and \(h.count - 3) more"] : h
    }
}

private struct InfoRow: View {
    let label: String
    let values: [String]
    let ink: Color
    /// Credited people: each name opens their artist page in Music.
    var names: [String] = []
    var open: ((String) -> Void)?
    var body: some View {
        VStack(spacing: 0) {
            Rectangle().fill(ink.opacity(0.3)).frame(height: 1)
            HStack(alignment: .firstTextBaseline) {
                Text(label.uppercased())
                    .font(.system(size: 9, weight: .semibold))
                    .tracking(1.6)
                    .foregroundStyle(ink.opacity(0.55))
                Spacer(minLength: 16)
                VStack(alignment: .trailing, spacing: 3) {
                    if let open, !names.isEmpty {
                        HStack(spacing: 0) {
                            ForEach(Array(names.prefix(3).enumerated()), id: \.offset) { i, n in
                                NameLink(name: n, comma: i < min(names.count, 3) - 1, font: .system(size: 14, weight: .medium),
                                         color: ink, hover: ink.opacity(0.6)) { open(n) }
                            }
                            if names.count > 3 { Text(" +\(names.count - 3)").font(.system(size: 14, weight: .medium)).foregroundStyle(ink.opacity(0.55)) }
                        }
                        .lineLimit(1)
                    }
                    ForEach(values, id: \.self) { v in
                        Text(v)
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(ink)
                            .lineLimit(1)
                    }
                }
            }
            .padding(.vertical, 9)
        }
    }
}

// MARK: Lyrics (above the controls)

/// The current line in the title's serif, sliding up line by line (same timing as the island).
private struct DiscLyric: View {
    @ObservedObject var m: Model
    let ink: Color
    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.2)) { ctx in
            let t = m.currentPosition(at: ctx.date) + 0.25
            let index = { if case .synced(let lines) = m.lyrics { return lyricIndex(lines, at: t) } else { return nil } }()
            ZStack {
                Text(LyricStrip.text(for: m.lyrics, line: index))
                    .font(.system(size: 26, weight: .regular, design: .serif))
                    .tracking(-0.4)
                    .foregroundStyle(ink.opacity(m.isPlaying ? 0.95 : 0.5))
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
                    .id(index ?? -1)
                    .transition(.asymmetric(insertion: .move(edge: .bottom).combined(with: .opacity),
                                            removal: .move(edge: .top).combined(with: .opacity)))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .frame(height: 70)
            .clipped()
            .animation(.spring(response: 0.5, dampingFraction: 0.9), value: index)
        }
    }
}

// MARK: Hand-drawn circle

/// A loose pen loop around the playing disc, drawn in one stroke that overshoots its start,
/// like a circle scribbled on a printout. `points` is the disc's outline on screen.
private struct HandCircle: View {
    let points: [CGPoint]
    let ink: Color
    let draw: Int
    @State private var progress: CGFloat = 0
    var body: some View {
        LoopShape(points: points)
            .trim(from: 0, to: progress)
            .stroke(ink.opacity(0.9), style: StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round))
            .onChange(of: draw) { _ in
                progress = 0
                withAnimation(.easeInOut(duration: 1.2)) { progress = 1 }
            }
            .onAppear { withAnimation(.easeInOut(duration: 1.2)) { progress = 1 } }
    }
}

private struct LoopShape: Shape {
    let points: [CGPoint]
    func path(in rect: CGRect) -> Path {
        var p = Path()
        let n = points.count
        guard n > 3 else { return p }
        let cx = points.map(\.x).reduce(0, +) / CGFloat(n)
        let cy = points.map(\.y).reduce(0, +) / CGFloat(n)
        let turns: CGFloat = 1.13, steps = 220
        let start = CGFloat(n) * 0.62          // begin top-left, like a hand would
        for s in 0...steps {
            let u = CGFloat(s) / CGFloat(steps) * turns
            let f = start + u * CGFloat(n)
            let i = Int(floor(f)) % n, j = (i + 1) % n, t = f - floor(f)
            let q = CGPoint(x: points[i].x + (points[j].x - points[i].x) * t,
                            y: points[i].y + (points[j].y - points[i].y) * t)
            // Slightly uneven, and spiralling out a touch so the overlap doesn't sit on the start.
            let a = u * 2 * .pi
            let k = 1.07 + 0.018 * sin(a * 2 + 1.3) + 0.012 * sin(a * 5 + 0.4) + 0.045 * u
            let pt = CGPoint(x: cx + (q.x - cx) * k, y: cy + (q.y - cy) * k)
            if s == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
        }
        return p
    }
}

// MARK: Transport (bottom)

private struct DiscTransport: View {
    @ObservedObject var m: Model
    let ink: Color
    let dark: Bool
    @State private var hoverBar = false
    var body: some View {
        VStack(spacing: 16) {
            TimelineView(.periodic(from: .now, by: 0.5)) { ctx in
                let pos = m.currentPosition(at: ctx.date)
                let frac = m.duration > 0 ? min(1, pos / m.duration) : 0
                HStack(spacing: 14) {
                    Text(m.duration > 0 ? fmtTime(pos) : "--:--")
                        .frame(width: 44, alignment: .trailing)
                    GeometryReader { g in
                        ZStack(alignment: .leading) {
                            Capsule().fill(ink.opacity(0.15))
                            Capsule().fill(ink).frame(width: max(4, g.size.width * frac))
                        }
                        .frame(height: hoverBar ? 6 : 3)
                        .frame(maxHeight: .infinity)
                        .contentShape(Rectangle())
                        .gesture(DragGesture(minimumDistance: 0).onEnded { v in
                            m.seek(to: Double(v.location.x / max(g.size.width, 1)))
                        })
                    }
                    .frame(height: 14)
                    .onHover { h in withAnimation(.easeOut(duration: 0.15)) { hoverBar = h } }
                    Text(m.duration > 0 ? "-" + fmtTime(max(0, m.duration - pos)) : "--:--")
                        .frame(width: 44, alignment: .leading)
                }
                .font(.system(size: 11, weight: .semibold).monospacedDigit())
                .foregroundStyle(ink.opacity(0.55))
            }
            HStack(spacing: 30) {
                RoundButton(symbol: "backward.fill", ink: ink, size: 18, plain: true) { m.command(.previous) }
                Button { m.command(.playPause) } label: {
                    Image(systemName: m.isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 22, weight: .bold))
                        .foregroundStyle(dark ? Color.black : Color.white)
                        .frame(width: 60, height: 60)
                        .background(Circle().fill(ink))
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                RoundButton(symbol: "forward.fill", ink: ink, size: 18, plain: true) { m.command(.next) }
            }
            .opacity(m.nowTitle == nil ? 0.4 : 1)
            .disabled(m.nowTitle == nil)
        }
    }
}

/// Round icon button in the screen's ink colour (filled lightly unless `plain`).
private struct RoundButton: View {
    let symbol: String
    let ink: Color
    var size: CGFloat = 13
    var plain = false
    var help: String = ""
    let action: () -> Void
    @State private var hover = false
    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: size, weight: .semibold))
                .foregroundStyle(ink.opacity(hover ? 1 : 0.8))
                .frame(width: size + 22, height: size + 22)
                .background(Circle().fill(ink.opacity(plain ? (hover ? 0.08 : 0) : (hover ? 0.14 : 0.07))))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .help(help)
        .onHover { h in withAnimation(.easeOut(duration: 0.15)) { hover = h } }
    }
}
