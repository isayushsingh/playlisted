//
//  IslandWide.swift
//  Playlisted
//
//  Expanded island body, two sections: player on the left (art, title, progress, controls),
//  playlists on the right (where the song is saved, or the add list). Fixed height so the
//  island keeps its shape when the right side changes.
//

import AppKit
import SwiftUI

let islandBodyH: CGFloat = 112

struct IslandWide: View {
    @ObservedObject var m: Model
    @ObservedObject var vm: NotchVM
    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            PlayerSection(m: m)
                .frame(width: 272)
            Rectangle()
                .fill(LinearGradient(colors: [.white.opacity(0), .white.opacity(0.14), .white.opacity(0)],
                                     startPoint: .top, endPoint: .bottom))
                .frame(width: 1)
                .padding(.horizontal, 14)
            Group {
                if vm.page == .add {
                    AddSection(m: m) { vm.page = .main }
                        .transition(.move(edge: .trailing).combined(with: .opacity))
                } else {
                    SavedSection(m: m) { vm.page = .add }
                        .transition(.move(edge: .leading).combined(with: .opacity))
                }
            }
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .clipped()
        }
        .frame(height: islandBodyH)
        .padding(.horizontal, 18)
        .padding(.top, 6)
        .padding(.bottom, 18)
    }
}

// MARK: Left: player

private struct PlayerSection: View {
    @ObservedObject var m: Model
    var body: some View {
        HStack(spacing: 14) {
            Thumb(m: m, size: islandBodyH - 8, corner: 18)
                .shadow(color: m.accent.opacity(0.5), radius: 16)
                .overlay(alignment: .bottomTrailing) {
                    if m.nowTitle != nil {
                        Equalizer(playing: m.isPlaying, tint: .white)
                            .padding(5)
                            .background(Circle().fill(.black.opacity(0.55)))
                            .padding(6)
                    }
                }
            VStack(alignment: .leading, spacing: 0) {
                Text(m.nowTitle ?? "Nothing playing")
                    .font(.system(size: 15, weight: .bold))
                    .tracking(-0.3)
                    .foregroundStyle(.white)
                    .lineLimit(2)
                Text(m.nowTitle == nil ? "Play something in Music" : m.nowArtist)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.white.opacity(0.55))
                    .lineLimit(1)
                    .padding(.top, 2)
                Spacer(minLength: 6)
                if m.nowTitle != nil { MiniTransport(m: m) }
            }
            .padding(.vertical, 4)
        }
    }
}

/// Thin album-coloured progress bar, with "time  ⏮ ⏯ ⏭  -time" underneath.
private struct MiniTransport: View {
    @ObservedObject var m: Model
    @State var hover = false
    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.5)) { ctx in
            let pos = m.currentPosition(at: ctx.date)
            let frac = m.duration > 0 ? pos / m.duration : 0
            VStack(spacing: 3) {
                GeometryReader { g in
                    ZStack(alignment: .leading) {
                        Capsule().fill(.white.opacity(0.14))
                        Capsule().fill(m.accent)
                            .frame(width: max(hover ? 5 : 3, g.size.width * frac))
                            .shadow(color: m.accent.opacity(0.8), radius: 4)
                    }
                    .frame(height: hover ? 5 : 3)
                    .frame(maxHeight: .infinity)
                    .contentShape(Rectangle())
                    .gesture(DragGesture(minimumDistance: 0).onEnded { v in
                        m.seek(to: Double(v.location.x / max(g.size.width, 1)))
                    })
                }
                .frame(height: 10)
                .onHover { h in withAnimation(.easeOut(duration: 0.15)) { hover = h } }
                HStack(spacing: 0) {
                    Text(m.duration > 0 ? fmtTime(pos) : "--:--")
                        .frame(width: 30, alignment: .leading)
                    Spacer(minLength: 0)
                    IconButton(symbol: "backward.fill", size: 11) { m.command(.previous) }
                    IconButton(symbol: m.isPlaying ? "pause.fill" : "play.fill", size: 16) { m.command(.playPause) }
                    IconButton(symbol: "forward.fill", size: 11) { m.command(.next) }
                    Spacer(minLength: 0)
                    Text(m.duration > 0 ? "-" + fmtTime(max(0, m.duration - pos)) : "--:--")
                        .frame(width: 34, alignment: .trailing)
                }
                .font(.system(size: 9.5, weight: .semibold).monospacedDigit())
                .foregroundStyle(.white.opacity(0.45))
            }
        }
    }
}

// MARK: Right: playlists

private struct SectionHeader<Trailing: View>: View {
    let title: String
    @ViewBuilder var trailing: Trailing
    var body: some View {
        HStack(spacing: 6) {
            Text(title.uppercased())
                .font(.system(size: 9, weight: .heavy))
                .tracking(1.3)
                .foregroundStyle(.white.opacity(0.45))
                .lineLimit(1)
            Spacer(minLength: 4)
            trailing
        }
        .frame(height: 22)
    }
}

/// Where the song is saved, with an Add button; also shows checking / adding / error states.
private struct SavedSection: View {
    @ObservedObject var m: Model
    let onAdd: () -> Void
    var body: some View {
        let hits = m.hits
        VStack(alignment: .leading, spacing: 6) {
            SectionHeader(title: headerTitle(hits.count)) {
                if m.nowTitle != nil && m.updated != nil && m.lastError == nil {
                    if let adding = m.addingTo {
                        HStack(spacing: 5) {
                            ProgressView().controlSize(.mini).scaleEffect(0.7).frame(width: 10, height: 10)
                            Text("Adding to \(adding)…").lineLimit(1)
                        }
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.7))
                    } else {
                        Chip(text: "Add", symbol: "plus", tint: .white, style: .ghost, action: onAdd)
                    }
                }
            }
            if let err = m.addError {
                Label(err, systemImage: "exclamationmark.triangle.fill")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(.orange)
                    .lineLimit(1)
            }
            content(hits)
        }
    }

    func headerTitle(_ n: Int) -> String {
        if m.nowTitle == nil { return "Playlists" }
        if m.lastError != nil || m.updated == nil { return "Playlists" }
        return n == 0 ? "Not in your playlists" : "In \(n) playlist\(n == 1 ? "" : "s")"
    }

    @ViewBuilder func content(_ hits: [String]) -> some View {
        if let e = m.lastError {
            Button { m.openPrivacy() } label: {
                Label(e + " — tap to allow", systemImage: "lock.fill")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(.orange)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        } else if m.nowTitle == nil {
            Hint(symbol: "music.note", text: "Start a song and I’ll show where it’s saved.")
        } else if m.updated == nil {
            HStack(spacing: 6) {
                ProgressView().controlSize(.mini)
                Text("Reading your playlists…")
            }
            .font(.system(size: 11.5, weight: .medium))
            .foregroundStyle(.white.opacity(0.55))
        } else if hits.isEmpty {
            Hint(symbol: "sparkles", text: "Fresh find — not saved anywhere yet.")
        } else {
            ScrollView(showsIndicators: false) {
                VStack(spacing: 4) {
                    ForEach(hits, id: \.self) { p in
                        PlaylistRow(name: p, trailing: "arrow.up.right", tint: m.accent) { m.open(p) }
                    }
                }
            }
        }
    }
}

/// Pick a playlist to add the current song to.
private struct AddSection: View {
    @ObservedObject var m: Model
    let back: () -> Void
    @State var query = ""
    var body: some View {
        let all = m.allPlaylists
        let names = filterPlaylists(all, query)
        let have = Set(m.hits)
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                PlaylistSearchField(text: $query, onSubmit: { pick(names.first { !have.contains($0) }) }, onEscape: back)
                Chip(text: "Done", symbol: nil, tint: .white, style: .ghost, action: back)
            }
            if all.isEmpty {
                Hint(symbol: "music.note.list", text: "No playlists found.")
            } else if names.isEmpty {
                NoMatches(query: query)
            } else {
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 4) {
                        ForEach(names, id: \.self) { name in
                            let has = have.contains(name)
                            PlaylistRow(name: name, trailing: has ? "checkmark" : "plus", tint: m.accent) {
                                pick(has ? nil : name)
                            }
                            .disabled(has)
                        }
                    }
                }
            }
        }
    }

    func pick(_ name: String?) {
        guard let name else { return }
        m.add(to: name)
        back()
    }
}

private struct PlaylistRow: View {
    let name: String
    let trailing: String
    let tint: Color
    let action: () -> Void
    @State var hover = false
    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: "music.note.list")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(tint)
                    .frame(width: 20, height: 20)
                    .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(tint.opacity(0.16)))
                Text(name)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.9))
                    .lineLimit(1)
                Spacer(minLength: 0)
                Image(systemName: trailing)
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(trailing == "checkmark" ? Color(red: 0.3, green: 0.95, blue: 0.55)
                                     : .white.opacity(hover ? 0.9 : 0.35))
            }
            .padding(.horizontal, 5).padding(.vertical, 3)
            .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(.white.opacity(hover ? 0.1 : 0)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { h in withAnimation(.easeOut(duration: 0.12)) { hover = h } }
    }
}

private struct Hint: View {
    let symbol: String
    let text: String
    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.white.opacity(0.5))
            Text(text)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(.white.opacity(0.55))
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.top, 2)
    }
}
