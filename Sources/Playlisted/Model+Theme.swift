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

    /// The ⋯ menu: quick actions only. Settings and the library tools live in the Playlisted window.
    func showMenu() {
        let menu = NSMenu()
        menu.autoenablesItems = false
        let info = NSMenuItem(title: footerText, action: nil, keyEquivalent: "")
        info.isEnabled = false
        menu.addItem(info)
        menu.addItem(.separator())
        let lyr = ClosureItem("Show Lyrics") { [weak self] in self?.showLyrics.toggle() }
        lyr.state = showLyrics ? .on : .off
        lyr.toolTip = "Time-synced lyrics under the Dynamic Island, from lrclib.net (sends the song title, artist and length)."
        if displayMode != .island { lyr.isEnabled = false; lyr.toolTip = "Lyrics show under the Dynamic Island" }
        menu.addItem(lyr)
        let reveal = ClosureItem("Show Song in Music") { [weak self] in self?.revealInMusic() }
        reveal.isEnabled = nowTitle != nil
        menu.addItem(reveal)
        let full = ClosureItem("Full Screen Player") { [weak self] in self?.onFullScreen?() }
        full.isEnabled = onFullScreen != nil
        menu.addItem(full)
        if nowTitle != nil, let a = artistNames(nowArtist).first {
            menu.addItem(ClosureItem("Never Play \(a) in Radio & Autoplay") { [weak self] in self?.skipArtistNow() })
        }
        let shuffle = ClosureItem("Shuffle Albums") { [weak self] in self?.shuffleByAlbum(from: "your library") }
        shuffle.isEnabled = !library.isEmpty && tidyBusy == nil
        menu.addItem(shuffle)
        menu.addItem(.separator())
        menu.addItem(ClosureItem("Open Playlisted…") { [weak self] in self?.onWindow?(nil) })
        menu.addItem(ClosureItem("Tidy Library…") { [weak self] in self?.onWindow?(.overview) })
        menu.addItem(ClosureItem("Artists…") { [weak self] in self?.onWindow?(.artists) })
        menu.addItem(ClosureItem("Genres…") { [weak self] in self?.onWindow?(.genres) })
        menu.addItem(ClosureItem("Playlists & Groups…") { [weak self] in self?.onWindow?(.playlists) })
        menu.addItem(ClosureItem("Settings…") { [weak self] in self?.onWindow?(.settings) })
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
