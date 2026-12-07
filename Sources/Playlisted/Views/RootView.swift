//
//  RootView.swift
//  Playlisted
//
//  Menu-bar panel: same look as the island (smoked glass + album glow, compact player,
//  playlist chips, inline add list), narrowed to W.
//

import AppKit
import SwiftUI

struct RootView: View {
    @ObservedObject var m: Model
    @State var page: NotchVM.Page = .main
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)
        VStack(spacing: 0) {
            HeaderBar(m: m) { Spacer(minLength: 0) }
                .padding(.horizontal, 12)
                .padding(.top, 12)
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
        .background(LiquidFill(m: m, shape: shape))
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
        let names = filterPlaylists(all, query)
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
                            AddRow(name: name, has: have.contains(name), tint: m.accent) {
                                m.add(to: name)
                                back()
                            }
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
    let action: () -> Void
    @State var hover = false
    var body: some View {
        Button(action: action) {
            HStack(spacing: 9) {
                Image(systemName: "music.note.list")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(tint)
                Text(name)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white.opacity(has ? 0.45 : 0.92))
                    .lineLimit(1)
                Spacer(minLength: 0)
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
        .disabled(has)
        .onHover { h in withAnimation(.easeOut(duration: 0.15)) { hover = h } }
    }
}
