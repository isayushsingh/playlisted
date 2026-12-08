//
//  NotchView.swift
//  Playlisted
//
//  The island: one black shape that grows out of the notch.
//  collapsed = art | notch | badge · peek = + title & status · expanded = full player.
//

import AppKit
import SwiftUI

/// Notch silhouette: outward-flared top corners (meeting the menu bar) and rounded bottom corners.
struct NotchShape: Shape {
    var top: CGFloat
    var bottom: CGFloat
    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(top, bottom) }
        set { top = newValue.first; bottom = newValue.second }
    }
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: r.minY))
        p.addQuadCurve(to: CGPoint(x: r.minX + top, y: r.minY + top), control: CGPoint(x: r.minX + top, y: r.minY))
        p.addLine(to: CGPoint(x: r.minX + top, y: r.maxY - bottom))
        p.addQuadCurve(to: CGPoint(x: r.minX + top + bottom, y: r.maxY), control: CGPoint(x: r.minX + top, y: r.maxY))
        p.addLine(to: CGPoint(x: r.maxX - top - bottom, y: r.maxY))
        p.addQuadCurve(to: CGPoint(x: r.maxX - top, y: r.maxY - bottom), control: CGPoint(x: r.maxX - top, y: r.maxY))
        p.addLine(to: CGPoint(x: r.maxX - top, y: r.minY + top))
        p.addQuadCurve(to: CGPoint(x: r.maxX, y: r.minY), control: CGPoint(x: r.maxX - top, y: r.minY))
        p.closeSubpath()
        return p
    }
}

private struct ShapeSizeKey: PreferenceKey {
    static var defaultValue: CGSize = .zero
    static func reduce(value: inout CGSize, nextValue: () -> CGSize) { value = nextValue() }
}

struct NotchView: View {
    @ObservedObject var m: Model
    @ObservedObject var vm: NotchVM

    var body: some View {
        let expanded = vm.mode == .expanded
        let liquid = vm.mode != .collapsed
        let flare: CGFloat = expanded ? 14 : 7
        let shape = NotchShape(top: flare, bottom: expanded ? 28 : (vm.mode == .peek ? 20 : (lyricsStrip ? 16 : 11)))
        content
            .padding(.horizontal, flare)
            .background(
                // Pure black in every state, so the island always reads as the notch itself; the
                // only colour is the small glow around the album art. (Cheap: no blur, no glass.)
                shape.fill(Color.black)
                    .shadow(color: .black.opacity(liquid ? 0.4 : 0), radius: 16, y: 6)
            )
            // Report the shape's size for hover hit-testing. Both the preference and onChange are
            // needed: with the preference alone the size could arrive late and the island closed early.
            .background(GeometryReader { g in
                Color.clear
                    .preference(key: ShapeSizeKey.self, value: g.size)
                    .onAppear { vm.shapeSize = g.size }
                    .onChange(of: g.size) { vm.shapeSize = $0 }
            })
            .onPreferenceChange(ShapeSizeKey.self) { vm.shapeSize = $0 }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .environment(\.colorScheme, .dark)
            // Opening may overshoot a touch; closing must not, or the shape dips behind the notch
            // before it settles.
            .animation(vm.mode == .collapsed ? .spring(response: 0.34, dampingFraction: 1)
                                             : .spring(response: 0.42, dampingFraction: 0.82), value: vm.mode)
            .animation(.spring(response: 0.35, dampingFraction: 0.85), value: vm.page)
            .animation(.easeInOut(duration: 0.3), value: m.hits)
            .animation(.easeInOut(duration: 0.25), value: m.nowTitle)
            .animation(.spring(response: 0.5, dampingFraction: 0.8), value: lyricsStrip)
    }

    @ViewBuilder var content: some View {
        switch vm.mode {
        case .collapsed:
            if lyricsStrip {
                VStack(spacing: 0) {
                    ears
                    LyricStrip(m: m).padding(.horizontal, lyricPadding).padding(.bottom, 6)
                }
                .frame(width: lyricsWidth)
                .transition(.opacity)
            } else {
                ears.transition(.opacity)
            }
        case .peek:
            VStack(spacing: 0) {
                ears
                PeekLine(m: m).padding(.horizontal, 14).padding(.bottom, 10).padding(.top, 2)
            }
            .frame(width: vm.notchW + 2 * earWidth(vm.notchH) + 90)
            .transition(.opacity)
        case .expanded:
            Expanded(m: m, vm: vm)
                .frame(width: NW)
                // In: fade and settle once the shape has started growing. Out: gone quickly, so the
                // content is never squeezed while the shape shrinks.
                .transition(.asymmetric(
                    insertion: .opacity.combined(with: .scale(scale: 0.97, anchor: .top))
                        .animation(.easeOut(duration: 0.22).delay(0.06)),
                    removal: .opacity.animation(.easeIn(duration: 0.1))))
        }
    }

    /// The slim lyrics line under the collapsed island: on, a song playing, something to show.
    var lyricsStrip: Bool {
        m.showLyrics && m.nowTitle != nil && m.lyrics != .off
    }

    let lyricPadding: CGFloat = 14

    /// Wide enough for 90% of the song's lines (fixed for the whole song so the island doesn't
    /// resize on every line; rarer long lines shrink to fit): at least the art–notch–badge row,
    /// at most 150 pt wider.
    var lyricsWidth: CGFloat {
        let row = vm.notchW + 2 * earWidth(vm.notchH)
        let texts: [String]
        switch m.lyrics {
        case .synced(let lines): texts = lines.map(\.text)
        default: texts = [LyricStrip.text(for: m.lyrics, line: nil)]
        }
        let widths = texts.map(lyricTextWidth).sorted()
        let typical = widths.isEmpty ? 0 : widths[Int(Double(widths.count - 1) * 0.9)]
        return min(row + 150, max(row, typical + 2 * lyricPadding))
    }

    /// Art on the left of the notch, saved badge on the right (empty notch when nothing plays).
    var ears: some View {
        let ear = earWidth(vm.notchH)
        let playing = m.nowTitle != nil
        return HStack(spacing: 0) {
            if playing {
                Thumb(m: m, size: vm.notchH - 14, corner: 5).frame(width: ear)
            }
            Color.clear.frame(width: vm.notchW)
            if playing {
                NotchBadge(m: m).frame(width: ear)
            }
        }
        .frame(height: vm.notchH)
    }
}

/// Green count when the song is in your playlists, orange "+" when not, spinner while checking.
struct NotchBadge: View {
    @ObservedObject var m: Model
    var body: some View {
        let n = m.hits.count
        Group {
            if m.updated == nil || m.busy {
                ProgressView().controlSize(.mini).tint(.white)
            } else {
                let saved = n > 0
                let color: Color = saved ? Color(red: 0.3, green: 0.95, blue: 0.55) : Color(red: 1, green: 0.62, blue: 0.25)
                Text(saved ? (n > 9 ? "9+" : "\(n)") : "+")
                    .font(.system(size: saved ? 10.5 : 13, weight: .heavy).monospacedDigit())
                    .foregroundStyle(.black)
                    .frame(width: 17, height: 17)
                    .background(Circle().fill(color))
                    .shadow(color: color.opacity(0.6), radius: 4)
            }
        }
        .frame(width: 18, height: 18)
    }
}

/// One-line "title — artist · status" shown for a few seconds after the song changes.
struct PeekLine: View {
    @ObservedObject var m: Model
    var body: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 1) {
                Text(m.nowTitle ?? "")
                    .font(.system(size: 12.5, weight: .bold))
                    .foregroundStyle(.white)
                Text(m.nowArtist)
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(.white.opacity(0.55))
            }
            .lineLimit(1)
            Spacer(minLength: 6)
            StatusTag(m: m)
        }
    }
}

/// The full player: status + buttons in the ears, then art/title, controls and playlists.
struct Expanded: View {
    @ObservedObject var m: Model
    @ObservedObject var vm: NotchVM
    var body: some View {
        VStack(spacing: 0) {
            HeaderBar(m: m) { Spacer(minLength: vm.notchW + 12) }
            .frame(height: vm.notchH)
            .padding(.horizontal, 18)   // same inset as the body, so the tag lines up with the art

            IslandWide(m: m, vm: vm)
        }
    }
}

/// The current lyric line under the notch, in time with the song; slides up as lines change.
struct LyricStrip: View {
    @ObservedObject var m: Model
    /// Show lines a touch early so they land with the singing, not after it.
    let lead = 0.25
    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.2)) { ctx in
            let t = m.currentPosition(at: ctx.date) + lead
            let index = { if case .synced(let lines) = m.lyrics { return lyricIndex(lines, at: t) } else { return nil } }()
            ZStack {
                Text(Self.text(for: m.lyrics, line: index))
                    .font(.system(size: lyricFontSize, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white.opacity(m.isPlaying ? 0.95 : 0.5))
                    .shadow(color: m.accent.opacity(0.6), radius: 6)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .id(index ?? -1)
                    .transition(.asymmetric(insertion: .move(edge: .bottom).combined(with: .opacity),
                                            removal: .move(edge: .top).combined(with: .opacity)))
            }
            .frame(maxWidth: .infinity)
            .frame(height: 22)
            .clipped()
            .animation(.spring(response: 0.45, dampingFraction: 0.85), value: index)
        }
    }

    /// What to show for a lyrics state; `line` is the current line's index when synced.
    static func text(for state: LyricsState, line: Int?) -> String {
        switch state {
        case .loading, .off: return "♪"
        case .instrumental: return "♪  Instrumental"
        case .notFound: return "No synced lyrics"
        case .synced(let lines):
            guard let line, !lines[line].text.isEmpty else { return "♪" }
            return lines[line].text
        }
    }
}

let lyricFontSize: CGFloat = 14

/// Rendered width of a lyric line in the strip's font.
func lyricTextWidth(_ s: String) -> CGFloat {
    let base = NSFont.systemFont(ofSize: lyricFontSize, weight: .semibold)
    let font = base.fontDescriptor.withDesign(.rounded).flatMap { NSFont(descriptor: $0, size: lyricFontSize) } ?? base
    return ceil((s as NSString).size(withAttributes: [.font: font]).width)
}
