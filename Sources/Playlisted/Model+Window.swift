//
//  Model+Window.swift
//  Playlisted
//
//  What the Playlisted window does to the library: add any library song to a playlist, show it in
//  Music, play it. Playlist sizes for the Playlists section.
//

import AppKit

extension Model {
    /// Adds a library song (not necessarily the one playing) to one of your playlists.
    func add(_ t: LibTrack, to playlist: String) {
        runTidy("Adding “\(t.title)” to \(playlist)…", addLibraryTrackScript(trackID: t.id, playlist: playlist)) { out in
            out == "already" ? "“\(t.title)” is already in \(playlist)" : "Added “\(t.title)” to \(playlist)"
        }
    }

    func reveal(_ t: LibTrack) {
        DispatchQueue.global(qos: .userInitiated).async { osa(revealTrackScript(trackID: t.id), launch: true) }
    }

    func play(_ t: LibTrack) {
        playFromLibrary(title: t.title, artist: t.artist) { ok in
            if !ok { self.tidyMessage = "Music couldn’t find “\(t.title)” in your library" }
            self.syncPlayback()
        }
    }

    /// Songs in each of your playlists (the index counts every entry, duplicates too).
    var playlistSizes: [String: Int] {
        var n: [String: Int] = [:]
        for songs in byID.values { for s in songs { n[s.playlist, default: 0] += 1 } }
        return n
    }
}

extension Model {
    /// Whether this library song is the one playing (same ID, or same song by title and artist).
    func isNowPlaying(_ t: LibTrack) -> Bool {
        guard let title = nowTitle else { return false }
        if let id = nowID { return id == t.id || (t.tkey == titleKey(title) && !t.akeys.isDisjoint(with: artistKeys(nowArtist)) && !libraryIDs.contains(id)) }
        return t.tkey == titleKey(title) && !t.akeys.isDisjoint(with: artistKeys(nowArtist))
    }

    /// Whether the playing song is by this artist (featured counts).
    func isPlaying(artist: String) -> Bool {
        guard nowTitle != nil else { return false }
        return artistNames(nowArtist).contains { fold($0) == fold(artist) }
    }
}

extension Model {
    /// ♥ / un-♥ the playing song in Music (its library copies). Updates right away, undone if Music says no.
    func toggleFavorite() {
        guard let title = nowTitle, let was = nowFavorited else { return }
        let artist = nowArtist, id = nowID, now = !was
        nowFavorited = now
        DispatchQueue.global(qos: .userInitiated).async {
            let r = osa(favoriteScript(title: title, artist: artist, id: id, on: now))
            DispatchQueue.main.async {
                guard self.nowTitle == title else { return }
                if !r.ok || r.out == "0" { self.nowFavorited = was; return }
                if let i = self.library.firstIndex(where: { $0.title == title && $0.artist == artist }) { self.library[i].favorited = now }
            }
        }
    }
}
