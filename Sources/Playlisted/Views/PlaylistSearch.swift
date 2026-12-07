//
//  PlaylistSearch.swift
//  Playlisted
//
//  Search box for the "add to playlist" list (island and menu-bar panel).
//  Return adds to the top result, Esc clears the search (or goes back when empty).
//

import AppKit
import SwiftUI

/// Playlists sorted by name, filtered by `query`: every word must appear (case and accents
/// ignored); names that start with the query come first.
func filterPlaylists(_ names: [String], _ query: String) -> [String] {
    let sorted = names.sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    let q = searchKey(query).trimmingCharacters(in: .whitespaces)
    guard !q.isEmpty else { return sorted }
    let words = q.split(separator: " ").map(String.init)
    let hits = sorted.filter { n in
        let f = searchKey(n)
        return words.allSatisfy { f.contains($0) }
    }
    let starts = hits.filter { searchKey($0).hasPrefix(q) }
    return starts + hits.filter { !searchKey($0).hasPrefix(q) }
}

/// Lowercased, accent-free, with curly quotes made straight (names mix ’ and ').
func searchKey(_ s: String) -> String {
    fold(s).replacingOccurrences(of: "’", with: "'").replacingOccurrences(of: "‘", with: "'")
}

struct PlaylistSearchField: View {
    @Binding var text: String
    let onSubmit: () -> Void
    let onEscape: () -> Void
    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(.white.opacity(0.5))
            TextField("Search playlists", text: $text)
                .textFieldStyle(.plain)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(.white)
                .focused($focused)
                .onSubmit(onSubmit)
                .onExitCommand { text.isEmpty ? onEscape() : (text = "") }
            if !text.isEmpty {
                Button { text = "" } label: {
                    Image(systemName: "xmark.circle.fill").font(.system(size: 11))
                        .frame(width: 18, height: 18)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .foregroundStyle(.white.opacity(0.45))
            }
        }
        .padding(.horizontal, 9).padding(.vertical, 5)
        .background(Capsule().fill(.white.opacity(focused ? 0.11 : 0.07)))
        .overlay(Capsule().strokeBorder(.white.opacity(focused ? 0.3 : 0.12)))
        .onAppear {
            // The window becomes key a moment after the add list opens.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { focused = true }
        }
    }
}

/// "No playlists match …" line.
struct NoMatches: View {
    let query: String
    var body: some View {
        Text("No playlists match “\(query)”")
            .font(.system(size: 11.5, weight: .medium))
            .foregroundStyle(.white.opacity(0.5))
            .lineLimit(1)
            .padding(.vertical, 4)
    }
}
