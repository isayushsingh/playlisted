//
//  TidyWindow.swift
//  Playlisted
//
//  "Tidy Library" window (⋯ › Tidy Library…): several copies of one song, albums split across
//  editions, and songs that won't play. Everything that changes the library asks twice and says
//  what it will do first.
//

import AppKit
import SwiftUI

@MainActor
final class TidyController {
    let m: Model
    private var window: NSWindow?
    init(model: Model) { m = model }

    func show() {
        if window == nil {
            let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 760, height: 600),
                             styleMask: [.titled, .closable, .resizable, .miniaturizable, .fullSizeContentView],
                             backing: .buffered, defer: false)
            w.title = "Tidy Library"
            w.titlebarAppearsTransparent = true
            w.appearance = NSAppearance(named: .darkAqua)
            w.backgroundColor = NSColor(white: 0.075, alpha: 1)
            w.minSize = NSSize(width: 620, height: 420)
            w.isReleasedWhenClosed = false
            w.contentView = NSHostingView(rootView: TidyView(m: m))
            w.center()
            window = w
        }
        m.refresh(queueIfBusy: true)
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }
}

private enum TidyTab: Hashable { case copies, splits, broken }

struct TidyView: View {
    @ObservedObject var m: Model
    @State private var tab: TidyTab = .copies
    @State private var singlesOnly = false

    var body: some View {
        let groups = m.duplicates
        let splits = m.splits
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Tidy your library").font(.system(size: 22, weight: .heavy)).tracking(-0.5)
                    Text(m.library.isEmpty ? "Reading your library…" : "\(m.library.count.formatted()) songs")
                        .font(.system(size: 12, weight: .medium)).foregroundStyle(.white.opacity(0.5))
                }
                Spacer()
                Button { m.refresh(queueIfBusy: true, force: true) } label: {
                    Label("Check again", systemImage: "arrow.clockwise")
                }
                .disabled(m.loading || m.tidyBusy != nil)
            }
            .padding(.horizontal, 24).padding(.top, 34)

            Picker("", selection: $tab) {
                Text("Same song, several copies (\(groups.count))").tag(TidyTab.copies)
                Text("Split albums (\(splits.count))").tag(TidyTab.splits)
                Text("Won’t play (\(m.brokenTracks.count))").tag(TidyTab.broken)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .padding(.horizontal, 24).padding(.top, 16)

            StatusLine(m: m).padding(.horizontal, 24).padding(.top, 10)

            Group {
                if !musicRunning() && m.library.isEmpty {
                    Empty(symbol: "music.note", text: "Open Music, then check again.")
                } else if m.library.isEmpty {
                    Empty(symbol: "hourglass", text: "Reading your library…")
                } else {
                    switch tab {
                    case .copies: CopiesTab(m: m, groups: groups, singlesOnly: $singlesOnly)
                    case .splits: SplitsTab(m: m, splits: splits)
                    case .broken: BrokenTab(m: m)
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .foregroundStyle(.white)
        .environment(\.colorScheme, .dark)
        .frame(minWidth: 620, minHeight: 420)
        .disabled(m.tidyBusy != nil)
    }
}

private struct StatusLine: View {
    @ObservedObject var m: Model
    var body: some View {
        HStack(spacing: 8) {
            if let b = m.tidyBusy {
                ProgressView().controlSize(.small)
                Text(b)
            } else if let msg = m.tidyMessage {
                Image(systemName: "checkmark.circle.fill").foregroundStyle(Color.brand)
                Text(msg)
            } else {
                Text("Nothing changes until you click, and every change asks twice.")
                    .foregroundStyle(.white.opacity(0.4))
            }
            Spacer()
        }
        .font(.system(size: 12, weight: .medium))
        .frame(height: 20)
    }
}

private struct Empty: View {
    let symbol: String
    let text: String
    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: symbol).font(.system(size: 26, weight: .medium)).foregroundStyle(.white.opacity(0.3))
            Text(text).font(.system(size: 13, weight: .medium)).foregroundStyle(.white.opacity(0.5))
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private struct Card<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 8) { content }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(.white.opacity(0.05)))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(.white.opacity(0.07)))
    }
}

/// A button that needs a second click: first shows `confirm` in red.
private struct TwoStepButton: View {
    let title: String
    let confirm: String
    let action: () -> Void
    @State private var armed = false
    var body: some View {
        HStack(spacing: 6) {
            if armed {
                Button("Cancel") { armed = false }
                Button(confirm) { armed = false; action() }
                    .buttonStyle(.borderedProminent).tint(Color(red: 0.9, green: 0.27, blue: 0.3))
            } else {
                Button(title) { armed = true }
            }
        }
        .controlSize(.small)
    }
}

// MARK: Copies

private struct CopiesTab: View {
    @ObservedObject var m: Model
    let groups: [DupGroup]
    @Binding var singlesOnly: Bool
    var body: some View {
        let singles = groups.filter(\.singleOnAlbum)
        let shown = singlesOnly ? singles : groups
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("The same song on several albums, singles or editions. Keep one: it takes the others’ places in your playlists and their play counts, then the others are removed.")
                    .font(.system(size: 12)).foregroundStyle(.white.opacity(0.55))
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 12)
                Toggle("Only singles that are on an album (\(singles.count))", isOn: $singlesOnly)
                    .toggleStyle(.checkbox).font(.system(size: 12))
                    .fixedSize()
            }
            .padding(.horizontal, 24)
            if shown.isEmpty {
                Empty(symbol: "checkmark.seal", text: singlesOnly ? "No singles with an album copy." : "No song is in your library twice.")
            } else {
                ScrollView {
                    LazyVStack(spacing: 10) {
                        ForEach(shown) { g in CopyGroupCard(m: m, group: g) }
                    }
                    .padding(.horizontal, 24).padding(.bottom, 24)
                }
            }
        }
        .padding(.top, 8)
    }
}

private struct CopyGroupCard: View {
    @ObservedObject var m: Model
    let group: DupGroup
    @State private var keepID: String?
    var body: some View {
        let keep = group.tracks.first { $0.id == keepID } ?? group.suggested
        let others = group.tracks.filter { $0.id != keep.id }
        let extraPlays = others.reduce(0) { $0 + $1.plays }
        let lists = Set(others.flatMap { m.playlists(of: $0.id) })
        Card {
            HStack(alignment: .firstTextBaseline) {
                Text(keep.title).font(.system(size: 14, weight: .bold))
                Text(keep.artist).font(.system(size: 13)).foregroundStyle(.white.opacity(0.55))
                Spacer()
                if group.singleOnAlbum { Tag(text: "Single + album") }
                Text("\(group.tracks.count) copies").font(.system(size: 11, weight: .semibold)).foregroundStyle(.white.opacity(0.4))
            }
            ForEach(group.tracks) { t in
                CopyRow(t: t, playlists: m.playlists(of: t.id), keep: t.id == keep.id) { keepID = t.id }
            }
            HStack(alignment: .center) {
                Text(summary(keep: keep, removing: others.count, plays: extraPlays, playlists: lists.count))
                    .font(.system(size: 11)).foregroundStyle(.white.opacity(0.45))
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 10)
                TwoStepButton(title: "Keep this one", confirm: "Remove \(others.count) cop\(others.count == 1 ? "y" : "ies")") {
                    m.keepOne(keep, of: group)
                }
            }
        }
    }

    func summary(keep: LibTrack, removing n: Int, plays: Int, playlists: Int) -> String {
        var s = "Keeps the copy from “\(keep.album.isEmpty ? "no album" : keep.album)”"
        if plays > 0 { s += ", adds \(plays) play\(plays == 1 ? "" : "s") to it" }
        if playlists > 0 { s += ", puts it in \(playlists) playlist\(playlists == 1 ? "" : "s") in the others’ places" }
        return s + ", and removes \(n) cop\(n == 1 ? "y" : "ies") from your library."
    }
}

private struct CopyRow: View {
    let t: LibTrack
    let playlists: [String]
    let keep: Bool
    let pick: () -> Void
    var body: some View {
        Button(action: pick) {
            HStack(spacing: 10) {
                Image(systemName: keep ? "largecircle.fill.circle" : "circle")
                    .foregroundStyle(keep ? Color.brand : .white.opacity(0.35))
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(t.album.isEmpty ? "No album" : t.album).font(.system(size: 12.5, weight: .semibold)).lineLimit(1)
                        if t.broken { Tag(text: "Won’t play", color: .orange) }
                    }
                    Text(detail).font(.system(size: 11)).foregroundStyle(.white.opacity(0.45)).lineLimit(1)
                }
                Spacer()
            }
            .padding(.vertical, 3)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    var detail: String {
        var parts = ["\(t.plays) play\(t.plays == 1 ? "" : "s")"]
        if let d = t.lastPlayed { parts.append("last played " + (addedLabel(d) ?? "")) }
        parts.append(playlists.isEmpty ? "in no playlists" : "in " + playlists.joined(separator: ", "))
        return parts.joined(separator: " · ")
    }
}

private struct Tag: View {
    let text: String
    var color: Color = .white
    var body: some View {
        Text(text)
            .font(.system(size: 9.5, weight: .bold))
            .foregroundStyle(color.opacity(0.9))
            .padding(.horizontal, 6).padding(.vertical, 2)
            .background(Capsule().fill(color.opacity(0.14)))
    }
}

// MARK: Split albums

private struct SplitsTab: View {
    @ObservedObject var m: Model
    let splits: [SplitAlbum]
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Songs of one album filed under different editions (Deluxe, Remastered…). Merging renames the album on the smaller part so they sit together. Music may undo it if Apple re-matches the album.")
                .font(.system(size: 12)).foregroundStyle(.white.opacity(0.55))
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 24)
            if splits.isEmpty {
                Empty(symbol: "checkmark.seal", text: "No split albums.")
            } else {
                ScrollView {
                    LazyVStack(spacing: 10) {
                        ForEach(splits) { s in
                            Card {
                                HStack(alignment: .firstTextBaseline) {
                                    Text(s.target).font(.system(size: 14, weight: .bold)).lineLimit(1)
                                    Text(s.artist).font(.system(size: 13)).foregroundStyle(.white.opacity(0.55)).lineLimit(1)
                                    Spacer()
                                }
                                ForEach(s.parts, id: \.album) { p in
                                    HStack {
                                        Image(systemName: "square.stack").foregroundStyle(.white.opacity(0.35))
                                        Text(p.album).font(.system(size: 12.5, weight: .semibold)).lineLimit(1)
                                        Spacer()
                                        Text("\(p.tracks.count) song\(p.tracks.count == 1 ? "" : "s")")
                                            .font(.system(size: 11)).foregroundStyle(.white.opacity(0.45))
                                    }
                                }
                                HStack {
                                    Text("Moves \(s.toMove.count) song\(s.toMove.count == 1 ? "" : "s") to “\(s.target)”.")
                                        .font(.system(size: 11)).foregroundStyle(.white.opacity(0.45))
                                    Spacer()
                                    TwoStepButton(title: "Merge", confirm: "Rename \(s.toMove.count) song\(s.toMove.count == 1 ? "" : "s")") {
                                        m.merge(s)
                                    }
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 24).padding(.bottom, 24)
                }
            }
        }
        .padding(.top, 8)
    }
}

// MARK: Won't play

private struct BrokenTab: View {
    @ObservedObject var m: Model
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Greyed out in Music: Apple no longer streams these copies. To fix one, play the song from search in Music; Playlisted’s island or panel then offers Replace, which swaps in the working version, keeps it in the same place in your playlists and removes the broken copy. It syncs, so your iPhone is fixed too.")
                .font(.system(size: 12)).foregroundStyle(.white.opacity(0.55))
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 24)
            if m.brokenTracks.isEmpty {
                Empty(symbol: "checkmark.seal", text: "Every song in your library plays.")
            } else {
                ScrollView {
                    LazyVStack(spacing: 6) {
                        ForEach(m.brokenTracks) { t in
                            HStack(spacing: 10) {
                                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("\(t.title) — \(t.artist)").font(.system(size: 12.5, weight: .semibold)).lineLimit(1)
                                    let lists = m.playlists(of: t.id)
                                    Text([t.album, lists.isEmpty ? "in no playlists" : "in " + lists.joined(separator: ", ")]
                                        .filter { !$0.isEmpty }.joined(separator: " · "))
                                        .font(.system(size: 11)).foregroundStyle(.white.opacity(0.45)).lineLimit(1)
                                }
                                Spacer()
                            }
                            .padding(.horizontal, 14).padding(.vertical, 9)
                            .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(.white.opacity(0.05)))
                        }
                    }
                    .padding(.horizontal, 24).padding(.bottom, 24)
                }
            }
        }
        .padding(.top, 8)
    }
}
