//
//  Model+Theme.swift
//  Playlisted
//
//  Colours from the artwork, and the ⋯ settings menu.
//

import AppKit
import SwiftUI

extension Model {
    func applyArt(_ img: NSImage?) {
        artwork = img
        guard let img, let c = vibrantColor(img)?.usingColorSpace(.sRGB) else {
            if let t = nowTitle {
                let h = hueFor(t)
                tint = Color(hue: h, saturation: 0.55, brightness: 0.18)
                accent = Color(hue: h, saturation: 0.5, brightness: 1)
            } else {
                tint = Color(white: 0.11); accent = .brand
            }
            return
        }
        var h: CGFloat = 0, s: CGFloat = 0, v: CGFloat = 0, a: CGFloat = 0
        c.getHue(&h, saturation: &s, brightness: &v, alpha: &a)
        tint = Color(hue: Double(h), saturation: Double(min(s, 0.75)), brightness: 0.2)
        accent = s < 0.12 ? Color.white : Color(hue: Double(h), saturation: Double(min(max(s, 0.45), 0.7)), brightness: 1)
    }

    /// The ⋯ menu: status, Open at Login, lyrics, island / menu bar, permissions, quit.
    func showMenu() {
        let menu = NSMenu()
        menu.autoenablesItems = false
        let info = NSMenuItem(title: footerText, action: nil, keyEquivalent: "")
        info.isEnabled = false
        menu.addItem(info)
        menu.addItem(.separator())
        let login = ClosureItem("Open at Login") { [weak self] in
            guard let self else { return }
            self.setLogin(!self.loginEnabled)
        }
        login.state = loginEnabled ? .on : .off
        menu.addItem(login)
        let lyr = ClosureItem("Show Lyrics") { [weak self] in self?.showLyrics.toggle() }
        lyr.state = showLyrics ? .on : .off
        lyr.toolTip = "Time-synced lyrics under the Dynamic Island, from lrclib.net (sends the song title, artist and length)."
        if displayMode != .island { lyr.isEnabled = false; lyr.toolTip = "Lyrics show under the Dynamic Island" }
        menu.addItem(lyr)
        let smart = ClosureItem("Include Smart Playlists") { [weak self] in self?.includeSmart.toggle() }
        smart.state = includeSmart ? .on : .off
        smart.toolTip = "Also show smart playlists that have the song. You can't add songs to them."
        menu.addItem(smart)
        let credits = ClosureItem("Song Credits") { [weak self] in self?.showCredits.toggle() }
        credits.state = showCredits ? .on : .off
        credits.toolTip = "Producers, engineers and players from musicbrainz.org (sends the song title and artist). Songwriters show either way."
        menu.addItem(credits)
        let reveal = ClosureItem("Show Song in Music") { [weak self] in self?.revealInMusic() }
        reveal.isEnabled = nowTitle != nil
        menu.addItem(reveal)
        menu.addItem(ClosureItem("Tidy Library…") { [weak self] in self?.onTidy?() })
        let full = ClosureItem("Full Screen Player") { [weak self] in self?.onFullScreen?() }
        full.isEnabled = onFullScreen != nil
        menu.addItem(full)
        menu.addItem(.separator())
        let header = NSMenuItem(title: "Show in", action: nil, keyEquivalent: "")
        header.isEnabled = false
        menu.addItem(header)
        for mode in DisplayMode.allCases {
            let it = ClosureItem(mode.title) { [weak self] in self?.displayMode = mode }
            it.state = displayMode == mode ? .on : .off
            if mode == .island && !hasNotch() { it.toolTip = "No notch on this screen: a small notch-style island sits at the top of your main display" }
            menu.addItem(it)
        }
        menu.addItem(.separator())
        menu.addItem(ClosureItem("Automation Settings…") { [weak self] in self?.openPrivacy() })
        menu.addItem(.separator())
        menu.addItem(ClosureItem("Quit Playlisted") { NSApp.terminate(nil) })
        // Open after the click that asked for it has finished, not inside its handling.
        let at = NSEvent.mouseLocation
        DispatchQueue.main.async { menu.popUp(positioning: nil, at: at, in: nil) }
    }
}

/// NSMenuItem that runs a closure.
final class ClosureItem: NSMenuItem {
    var handler: () -> Void = {}
    convenience init(_ title: String, _ h: @escaping () -> Void) {
        self.init(title: title, action: #selector(fire), keyEquivalent: "")
        target = self
        handler = h
    }
    @objc func fire() { handler() }
}
