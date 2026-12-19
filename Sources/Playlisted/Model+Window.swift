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
        DispatchQueue.global(qos: .userInitiated).async { osa(revealTrackScript(trackID: t.id)) }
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
