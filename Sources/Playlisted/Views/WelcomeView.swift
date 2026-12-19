//
//  WelcomeView.swift
//  Playlisted
//
//  First-run screen: pick Dynamic Island or Menu Bar, and explain the Music permission.
//

import AppKit
import SwiftUI

struct WelcomeView: View {
    let notch: Bool
    let done: (DisplayMode) -> Void
    @State var choice: DisplayMode

    init(notch: Bool, done: @escaping (DisplayMode) -> Void) {
        self.notch = notch
        self.done = done
        _choice = State(initialValue: .island)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 4) {
                GrooveMark().frame(width: 30, height: 30).padding(.bottom, 8)
                Text("Welcome to Playlisted")
                    .font(.system(size: 22, weight: .bold)).tracking(-0.4)
                Text("See which of your playlists already have the song that’s playing.")
                    .font(.system(size: 13)).foregroundStyle(.secondary)
            }
            Text("WHERE SHOULD IT LIVE?")
                .font(.system(size: 10, weight: .heavy)).tracking(1.4).foregroundStyle(.secondary)
            HStack(spacing: 14) {
                ModeCard(mode: .island, selected: choice == .island, enabled: true,
                         caption: notch ? "Grows out of the notch on hover" : "A notch-style island at the top of your screen") {
                    choice = .island
                }
                ModeCard(mode: .menuBar, selected: choice == .menuBar, enabled: true,
                         caption: "A small icon in the menu bar") {
                    choice = .menuBar
                }
            }
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "lock.shield.fill").font(.system(size: 16)).foregroundStyle(Color.brand)
                Text("Next, macOS asks to let Playlisted control **Music**. Allow it: that’s how the app reads your playlists and controls playback. Nothing leaves your Mac except artwork lookups (and lyrics lookups, if you turn lyrics on).")
                    .font(.system(size: 12)).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Text("You can switch later from the ⋯ menu.")
                .font(.system(size: 11)).foregroundStyle(.tertiary)
            HStack {
                Spacer()
                Button("Continue") { done(choice) }
                    .keyboardShortcut(.defaultAction)
                    .controlSize(.large)
            }
        }
        .padding(26)
        .frame(width: 500)
    }
}

private struct ModeCard: View {
    let mode: DisplayMode
    let selected: Bool
    let enabled: Bool
    let caption: String
    let pick: () -> Void
    var body: some View {
        Button(action: pick) {
            VStack(alignment: .leading, spacing: 10) {
                preview
                    .frame(height: 96)
                    .frame(maxWidth: .infinity)
                    .background(LinearGradient(colors: [Color(red: 0.35, green: 0.2, blue: 0.55), Color(red: 0.9, green: 0.4, blue: 0.45)],
                                               startPoint: .topLeading, endPoint: .bottomTrailing))
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text(mode.title).font(.system(size: 13, weight: .semibold))
                    Text(caption).font(.system(size: 11)).foregroundStyle(.secondary)
                }
            }
            .padding(10)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color.primary.opacity(selected ? 0.08 : 0.03)))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(selected ? Color.accentColor : Color.primary.opacity(0.1), lineWidth: selected ? 2 : 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.45)
    }

    /// Tiny illustration of a screen top: the island around a notch, or a menu-bar icon.
    @ViewBuilder var preview: some View {
        VStack(spacing: 0) {
            ZStack {
                Rectangle().fill(.black.opacity(0.35)).frame(height: 14)
                if mode == .island {
                    HStack(spacing: 0) {
                        RoundedRectangle(cornerRadius: 2).fill(Color.orange).frame(width: 9, height: 9).frame(width: 16)
                        Color.clear.frame(width: 44)
                        Circle().fill(Color.green).frame(width: 8, height: 8).frame(width: 16)
                    }
                    .frame(height: 16)
                    .background(NotchShape(top: 0.01, bottom: 7).fill(.black))
                    .frame(maxHeight: .infinity, alignment: .top)
                } else {
                    HStack(spacing: 6) {
                        Spacer()
                        GrooveMark(color: .white).frame(width: 9, height: 9)
                        Image(systemName: "wifi").font(.system(size: 7))
                        Text("9:41").font(.system(size: 7, weight: .semibold))
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 8)
                }
            }
            .frame(height: 16)
            Spacer(minLength: 0)
            if mode == .island {
                RoundedRectangle(cornerRadius: 9).fill(.black.opacity(0.75))
                    .frame(width: 90, height: 50)
                    .overlay(alignment: .topLeading) {
                        RoundedRectangle(cornerRadius: 4).fill(Color.orange).frame(width: 18, height: 18).padding(7)
                    }
                    .offset(y: -12)
            } else {
                RoundedRectangle(cornerRadius: 9).fill(.black.opacity(0.75))
                    .frame(width: 60, height: 62)
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .padding(.trailing, 14)
                    .offset(y: -8)
            }
            Spacer(minLength: 0)
        }
    }
}
