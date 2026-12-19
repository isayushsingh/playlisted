//
//  Model+Add.swift
//  Playlisted
//
//  Adding the current song to one of the user's playlists.
//

import AppKit

extension Model {
    func add(to playlist: String) {
        guard let title = nowTitle, !busy else { return }
        guard musicRunning() else { addError = "Open Music first"; return }
        let artist = nowArtist
        let id = nowID ?? ""
        addingTo = playlist
        addError = nil
        DispatchQueue.global(qos: .userInitiated).async {
            let r = osa(addCurrentTrackScript(to: playlist, expected: title))
            DispatchQueue.main.async {
                self.addingTo = nil
                if r.ok {
                    // Show it straight away; the re-index below confirms it.
                    if r.out != "already" {
                        self.index(self.songs + [Song(id: id, title: title, artist: artist, playlist: playlist,
                                                      playlistID: "", added: Date(),
                                                      tkey: titleKey(title), akeys: artistKeys(artist))])
                    }
                    self.refresh(queueIfBusy: true, force: true)
                } else {
                    self.addError = Self.addErrorText(r.err)
                    // A playlist that vanished or was renamed: re-read so the list is current.
                    if r.err.contains("9003") { self.refresh(queueIfBusy: true, force: true) }
                }
            }
        }
    }

    /// Takes the playing song out of `playlist` (only that playlist; it stays in the library).
    func remove(from playlist: String) {
        guard nowTitle != nil, !busy else { return }
        guard musicRunning() else { addError = "Open Music first"; return }
        let entries = matches.filter { $0.playlist == playlist }
        guard !entries.isEmpty else { return }
        let ids = Array(Set(entries.map(\.id)))
        let pid = entries.first { !$0.playlistID.isEmpty }?.playlistID ?? ""
        removingFrom = playlist
        addError = nil
        DispatchQueue.global(qos: .userInitiated).async {
            let r = osa(removeTracksScript(playlistID: pid, playlistName: playlist, trackIDs: ids))
            DispatchQueue.main.async {
                self.removingFrom = nil
                if r.ok {
                    let gone = Set(ids)
                    self.index(self.songs.filter { !($0.playlist == playlist && gone.contains($0.id)) })
                } else {
                    self.addError = Self.addErrorText(r.err)
                }
                self.refresh(queueIfBusy: true, force: true)
            }
        }
    }

    /// Removes repeated copies of the playing song from `playlist`, keeping one.
    func removeExtraCopies(from playlist: String) {
        guard nowTitle != nil, !busy else { return }
        guard musicRunning() else { addError = "Open Music first"; return }
        let entries = matches.filter { $0.playlist == playlist }
        guard entries.count > 1 else { return }
        let ids = Array(Set(entries.map(\.id)))
        let pid = entries.first { !$0.playlistID.isEmpty }?.playlistID ?? ""
        removingFrom = playlist
        addError = nil
        DispatchQueue.global(qos: .userInitiated).async {
            let r = osa(removeExtraCopiesScript(playlistID: pid, playlistName: playlist, trackIDs: ids))
            DispatchQueue.main.async {
                self.removingFrom = nil
                if r.ok {
                    // Keep the first entry, drop the rest, until the re-index confirms it.
                    var kept = false
                    self.index(self.songs.filter { s in
                        guard s.playlist == playlist, ids.contains(s.id) else { return true }
                        defer { kept = true }
                        return !kept
                    })
                } else {
                    self.addError = Self.addErrorText(r.err)
                }
                self.refresh(queueIfBusy: true, force: true)
            }
        }
    }

    /// Adding or removing in progress.
    var busy: Bool { addingTo != nil || removingFrom != nil || tidyBusy != nil }

    /// "Adding to …" / "Removing from …" while Music works on it.
    var busyText: String? {
        if let p = addingTo { return "Adding to \(p)…" }
        if let p = removingFrom { return "Removing from \(p)…" }
        if let t = tidyBusy { return t }
        return nil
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
