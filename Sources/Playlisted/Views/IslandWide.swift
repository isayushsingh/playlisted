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
            PlayerSection(m: m, vm: vm)
                .frame(width: 300)
            Rectangle()
                .fill(LinearGradient(colors: [.white.opacity(0), .white.opacity(0.12), .white.opacity(0)],
                                     startPoint: .top, endPoint: .bottom))
                .frame(width: 1)
                .padding(.horizontal, 14)
            Group {
                if let text = m.busyText {
                    BusySection(text: text, tint: m.accent)
                        .transition(.opacity)
                } else if vm.page == .add {
                    AddSection(m: m) { vm.page = .main }
                        .transition(.move(edge: .trailing).combined(with: .opacity))
                } else if vm.page == .credits {
                    CreditsSection(m: m) { vm.page = .main }
                        .transition(.move(edge: .trailing).combined(with: .opacity))
                } else if m.nowTitle == nil {
                    QuickPlaySection(m: m)
                        .transition(.opacity)
                } else {
                    SavedSection(m: m) { vm.page = .add }
                        .transition(.move(edge: .leading).combined(with: .opacity))
                }
            }
            // A little room inside the clip so the chips' outlines (taller than the 22 pt header
            // row) aren't cut off at the top and right.
            .padding(.top, 2).padding(.trailing, 1)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .clipped()
        }
        .frame(height: islandBodyH)
        .padding(.horizontal, 18)
        .padding(.top, 6)
        .padding(.bottom, 18)
        .animation(.easeInOut(duration: 0.2), value: m.busyText)
    }
}

// MARK: Left: player

/// Big art on the left; title, artist (album colour), progress with times under its ends,
/// then the transport centred underneath. A small lyrics toggle sits at the end of the title line.
private struct PlayerSection: View {
    @ObservedObject var m: Model
    @ObservedObject var vm: NotchVM
    @State var titleHover = false
    var body: some View {
        HStack(spacing: 14) {
            ArtButton(m: m, size: islandBodyH, corner: 14)
                // A small, soft glow just around the art; the rest of the island stays black.
                .shadow(color: m.accent.opacity(0.35), radius: 14)
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .center, spacing: 6) {
                    Text(m.nowTitle ?? "Nothing playing")
                        .font(.system(size: 15, weight: .bold))
                        .tracking(-0.3)
                        .foregroundStyle(.white)
                        .underline(titleHover && m.nowTitle != nil, color: .white.opacity(0.4))
                        .lineLimit(1)
                        .contentShape(Rectangle())
                        .onTapGesture { if m.nowTitle != nil { m.revealInMusic() } }
                        .onHover { h in titleHover = h }
                        .help(m.nowTitle != nil ? "Show in Music" : "")
                    Spacer(minLength: 0)
                    if m.nowTitle != nil {
                        HStack(spacing: 0) {
                            if let fav = m.nowFavorited {
                                SmallToggle(symbol: fav ? "heart.fill" : "heart", on: fav, tint: Color(red: 1, green: 0.27, blue: 0.36),
                                            help: fav ? "Remove from Favourites" : "Favourite (like ♥ in Music)") { m.toggleFavorite() }
                            }
                            if m.hasCredits || m.showCredits {
                                SmallToggle(symbol: "info.circle.fill", on: vm.page == .credits, tint: m.accent,
                                            help: "Credits") { vm.page = vm.page == .credits ? .main : .credits }
                            }
                            LyricsToggle(m: m)
                        }
                        .padding(.trailing, -4).padding(.vertical, -3)
                    }
                }
                Text(m.nowTitle == nil ? "Play something in Music" : m.nowArtist)
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(m.nowTitle == nil ? .white.opacity(0.55) : m.accent)
                    .lineLimit(1)
                    .padding(.top, 2)
                Spacer(minLength: 4)
                if m.nowTitle != nil { MiniTransport(m: m) }
            }
            .padding(.top, 2)
        }
    }
}

/// Progress bar with times under its ends, then ⏮ ⏯ ⏭ centred (island and menu-bar panel).
struct MiniTransport: View {
    @ObservedObject var m: Model
    @State var hover = false
    var body: some View {
        VStack(spacing: 0) {
            // Only the bar and times tick; the buttons below don't redraw every half second.
            TimelineView(.periodic(from: .now, by: 0.5)) { ctx in
                let pos = m.currentPosition(at: ctx.date)
                let frac = m.duration > 0 ? min(1, pos / m.duration) : 0
                VStack(spacing: 3) {
                    GeometryReader { g in
                        ZStack(alignment: .leading) {
                            Capsule().fill(.white.opacity(0.14))
                            Capsule().fill(m.accent)
                                .frame(width: max(hover ? 5 : 3, g.size.width * frac))
                        }
                        .frame(height: hover ? 5 : 3)
                        .frame(maxHeight: .infinity)
                        .contentShape(Rectangle())
                        .gesture(DragGesture(minimumDistance: 0).onEnded { v in
                            m.seek(to: Double(v.location.x / max(g.size.width, 1)))
                        })
                    }
                    .frame(height: 9)
                    .onHover { h in withAnimation(.easeOut(duration: 0.15)) { hover = h } }
                    HStack {
                        Text(m.duration > 0 ? fmtTime(pos) : "--:--")
                        Spacer(minLength: 0)
                        Text(m.duration > 0 ? "-" + fmtTime(max(0, m.duration - pos)) : "--:--")
                    }
                    .font(.system(size: 9.5, weight: .semibold).monospacedDigit())
                    .foregroundStyle(.white.opacity(0.45))
                }
            }
            HStack(spacing: 10) {
                IconButton(symbol: "backward.fill", size: 13) { m.command(.previous) }
                IconButton(symbol: m.isPlaying ? "pause.fill" : "play.fill", size: 20) { m.command(.playPause) }
                IconButton(symbol: "forward.fill", size: 13) { m.command(.next) }
            }
            .padding(.top, 1)
        }
    }
}

/// Small lyrics on/off button at the end of the title line (same switch as ⋯ › Show Lyrics).
private struct LyricsToggle: View {
    @ObservedObject var m: Model
    @State var hover = false
    var body: some View {
        Button { m.showLyrics.toggle() } label: {
            Image(systemName: "quote.bubble.fill")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(m.showLyrics ? m.accent : .white.opacity(hover ? 0.85 : 0.4))
                .frame(width: 22, height: 22)
                .background(Circle().fill(.white.opacity(m.showLyrics ? 0.12 : (hover ? 0.1 : 0))))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .help(m.showLyrics ? "Hide lyrics under the notch" : "Show lyrics under the notch")
        .onHover { h in withAnimation(.easeOut(duration: 0.15)) { hover = h } }
    }
}

/// Whole right side while Music adds or removes the song.
private struct BusySection: View {
    let text: String
    let tint: Color
    var body: some View {
        VStack(spacing: 10) {
            ProgressView().controlSize(.small).tint(tint)
            Text(text)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(.white.opacity(0.7))
                .lineLimit(1)
                .truncationMode(.middle)
                .padding(.horizontal, 12)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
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
                if m.nowTitle != nil && m.lastError == nil {
                    LibraryTag(inLibrary: m.inLibrary, tint: m.accent)
                        .padding(.trailing, 4)
                }
                if m.nowTitle != nil && m.updated != nil && m.lastError == nil {
                    Chip(text: "Add", symbol: "plus", tint: .white, style: .ghost, action: onAdd)
                }
            }
            .animation(.easeOut(duration: 0.2), value: m.inLibrary)
            if let err = m.addError {
                Label(err, systemImage: "exclamationmark.triangle.fill")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(.orange)
                    .lineLimit(1)
            } else if !m.brokenCopies.isEmpty {
                Banner(symbol: "exclamationmark.triangle.fill", text: "Your library copy won’t play",
                       color: dupeOrange, action: "Replace", help: "Put this working version in your library and playlists, in the same places, and remove the broken copy") {
                    m.replaceBroken()
                }
            } else if let n = m.skipNote {
                Banner(symbol: "forward.fill", text: n.text, color: .white, action: "Undo",
                       help: "Go back and let it play this time", dismiss: { m.skipNote = nil }) {
                    m.undoSkip()
                }
            } else if let r = m.removedPlaying {
                Banner(symbol: "tray.and.arrow.down.fill", text: "Was in \(r.playlists.first ?? "")" + (r.playlists.count > 1 ? " +\(r.playlists.count - 1)" : ""),
                       color: Color.brand, action: "Put back",
                       help: "You deleted it from your library, which took it out of \(r.playlists.joined(separator: ", ")). Put it back in.",
                       dismiss: { m.dropRemoved([r.id]) }) {
                    m.putBack(r)
                }
            } else if let r = m.resume {
                Banner(symbol: "arrow.uturn.backward", text: "Back to \(r.context.playlist)", color: .white,
                       action: "Go", help: "Play \(r.context.playlist) again from “\(r.context.title)”",
                       dismiss: { m.dismissResume() }) {
                    m.resumePlaylist()
                }
            }
            content(hits)
        }
    }

    func headerTitle(_ n: Int) -> String {
        if m.nowTitle == nil { return "Playlists" }
        if m.lastError != nil || m.updated == nil { return "Playlists" }
        return n == 0 ? "No playlists" : "In \(n) playlist\(n == 1 ? "" : "s")"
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
        } else if m.updated == nil {
            HStack(spacing: 6) {
                ProgressView().controlSize(.mini)
                Text("Reading your playlists…")
            }
            .font(.system(size: 11.5, weight: .medium))
            .foregroundStyle(.white.opacity(0.55))
        } else if hits.isEmpty {
            Hint(symbol: "sparkles", text: m.inLibrary == true
                 ? "In your library, but not in a playlist yet."
                 : "Fresh find — not saved anywhere yet.")
        } else {
            ScrollView(showsIndicators: false) {
                VStack(spacing: 4) {
                    ForEach(hits, id: \.self) { p in
                        SavedRow(name: p, detail: m.addedText(in: p), tint: m.accent,
                                 copies: m.copies(in: p), smart: m.smartPlaylists.contains(p),
                                 open: { m.open(p) }, remove: { m.remove(from: p) },
                                 removeExtras: { m.removeExtraCopies(from: p) })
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
        let names = pinFirst(filterPlaylists(all, query), pins: m.pinned)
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
                            PlaylistRow(name: name, trailing: has ? "checkmark" : "plus", tint: m.accent,
                                        pinned: m.isPinned(name), play: { m.play(playlist: name) }) {
                                pick(has ? nil : name)
                            }
                            .pinMenu(m, name)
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

/// A playlist in the add list. Pinned ones show a pin, and a ▶ on hover to play them.
private struct PlaylistRow: View {
    let name: String
    let trailing: String
    let tint: Color
    var pinned = false
    var play: () -> Void = {}
    let action: () -> Void
    @State var hover = false
    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: pinned ? "pin.fill" : "music.note.list")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(tint)
                    .frame(width: 20, height: 20)
                    .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(tint.opacity(0.16)))
                Text(name)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.9))
                    .lineLimit(1)
                Spacer(minLength: 0)
                if pinned && hover {
                    RowIcon(symbol: "play.fill", help: "Play \(name)", action: play)
                        .padding(.vertical, -3)
                }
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

/// A playlist that has the song. Shows when it was added; on hover that makes way for
/// "remove from this playlist" and "open in Music". Removing asks once more before it acts.
/// A song that's in the playlist more than once gets a "2×" pill that offers to remove the extras.
/// Smart playlists (gear icon) can't be edited, so they only open.
private struct SavedRow: View {
    let name: String
    let detail: String?
    let tint: Color
    var copies = 1
    var smart = false
    let open: () -> Void
    let remove: () -> Void
    var removeExtras: () -> Void = {}
    @State var hover = false
    @State var confirming = false
    @State var fixing = false
    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: smart ? "gearshape" : "music.note.list")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: 20, height: 20)
                .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(tint.opacity(0.16)))
            Text(name)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(.white.opacity(0.9))
                .lineLimit(1)
            if copies > 1 && !fixing && !confirming {
                Button { withAnimation(.easeOut(duration: 0.15)) { fixing = true } } label: {
                    Text("\(copies)×")
                        .font(.system(size: 9.5, weight: .heavy).monospacedDigit())
                        .foregroundStyle(dupeOrange)
                        .padding(.horizontal, 6).frame(height: 16)
                        .background(Capsule().fill(dupeOrange.opacity(0.16)))
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .help("This song is in \(name) \(copies) times. Click to keep one.")
                .fixedSize()
            }
            Spacer(minLength: 0)
            if fixing {
                Button(action: removeExtras) {
                    Text(copies == 2 ? "Remove 1 copy" : "Remove \(copies - 1) copies")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(.black.opacity(0.85))
                        .padding(.horizontal, 8).frame(height: 20)
                        .background(Capsule().fill(dupeOrange))
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .fixedSize()
                .transition(.opacity.combined(with: .scale(scale: 0.9)))
            } else if confirming {
                Button(action: remove) {
                    Text("Remove")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 8).frame(height: 20)
                        .background(Capsule().fill(removeRed))
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .transition(.opacity.combined(with: .scale(scale: 0.9)))
            } else if hover {
                HStack(spacing: 2) {
                    if !smart {
                        RowIcon(symbol: "minus.circle", help: "Remove from \(name)", color: removeRed) {
                            withAnimation(.easeOut(duration: 0.15)) { confirming = true }
                        }
                    }
                    RowIcon(symbol: "arrow.up.right", help: "Open in Music", action: open)
                }
                .transition(.opacity)
            } else if let detail {
                Text(detail)
                    .font(.system(size: 10, weight: .medium).monospacedDigit())
                    .foregroundStyle(.white.opacity(0.42))
                    .lineLimit(1)
                    .fixedSize()
                    .padding(.trailing, 4)
                    .transition(.opacity)
            }
        }
        .frame(height: 22)
        .padding(.horizontal, 5).padding(.vertical, 2)
        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(.white.opacity(hover ? 0.1 : 0)))
        .contentShape(Rectangle())
        .onTapGesture { if !confirming && !fixing { open() } }
        .onHover { h in
            withAnimation(.easeOut(duration: 0.12)) {
                hover = h
                if !h { confirming = false; fixing = false }
            }
        }
    }
}

private let removeRed = Color(red: 1, green: 0.33, blue: 0.36)
private let dupeOrange = Color(red: 1, green: 0.66, blue: 0.3)

/// Small round icon button used inside a playlist row.
private struct RowIcon: View {
    let symbol: String
    let help: String
    var color: Color = .white
    let action: () -> Void
    @State var hover = false
    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(color.opacity(hover ? 1 : (color == .white ? 0.6 : 0.85)))
                .frame(width: 20, height: 20)
                .background(Circle().fill(color.opacity(hover ? 0.18 : 0)))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .help(help)
        .onHover { h in hover = h }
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

// MARK: Small pieces for the newer features

/// Round icon toggle on the title line (credits), same look as the lyrics toggle.
private struct SmallToggle: View {
    let symbol: String
    let on: Bool
    let tint: Color
    let help: String
    let action: () -> Void
    @State var hover = false
    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(on ? tint : .white.opacity(hover ? 0.85 : 0.4))
                .frame(width: 22, height: 22)
                .background(Circle().fill(.white.opacity(on ? 0.12 : (hover ? 0.1 : 0))))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .help(help)
        .onHover { h in withAnimation(.easeOut(duration: 0.15)) { hover = h } }
    }
}

/// One-line notice above the playlists with a small action pill.
private struct Banner: View {
    let symbol: String
    let text: String
    let color: Color
    let action: String
    let help: String
    var dismiss: (() -> Void)? = nil
    let perform: () -> Void
    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: symbol)
                .font(.system(size: 9.5, weight: .bold))
                .foregroundStyle(color)
            Text(text)
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(.white.opacity(0.8))
                .lineLimit(1)
                .truncationMode(.middle)
            Spacer(minLength: 4)
            Button(action: perform) {
                Text(action)
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(color == .white ? .black : .black.opacity(0.85))
                    .padding(.horizontal, 8).frame(height: 18)
                    .background(Capsule().fill(color == .white ? Color.white.opacity(0.9) : color))
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .help(help)
            .fixedSize()
            if let dismiss {
                Button(action: dismiss) {
                    Image(systemName: "xmark")
                        .font(.system(size: 8.5, weight: .bold))
                        .foregroundStyle(.white.opacity(0.55))
                        .frame(width: 18, height: 18)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Dismiss")
            }
        }
        .padding(.leading, 7).padding(.trailing, dismiss == nil ? 7 : 3).frame(height: 24)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(color.opacity(0.1)))
    }
}

extension View {
    /// Right-click menu on a playlist row: pin / unpin and reorder pins.
    func pinMenu(_ m: Model, _ name: String) -> some View {
        contextMenu {
            if m.isPinned(name) {
                Button("Unpin") { m.togglePin(name) }
                if m.pinned.first != name { Button("Move Up") { m.movePin(name, by: -1) } }
                if m.pinned.last != name { Button("Move Down") { m.movePin(name, by: 1) } }
            } else {
                Button("Pin to Top") { m.togglePin(name) }
                    .disabled(m.pinned.count >= Model.maxPins)
            }
            Divider()
            Button("Play \(name)") { m.play(playlist: name) }
            Button("Open in Music") { m.open(name) }
        }
    }
}

/// Nothing playing: start one of your playlists. Pinned ones first (right-click any to pin).
private struct QuickPlaySection: View {
    @ObservedObject var m: Model
    var body: some View {
        let list = pinFirst(filterPlaylists(m.allPlaylists, ""), pins: m.pinned)
        VStack(alignment: .leading, spacing: 6) {
            SectionHeader(title: m.livePins.isEmpty ? "Play a playlist" : "Pinned") { EmptyView() }
            if let e = m.lastError {
                Button { m.openPrivacy() } label: {
                    Label(e + " — tap to allow", systemImage: "lock.fill")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(.orange)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            } else if list.isEmpty {
                Hint(symbol: "music.note", text: "Start a song and I’ll show where it’s saved.")
            } else {
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 4) {
                        ForEach(list, id: \.self) { name in
                            PlaylistRow(name: name, trailing: "play.fill", tint: m.accent, pinned: m.isPinned(name)) {
                                m.play(playlist: name)
                            }
                            .pinMenu(m, name)
                        }
                        if m.livePins.isEmpty {
                            Text("Right-click a playlist to pin it here.")
                                .font(.system(size: 10, weight: .medium))
                                .foregroundStyle(.white.opacity(0.35))
                                .padding(.top, 2)
                        }
                    }
                }
            }
        }
    }
}

/// Who wrote, produced and played on the song.
private struct CreditsSection: View {
    @ObservedObject var m: Model
    let back: () -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            SectionHeader(title: "Credits") {
                Chip(text: "Done", symbol: nil, tint: .white, style: .ghost, action: back)
            }
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 7) {
                    if !m.writers.isEmpty { CreditLine(role: "Written by", names: m.writers, tint: m.accent, open: m.openArtist) }
                    if let c = m.credits {
                        if !c.producers.isEmpty { CreditLine(role: "Produced by", names: c.producers, tint: m.accent, open: m.openArtist) }
                        ForEach(c.others, id: \.self) { r in CreditLine(role: r.role, names: r.names, tint: m.accent, open: m.openArtist) }
                    }
                    if !m.showCredits {
                        Text("Turn on Song credits in ⋯ › Settings for producers and players (from MusicBrainz).")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(.white.opacity(0.38))
                            .fixedSize(horizontal: false, vertical: true)
                    } else if m.credits == nil {
                        HStack(spacing: 6) {
                            ProgressView().controlSize(.mini)
                            Text("Looking up credits…")
                        }
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(.white.opacity(0.45))
                    } else if m.credits?.isEmpty == true && m.writers.isEmpty {
                        Hint(symbol: "questionmark.circle", text: "No credits found for this song.")
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }
}

private struct CreditLine: View {
    let role: String
    let names: [String]
    let tint: Color
    let open: (String) -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(role.uppercased())
                .font(.system(size: 8.5, weight: .heavy))
                .tracking(1.1)
                .foregroundStyle(.white.opacity(0.4))
            Flow(spacing: 0) {
                ForEach(Array(names.enumerated()), id: \.offset) { i, n in
                    NameLink(name: n, comma: i < names.count - 1, font: .system(size: 11.5, weight: .semibold),
                             color: .white.opacity(0.88), hover: tint) { open(n) }
                }
            }
        }
    }
}

/// A credited name: click opens the person's artist page in Music.
struct NameLink: View {
    let name: String
    var comma = false
    let font: Font
    let color: Color
    let hover: Color
    let action: () -> Void
    @State private var on = false
    var body: some View {
        HStack(spacing: 0) {
            Button(action: action) {
                Text(name).font(font).foregroundStyle(on ? hover : color).underline(on)
            }
            .buttonStyle(.plain)
            .contentShape(Rectangle())
            .onHover { on = $0 }
            .help("Open \(name) in Music")
            if comma { Text(", ").font(font).foregroundStyle(color) }
        }
    }
}
