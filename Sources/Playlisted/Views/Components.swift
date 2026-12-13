//
//  Components.swift
//  Playlisted
//
//  Small views shared by the island and the menu-bar panel.
//

import AppKit
import SwiftUI



/// Width of the menu-bar panel.
let W: CGFloat = 300
/// Width of the expanded notch island.
let NW: CGFloat = 640

struct GlassButton: View {
    let symbol: String
    let action: () -> Void
    @State var hover = false
    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 24, height: 24)
                .liquidGlass(Circle(), interactive: true)
                .overlay(Circle().strokeBorder(.white.opacity(hover ? 0.3 : 0.08)))
                // The whole circle is clickable, not just the symbol's pixels: a plain-style
                // button only hit-tests what it draws, and the glass doesn't count.
                .contentShape(Circle())
                .scaleEffect(hover ? 1.08 : 1)
        }
        .buttonStyle(.plain)
        .onHover { h in withAnimation(.spring(response: 0.25)) { hover = h } }
    }
}

struct StatusTag: View {
    @ObservedObject var m: Model
    var body: some View {
        if m.nowTitle != nil {
            let saved = !m.hits.isEmpty
            let ready = m.updated != nil
            let color: Color = !ready ? .gray : (saved ? Color(red: 0.3, green: 0.95, blue: 0.55) : Color(red: 1, green: 0.62, blue: 0.25))
            let text = !ready ? "Checking" : (saved ? "Saved" : "Not saved")
            HStack(spacing: 6) {
                Circle().fill(color).frame(width: 5, height: 5).shadow(color: color, radius: 4)
                Text(text.uppercased())
                    .font(.system(size: 8.5, weight: .heavy))
                    .tracking(1.4)
                    .foregroundStyle(.white.opacity(0.9))
            }
            .padding(.horizontal, 8).padding(.vertical, 4)
            .liquidGlass(Capsule())
            .overlay(Capsule().strokeBorder(.white.opacity(0.12)))
        }
    }
}

func fmtTime(_ t: Double) -> String {
    guard t.isFinite, t >= 0 else { return "--:--" }
    let s = Int(t.rounded(.down))
    return String(format: "%d:%02d", s / 60, s % 60)
}

/// Album art (or a tinted placeholder) as a small rounded square.
struct Thumb: View {
    @ObservedObject var m: Model
    let size: CGFloat
    let corner: CGFloat
    var body: some View {
        Group {
            if let art = m.artwork {
                Image(nsImage: art).resizable().scaledToFill()
            } else {
                ZStack {
                    m.tint
                    GrooveMark(color: m.accent)
                        .frame(width: size * 0.5, height: size * 0.5)
                }
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
    }
}

/// The artwork; clicking it opens the full-screen player (an expand icon shows on hover).
struct ArtButton: View {
    @ObservedObject var m: Model
    let size: CGFloat
    let corner: CGFloat
    @State var hover = false
    var body: some View {
        Thumb(m: m, size: size, corner: corner)
            .overlay {
                if hover && m.onFullScreen != nil {
                    ZStack {
                        RoundedRectangle(cornerRadius: corner, style: .continuous).fill(.black.opacity(0.35))
                        Image(systemName: "arrow.up.left.and.arrow.down.right")
                            .font(.system(size: size * 0.2, weight: .semibold))
                            .foregroundStyle(.white)
                    }
                    .transition(.opacity)
                }
            }
            .contentShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
            .onHover { h in withAnimation(.easeOut(duration: 0.15)) { hover = h } }
            .onTapGesture { m.onFullScreen?() }
            .help("Full Screen Player")
    }
}

/// Borderless transport button that brightens and grows a little on hover.
struct IconButton: View {
    let symbol: String
    let size: CGFloat
    let action: () -> Void
    @State var hover = false
    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: size, weight: .semibold))
                .foregroundStyle(.white.opacity(hover ? 1 : 0.85))
                .frame(width: size + 16, height: size + 16)
                .background(Circle().fill(.white.opacity(hover ? 0.12 : 0)))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .onHover { h in withAnimation(.easeOut(duration: 0.15)) { hover = h } }
    }
}

/// Saved/Not saved tag on the left, refresh + settings on the right.
struct HeaderBar<Middle: View>: View {
    @ObservedObject var m: Model
    @ViewBuilder var middle: Middle
    var body: some View {
        HStack(spacing: 6) {
            StatusTag(m: m)
            middle
            if m.loading {
                ProgressView().controlSize(.small).scaleEffect(0.5).frame(width: 24, height: 24)
            } else {
                GlassButton(symbol: "arrow.clockwise") { m.refresh(force: true) }
            }
            GlassButton(symbol: "ellipsis") { m.showMenu() }
        }
    }
}

struct Chip: View {
    enum Style { case solid, ghost }
    let text: String
    let symbol: String?
    let tint: Color
    let style: Style
    var busy = false
    let action: () -> Void
    @State var hover = false
    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                if busy {
                    ProgressView().controlSize(.mini).scaleEffect(0.7).frame(width: 10, height: 10)
                } else if let symbol {
                    Image(systemName: symbol).font(.system(size: 9, weight: .bold))
                        .foregroundStyle(style == .solid ? tint : .white.opacity(0.8))
                }
                Text(text)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.white.opacity(style == .solid ? 0.95 : (hover ? 0.95 : 0.7)))
                    .lineLimit(1)
            }
            .padding(.horizontal, 10).padding(.vertical, 6)
            .background(Capsule().fill(style == .solid ? tint.opacity(hover ? 0.32 : 0.2) : .white.opacity(hover ? 0.1 : 0.04)))
            .overlay(
                Capsule().strokeBorder(style == .solid ? tint.opacity(0.45) : .white.opacity(hover ? 0.35 : 0.2),
                                       style: StrokeStyle(lineWidth: 1, dash: style == .ghost ? [3, 3] : []))
            )
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .disabled(busy)
        .onHover { h in withAnimation(.easeOut(duration: 0.15)) { hover = h } }
    }
}

/// Three bouncing bars while playing; flat when paused.
struct Equalizer: View {
    let playing: Bool
    let tint: Color
    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 20, paused: !playing)) { ctx in
            let t = ctx.date.timeIntervalSinceReferenceDate
            HStack(alignment: .bottom, spacing: 1.5) {
                ForEach(0..<3, id: \.self) { i in
                    let d = Double(i)
                    let h = playing ? 3 + 6 * abs(sin(t * (5.1 + d * 1.7) + d * 1.9)) : 2.5
                    Capsule().fill(tint).frame(width: 2, height: h)
                }
            }
            .frame(height: 9, alignment: .bottom)
        }
    }
}

/// Wrapping row layout for chips.
struct Flow: Layout {
    var spacing: CGFloat = 6
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxW = proposal.width ?? 400
        var x: CGFloat = 0, y: CGFloat = 0, rowH: CGFloat = 0, w: CGFloat = 0
        for s in subviews {
            let sz = s.sizeThatFits(ProposedViewSize(width: maxW, height: nil))
            if x > 0 && x + sz.width > maxW { y += rowH + spacing; x = 0; rowH = 0 }
            x += sz.width + spacing
            rowH = max(rowH, sz.height)
            w = max(w, x - spacing)
        }
        return CGSize(width: proposal.width ?? w, height: y + rowH)
    }
    func placeSubviews(in b: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x: CGFloat = 0, y: CGFloat = 0, rowH: CGFloat = 0
        for s in subviews {
            let sz = s.sizeThatFits(ProposedViewSize(width: b.width, height: nil))
            if x > 0 && x + sz.width > b.width { y += rowH + spacing; x = 0; rowH = 0 }
            s.place(at: CGPoint(x: b.minX + x, y: b.minY + y), proposal: ProposedViewSize(width: sz.width, height: sz.height))
            x += sz.width + spacing
            rowH = max(rowH, sz.height)
        }
    }
}

/// "In library" / "Not in library" for the playing song; nothing while unknown.
struct LibraryTag: View {
    let inLibrary: Bool?
    let tint: Color
    var body: some View {
        if let on = inLibrary {
            HStack(spacing: 3) {
                Image(systemName: on ? "checkmark.circle.fill" : "plus.circle")
                    .font(.system(size: 9.5, weight: .bold))
                    .foregroundStyle(on ? tint : .white.opacity(0.5))
                Text(on ? "In library" : "Not in library")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.white.opacity(on ? 0.7 : 0.5))
            }
            .lineLimit(1)
            .fixedSize()
            .help(on ? "This song is in your Music library" : "This song isn’t in your Music library yet")
            .transition(.opacity)
        }
    }
}
