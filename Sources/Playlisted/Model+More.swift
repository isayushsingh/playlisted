//
//  Model+More.swift
//  Playlisted
//
//  Features from the second Reddit thread ("What annoys you most about Apple Music?"):
//  - groups: Music's playlist folders, made and filled from the window, played as one playlist
//  - shuffle by album (iTunes had it; Apple Music only shuffles songs)
//  - on this Mac: albums and playlists that really are downloaded
//  - songs that left your playlists because their library copy was deleted, with Put back
//  - album names Music changed on its own (re-matched to another release), with Undo
//  - a skip list: artists and genres skipped in radio, autoplay and recommendations
//

import AppKit

struct SkipNote: Equatable {
    let key: String
    let text: String
}

/// Small JSON files in ~/Library/Application Support/Playlisted.
private func supportURL(_ name: String) -> URL {
    FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("Playlisted").appendingPathComponent(name)
}

func loadJSON<T: Decodable>(_ name: String) -> T? {
    guard let d = try? Data(contentsOf: supportURL(name)) else { return nil }
    return try? JSONDecoder().decode(T.self, from: d)
}

func saveJSON<T: Encodable>(_ value: T, _ name: String) {
    let url = supportURL(name)
    try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    if let d = try? JSONEncoder().encode(value) { try? d.write(to: url, options: .atomic) }
}

extension Model {
    // MARK: After each full scan

    func afterScan(oldSongs: [Song], oldLibrary: [LibTrack], tracks: [LibTrack], playlists: [String]) {
        let gone = detectRemoved(old: oldSongs, new: songs, oldLibrary: oldLibrary, newLibrary: tracks, playlists: playlists)
        if !gone.isEmpty {
            removedSongs = mergeLog(removedSongs, adding: gone)
            saveJSON(removedSongs, "removed-songs.json")
        }
        // A song that's back in the library isn't "removed" any more.
        let back = removedSongs.filter { r in tracks.contains { sameSong($0, probe(r.title, r.artist)) } }
        if !back.isEmpty { dropRemoved(back.map(\.id)) }

        guard !tracks.isEmpty else { return }
        let changed = detectAlbumChanges(snapshot: albumSnapshot, tracks: tracks)
        if !changed.isEmpty {
            albumChanges = mergeLog(albumChanges, adding: changed)
            saveJSON(albumChanges, "album-changes.json")
        }
        albumSnapshot = Dictionary(tracks.map { ($0.id, $0.album) }, uniquingKeysWith: { a, _ in a })
        saveJSON(albumSnapshot, "album-snapshot.json")
    }

    func probe(_ title: String, _ artist: String) -> LibTrack {
        LibTrack(id: "", cls: "", cloud: "", plays: 0, lastPlayed: nil, added: nil, title: title, artist: artist,
                 album: "", albumArtist: "", tkey: titleKey(title), akeys: artistKeys(artist))
    }

    /// Our own album edits (merge, undo) aren't Music's: record them before the next scan.
    func expectAlbum(_ album: String, for ids: [String]) {
        for id in ids { albumSnapshot[id] = album }
        saveJSON(albumSnapshot, "album-snapshot.json")
    }

    // MARK: Removed songs

    func dropRemoved(_ ids: [String]) {
        removedSongs.removeAll { ids.contains($0.id) }
        saveJSON(removedSongs, "removed-songs.json")
    }

    /// The removed song that's playing now and isn't back in the library.
    var removedPlaying: RemovedSong? {
        guard let t = nowTitle, inLibrary == false else { return nil }
        return removedMatch(title: t, artist: nowArtist, in: removedSongs)
    }

    /// Adds the playing song back to the playlists it was in (and so to the library).
    func putBack(_ r: RemovedSong) {
        guard let title = nowTitle, tidyBusy == nil, musicRunning() else { return }
        let lists = r.playlists.filter { allPlaylists.contains($0) }
        guard !lists.isEmpty else { dropRemoved([r.id]); return }
        tidyBusy = "Putting “\(title)” back…"
        tidyMessage = nil
        DispatchQueue.global(qos: .userInitiated).async {
            var done = 0
            var err: String?
            for p in lists {
                let res = osa(addCurrentTrackScript(to: p, expected: title))
                if res.ok { done += 1 } else { err = res.err; break }
            }
            DispatchQueue.main.async {
                self.tidyBusy = nil
                if let err {
                    self.addError = Self.addErrorText(err)
                    self.tidyMessage = self.addError
                } else {
                    self.tidyMessage = "Put “\(title)” back in \(done) playlist\(done == 1 ? "" : "s")"
                    self.dropRemoved([r.id])
                }
                self.refresh(queueIfBusy: true, force: true)
            }
        }
    }

    /// Opens Music's search for a removed song (Apple Music links open in the Music app).
    func searchInMusic(_ r: RemovedSong) {
        var c = URLComponents(string: "music://music.apple.com/search")!
        c.queryItems = [URLQueryItem(name: "term", value: r.title + " " + r.artist)]
        if let u = c.url { NSWorkspace.shared.open(u) }
    }

    // MARK: Album changes

    func undoAlbumChange(_ c: AlbumChange) {
        expectAlbum(c.from, for: [c.id])
        albumChanges.removeAll { $0.id == c.id }
        saveJSON(albumChanges, "album-changes.json")
        runTidy("Putting “\(c.title)” back on “\(c.from)”…", mergeAlbumScript(trackIDs: [c.id], album: c.from)) { _ in
            "“\(c.title)” is back on “\(c.from)”"
        }
    }

    func dismissAlbumChanges(_ ids: [String]) {
        albumChanges.removeAll { ids.contains($0.id) }
        saveJSON(albumChanges, "album-changes.json")
    }

    // MARK: Groups

    func playlists(inGroup id: String) -> [String] {
        allPlaylists.filter { playlistFolder[$0] == id }
    }

    func moveToGroup(_ playlist: String, folderID: String) {
        guard let pid = playlistIDs[playlist] else { return }
        let g = folders.first { $0.id == folderID }?.name ?? "the group"
        runTidy("Moving \(playlist) to \(g)…", moveToGroupScript(playlistID: pid, folderID: folderID)) { _ in
            "Moved \(playlist) to \(g)"
        }
    }

    func newGroup(_ name: String, with playlist: String) {
        let n = name.trimmingCharacters(in: .whitespaces)
        guard !n.isEmpty, let pid = playlistIDs[playlist] else { return }
        runTidy("Making the group \(n)…", newGroupScript(name: n, playlistID: pid)) { _ in
            "Made the group \(n) with \(playlist) in it"
        }
    }

    func playGroup(_ f: PlaylistFolder, shuffle: Bool) {
        DispatchQueue.global(qos: .userInitiated).async {
            let r = osa(playGroupScript(folderID: f.id, shuffle: shuffle), launch: true)
            DispatchQueue.main.async {
                if !r.ok { self.tidyMessage = "Music couldn’t play \(f.name)" }
                self.syncPlayback()
            }
        }
    }

    func revealPlaylist(id: String) {
        DispatchQueue.global(qos: .userInitiated).async { osa(revealPlaylistScript(id: id), launch: true) }
    }

    // MARK: Shuffle by album

    /// Library songs of a playlist, in no particular order.
    func libraryTracks(inPlaylist name: String) -> [LibTrack] {
        let ids = Set(songs.filter { $0.playlist == name }.map(\.id))
        return library.filter { ids.contains($0.id) }
    }

    /// Plays whole albums in random order: the songs given, or up to 25 albums of the library.
    func shuffleByAlbum(_ tracks: [LibTrack]? = nil, from source: String) {
        let order = tracks.map { albumShuffleOrder($0) } ?? albumShuffleOrder(library, maxAlbums: 25)
        guard !order.isEmpty else { tidyMessage = "No songs to shuffle in \(source)"; return }
        let albums = Set(order.map(albumKey)).count
        runTidy("Shuffling \(albums) album\(albums == 1 ? "" : "s") from \(source)…", albumShuffleScript(trackIDs: order.map(\.id)), log: false) { out in
            albums == 1 ? "Playing \(source) (\(out) songs, Shuffle off)"
                : "Playing \(albums) album\(albums == 1 ? "" : "s") from \(source) in random order (\(out) songs, Shuffle off)"
        }
    }

    // MARK: On this Mac

    var onMacIDs: Set<String> { Set(library.lazy.filter(\.onMac).map(\.id)) }

    // MARK: Skip list

    /// Skips the playing song if it's on the skip list (once per song, after the library check).
    func maybeSkip() {
        guard !skipRules.isEmpty, let title = nowTitle, isPlaying else { return }
        let key = title + "|" + nowArtist
        guard skippedFor != key else { return }
        skippedFor = key
        if allowOnce == key { allowOnce = nil; return }
        guard let why = skipReason(artist: nowArtist, genre: nowGenre, rules: skipRules) else { return }
        if skipRules.onlyNotInLibrary && inLibrary != false { return }
        skipNote = SkipNote(key: key, text: "Skipped “\(title)” · \(why)")
        command(.next)
        DispatchQueue.main.asyncAfter(deadline: .now() + 10) {
            if self.skipNote?.key == key { self.skipNote = nil }
        }
    }

    /// Goes back to the song that was just skipped and lets it play this time.
    func undoSkip() {
        guard let n = skipNote else { return }
        allowOnce = n.key
        skippedFor = nil
        skipNote = nil
        command(.previous)
    }

    func addSkip(artist: String? = nil, genre: String? = nil) {
        if let a = artist?.trimmingCharacters(in: .whitespaces), !a.isEmpty,
           !skipRules.artists.contains(where: { fold($0) == fold(a) }) { skipRules.artists.append(a) }
        if let g = genre?.trimmingCharacters(in: .whitespaces), !g.isEmpty,
           !skipRules.genres.contains(where: { fold($0) == fold(g) }) { skipRules.genres.append(g) }
    }

    /// From the ⋯ menu: never play this artist again and skip the song now.
    func skipArtistNow() {
        guard let a = artistNames(nowArtist).first, let t = nowTitle else { return }
        addSkip(artist: a)
        skippedFor = t + "|" + nowArtist
        skipNote = SkipNote(key: skippedFor!, text: "Skipped “\(t)” · \(a) won’t play in radio or autoplay")
        command(.next)
    }
}
