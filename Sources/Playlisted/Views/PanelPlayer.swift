//
//  PanelPlayer.swift
//  Playlisted
//
//  The menu-bar panel's player: art + title, an album-coloured progress line with controls
//  under it, and the playlists that have the song as chips.
//

import AppKit
import SwiftUI

struct PanelPlayer: View {
    @ObservedObject var m: Model
    let onAdd: () -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                Thumb(m: m, size: 46, corner: 11)
                    .shadow(color: m.accent.opacity(0.55), radius: 14)
                VStack(alignment: .leading, spacing: 2) {
                    Text(m.nowTitle ?? "Nothing playing")
                        .font(.system(size: 14.5, weight: .bold))
                        .tracking(-0.3)
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    HStack(spacing: 6) {
                        Text(m.nowTitle == nil ? "Play something in Music" : m.nowArtist)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.white.opacity(0.6))
                            .lineLimit(1)
                        if m.nowTitle != nil { Equalizer(playing: m.isPlaying, tint: m.accent) }
                    }
                }
                Spacer(minLength: 0)
            }
            if m.nowTitle != nil {
                VStack(spacing: 2) {
                    ProgressLine(m: m)
                    transport.frame(maxWidth: .infinity)
                }
                PlaylistChips(m: m, onAdd: onAdd)
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 16)
    }

    var transport: some View {
        HStack(spacing: 10) {
            IconButton(symbol: "backward.fill", size: 13) { m.command(.previous) }
            IconButton(symbol: m.isPlaying ? "pause.fill" : "play.fill", size: 19) { m.command(.playPause) }
            IconButton(symbol: "forward.fill", size: 13) { m.command(.next) }
        }
    }
}

/// "2:17 ━━━━━━──── -1:06" in the album colour; click to seek.
struct ProgressLine: View {
    @ObservedObject var m: Model
    @State var hover = false
    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.5)) { ctx in
            let pos = m.currentPosition(at: ctx.date)
            let frac = m.duration > 0 ? pos / m.duration : 0
            HStack(spacing: 9) {
                Text(m.duration > 0 ? fmtTime(pos) : "--:--")
                    .frame(width: 30, alignment: .leading)
                GeometryReader { g in
                    ZStack(alignment: .leading) {
                        Capsule().fill(.white.opacity(0.14))
                        Capsule().fill(m.accent)
                            .frame(width: max(hover ? 6 : 4, g.size.width * frac))
                            .shadow(color: m.accent.opacity(0.8), radius: 5)
                    }
                    .frame(height: hover ? 6 : 4)
                    .frame(maxHeight: .infinity)
                    .contentShape(Rectangle())
                    .gesture(DragGesture(minimumDistance: 0).onEnded { v in
                        m.seek(to: Double(v.location.x / max(g.size.width, 1)))
                    })
                }
                .frame(height: 12)
                .onHover { h in withAnimation(.easeOut(duration: 0.15)) { hover = h } }
                Text(m.duration > 0 ? "-" + fmtTime(max(0, m.duration - pos)) : "--:--")
                    .frame(width: 34, alignment: .trailing)
            }
            .font(.system(size: 9.5, weight: .semibold).monospacedDigit())
            .foregroundStyle(.white.opacity(0.5))
        }
    }
}

/// The playlists that have the song as tinted chips, then an "Add" chip.
struct PlaylistChips: View {
    @ObservedObject var m: Model
    let onAdd: () -> Void
    var body: some View {
        Flow(spacing: 6) {
            if let e = m.lastError {
                Chip(text: e + " — allow", symbol: "exclamationmark.triangle.fill", tint: .orange, style: .solid) { m.openPrivacy() }
            } else if m.updated == nil {
                Chip(text: "Reading playlists…", symbol: nil, tint: .white, style: .ghost, busy: true) {}
            } else {
                ForEach(m.hits, id: \.self) { p in
                    Chip(text: p, symbol: "music.note.list", tint: m.accent, style: .solid) { m.open(p) }
                }
                if let adding = m.addingTo {
                    Chip(text: "Adding to \(adding)…", symbol: nil, tint: m.accent, style: .ghost, busy: true) {}
                } else if let err = m.addError {
                    Chip(text: err, symbol: "exclamationmark.triangle.fill", tint: .orange, style: .ghost, action: onAdd)
                } else {
                    Chip(text: m.hits.isEmpty ? "Add to a playlist" : "Add", symbol: "plus", tint: .white, style: .ghost, action: onAdd)
                }
            }
        }
    }
}
