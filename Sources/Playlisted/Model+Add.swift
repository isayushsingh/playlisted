//
//  Model+Add.swift
//  Playlisted
//
//  Adding the current song to one of the user's playlists.
//

import AppKit

extension Model {
    func add(to playlist: String) {
        guard let title = nowTitle, addingTo == nil else { return }
        guard musicRunning() else { addError = "Open Music first"; return }
        let artist = nowArtist
        addingTo = playlist
        addError = nil
        DispatchQueue.global(qos: .userInitiated).async {
            let r = osa(addCurrentTrackScript(to: playlist, expected: title))
            DispatchQueue.main.async {
                self.addingTo = nil
                if r.ok {
                    // Show it straight away; the re-index below confirms it.
                    self.songs.append(Song(title: title, artist: artist, playlist: playlist,
                                           tkey: titleKey(title), akeys: artistKeys(artist)))
                    self.byTitle = Dictionary(grouping: self.songs, by: { $0.tkey })
                    self.refresh(queueIfBusy: true)
                } else {
                    self.addError = Self.addErrorText(r.err)
                    // A playlist that vanished or was renamed: re-read so the list is current.
                    if r.err.contains("9003") { self.refresh(queueIfBusy: true) }
                }
            }
        }
    }

    static func addErrorText(_ err: String) -> String {
        if err.contains("-1743") { return "Not allowed to control Music" }
        if err.contains("9001") { return "The song changed — try again" }
        if err.contains("9002") { return "Turn on Sync Library in Music to add streamed songs" }
        if err.contains("9003") { return "Playlist not found — list refreshed" }
        if err.contains("9004") { return "This playlist can’t be edited" }
        if err.contains("-1712") { return "Music didn’t respond — try again" }
        if err.contains("-1728") { return "Music can’t reach this song" }
        if err.contains("-600") || err.contains("-609") { return "Open Music first" }
        return clip(err.trimmingCharacters(in: .whitespacesAndNewlines), 40)
    }
}
