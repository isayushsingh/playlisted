//
//  Model+Companion.swift
//  Playlisted
//
//  What the 1.11 window features do: shuffle with artists apart, remove repeats inside a playlist,
//  add what one playlist is missing from another, find moved files, edit details (with undo),
//  fill blank years, genres and covers, play a random album, the index on disk and the change log.
//

import AppKit

/// The last details edit, kept to undo it.
struct DetailsUndo: Equatable {
    let label: String
    let edits: [TrackChanges]
}

/// Lets a background job see that the user pressed Stop.
final class CancelFlag: @unchecked Sendable {
    private let lock = NSLock()
    private var value = false
    var cancelled: Bool {
        get { lock.lock(); defer { lock.unlock() }; return value }
        set { lock.lock(); value = newValue; lock.unlock() }
    }
}

/// "<added><TAB><skipped>" → (added, skipped).
func addCountsOf(_ out: String) -> (added: Int, skipped: Int) {
    let f = out.trimmingCharacters(in: .whitespacesAndNewlines).split(separator: "\t").map { Int($0) ?? 0 }
    return (f.first ?? 0, f.count > 1 ? f[1] : 0)
}

/// Results of an iTunes Search for a song (same request as the cover lookup).
func itunesSongResults(title: String, artist: String, country: String) -> [[String: Any]] {
    var comps = URLComponents(string: "https://itunes.apple.com/search")!
    comps.queryItems = [URLQueryItem(name: "term", value: "\(title) \(artist)"),
                        URLQueryItem(name: "entity", value: "song"),
                        URLQueryItem(name: "limit", value: "10"),
                        URLQueryItem(name: "country", value: country)]
    guard let url = comps.url, let obj = httpGetJSON(url) as? [String: Any] else { return [] }
    return obj["results"] as? [[String: Any]] ?? []
}

/// Audio files under a folder (and its folders), up to `limit`.
func audioFiles(under folder: URL, limit: Int = 100_000) -> [String] {
    guard let e = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: [.isRegularFileKey],
                                                 options: [.skipsHiddenFiles, .skipsPackageDescendants]) else { return [] }
    var out: [String] = []
    for case let u as URL in e where audioExtensions.contains(u.pathExtension.lowercased()) {
        out.append(u.path)
        if out.count >= limit { break }
    }
    return out
}

extension Model {
    // MARK: The index on disk

    /// ~/Library/Caches/Playlisted/index.json (tests point it elsewhere).
    static var indexURL = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("Playlisted").appendingPathComponent("index.json")

    func makeSnapshot() -> IndexSnapshot {
        var s = IndexSnapshot()
        s.songs = songs
        s.library = library
        s.playlists = allPlaylists
        s.smart = Array(smartPlaylists).sorted()
        s.folders = folders
        s.playlistFolder = playlistFolder
        s.playlistIDs = playlistIDs
        s.playlistDuration = playlistDuration
        s.uniqueCount = uniqueCount
        s.signature = lastSignature
        s.savedAt = lastFullScan ?? Date()
        return s
    }

    func apply(_ s: IndexSnapshot) {
        smartPlaylists = Set(s.smart)
        setLibrary(s.library)
        index(s.songs)
        allPlaylists = s.playlists
        folders = s.folders
        playlistFolder = s.playlistFolder
        playlistIDs = s.playlistIDs
        playlistDuration = s.playlistDuration
        uniqueCount = s.uniqueCount
        lastSignature = s.signature
        lastFullScan = s.savedAt
    }

    /// Shows the last saved index right away (Music is read again straight after).
    func restoreIndex() {
        guard songs.isEmpty, library.isEmpty, let s = loadSnapshot(from: Self.indexURL) else { return }
        apply(s)
    }

    func saveIndex() {
        let s = makeSnapshot(), url = Self.indexURL
        DispatchQueue.global(qos: .utility).async { try? saveSnapshot(s, to: url) }
    }

    // MARK: Change log

    func logChange(_ text: String) {
        guard !text.contains(" is already in ") else { return }
        changeLog = mergeLog(changeLog, adding: [ChangeRecord(text: text)])
        saveJSON(changeLog, "changes-log.json")
    }

    var changeLines: [ChangeLine] { Playlisted.changeLines(mine: changeLog, music: albumChanges) }

    /// Several Music calls in a row off the main thread, then a re-read. `work` returns the message,
    /// or throws one.
    func runJob(_ busyText: String, log: Bool = true, _ work: @escaping () -> Result<String, JobError>, then: ((Bool) -> Void)? = nil) {
        guard tidyBusy == nil else { return }
        guard musicRunning() else { tidyMessage = "Open Music first"; return }
        tidyBusy = busyText
        tidyMessage = nil
        DispatchQueue.global(qos: .userInitiated).async {
            let r = work()
            DispatchQueue.main.async {
                self.tidyBusy = nil
                switch r {
                case .success(let text):
                    self.tidyMessage = text
                    if log { self.logChange(text) }
                    then?(true)
                case .failure(let e):
                    self.tidyMessage = e.text
                    then?(false)
                }
                self.refresh(queueIfBusy: true, force: true)
            }
        }
    }

    // MARK: Shuffle, artists apart

    static let spreadLimit = 400

    /// Plays the songs given (or the library) in random order with the same artist kept apart.
    func spreadShuffle(_ tracks: [LibTrack]? = nil, from source: String) {
        var order = spreadShuffleOrder(tracks ?? library)
        let capped = order.count > Self.spreadLimit
        if capped { order = Array(order.prefix(Self.spreadLimit)) }
        guard !order.isEmpty else { tidyMessage = "No songs to shuffle in \(source)"; return }
        runTidy("Shuffling \(plural(order.count, "song")) from \(source), artists apart…",
                helperPlaylistScript(trackIDs: order.map(\.id), name: spreadShuffleName, note: spreadShuffleNote), log: false) { out in
            "Playing \(out) songs from \(source), artists apart" + (capped ? " (\(Self.spreadLimit) of them)" : "") + " · Shuffle off"
        }
    }

    // MARK: Repeats in a playlist

    func removeRepeat(_ r: PlaylistRepeat) {
        let title = r.keep.song.title
        runTidy("Removing \(plural(r.extras.count, "extra copy", "extra copies")) of “\(title)” from \(r.playlist)…",
                removeExtraCopiesScript(playlistID: r.playlistID, playlistName: r.playlist, trackIDs: r.trackIDs)) { out in
            let n = Int(out.trimmingCharacters(in: .whitespacesAndNewlines)) ?? r.extras.count
            return "Removed \(plural(n, "extra copy", "extra copies")) of “\(title)” from \(r.playlist)"
        }
    }

    // MARK: Compare playlists

    /// Adds the songs (library ones only: a friend's song in a shared playlist can't be copied) to `playlist`.
    func addMissing(_ list: [Song], to playlist: String) {
        var seen = Set<String>()
        let ids = list.map(\.id).filter { libraryIDs.contains($0) && seen.insert($0).inserted }
        guard !ids.isEmpty else { tidyMessage = "None of these songs are in your library, so they can’t be copied"; return }
        let notInLibrary = list.count - ids.count
        runTidy("Adding \(plural(ids.count, "song")) to \(playlist)…",
                addTracksScript(trackIDs: ids, playlistID: playlistIDs[playlist] ?? "", playlistName: playlist)) { out in
            let c = addCountsOf(out)
            var s = "Added \(plural(c.added, "song")) to \(playlist)"
            if c.skipped > 0 { s += " (\(c.skipped) already there)" }
            if notInLibrary > 0 { s += " · \(notInLibrary) not in your library" }
            return s
        }
    }

    // MARK: Missing files

    var missingFiles: [LibTrack] { library.filter(\.fileMissing) }

    func relink(_ t: LibTrack, to path: String) {
        let name = URL(fileURLWithPath: path).lastPathComponent
        runTidy("Finding “\(t.title)”…", relinkScript(trackID: t.id, path: path)) { _ in "“\(t.title)” plays from “\(name)” again" }
    }

    /// Relinks several songs (from a folder search) one after another.
    func relinkAll(_ pairs: [(LibTrack, String)]) {
        let jobs = pairs.map { ($0.0.id, $0.1) }
        runJob("Finding \(plural(jobs.count, "song"))…") {
            var done = 0
            for (id, path) in jobs where osa(relinkScript(trackID: id, path: path)).ok { done += 1 }
            return done > 0 ? .success("Found \(plural(done, "song")) again" + (done < jobs.count ? " (\(jobs.count - done) Music wouldn’t take)" : ""))
                : .failure(JobError("Music wouldn’t take those files"))
        }
    }

    // MARK: Editing details

    func edit(_ t: LibTrack, _ e: TrackEdit) {
        let changes = editChanges(t, e)
        guard !changes.isEmpty else { return }
        applyEdits([TrackChanges(id: t.id, changes: changes)], undo: [TrackChanges(id: t.id, changes: undoChanges(t, changes))],
                   busy: "Saving “\(t.title)”…", done: "Edited “\(t.title)”: " + changes.map { $0.field.label.lowercased() }.joined(separator: ", "))
    }

    func applyEdits(_ edits: [TrackChanges], undo: [TrackChanges], busy: String, done: String) {
        guard !edits.isEmpty else { return }
        expectAlbums(edits)
        runTidy(busy, editTracksScript(edits)) { _ in
            self.lastEdit = DetailsUndo(label: done, edits: undo)
            return done
        }
    }

    func undoLastEdit() {
        guard let u = lastEdit else { return }
        lastEdit = nil
        expectAlbums(u.edits)
        runTidy("Undoing…", editTracksScript(u.edits)) { _ in "Undid: " + u.label }
    }

    /// Album names we change ourselves aren't "Changed by Music".
    private func expectAlbums(_ edits: [TrackChanges]) {
        for e in edits { for c in e.changes where c.field == .album { expectAlbum(c.value, for: [e.id]) } }
    }

    // MARK: Filling blanks

    static let lookupLimit = 40

    /// Asks the iTunes Search API about songs, one every 3 seconds (Apple allows about 20 a minute).
    /// Sends each song's title and artist, like the cover lookup does.
    func lookUpDetails(_ tracks: [LibTrack]) {
        guard lookupProgress == nil else { return }
        let list = Array(tracks.filter { foundDetails[$0.id] == nil }.prefix(Self.lookupLimit))
        guard !list.isEmpty else { return }
        let flag = CancelFlag()
        lookupFlag = flag
        let region = Locale.current.region?.identifier ?? "US"
        let countries = region == "US" ? ["US"] : [region, "US"]
        lookupProgress = "Looking up 1 of \(list.count)"
        DispatchQueue.global(qos: .utility).async {
            for (i, t) in list.enumerated() {
                if flag.cancelled { break }
                var found: FoundDetails?
                for c in countries {
                    found = pickITunesDetails(itunesSongResults(title: t.title, artist: t.artist, country: c), title: t.title, artist: t.artist, album: t.album)
                    if found != nil { break }
                }
                let result = found ?? FoundDetails()
                DispatchQueue.main.async {
                    self.foundDetails[t.id] = result
                    if !flag.cancelled { self.lookupProgress = i + 1 < list.count ? "Looking up \(i + 2) of \(list.count)" : nil }
                }
                if i + 1 < list.count { Thread.sleep(forTimeInterval: 3.1) }
            }
            DispatchQueue.main.async { if self.lookupFlag === flag { self.lookupProgress = nil; self.lookupFlag = nil } }
        }
    }

    func stopLookup() {
        lookupFlag?.cancelled = true
        lookupFlag = nil
        lookupProgress = nil
    }

    /// Saves what was found for these songs: blank years and genres, and covers for your own files
    /// that have none. Years and genres can be undone; covers stay.
    func saveFound(_ tracks: [LibTrack]) {
        var edits: [TrackChanges] = [], undo: [TrackChanges] = []
        var covers: [(String, URL)] = []
        let noArt = missingArtwork ?? []
        for t in tracks {
            guard let d = foundDetails[t.id] else { continue }
            let ch = fillBlanks(t, d)
            if !ch.isEmpty {
                edits.append(TrackChanges(id: t.id, changes: ch))
                undo.append(TrackChanges(id: t.id, changes: undoChanges(t, ch)))
            }
            if noArt.contains(t.id), let u = d.artworkURL { covers.append((t.id, u)) }
        }
        guard !edits.isEmpty || !covers.isEmpty else { tidyMessage = "Nothing new to save"; return }
        let script = edits.isEmpty ? nil : editTracksScript(edits)
        let ids = Set(tracks.map(\.id))
        runJob("Saving details for \(plural(Set(edits.map(\.id) + covers.map(\.0)).count, "song"))…") {
            var changed = 0, art = 0
            if let script {
                let r = osa(script)
                guard r.ok else { return .failure(JobError(Self.tidyErrorText(r.err))) }
                changed = Int(r.out.trimmingCharacters(in: .whitespacesAndNewlines)) ?? edits.count
            }
            for (id, url) in covers {
                guard let data = httpGet(url) else { continue }
                let path = NSTemporaryDirectory() + "playlisted-cover-\(UUID().uuidString).jpg"
                guard (try? data.write(to: URL(fileURLWithPath: path))) != nil else { continue }
                if osa(setArtworkScript(trackID: id, path: path)).ok { art += 1 }
                try? FileManager.default.removeItem(atPath: path)
            }
            var parts: [String] = []
            if changed > 0 { parts.append("filled in \(plural(changed, "song"))") }
            if art > 0 { parts.append("added \(plural(art, "cover"))") }
            return parts.isEmpty ? .failure(JobError("Music didn’t take the changes")) : .success(parts.joined(separator: ", ").capitalizedFirst)
        } then: { ok in
            guard ok else { return }
            if !undo.isEmpty { self.lastEdit = DetailsUndo(label: "filled-in years and genres", edits: undo) }
            for id in ids { self.foundDetails[id] = nil }
            self.missingArtwork?.subtract(covers.map(\.0))
        }
    }

    /// Asks Music which of your own files have no cover (read-only, one question per file).
    func checkMissingArtwork() {
        guard tidyBusy == nil, musicRunning() else { if !musicRunning() { tidyMessage = "Open Music first" }; return }
        tidyBusy = "Checking covers…"
        DispatchQueue.global(qos: .userInitiated).async {
            let r = osa(missingArtworkScript)
            DispatchQueue.main.async {
                self.tidyBusy = nil
                if r.ok {
                    self.missingArtwork = Set(r.out.split(separator: "\n").map(String.init))
                } else {
                    self.tidyMessage = Self.tidyErrorText(r.err)
                }
            }
        }
    }

    // MARK: Never played

    /// Plays one album, picked at random from the albums of `candidates`, start to finish.
    func playRandomAlbum(from candidates: [LibTrack]) {
        var g = SystemRandomNumberGenerator()
        guard let album = randomAlbum(from: candidates, library: library, using: &g), let first = album.first else {
            tidyMessage = "No album to play"
            return
        }
        shuffleByAlbum(album, from: first.album)
    }
}

struct JobError: Error, Equatable {
    let text: String
    init(_ text: String) { self.text = text }
}

extension String {
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}
