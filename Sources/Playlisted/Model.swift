//
//  Model.swift
//  Playlisted
//
//  App state: now playing, playback position, playlist index and matching.
//

import AppKit
import SwiftUI
import ServiceManagement

@MainActor
final class Model: ObservableObject {
    @Published var nowTitle: String?
    @Published var nowArtist: String = ""
    @Published var artwork: NSImage?
    @Published var loading = false
    @Published var updated: Date?
    @Published var lastError: String?
    @Published var loginEnabled = SMAppService.mainApp.status == .enabled
    @Published var uniqueCount = 0
    /// Dark colour taken from the artwork (glass tint, placeholder art).
    @Published var tint = Color(white: 0.11)
    @Published var isPlaying = false
    @Published var duration: Double = 0
    @Published var basePosition: Double = 0
    @Published var stamp = Date()
    /// Bright colour taken from the artwork (progress bar, icons, glow).
    @Published var accent = Color.white
    @Published var allPlaylists: [String] = []
    @Published var addingTo: String?
    @Published var addError: String?
    /// Time-synced lyrics under the island (off by default; uses lrclib.net when on).
    @Published var showLyrics = UserDefaults.standard.bool(forKey: "showLyrics") {
        didSet {
            UserDefaults.standard.set(showLyrics, forKey: "showLyrics")
            lyricsFor = nil
            if showLyrics { ensureLyrics() } else { lyrics = .off }
            updateLyricsTimer()
        }
    }
    @Published var lyrics: LyricsState = .off
    /// Where the UI lives; nil until chosen on the welcome screen.
    @Published var displayMode: DisplayMode? = UserDefaults.standard.string(forKey: "displayMode").flatMap(DisplayMode.init) {
        didSet { UserDefaults.standard.set(displayMode?.rawValue, forKey: "displayMode") }
    }

    var songs: [Song] = []
    var byTitle: [String: [Song]] = [:]
    var artCache: [String: NSImage] = [:]
    var observer: Any?
    var lyricsFor: String?
    var lyricsCache: [String: LyricsState] = [:]
    var lyricsTimer: Timer?
    var musicObserver: Any?
    var quitObserver: Any?
    var timer: Timer?
    /// A re-index was requested while one was already running; run again when it ends
    /// so changes made mid-scan (e.g. a song just added to a playlist) aren't missed.
    var refreshPending = false

    func start() {
        observer = DistributedNotificationCenter.default().addObserver(
            forName: NSNotification.Name("com.apple.Music.playerInfo"), object: nil, queue: .main
        ) { [weak self] n in
            let state = n.userInfo?["Player State"] as? String
            let name = n.userInfo?["Name"] as? String
            let artist = n.userInfo?["Artist"] as? String
            let total = (n.userInfo?["Total Time"] as? NSNumber)?.doubleValue
            MainActor.assumeIsolated { self?.handlePlayer(state: state, name: name, artist: artist, total: total) }
        }
        // Music doesn't announce playlist edits, so re-index whenever the user leaves Music:
        // that's right after they'd have added a song to a playlist.
        musicObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didDeactivateApplicationNotification, object: nil, queue: .main
        ) { [weak self] n in
            let app = n.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            guard app?.bundleIdentifier == "com.apple.Music" else { return }
            MainActor.assumeIsolated { self?.refresh(queueIfBusy: true) }
        }
        // Music quit: it may not send a final "Stopped", so clear the song ourselves.
        quitObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didTerminateApplicationNotification, object: nil, queue: .main
        ) { [weak self] n in
            let app = n.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            guard app?.bundleIdentifier == "com.apple.Music" else { return }
            MainActor.assumeIsolated { self?.handlePlayer(state: "Stopped", name: nil, artist: nil, total: nil) }
        }
        timer = Timer.scheduledTimer(withTimeInterval: 300, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        }
        readCurrentTrack()
        refresh()
        updateLyricsTimer()
    }

    func willShow() {
        loginEnabled = SMAppService.mainApp.status == .enabled
        if nowTitle == nil { readCurrentTrack() }
        syncPlayback()
        if !loading, updated == nil || Date().timeIntervalSince(updated!) > 60 { refresh() }
    }

    func handlePlayer(state: String?, name: String?, artist: String?, total: Double?) {
        if state == "Stopped" {
            nowTitle = nil; nowArtist = ""; applyArt(nil)
            isPlaying = false; basePosition = 0; duration = 0
        } else {
            if let name {
                if name != nowTitle || (artist ?? "") != nowArtist { basePosition = 0; stamp = Date() }
                setNow(name, artist ?? "")
            }
            if let total, total > 0 { duration = total / 1000 }
            if let state { isPlaying = state == "Playing" }
            syncPlayback()
            ensureLyrics()
        }
        if updated == nil { refresh() }
    }

    // MARK: Lyrics

    /// Loads lyrics for the current song once (cached per song).
    func ensureLyrics() {
        guard showLyrics, let title = nowTitle else { return }
        let artist = nowArtist
        let key = title + "|" + artist
        guard lyricsFor != key else { return }
        lyricsFor = key
        if let c = lyricsCache[key] { lyrics = c; return }
        lyrics = .loading
        let dur = duration
        DispatchQueue.global(qos: .utility).async {
            let r = fetchLyrics(title: title, artist: artist, duration: dur)
            DispatchQueue.main.async {
                // Cache real answers only; if LRCLIB was unreachable, retry on the next player event.
                if let r { self.lyricsCache[key] = r }
                guard self.lyricsFor == key else { return }
                if r == nil { self.lyricsFor = nil }
                let shown = r ?? .notFound
                self.lyrics = shown
                if shown == .notFound {
                    // Say so briefly, then get out of the way.
                    DispatchQueue.main.asyncAfter(deadline: .now() + 4) {
                        let now = self.nowTitle.map { $0 + "|" + self.nowArtist }
                        if now == key, self.lyrics == .notFound { self.lyrics = .off }
                    }
                }
            }
        }
    }

    /// While lyrics are on, re-read the play position every few seconds so lines stay in time
    /// (the app otherwise only extrapolates the position while closed).
    func updateLyricsTimer() {
        lyricsTimer?.invalidate(); lyricsTimer = nil
        guard showLyrics else { return }
        lyricsTimer = Timer.scheduledTimer(withTimeInterval: 6, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self, self.isPlaying, self.nowTitle != nil, self.displayMode == .island else { return }
                self.syncPlayback()
            }
        }
    }

    // MARK: Playback

    func currentPosition(at d: Date) -> Double {
        let p = basePosition + (isPlaying ? d.timeIntervalSince(stamp) : 0)
        return duration > 0 ? min(max(p, 0), duration) : max(p, 0)
    }

    func syncPlayback() {
        guard musicRunning() else { return }
        DispatchQueue.global().async {
            let r = osa("""
            tell application "Music"
                set s to player state as text
                set p to 0
                try
                    set p to player position
                end try
                set d to 0
                try
                    set d to duration of current track
                end try
                return s & tab & (p as text) & tab & (d as text)
            end tell
            """)
            let f = r.out.components(separatedBy: "\t")
            DispatchQueue.main.async {
                guard r.ok, f.count >= 3 else { return }
                self.isPlaying = f[0] == "playing"
                self.basePosition = Double(f[1].replacingOccurrences(of: ",", with: ".")) ?? self.basePosition
                self.stamp = Date()
                if let d = Double(f[2].replacingOccurrences(of: ",", with: ".")), d > 0 { self.duration = d }
            }
        }
    }

    enum PlayerCommand: String {
        case playPause = "playpause", next = "next track", previous = "back track"
    }

    func command(_ c: PlayerCommand) {
        if c == .playPause {
            // Update the UI right away; the sync below confirms the real state.
            basePosition = currentPosition(at: Date())
            stamp = Date()
            isPlaying.toggle()
        }
        DispatchQueue.global().async {
            osa("tell application \"Music\" to \(c.rawValue)")
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { self.syncPlayback() }
        }
    }

    func seek(to fraction: Double) {
        guard duration > 0 else { return }
        let t = max(0, min(duration, fraction * duration))
        basePosition = t
        stamp = Date()
        DispatchQueue.global().async {
            osa("tell application \"Music\" to set player position to \(t)")
        }
    }

    func setNow(_ title: String, _ artist: String) {
        let changed = title != nowTitle || artist != nowArtist
        nowTitle = title
        nowArtist = artist
        if changed { addError = nil; fetchArtwork(title: title, artist: artist) }
    }

    func readCurrentTrack() {
        guard musicRunning() else { return }
        DispatchQueue.global().async {
            let r = osa("tell application \"Music\"\nif player state is not stopped then return (name of current track) & tab & (artist of current track)\nend tell")
            let parts = r.out.components(separatedBy: "\t")
            DispatchQueue.main.async {
                if r.ok, parts.count >= 2, self.nowTitle == nil { self.setNow(parts[0], parts[1]) }
            }
        }
    }

    func refresh(queueIfBusy: Bool = false) {
        if loading { if queueIfBusy { refreshPending = true }; return }
        guard musicRunning() else { return }
        loading = true
        DispatchQueue.global(qos: .userInitiated).async {
            let r = osa(libraryScript)
            var list: [Song] = []
            var names: [String] = []
            if r.ok {
                for line in r.out.split(separator: "\n", omittingEmptySubsequences: true) {
                    let f = line.split(separator: "\t", omittingEmptySubsequences: false).map(String.init)
                    if f.count == 1 { if !names.contains(f[0]) { names.append(f[0]) }; continue }
                    guard f.count >= 3 else { continue }
                    list.append(Song(title: f[1], artist: f[2], playlist: f[0],
                                     tkey: titleKey(f[1]), akeys: artistKeys(f[2])))
                }
            }
            let unique = Set(list.map { s in s.tkey + "|" + s.artist }).count
            DispatchQueue.main.async {
                self.loading = false
                if r.ok {
                    self.songs = list
                    self.allPlaylists = names
                    self.byTitle = Dictionary(grouping: list, by: { $0.tkey })
                    self.uniqueCount = unique
                    self.updated = Date()
                    self.lastError = nil
                } else {
                    self.lastError = r.err.contains("-1743") ? "Not allowed to read Music"
                        : clip(r.err.trimmingCharacters(in: .whitespacesAndNewlines), 40)
                }
                if self.refreshPending { self.refreshPending = false; self.refresh() }
            }
        }
    }

    // Album art: Apple's public iTunes Search API (best match by title+artist,
    // your region then US), falling back to the artwork stored in Music itself.
    func fetchArtwork(title: String, artist: String) {
        let key = title + "|" + artist
        if let c = artCache[key] { applyArt(c); return }
        applyArt(nil)
        let region = Locale.current.region?.identifier ?? "US"
        DispatchQueue.global(qos: .userInitiated).async {
            var data: Data?
            for c in (region == "US" ? ["US"] : [region, "US"]) {
                if let d = itunesArt(title: title, artist: artist, country: c) { data = d; break }
            }
            if data == nil { data = localArt() }
            DispatchQueue.main.async {
                guard let data, let img = NSImage(data: data) else { return }
                self.artCache[key] = img
                if self.nowTitle == title && self.nowArtist == artist { self.applyArt(img) }
            }
        }
    }

    var hits: [String] {
        guard let t = nowTitle else { return [] }
        let ak = artistKeys(nowArtist)
        let found = (byTitle[titleKey(t)] ?? []).filter {
            ak.isEmpty || $0.akeys.isEmpty || !$0.akeys.isDisjoint(with: ak)
        }
        var seen = Set<String>()
        return found.map { $0.playlist }.filter { seen.insert($0).inserted }
    }

    var footerText: String {
        if loading { return "Reading your playlists…" }
        guard let u = updated else { return musicRunning() ? "Not read yet" : "Open Music to start" }
        let df = DateFormatter(); df.timeStyle = .short
        let nf = NumberFormatter(); nf.numberStyle = .decimal
        return "\(nf.string(from: NSNumber(value: uniqueCount)) ?? "\(uniqueCount)") songs · updated \(df.string(from: u))"
    }

    func open(_ playlist: String) {
        DispatchQueue.global().async {
            osa("tell application \"Music\"\nactivate\nreveal user playlist \(asLiteral(playlist))\nend tell")
        }
    }

    func setLogin(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {}
        loginEnabled = SMAppService.mainApp.status == .enabled
    }

    func openPrivacy() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation")!)
    }
}
