//
//  RootView.swift
//  Playlisted
//
//  Menu-bar panel: same look as the island (dark, glow only around the art, player,
//  playlist chips, inline add list), narrowed to W.
//

import AppKit
import SwiftUI

struct RootView: View {
    @ObservedObject var m: Model
    @State var page: NotchVM.Page = .main
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        VStack(spacing: 0) {
            HeaderBar(m: m) { Spacer(minLength: 0) }
                .padding(.horizontal, 16)   // same inset as the art below
                .padding(.top, 14)
            if page == .main {
                PanelPlayer(m: m, onAdd: { page = .add })
                    .padding(.top, 4)
                    .transition(.opacity)
            } else {
                AddList(m: m) { page = .main }
                    .transition(.opacity)
            }
        }
        .frame(width: W)
        .background(
            // Dark and calm like the island: the only colour is the glow around the art.
            shape.fill(Color(white: 0.075))
                .overlay(shape.strokeBorder(.white.opacity(0.1), lineWidth: 1))
        )
        .clipShape(shape)
        .environment(\.colorScheme, .dark)
        .animation(.spring(response: 0.35, dampingFraction: 0.85), value: page)
        .animation(.easeInOut(duration: 0.3), value: m.hits)
        .animation(.easeInOut(duration: 0.25), value: m.nowTitle)
        // Never leave the add list open for a different song.
        .onChange(of: m.nowTitle) { _ in page = .main }
    }
}

/// Inline playlist picker: tap a playlist to add the current song to it.
struct AddList: View {
    @ObservedObject var m: Model
    let back: () -> Void
    @State var query = ""
    var body: some View {
        let all = m.allPlaylists
        let names = pinFirst(filterPlaylists(all, query), pins: m.pinned)
        let have = Set(m.hits)
        VStack(alignment: .leading, spacing: 6) {
            Button(action: back) {
                HStack(spacing: 6) {
                    Image(systemName: "chevron.left").font(.system(size: 10, weight: .bold))
                    Text("Add to playlist").font(.system(size: 12.5, weight: .bold))
                    Spacer(minLength: 0)
                }
                .foregroundStyle(.white.opacity(0.85))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 6).padding(.top, 10)

            if !all.isEmpty {
                PlaylistSearchField(text: $query, onSubmit: {
                    if let n = names.first(where: { !have.contains($0) }) { m.add(to: n); back() }
                }, onEscape: back)
            }

            if all.isEmpty {
                Text("No playlists found.")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(.white.opacity(0.45))
                    .padding(6)
            } else if names.isEmpty {
                NoMatches(query: query).padding(.horizontal, 6)
            } else {
                ScrollView {
                    VStack(spacing: 4) {
                        ForEach(names, id: \.self) { name in
                            AddRow(name: name, has: have.contains(name), tint: m.accent, pinned: m.isPinned(name),
                                   play: { m.play(playlist: name) }) {
                                guard !have.contains(name) else { return }
                                m.add(to: name)
                                back()
                            }
                            .pinMenu(m, name)
                        }
                    }
                }
                // Fixed to the full list's height so the panel doesn't jump while typing.
                .frame(height: min(CGFloat(all.count) * 35, 280))
            }
        }
        .padding(.horizontal, 10).padding(.bottom, 10)
    }
}

struct AddRow: View {
    let name: String
    let has: Bool
    let tint: Color
    var pinned = false
    var play: () -> Void = {}
    let action: () -> Void
    @State var hover = false
    var body: some View {
        Button(action: action) {
            HStack(spacing: 9) {
                Image(systemName: pinned ? "pin.fill" : "music.note.list")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(tint)
                Text(name)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white.opacity(has ? 0.45 : 0.92))
                    .lineLimit(1)
                Spacer(minLength: 0)
                if pinned && hover {
                    Button(action: play) {
                        Image(systemName: "play.fill")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(.white.opacity(0.85))
                            .frame(width: 20, height: 20)
                            .background(Circle().fill(.white.opacity(0.12)))
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .help("Play \(name)")
                }
                Image(systemName: has ? "checkmark" : "plus")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(has ? Color(red: 0.3, green: 0.95, blue: 0.55) : .white.opacity(hover ? 1 : 0.5))
            }
            .padding(.horizontal, 10).padding(.vertical, 7)
            .background(RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(.white.opacity(hover && !has ? 0.12 : 0.06)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { h in withAnimation(.easeOut(duration: 0.15)) { hover = h } }
    }
}
