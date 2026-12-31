//
//  WelcomeView.swift
//  Playlisted
//
//  First run: a short interactive tour in the window's editorial look. 1 what Playlisted is
//  (notch, menu bar AND a window), 2 a notch to try (hover, Add), 3 pick notch or menu bar,
//  4 where the window opens from (a ⋯ menu to click), 5 a small copy of the window whose sidebar
//  works, 6 the Music permission. Settings › Show the tour plays it again.
//  Everything shown is made up: songs, playlists, covers.
//

import AppKit
import SwiftUI

struct WelcomeView: View {
    @Environment(\.colorScheme) var scheme
    let notch: Bool
    /// Played again from Settings (the mode is already chosen, Music already asked).
    let replay: Bool
    /// Chosen mode, whether to open the window, and at which section.
    let done: (DisplayMode, Bool, WindowSection?) -> Void
    @State var choice: DisplayMode
    @State var step: Int
    @State private var forward = true
    @State var section: WindowSection?
    /// Renders step 2 with the notch already open (render test).
    var notchOpen = false

    static let titles = ["Welcome", "The notch", "Where it lives", "The window", "Find your way", "Ready"]
    var last: Int { Self.titles.count - 1 }

    init(notch: Bool, current: DisplayMode?, step: Int = 0, section: WindowSection? = nil,
         done: @escaping (DisplayMode, Bool, WindowSection?) -> Void) {
        self.notch = notch
        self.replay = current != nil
        self.done = done
        _choice = State(initialValue: current ?? .island)
        _step = State(initialValue: step)
        _section = State(initialValue: section)
    }

    var body: some View {
        let p = Paper(scheme)
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                GrooveMark(color: p.ink).frame(width: 15, height: 15)
                Text("playlisted").font(.system(size: 14, weight: .heavy)).tracking(-0.6).foregroundStyle(p.ink)
                Spacer()
                Mono(String(format: "%02d / %02d · ", step + 1, Self.titles.count) + Self.titles[step], size: 9.5, color: p.faint)
            }
            .padding(.leading, 84).padding(.trailing, 30).frame(height: 40)
            Rule()
            ZStack {
                page
                    .id(step)
                    .transition(.asymmetric(insertion: .offset(x: forward ? 40 : -40).combined(with: .opacity), removal: .opacity))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipped()
            Rule()
            footer.padding(.horizontal, 30).frame(height: 64)
        }
        .frame(width: 720, height: 580)
        .background(p.bg)
        .environment(\.paper, p)
        .tint(Paper.accent)
    }

    func go(_ to: Int) {
        forward = to > step
        withAnimation(.easeOut(duration: 0.28)) { step = max(0, min(last, to)) }
    }

    @ViewBuilder var page: some View {
        switch step {
        case 0: TourIntro()
        case 1: TourNotch(notch: notch, open: notchOpen, adding: false)
        case 2: TourMode(notch: notch, choice: $choice)
        case 3: TourMenu { s in section = s; go(4) }
        case 4: TourWindow(section: $section)
        default: TourReady(replay: replay)
        }
    }

    var footer: some View {
        HStack(spacing: 12) {
            HStack(spacing: 6) {
                ForEach(0...last, id: \.self) { i in
                    Button { go(i) } label: {
                        Capsule().fill(i == step ? Paper.accent : Color.primary.opacity(i < step ? 0.35 : 0.13))
                            .frame(width: i == step ? 22 : 7, height: 7)
                            .contentShape(Rectangle().inset(by: -4))
                    }
                    .buttonStyle(.plain)
                    .help(Self.titles[i])
                }
            }
            .animation(.easeOut(duration: 0.2), value: step)
            Spacer()
            if step > 0 {
                InkButton(title: "Back", filled: false) { go(step - 1) }
                    .keyboardShortcut(.leftArrow, modifiers: [])
            }
            if step < last {
                InkButton(title: step == 0 ? "Show me" : "Next", symbol: "arrow.right") { go(step + 1) }
                    .keyboardShortcut(.defaultAction)
            } else {
                InkButton(title: replay ? "Done" : "Start", filled: false) { done(choice, false, nil) }
                InkButton(title: replay ? "Open the window" : "Start and open the window", symbol: "macwindow") { done(choice, true, section) }
                    .keyboardShortcut(.defaultAction)
            }
        }
    }
}

// MARK: - Shared bits

/// Kicker, huge title and a paragraph: the top of every step.
private struct TourHead: View {
    @Environment(\.paper) var p
    let kicker: String
    let title: String
    let text: String
    var size: CGFloat = 46
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Mono(kicker, color: Paper.accent, weight: .medium)
            Text(title.uppercased()).font(.display(size)).tracking(-1.4).foregroundStyle(p.ink)
                .lineLimit(2).minimumScaleFactor(0.6).fixedSize(horizontal: false, vertical: true)
            Text(text).font(.system(size: 13)).foregroundStyle(p.sub).lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// A made-up album cover: a gradient with a sun, from a hue.
struct TourCover: View {
    let hue: Double
    var size: CGFloat = 30
    var body: some View {
        RoundedRectangle(cornerRadius: size * 0.12, style: .continuous)
            .fill(LinearGradient(colors: [Color(hue: hue, saturation: 0.55, brightness: 0.95), Color(hue: hue + 0.08, saturation: 0.8, brightness: 0.45)],
                                 startPoint: .top, endPoint: .bottom))
            .overlay(Circle().fill(.white.opacity(0.85)).frame(width: size * 0.32).offset(y: -size * 0.06))
            .frame(width: size, height: size)
    }
}

/// A pointing hint that bobs a little.
private struct Hint: View {
    let text: String
    var symbol = "hand.point.up.left.fill"
    @State private var up = false
    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: symbol).offset(y: up ? -2 : 1)
            Text(text.uppercased()).tracking(0.8)
        }
        .font(.mono(10, .semibold))
        .foregroundStyle(Paper.accent)
        .onAppear { withAnimation(.easeInOut(duration: 0.7).repeatForever()) { up = true } }
    }
}

/// The top of a made-up screen: blue hills wallpaper and a menu bar.
private struct MiniScreen<Content: View>: View {
    var menuIcon = false
    @ViewBuilder var content: Content
    var body: some View {
        // The wallpaper is a background, so its hills never change the size.
        Color.clear
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(
                ZStack {
                    LinearGradient(colors: [Color(red: 0.62, green: 0.85, blue: 1), Color(red: 0.18, green: 0.53, blue: 1), Color(red: 0.0, green: 0.27, blue: 0.75)],
                                   startPoint: .top, endPoint: .bottom)
                    GeometryReader { g in
                        Ellipse().fill(Color(red: 0.05, green: 0.3, blue: 0.7).opacity(0.7))
                            .frame(width: g.size.width * 1.2, height: g.size.height * 0.5).position(x: g.size.width * 0.25, y: g.size.height * 1.02)
                        Ellipse().fill(Color(red: 0.02, green: 0.2, blue: 0.55).opacity(0.8))
                            .frame(width: g.size.width * 1.3, height: g.size.height * 0.55).position(x: g.size.width * 0.95, y: g.size.height * 1.08)
                    }
                }
            )
            .overlay(alignment: .top) {
                HStack(spacing: 10) {
                    Image(systemName: "applelogo").font(.system(size: 10))
                    Text("Music").font(.system(size: 10.5, weight: .bold))
                    Spacer()
                    if menuIcon { GrooveMark(color: .white).frame(width: 11, height: 11) }
                    Image(systemName: "wifi").font(.system(size: 9.5))
                    Text("9:41").font(.system(size: 10.5, weight: .medium))
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 12).frame(height: 22)
                .background(.black.opacity(0.18))
            }
            .overlay(alignment: .top) { content }
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(.black.opacity(0.15)))
    }
}

// MARK: - 1 Welcome

private struct TourIntro: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 26) {
            TourHead(kicker: "Welcome to Playlisted", title: "Three places,\none app",
                     text: "Playlisted shows which of your playlists already have the song that’s playing, and adds the tools Apple Music forgot. The notch or the menu bar is for the song. The window is for the rest of your library.",
                     size: 52)
            HStack(alignment: .top, spacing: 14) {
                PlaceCard(n: "A", title: "The notch", text: "Point at it: the song, the playlists that have it, Add.") {
                    ZStack(alignment: .top) {
                        Color.black.opacity(0.0)
                        HStack(spacing: 0) {
                            TourCover(hue: 0.58, size: 12).frame(width: 22)
                            Color.clear.frame(width: 46)
                            Text("2").font(.system(size: 8, weight: .bold)).foregroundStyle(.black)
                                .frame(width: 12, height: 12).background(Circle().fill(Color.brand)).frame(width: 22)
                        }
                        .frame(height: 20).background(NotchShape(top: 4, bottom: 8).fill(.black))
                    }
                }
                PlaceCard(n: "B", title: "The menu bar", text: "Rather have an icon? The same thing in a small panel.") {
                    ZStack(alignment: .topTrailing) {
                        HStack(spacing: 6) {
                            GrooveMark(color: .white).frame(width: 10, height: 10)
                            Image(systemName: "wifi").font(.system(size: 8))
                        }
                        .foregroundStyle(.white).padding(.horizontal, 8).padding(.top, 5)
                        RoundedRectangle(cornerRadius: 7).fill(.black.opacity(0.85)).frame(width: 62, height: 44)
                            .overlay(alignment: .topLeading) { TourCover(hue: 0.58, size: 16).padding(6) }
                            .padding(.top, 22).padding(.trailing, 8)
                    }
                }
                PlaceCard(n: "C", title: "The window", text: "Your library: tidy up, artists, genres, playlists.", fresh: true) {
                    HStack(spacing: 0) {
                        VStack(alignment: .leading, spacing: 4) {
                            ForEach(0..<6, id: \.self) { i in
                                Capsule().fill(i == 2 ? Color.brand : .black.opacity(0.22)).frame(width: i == 2 ? 26 : 22 + CGFloat(i % 3) * 4, height: 3)
                            }
                        }
                        .padding(8).frame(maxHeight: .infinity, alignment: .top)
                        .background(Color(red: 0.93, green: 0.92, blue: 0.9))
                        VStack(alignment: .leading, spacing: 4) {
                            Text("ARTISTS").font(.display(13)).foregroundStyle(.black)
                            ForEach(0..<3, id: \.self) { i in
                                HStack(spacing: 4) { TourCover(hue: 0.5 + Double(i) * 0.1, size: 9); Capsule().fill(.black.opacity(0.2)).frame(width: 34, height: 3) }
                            }
                        }
                        .padding(8).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                        .background(Color(red: 0.957, green: 0.953, blue: 0.933))
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 6))
                    .padding(.horizontal, 14).padding(.top, 12).padding(.bottom, -6)
                }
            }
        }
        .padding(.horizontal, 40).padding(.top, 30)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

private struct PlaceCard<Art: View>: View {
    @Environment(\.paper) var p
    let n: String
    let title: String
    let text: String
    var fresh = false
    @ViewBuilder var art: Art
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ZStack { Color.clear; art }
                .frame(height: 92)
                .background(LinearGradient(colors: [Color(red: 0.6, green: 0.84, blue: 1), Color(red: 0.18, green: 0.53, blue: 1)], startPoint: .top, endPoint: .bottom))
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            HStack(spacing: 6) {
                Mono(n, size: 9.5, color: Paper.accent, weight: .semibold)
                Text(title).font(.system(size: 14, weight: .bold)).foregroundStyle(p.ink)
                if fresh {
                    Text("NEW").font(.mono(8.5, .bold)).foregroundStyle(.white).padding(.horizontal, 5).padding(.vertical, 2)
                        .background(Capsule().fill(Paper.accent))
                }
            }
            Text(text).font(.system(size: 11.5)).foregroundStyle(p.sub).fixedSize(horizontal: false, vertical: true)
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 12).fill(p.card))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(p.line))
        .frame(maxWidth: .infinity)
    }
}

// MARK: - 2 The notch

private struct TourNotch: View {
    let notch: Bool
    @State var open: Bool
    @State var adding: Bool
    @State private var saved = ["late night drives", "road trip mix"]
    @State private var justAdded: String?
    @State private var leave: DispatchWorkItem?
    let all = ["late night drives", "road trip mix", "gym", "sunday morning", "chill vibes only"]

    var hint: String {
        if justAdded != nil { return "That’s the whole idea" }
        if adding { return "Pick a playlist" }
        return open ? "Now click + Add" : "Point at the notch"
    }

    var body: some View {
        HStack(alignment: .top, spacing: 30) {
            VStack(alignment: .leading, spacing: 18) {
                TourHead(kicker: "02 · The notch", title: "Point at\nthe notch",
                         text: notch ? "Try it here. It opens with the song that’s playing and every playlist that already has it. When the song changes it peeks out for a moment."
                                     : "Try it here. Your screen has no notch, so Playlisted draws a small one at the top. It opens with the song that’s playing and every playlist that already has it.")
                VStack(alignment: .leading, spacing: 8) {
                    tip("photo", "Click the artwork for a full-screen player")
                    tip("music.note", "♪ shows lyrics, ⓘ shows the credits")
                    tip("heart", "♥ favourites the song in Music")
                    tip("ellipsis.circle", "⋯ has the rest, including the window")
                }
                Hint(text: hint).padding(.top, 4).animation(.default, value: hint)
            }
            .frame(width: 250)
            MiniScreen {
                island.padding(.top, 0)
            }
            .frame(width: 360, height: 330)
        }
        .padding(.horizontal, 40).padding(.top, 30)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    func tip(_ symbol: String, _ text: String) -> some View {
        HStack(spacing: 9) {
            Image(systemName: symbol).font(.system(size: 11)).foregroundStyle(Paper.accent).frame(width: 16)
            Text(text).font(.system(size: 12)).foregroundStyle(.secondary)
        }
    }

    var island: some View {
        let w: CGFloat = open ? 336 : 150
        let h: CGFloat = open ? 176 : 24
        return ZStack(alignment: .top) {
            NotchShape(top: open ? 8 : 5, bottom: open ? 22 : 9).fill(.black)
            if open {
                (adding ? AnyView(addList) : AnyView(player))
                    .padding(.top, 26).padding(.horizontal, 16).padding(.bottom, 12)
                    .transition(.opacity)
            } else {
                HStack(spacing: 0) {
                    TourCover(hue: 0.58, size: 15).frame(width: 30)
                    Spacer()
                    Text("\(saved.count)").font(.system(size: 9, weight: .heavy)).foregroundStyle(.black)
                        .frame(width: 15, height: 15).background(Circle().fill(Color.brand)).frame(width: 30)
                }
                .frame(height: 24)
                .transition(.opacity)
            }
        }
        .frame(width: w, height: h)
        .contentShape(Rectangle())
        .onHover { inside in
            leave?.cancel()
            if inside { withAnimation(.spring(response: 0.38, dampingFraction: 0.8)) { open = true } }
            else {
                let work = DispatchWorkItem {
                    withAnimation(.spring(response: 0.32, dampingFraction: 1)) { open = false; adding = false }
                }
                leave = work
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5, execute: work)
            }
        }
        .onTapGesture { if !open { withAnimation(.spring(response: 0.38, dampingFraction: 0.8)) { open = true } } }
    }

    var player: some View {
        HStack(alignment: .top, spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                TourCover(hue: 0.58, size: 66)
                Text("Golden Hour Drive").font(.system(size: 12, weight: .bold)).foregroundStyle(.white).lineLimit(1)
                Text("Saltwater").font(.system(size: 11)).foregroundStyle(Color(red: 0.49, green: 0.75, blue: 1))
                Capsule().fill(.white.opacity(0.2)).frame(width: 110, height: 3)
                    .overlay(alignment: .leading) { Capsule().fill(.white).frame(width: 46, height: 3) }
            }
            .frame(width: 112, alignment: .leading)
            VStack(alignment: .leading, spacing: 5) {
                Text("IN \(saved.count) PLAYLISTS").font(.system(size: 9, weight: .heavy)).tracking(1).foregroundStyle(.white.opacity(0.5))
                ForEach(saved.suffix(4), id: \.self) { name in
                    HStack(spacing: 6) {
                        Image(systemName: "music.note.list").font(.system(size: 9)).foregroundStyle(Color.brand)
                        Text(name).font(.system(size: 11.5, weight: .medium)).foregroundStyle(.white).lineLimit(1)
                        Spacer()
                        Text(name == justAdded ? "now" : "3 days ago").font(.system(size: 9)).foregroundStyle(.white.opacity(0.4))
                    }
                    .padding(.vertical, 3).padding(.horizontal, 6)
                    .background(RoundedRectangle(cornerRadius: 5).fill(.white.opacity(name == justAdded ? 0.14 : 0.05)))
                }
                Spacer(minLength: 0)
                Button { withAnimation(.easeOut(duration: 0.2)) { adding = true } } label: {
                    HStack(spacing: 4) { Image(systemName: "plus"); Text("Add") }
                        .font(.system(size: 11, weight: .semibold)).foregroundStyle(.white)
                        .padding(.horizontal, 10).padding(.vertical, 4)
                        .background(Capsule().fill(Color.brand))
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
    }

    var addList: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text("ADD TO…").font(.system(size: 9, weight: .heavy)).tracking(1).foregroundStyle(.white.opacity(0.5))
                Spacer()
                Button("Done") { withAnimation { adding = false } }.buttonStyle(.plain)
                    .font(.system(size: 10.5, weight: .semibold)).foregroundStyle(Color.brand)
            }
            ForEach(all, id: \.self) { name in
                let has = saved.contains(name)
                Button {
                    guard !has else { return }
                    withAnimation(.easeOut(duration: 0.25)) { saved.append(name); justAdded = name; adding = false }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: has ? "checkmark.circle.fill" : "plus.circle").font(.system(size: 10.5))
                            .foregroundStyle(has ? Color.brand : .white.opacity(0.6))
                        Text(name).font(.system(size: 11.5)).foregroundStyle(.white.opacity(has ? 0.5 : 1))
                        Spacer()
                    }
                    .padding(.vertical, 2.5).padding(.horizontal, 6)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }
}

// MARK: - 3 Where it lives

private struct TourMode: View {
    let notch: Bool
    @Binding var choice: DisplayMode
    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            TourHead(kicker: "03 · Where it lives", title: "Notch or menu bar?",
                     text: notch ? "Your Mac has a notch, so the island grows out of it. Or keep it as an icon in the menu bar. The window works the same either way. You can switch any time in the window’s Settings."
                                 : "No notch on this screen, so Playlisted draws a small one at the top, and it hides along with the menu bar. Or keep it as an icon in the menu bar. You can switch any time in the window’s Settings.")
            HStack(spacing: 16) {
                ModeCard(mode: .island, selected: choice == .island,
                         caption: notch ? "Grows out of the notch when you point at it" : "A small notch of its own at the top of the screen") { choice = .island }
                ModeCard(mode: .menuBar, selected: choice == .menuBar, caption: "A small icon in the menu bar opens a panel") { choice = .menuBar }
            }
        }
        .padding(.horizontal, 40).padding(.top, 30)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

private struct ModeCard: View {
    @Environment(\.paper) var p
    let mode: DisplayMode
    let selected: Bool
    let caption: String
    let pick: () -> Void
    var body: some View {
        Button(action: pick) {
            VStack(alignment: .leading, spacing: 12) {
                MiniScreen(menuIcon: mode == .menuBar) { preview }
                    .frame(height: 150)
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(mode.title).font(.system(size: 15, weight: .bold)).foregroundStyle(p.ink)
                        Text(caption).font(.system(size: 11.5)).foregroundStyle(p.sub).fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer()
                    Image(systemName: selected ? "checkmark.circle.fill" : "circle").font(.system(size: 18))
                        .foregroundStyle(selected ? Paper.accent : p.faint)
                }
            }
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(p.card))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(selected ? Paper.accent : p.line, lineWidth: selected ? 2 : 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder var preview: some View {
        if mode == .island {
            HStack(alignment: .top, spacing: 10) {
                TourCover(hue: 0.58, size: 44)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Golden Hour Drive").font(.system(size: 9.5, weight: .bold))
                    Text("In 2 playlists").font(.system(size: 8.5)).opacity(0.6)
                }
                .foregroundStyle(.white)
                Spacer()
            }
            .padding(.top, 26).padding(.horizontal, 14)
            .frame(width: 200, height: 82, alignment: .top)
            .background(NotchShape(top: 6, bottom: 16).fill(.black))
        } else {
            HStack(spacing: 8) {
                TourCover(hue: 0.58, size: 34)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Golden Hour Drive").font(.system(size: 9, weight: .bold))
                    Text("In 2 playlists").font(.system(size: 8)).opacity(0.6)
                }
                .foregroundStyle(.white)
            }
            .padding(10)
            .background(RoundedRectangle(cornerRadius: 12).fill(Color(white: 0.08)))
            .frame(maxWidth: .infinity, alignment: .trailing)
            .padding(.trailing, 14).padding(.top, 30)
        }
    }
}

// MARK: - 4 Where the window opens from

private struct TourMenu: View {
    @Environment(\.paper) var p
    let open: (WindowSection?) -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 30) {
            VStack(alignment: .leading, spacing: 18) {
                TourHead(kicker: "04 · The window", title: "And there’s\na window",
                         text: "The notch is for the song that’s playing. For everything else there’s the Playlisted window. Open it from ⋯ in the notch or the menu-bar panel.")
                VStack(alignment: .leading, spacing: 8) {
                    line("dock.rectangle", "While it’s open, Playlisted is in the Dock and ⌘-Tab")
                    line("xmark.circle", "Close it and it’s just the notch again")
                    line("arrow.right.circle", "Tidy Library…, Artists… and the rest open it at that page")
                }
                Hint(text: "Click Open Playlisted…").padding(.top, 4)
            }
            .frame(width: 270)
            MiniScreen {
                VStack(alignment: .trailing, spacing: 6) {
                    // The ⋯ button at the island's corner, then the menu it opens.
                    HStack(spacing: 0) {
                        TourCover(hue: 0.58, size: 15).frame(width: 30)
                        Spacer()
                        Image(systemName: "ellipsis").font(.system(size: 11, weight: .bold)).foregroundStyle(.white)
                            .frame(width: 22, height: 16).background(Capsule().fill(.white.opacity(0.22))).frame(width: 34)
                    }
                    .frame(width: 170, height: 24).background(NotchShape(top: 5, bottom: 9).fill(.black))
                    .frame(maxWidth: .infinity)
                    MockMenu(open: open).padding(.trailing, 44)
                }
            }
            .frame(width: 340, height: 360)
        }
        .padding(.horizontal, 40).padding(.top, 30)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    func line(_ symbol: String, _ text: String) -> some View {
        HStack(spacing: 9) {
            Image(systemName: symbol).font(.system(size: 11)).foregroundStyle(Paper.accent).frame(width: 16)
            Text(text).font(.system(size: 12)).foregroundStyle(p.sub).fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// A copy of the ⋯ menu: the window items work (they move on to the next step).
private struct MockMenu: View {
    let open: (WindowSection?) -> Void
    @State private var hover: String?
    @State private var pulse = false
    let quick = ["Show Lyrics", "Show Song in Music", "Full Screen Player", "Shuffle Albums"]
    let window: [(String, WindowSection?)] = [("Open Playlisted…", nil), ("Tidy Library…", .overview), ("Artists…", .artists),
                                              ("Genres…", .genres), ("Playlists & Groups…", .playlists), ("Settings…", .settings)]
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(quick, id: \.self) { row($0, enabled: false) {} }
            Divider().padding(.vertical, 4).padding(.horizontal, 8)
            ForEach(window, id: \.0) { item in row(item.0, enabled: true) { open(item.1) } }
            Divider().padding(.vertical, 4).padding(.horizontal, 8)
            row("Quit Playlisted", enabled: false) {}
        }
        .padding(5)
        .frame(width: 196)
        .background(RoundedRectangle(cornerRadius: 10).fill(.regularMaterial))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(.black.opacity(0.1)))
        .shadow(color: .black.opacity(0.25), radius: 14, y: 6)
        .onAppear { withAnimation(.easeInOut(duration: 0.9).repeatForever()) { pulse = true } }
    }

    func row(_ title: String, enabled: Bool, _ action: @escaping () -> Void) -> some View {
        let first = title == "Open Playlisted…"
        let on = hover == title || (first && hover == nil && pulse)
        return Button(action: action) {
            Text(title).font(.system(size: 12.5))
                .foregroundStyle(on && enabled ? .white : (enabled ? .primary : .secondary))
                .padding(.horizontal, 9).padding(.vertical, 3)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 5).fill(on && enabled ? Color.brand : .clear))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .onHover { inside in if enabled { hover = inside ? title : (hover == title ? nil : hover) } }
    }
}

// MARK: - 5 The window, section by section

struct TourSection {
    let s: WindowSection
    let text: String
    let rows: [(String, String, Double)]
    var n: Int { s.number }
    var title: String { s.title }
    var kicker: String { s.kicker }
}

let tourSections: [TourSection] = [
    TourSection(s: .overview, text: "Your library counted: songs, hours, artists, albums. Tiles show what needs a look; click one to go there.",
                rows: [("2,068 songs", "5.6 days · 412 artists", 0.58), ("3 split albums", "Merge →", 0.05)]),
    TourSection(s: .copies, text: "The same song saved twice: on the album and as a single, or an old upload. Keep one, and its playlists, plays and place in every playlist carry over.",
                rows: [("Golden Hour Drive", "Coastlines · keep", 0.38), ("Golden Hour Drive", "Golden Hour Drive - Single · remove", 0.0)]),
    TourSection(s: .repeats, text: "A song that’s in the same playlist twice. The first one stays, the extras go. Every playlist, in one list.",
                rows: [("Sea Glass", "late night drives · No. 4 and No. 31", 0.58)]),
    TourSection(s: .splits, text: "One album broken in two by a deluxe edition or a remaster. Put it back together.",
                rows: [("Paper Lanterns", "8 songs", 0.05), ("Lanterns (Deluxe Edition)", "3 songs", 0.05)]),
    TourSection(s: .broken, text: "Greyed-out songs Apple stopped streaming, and your own files Music can’t find any more. Swap in a copy, or point it at the file.",
                rows: [("Midnight Static", "No longer available", 0.75), ("Demo 2", "File missing · found in Music/Old", 0.32)]),
    TourSection(s: .details, text: "Songs with no year, genre or cover. Look them up and fill the blanks; anything you set yourself stays.",
                rows: [("Night Swim", "No year → 2016", 0.32), ("Sunday Reset", "No genre → Folk", 0.15)]),
    TourSection(s: .removed, text: "Songs that disappeared from your playlists when Apple pulled them. See what went, and put it back.",
                rows: [("Sea Glass", "was in road trip mix", 0.5)]),
    TourSection(s: .changed, text: "Albums Music renamed or re-matched without asking. Undo with a click.",
                rows: [("Small Rooms", "was “Small Rooms (2016)”", 0.32)]),
    TourSection(s: .artists, text: "Every artist, featured ones too, with their songs by album, their most played, your favourites and a search.",
                rows: [("Saltwater", "14 songs · 3 albums", 0.58), ("Maple & Moth", "6 songs", 0.32), ("The Velvet Hours", "9 songs", 0.05)]),
    TourSection(s: .genres, text: "Genre, artist, album in columns, like iTunes had. The search filters as you type.",
                rows: [("Electronic", "Saltwater · Coastlines", 0.62), ("Folk", "Maple & Moth · Small Rooms", 0.3)]),
    TourSection(s: .collections, text: "Every live, acoustic and remixed song in one place, plus your loved, newest and never-played songs. Play a random album.",
                rows: [("Live", "12 songs", 0.05), ("Never played", "48 songs", 0.62)]),
    TourSection(s: .playlists, text: "Every playlist with its size and length up top. Sort, pin, group, shuffle by album or with artists kept apart.",
                rows: [("late night drives", "48 songs · 3 hr 2 min", 0.66), ("gym", "31 songs · 1 hr 50 min", 0.0)]),
    TourSection(s: .compare, text: "Two playlists side by side: what they share and what each one is missing. Add the missing songs in one go.",
                rows: [("Only in gym", "9 songs · add to running 5k", 0.0)]),
    TourSection(s: .onMac, text: "What really plays offline: the albums and playlists with files on this Mac.",
                rows: [("Coastlines", "8 of 8 songs", 0.58)]),
    TourSection(s: .history, text: "The songs you just played, streamed ones too, and every change made to your library, by you or by Music.",
                rows: [("Harbour Lights", "Streamed · 2 min ago", 0.55), ("Kept one copy", "By you · yesterday", 0.3)]),
    TourSection(s: .settings, text: "Notch or menu bar, Open at Login, lyrics, credits, the skip list. Show this tour again from here.",
                rows: [("Show in", "Notch", 0.6), ("Show lyrics", "Off", 0.6)]),
]

private struct TourWindow: View {
    @Environment(\.paper) var p
    @Binding var section: WindowSection?
    @State private var seen: Set<Int> = []

    var current: TourSection { tourSections.first { $0.s == (section ?? .overview) } ?? tourSections[0] }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .bottom) {
                VStack(alignment: .leading, spacing: 6) {
                    Mono("05 · Find your way", color: Paper.accent, weight: .medium)
                    Text("THE WINDOW, PAGE BY PAGE").font(.display(30)).tracking(-0.8).foregroundStyle(p.ink)
                }
                Spacer()
                if seen.count < 3 { Hint(text: "Click the sidebar", symbol: "hand.point.left.fill") }
                else { Mono("\(seen.count) of \(tourSections.count) seen", size: 9.5, color: Paper.accent, weight: .semibold) }
            }
            // A small copy of the window: same sidebar, numbers and look.
            HStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 5) {
                        ForEach([Color(red: 1, green: 0.37, blue: 0.34), Color(red: 1, green: 0.74, blue: 0.18), Color(red: 0.16, green: 0.79, blue: 0.25)], id: \.self) {
                            Circle().fill($0).frame(width: 8, height: 8)
                        }
                    }
                    .padding(.bottom, 12)
                    HStack(spacing: 5) {
                        GrooveMark(color: p.ink).frame(width: 12, height: 12)
                        Text("playlisted").font(.system(size: 12.5, weight: .heavy)).tracking(-0.6).foregroundStyle(p.ink)
                    }
                    .padding(.bottom, 10)
                    Mono("Tidy up", size: 8, color: p.faint).padding(.bottom, 2)
                    ForEach(tourSections.filter { $0.s.group == "Tidy up" }, id: \.n) { item($0) }
                    Mono("Browse", size: 8, color: p.faint).padding(.top, 6).padding(.bottom, 2)
                    ForEach(tourSections.filter { $0.s.group == "Browse" }, id: \.n) { item($0) }
                    Spacer(minLength: 4)
                    ForEach(tourSections.filter { $0.s == .settings }, id: \.n) { item($0) }
                }
                .padding(12)
                .frame(width: 168)
                Rectangle().fill(p.line).frame(width: 1)
                detail
                    .id(current.n)
                    .transition(.opacity.combined(with: .offset(y: 5)))
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
            .animation(.easeOut(duration: 0.2), value: current.n)
            .background(p.bg)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(p.ink.opacity(0.16)))
            .shadow(color: .black.opacity(p.dark ? 0.5 : 0.12), radius: 16, y: 8)
        }
        .padding(.horizontal, 34).padding(.top, 22).padding(.bottom, 18)
        .onAppear { seen.insert(current.n) }
    }

    func item(_ t: TourSection) -> some View {
        let on = t.s == current.s
        return Button { section = t.s; seen.insert(t.n) } label: {
            HStack(spacing: 6) {
                Text(String(format: "%02d", t.n)).font(.mono(8)).foregroundStyle(on ? Paper.accent : p.faint).frame(width: 14, alignment: .leading)
                Text(t.title).font(.system(size: 11, weight: on ? .semibold : .regular)).foregroundStyle(on ? p.ink : p.sub).lineLimit(1)
                Spacer(minLength: 2)
                if seen.contains(t.n) && !on { Circle().fill(Paper.accent.opacity(0.6)).frame(width: 4, height: 4) }
            }
            .padding(.vertical, 1.5).padding(.horizontal, 6)
            .background(RoundedRectangle(cornerRadius: 5).fill(on ? p.ink.opacity(0.07) : .clear))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.horizontal, -6)
    }

    var detail: some View {
        let t = current
        return VStack(alignment: .leading, spacing: 8) {
            Mono(t.kicker, size: 9, color: Paper.accent, weight: .medium)
            Text(t.title.uppercased()).font(.display(34)).tracking(-1).foregroundStyle(p.ink).lineLimit(1).minimumScaleFactor(0.6)
            Text(t.text).font(.system(size: 12)).foregroundStyle(p.sub).fixedSize(horizontal: false, vertical: true)
            Rule().padding(.vertical, 6)
            ForEach(Array(t.rows.enumerated()), id: \.offset) { i, r in
                HStack(spacing: 10) {
                    Text(String(format: "%02d", i + 1)).font(.mono(9)).foregroundStyle(p.faint)
                    TourCover(hue: r.2, size: 28)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(r.0).font(.system(size: 12, weight: .semibold)).foregroundStyle(p.ink)
                        Mono(r.1, size: 8.5)
                    }
                    Spacer()
                }
                .padding(.vertical, 3)
            }
        }
        .padding(.horizontal, 22).padding(.top, 20)
    }
}

// MARK: - 6 Ready

private struct TourReady: View {
    @Environment(\.paper) var p
    let replay: Bool
    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            TourHead(kicker: "06 · Ready", title: replay ? "That’s the tour" : "One last thing",
                     text: replay ? "Everything is where it was. Open the window to look around, or go back to the music."
                                  : "Next, macOS asks to let Playlisted control Music. Allow it: that’s how Playlisted reads your playlists and controls playback.")
            VStack(alignment: .leading, spacing: 12) {
                fact("lock.shield", "Stays on your Mac", "Your library and playlists are read on this Mac and never uploaded. Only artwork lookups go out (and lyrics or credits lookups, if you turn those on).")
                fact("hand.raised", "Nothing changes until you say so", "Tidy up shows what it would do first. Removing or replacing a song always asks.")
                fact("ellipsis.circle", "Find it again", "⋯ › Open Playlisted… opens the window. Settings › Show the tour plays this again.")
            }
            .frame(maxWidth: 520, alignment: .leading)
        }
        .padding(.horizontal, 40).padding(.top, 30)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    func fact(_ symbol: String, _ title: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol).font(.system(size: 15)).foregroundStyle(Paper.accent).frame(width: 22)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.system(size: 13.5, weight: .semibold)).foregroundStyle(p.ink)
                Text(text).font(.system(size: 12)).foregroundStyle(p.sub).fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}
