//
//  PanelPlayer.swift
//  Playlisted
//
//  The menu-bar panel's player: one row like the island (big art | title, artist in the album
//  colour, progress, controls), and the playlists that have the song as chips.
//

import AppKit
import SwiftUI

struct PanelPlayer: View {
    @ObservedObject var m: Model
    let onAdd: () -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            // One row, like the island: art | title, artist, progress, controls.
            HStack(alignment: .top, spacing: 14) {
                ArtButton(m: m, size: artSize, corner: 13)
                    // Small, soft glow just around the art; the panel itself stays dark.
                    .shadow(color: m.accent.opacity(0.35), radius: 14)
                VStack(alignment: .leading, spacing: 0) {
                    HStack(alignment: .center, spacing: 6) {
                        Text(m.nowTitle ?? "Nothing playing")
                            .font(.system(size: 15, weight: .bold))
                            .tracking(-0.3)
                            .foregroundStyle(.white)
                            .lineLimit(1)
                            .onTapGesture { if m.nowTitle != nil { m.revealInMusic() } }
                            .help(m.nowTitle != nil ? "Show in Music" : "")
                        Spacer(minLength: 0)
                        if m.nowTitle != nil {
                            Equalizer(playing: m.isPlaying, tint: .white.opacity(0.45))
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
                .frame(height: m.nowTitle != nil ? artSize : nil)
            }
            if m.nowTitle != nil {
                VStack(alignment: .leading, spacing: 10) {
                    Rectangle()
                        .fill(LinearGradient(colors: [.white.opacity(0), .white.opacity(0.12), .white.opacity(0)],
                                             startPoint: .leading, endPoint: .trailing))
                        .frame(height: 1)
                    HStack(spacing: 6) {
                        Text(playlistsHeading.uppercased())
                            .font(.system(size: 9, weight: .heavy))
                            .tracking(1.3)
                            .foregroundStyle(.white.opacity(0.45))
                            .lineLimit(1)
                        Spacer(minLength: 4)
                        if m.lastError == nil { LibraryTag(inLibrary: m.inLibrary, tint: m.accent) }
                    }
                    .animation(.easeOut(duration: 0.2), value: m.inLibrary)
                    PlaylistChips(m: m, onAdd: onAdd)
                    if !m.brokenCopies.isEmpty {
                        Chip(text: "Your library copy won’t play · Replace", symbol: "exclamationmark.triangle.fill",
                             tint: .orange, style: .ghost) { m.replaceBroken() }
                            .help("Put this working version in your library and playlists, in the same places, and remove the broken copy")
                    } else if let n = m.skipNote {
                        HStack(spacing: 6) {
                            Chip(text: n.text, symbol: "forward.fill", tint: .white, style: .ghost) { m.undoSkip() }
                                .help("Undo: go back and let it play this time")
                            Chip(text: "Undo", symbol: nil, tint: .white, style: .ghost) { m.undoSkip() }
                        }
                    } else if let r = m.removedPlaying {
                        Chip(text: "Was in \(r.playlists.first ?? "")" + (r.playlists.count > 1 ? " +\(r.playlists.count - 1)" : "") + " · Put back",
                             symbol: "tray.and.arrow.down.fill", tint: .white, style: .ghost) { m.putBack(r) }
                            .help("You deleted it from your library, which took it out of \(r.playlists.joined(separator: ", ")). Put it back in.")
                    } else if let r = m.resume {
                        HStack(spacing: 6) {
                            Chip(text: "Back to \(r.context.playlist)", symbol: "arrow.uturn.backward",
                                 tint: .white, style: .ghost) { m.resumePlaylist() }
                                .help("Play \(r.context.playlist) again from “\(r.context.title)”")
                            Chip(text: "Dismiss", symbol: nil, tint: .white, style: .ghost) { m.dismissResume() }
                        }
                    }
                }
            } else if !m.allPlaylists.isEmpty {
                // Nothing playing: start a pinned playlist (or any, until some are pinned).
                VStack(alignment: .leading, spacing: 10) {
                    Text((m.livePins.isEmpty ? "Play a playlist" : "Pinned").uppercased())
                        .font(.system(size: 9, weight: .heavy))
                        .tracking(1.3)
                        .foregroundStyle(.white.opacity(0.45))
                    Flow(spacing: 6) {
                        let list = m.livePins.isEmpty ? Array(filterPlaylists(m.allPlaylists, "").prefix(6)) : m.livePins
                        ForEach(list, id: \.self) { p in
                            Chip(text: p, symbol: "play.fill", tint: m.accent, style: .solid) { m.play(playlist: p) }
                                .pinMenu(m, p)
                        }
                    }
                    if m.livePins.isEmpty {
                        Text("Right-click a playlist in the Add list to pin it.")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(.white.opacity(0.35))
                    }
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 10)
        .padding(.bottom, 16)
    }

    /// Same wording as the island's right-hand heading.
    var playlistsHeading: String {
        if m.lastError != nil || m.updated == nil { return "Playlists" }
        let n = m.hits.count
        return n == 0 ? "No playlists" : "In \(n) playlist\(n == 1 ? "" : "s")"
    }

    var artSize: CGFloat { m.nowTitle != nil ? 104 : 56 }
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
                    let n = m.copies(in: p)
                    Chip(text: n > 1 ? "\(p) · \(n)×" : p,
                         symbol: m.smartPlaylists.contains(p) ? "gearshape" : "music.note.list",
                         tint: m.accent, style: .solid) { m.open(p) }
                        .help(n > 1 ? "In \(p) \(n) times. Right-click to keep one."
                              : m.addedText(in: p).map { "Added \($0)" } ?? "Open in Music")
                        .contextMenu {
                            if n > 1 {
                                Button(n == 2 ? "Remove 1 Extra Copy" : "Remove \(n - 1) Extra Copies") { m.removeExtraCopies(from: p) }
                            }
                            Button("Open in Music") { m.open(p) }
                        }
                }
                if let busy = m.busyText {
                    Chip(text: busy, symbol: nil, tint: m.accent, style: .ghost, busy: true) {}
                } else if let err = m.addError {
                    Chip(text: err, symbol: "exclamationmark.triangle.fill", tint: .orange, style: .ghost, action: onAdd)
                } else {
                    Chip(text: m.hits.isEmpty ? "Add to a playlist" : "Add", symbol: "plus", tint: .white, style: .ghost, action: onAdd)
                }
            }
        }
    }
}
