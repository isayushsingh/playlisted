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
    @Published var nowAlbum: String = ""
    /// Persistent ID of the playing track, when Music reports one (library songs).
    @Published var nowID: String?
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
    @Published var removingFrom: String?
    @Published var addError: String?
    /// Whether the playing song is in the library; nil while unknown (checking, or nothing playing).
    @Published var inLibrary: Bool?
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
    /// Also read smart playlists (off by default: ones like "Recently Played" match almost anything).
    @Published var includeSmart = UserDefaults.standard.bool(forKey: "includeSmart") {
        didSet {
            UserDefaults.standard.set(includeSmart, forKey: "includeSmart")
            refresh(queueIfBusy: true, force: true)
        }
    }
    /// Names of the smart playlists in the index (shown, but you can't add to or remove from them).
    @Published var smartPlaylists: Set<String> = []
    /// Music's Composer field for the playing song ("Written by").
    @Published var nowComposer = ""
    /// Producers and more from MusicBrainz (only when `showCredits` is on).
    @Published var credits: Credits?
    @Published var showCredits = UserDefaults.standard.bool(forKey: "showCredits") {
        didSet {
            UserDefaults.standard.set(showCredits, forKey: "showCredits")
            creditsFor = nil
            if showCredits { ensureCredits() } else { credits = nil }
        }
    }
    /// Playlists pinned to the top of the add list and shown for quick play, in the user's order.
    @Published var pinned: [String] = UserDefaults.standard.stringArray(forKey: "pinnedPlaylists") ?? [] {
        didSet { UserDefaults.standard.set(pinned, forKey: "pinnedPlaylists") }
    }
    /// Every library song (read with the playlists; used by the library tools and repair).
    @Published var library: [LibTrack] = []
    /// IDs of every library song (for quick "is this the playing song?" checks).
    var libraryIDs = Set<String>()
    /// Library songs that won't play (greyed out in Music).
    @Published var brokenTracks: [LibTrack] = []
    /// After the playing playlist changed: the one that was playing and where, to go back to.
    @Published var resume: ResumeOffer?
    /// A library tool is working ("Keeping one copy…"), or what it last did / why it failed.
    @Published var tidyBusy: String?
    @Published var tidyMessage: String?
    /// Music's playlist folders, shown as groups; which group each playlist is in (name → folder
    /// ID) and each playlist's persistent ID (name → ID).
    @Published var folders: [PlaylistFolder] = []
    @Published var playlistFolder: [String: String] = [:]
    var playlistIDs: [String: String] = [:]
    /// Playlist name → its length in seconds, as Music adds it up.
    @Published var playlistDuration: [String: Double] = [:]
    /// Songs that left your playlists because their library copy was deleted.
    @Published var removedSongs: [RemovedSong] = loadJSON("removed-songs.json") ?? []
    /// Album names Music changed (re-matched a song to another release).
    @Published var albumChanges: [AlbumChange] = loadJSON("album-changes.json") ?? []
    var albumSnapshot: [String: String] = loadJSON("album-snapshot.json") ?? [:]
    /// Artists and genres to skip in radio, autoplay and recommendations.
    @Published var skipRules: SkipRules = loadJSON("skip-rules.json") ?? SkipRules() {
        didSet { saveJSON(skipRules, "skip-rules.json") }
    }
    @Published var nowGenre = ""
    /// ♥ on the playing song (library songs only; nil = unknown or not in the library).
    @Published var nowFavorited: Bool?
    /// Library counts for the overview and the window's footer (worked out when the library is read).
    @Published var stats = LibraryStats()
    /// Songs repeated inside a playlist, for every playlist (worked out when the playlists are read).
    @Published var repeats: [PlaylistRepeat] = []
    /// What Playlisted changed in the library, newest first (History › Changes).
    @Published var changeLog: [ChangeRecord] = loadJSON("changes-log.json") ?? []
    /// The song whose details the window is editing (the Edit Details sheet).
    @Published var editingTrack: LibTrack?
    /// The last details edit, to undo it.
    @Published var lastEdit: DetailsUndo?
    /// Your own songs without a cover (nil until checked: it asks Music about every file).
    @Published var missingArtwork: Set<String>?
    /// Details found on the iTunes Search API, by library song ID, waiting to be saved.
    @Published var foundDetails: [String: FoundDetails] = [:]
    /// "Looking up 3 of 40" while details are being looked up.
    @Published var lookupProgress: String?
    var lookupFlag: CancelFlag?
    /// "Skipped …" after the skip list skipped a song, with Undo.
    @Published var skipNote: SkipNote?
    var skippedFor: String?
    var allowOnce: String?
    /// Where the UI lives; nil until chosen on the welcome screen.
    @Published var displayMode: DisplayMode? = UserDefaults.standard.string(forKey: "displayMode").flatMap(DisplayMode.init) {
        didSet { UserDefaults.standard.set(displayMode?.rawValue, forKey: "displayMode") }
    }

    var songs: [Song] = []
    var byTitle: [String: [Song]] = [:]
    var byID: [String: [Song]] = [:]
    var addedLog = AddedLog.load()
    /// Playlist fingerprint at the last full scan, and when that scan ran.
    var lastSignature: String?
    var lastFullScan: Date?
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
    /// Opens the full-screen player (set by the app delegate).
    var onFullScreen: (() -> Void)?
    /// Opens the Playlisted window, on a section if given (set by the app delegate).
    var onWindow: ((WindowSection?) -> Void)?
    /// Plays the first-run tour again (Settings).
    var onTour: (() -> Void)?
    var creditsFor: String?
    var creditsCache: [String: Credits] = [:]
    /// Where the previous song was playing from (for "back to where you were").
    var lastContext: PlayContext?
    var contextReadFor: String?

    func start() {
        observer = DistributedNotificationCenter.default().addObserver(
            forName: NSNotification.Name("com.apple.Music.playerInfo"), object: nil, queue: .main
        ) { [weak self] n in
            let state = n.userInfo?["Player State"] as? String
            let name = n.userInfo?["Name"] as? String
            let artist = n.userInfo?["Artist"] as? String
            let album = n.userInfo?["Album"] as? String
            let total = (n.userInfo?["Total Time"] as? NSNumber)?.doubleValue
            let id = persistentIDString(n.userInfo?["PersistentID"])
            let composer = n.userInfo?["Composer"] as? String
            let genre = n.userInfo?["Genre"] as? String
            MainActor.assumeIsolated {
                self?.handlePlayer(state: state, name: name, artist: artist, album: album, total: total, id: id, composer: composer, genre: genre)
            }
        }
        // Music doesn't announce playlist edits, so re-index whenever the user leaves Music:
        // that's right after they'd have added a song to a playlist.
        musicObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didDeactivateApplicationNotification, object: nil, queue: .main
        ) { [weak self] n in
            let app = n.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            guard let app, app.bundleIdentifier == "com.apple.Music" else { return }
            // Quitting Music also "leaves" it: wait a moment and skip the re-index if it's gone,
            // or the scan would start Music again.
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                guard !app.isTerminated, musicRunning() else { return }
                MainActor.assumeIsolated { self?.refresh(queueIfBusy: true) }
            }
        }
        // Music quit: it may not send a final "Stopped", so clear the song ourselves.
        quitObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didTerminateApplicationNotification, object: nil, queue: .main
        ) { [weak self] n in
            let app = n.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            guard app?.bundleIdentifier == "com.apple.Music" else { return }
            MainActor.assumeIsolated { self?.handlePlayer(state: "Stopped", name: nil, artist: nil, album: nil, total: nil, id: nil) }
        }
        timer = Timer.scheduledTimer(withTimeInterval: 300, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        }
        restoreIndex()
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

    func handlePlayer(state: String?, name: String?, artist: String?, album: String? = nil, total: Double?, id: String?,
                      composer: String? = nil, genre: String? = nil) {
        if state == "Stopped" {
            nowTitle = nil; nowArtist = ""; nowAlbum = ""; nowID = nil; inLibrary = nil; applyArt(nil)
            nowComposer = ""; credits = nil; nowGenre = ""; nowFavorited = nil
            isPlaying = false; basePosition = 0; duration = 0
        } else {
            if let name {
                let changed = name != nowTitle || (artist ?? "") != nowArtist
                if changed { basePosition = 0; stamp = Date() }
                setNow(name, artist ?? "")
                if let album { nowAlbum = album } else if changed { nowAlbum = "" }
                // Music's notification has no track ID on recent macOS: ask once per song.
                if let id { nowID = id } else if changed { nowID = nil; readCurrentID(expected: name) }
                if let composer { nowComposer = composer } else if changed { nowComposer = "" }
                if let genre { nowGenre = genre } else if changed { nowGenre = "" }
                if changed { inLibrary = nil; nowFavorited = nil; checkLibrary(); credits = nil; readPlayContext() }
            }
            if let total, total > 0 { duration = total / 1000 }
            if let state { isPlaying = state == "Playing" }
            syncPlayback()
            ensureLyrics()
            ensureCredits()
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

    /// Reads the playing track's persistent ID (used for exact matching) if it's still `expected`.
    func readCurrentID(expected: String) {
        guard musicRunning() else { return }
        DispatchQueue.global(qos: .userInitiated).async {
            let r = osa("tell application \"Music\" to get (name of current track) & tab & (persistent ID of current track)")
            let f = r.out.components(separatedBy: "\t")
            DispatchQueue.main.async {
                guard r.ok, f.count == 2, f[0] == expected, self.nowTitle == expected else { return }
                self.nowID = f[1]
                if self.inLibrary == false { self.checkLibrary() }
            }
        }
    }

    func readCurrentTrack() {
        guard musicRunning() else { return }
        DispatchQueue.global().async {
            let r = osa("""
            tell application "Music"
                if player state is stopped then return ""
                set pid to ""
                try
                    set pid to persistent ID of current track
                end try
                set alb to ""
                try
                    set alb to album of current track
                end try
                return (name of current track) & tab & (artist of current track) & tab & pid & tab & alb
            end tell
            """)
            let parts = r.out.components(separatedBy: "\t")
            DispatchQueue.main.async {
                guard r.ok, parts.count >= 2, self.nowTitle == nil else { return }
                self.setNow(parts[0], parts[1])
                self.nowID = parts.count > 2 && !parts[2].isEmpty ? parts[2] : nil
                self.nowAlbum = parts.count > 3 ? parts[3] : ""
                self.checkLibrary()
            }
        }
    }

    /// Re-reads the playlists. Unless `force`d, a quick fingerprint check runs first and the full
    /// scan is skipped when no playlist changed (still re-read at least every 30 minutes, which
    /// also picks up edited song titles).
    func refresh(queueIfBusy: Bool = false, force: Bool = false) {
        if loading { if queueIfBusy { refreshPending = true }; return }
        guard musicRunning() else { return }
        loading = true
        let known = lastSignature
        let fresh = lastFullScan.map { Date().timeIntervalSince($0) < 1800 } ?? false
        var log = addedLog
        let smartOn = includeSmart
        DispatchQueue.global(qos: .userInitiated).async {
            let sig = osa(playlistsSignatureScript)
            if !force, fresh, sig.ok, sig.out == known {
                DispatchQueue.main.async { self.finishRefresh() }
                return
            }
            let r = osa(libraryScript(includeSmart: smartOn))
            var list: [Song] = []
            var names: [String] = []
            var smart = Set<String>()
            var folders: [PlaylistFolder] = []
            var inFolder: [String: String] = [:]
            var ids: [String: String] = [:]
            var lengths: [String: Double] = [:]
            if r.ok {
                var nameOf: [String: String] = [:]   // playlist id → name (track lines carry the id)
                for line in r.out.split(separator: "\n", omittingEmptySubsequences: true) {
                    let f = line.split(separator: "\t", maxSplits: 6, omittingEmptySubsequences: false).map(String.init)
                    if f.count == 4, f[0] == "F" {
                        folders.append(PlaylistFolder(id: f[1], name: f[3], parentID: f[2]))
                    } else if f.count >= 3, f[0] == "S" {
                        nameOf[f[1]] = f[2]
                        smart.insert(f[2])
                    } else if f.count >= 3, f[0] == "P", !helperPlaylistNames.contains(f[2]) {
                        nameOf[f[1]] = f[2]
                        ids[f[2]] = f[1]
                        if f.count >= 4, !f[3].isEmpty { inFolder[f[2]] = f[3] }
                        if f.count >= 5 { lengths[f[2]] = Double(f[4]) ?? 0 }
                        if !names.contains(f[2]) { names.append(f[2]) }
                    } else if f.count >= 6, f[0] == "T", nameOf[f[1]] != nil {
                        list.append(Song(id: f[2], title: f[4], artist: f[5], playlist: nameOf[f[1]] ?? "",
                                         playlistID: f[1], added: parseLocalISO(f[3]),
                                         tkey: titleKey(f[4]), akeys: artistKeys(f[5]),
                                         duration: f.count >= 7 ? Double(f[6]) ?? 0 : 0))
                    }
                }
                // Swap each song's library date for the date it appeared in that playlist.
                var scan: [String: Date?] = [:]
                for s in list { scan[AddedLog.key(playlistID: s.playlistID, trackID: s.id)] = s.added }
                let dates = log.update(scan)
                log.save()
                for i in list.indices {
                    list[i].added = dates[AddedLog.key(playlistID: list[i].playlistID, trackID: list[i].id)]
                }
            }
            let unique = Set(list.map(\.id)).count
            // Every library song too, for the library tools and broken-song repair.
            let lib = r.ok ? osa(libraryTracksScript) : nil
            let tracks = lib.flatMap { $0.ok ? parseLibrary($0.out) : nil }
            DispatchQueue.main.async {
                let oldSongs = self.songs, oldLibrary = self.library
                if let tracks { self.setLibrary(tracks) }
                if r.ok {
                    self.addedLog = log
                    self.index(list)
                    self.folders = folders.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
                    self.playlistFolder = inFolder
                    self.playlistIDs = ids
                    self.playlistDuration = lengths
                    if let tracks { self.afterScan(oldSongs: oldSongs, oldLibrary: oldLibrary, tracks: tracks, playlists: names) }
                    self.allPlaylists = names
                    self.smartPlaylists = smart.subtracting(names)
                    self.repeats = playlistRepeats(self.songs, skip: self.smartPlaylists)
                    self.uniqueCount = unique
                    self.lastSignature = sig.ok ? sig.out : nil
                    self.lastFullScan = Date()
                    self.lastError = nil
                    if tracks != nil { self.saveIndex() }
                } else {
                    self.lastError = r.err.contains("-1743") ? "Not allowed to read Music"
                        : clip(r.err.trimmingCharacters(in: .whitespacesAndNewlines), 40)
                }
                self.finishRefresh(ok: r.ok)
            }
        }
    }

    private func finishRefresh(ok: Bool = true) {
        loading = false
        if ok { updated = Date(); checkLibrary() }
        if refreshPending { refreshPending = false; refresh(force: true) }
    }

    /// Looks up whether the playing song is in the library. Runs on song change and after each
    /// re-index (so adding or deleting it in Music shows up when the user leaves Music).
    func checkLibrary() {
        guard let title = nowTitle, musicRunning() else { if nowTitle == nil { inLibrary = nil }; return }
        let artist = nowArtist, id = nowID
        if !hits.isEmpty { inLibrary = true }   // playlist songs are library songs; confirm below
        DispatchQueue.global(qos: .utility).async {
            let r = osa(inLibraryScript(title: title, artist: artist, id: id))
            DispatchQueue.main.async {
                guard r.ok, self.nowTitle == title, self.nowArtist == artist else { return }
                let a = parseInLibrary(r.out)
                self.inLibrary = a.inLibrary
                self.nowFavorited = a.inLibrary ? a.favorited : nil
                self.maybeSkip()
            }
        }
    }

    /// Replaces the in-memory index.
    func index(_ list: [Song]) {
        songs = list
        byTitle = Dictionary(grouping: list, by: { $0.tkey })
        byID = Dictionary(grouping: list, by: { $0.id })
        repeats = playlistRepeats(list, skip: smartPlaylists)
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

    /// The playlist entries for the playing song: by persistent ID when the song is in the library
    /// (exact, so a live version or remaster with the same title doesn't count), otherwise by
    /// normalised title plus at least one shared artist.
    var matches: [Song] {
        guard let t = nowTitle else { return [] }
        if let id = nowID, let exact = byID[id], !exact.isEmpty { return exact }
        let ak = artistKeys(nowArtist)
        return (byTitle[titleKey(t)] ?? []).filter {
            ak.isEmpty || $0.akeys.isEmpty || !$0.akeys.isDisjoint(with: ak)
        }
    }

    /// Names of the playlists that have the playing song, in library order.
    var hits: [String] {
        var seen = Set<String>()
        return matches.map(\.playlist).filter { seen.insert($0).inserted }
    }

    /// How many times the playing song is in `playlist` (more than 1 = duplicates).
    func copies(in playlist: String) -> Int {
        matches.filter { $0.playlist == playlist }.count
    }

    /// When the playing song appeared in `playlist`, e.g. "3 days ago".
    func addedText(in playlist: String) -> String? {
        let dates = matches.filter { $0.playlist == playlist }.compactMap(\.added).filter { $0 > AddedLog.unknown }
        return addedLabel(dates.min())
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
            osa("tell application \"Music\"\nactivate\nreveal user playlist \(asLiteral(playlist))\nend tell", launch: true)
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

/// Music's persistent ID (a 64-bit number in notifications) as the hex string AppleScript uses.
func persistentIDString(_ v: Any?) -> String? {
    guard let n = v as? NSNumber else { return nil }
    return String(format: "%016llX", UInt64(bitPattern: n.int64Value))
}

/// Parses AppleScript's `«class isot»` dates ("2024-01-12T18:41:03", local time).
func parseLocalISO(_ s: String) -> Date? {
    guard !s.isEmpty else { return nil }
    let f = DateFormatter()
    f.locale = Locale(identifier: "en_US_POSIX")
    f.timeZone = .current
    f.dateFormat = "yyyy-MM-dd'T'HH:mm:ss"
    return f.date(from: s)
}
