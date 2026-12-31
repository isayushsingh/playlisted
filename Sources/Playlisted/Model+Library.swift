//
//  Model+Library.swift
//  Playlisted
//
//  The library tools: several copies of one song (keep one), albums split across editions
//  (merge), and songs that won't play (replace with the version that's playing).
//

import AppKit

extension Model {
    func setLibrary(_ tracks: [LibTrack]) {
        libraryIDs = Set(tracks.map(\.id))
        library = tracks
        brokenTracks = tracks.filter(\.broken)
        stats = libraryStats(tracks)
    }

    /// The user's (non-smart) playlists that have library song `id`.
    func playlists(of id: String) -> [String] {
        var seen = Set<String>()
        return (byID[id] ?? []).map(\.playlist).filter { !smartPlaylists.contains($0) && seen.insert($0).inserted }
    }

    var duplicates: [DupGroup] { duplicateGroups(library) { self.playlists(of: $0).count } }
    var splits: [SplitAlbum] { splitAlbums(library) }

    /// Library copies of the playing song that won't play (not the one playing, if it's from the library).
    var brokenCopies: [LibTrack] {
        guard let t = nowTitle else { return [] }
        let probe = LibTrack(id: "", cls: "", cloud: "", plays: 0, lastPlayed: nil, added: nil, title: t,
                             artist: nowArtist, album: "", albumArtist: "", tkey: titleKey(t), akeys: artistKeys(nowArtist))
        return brokenTracks.filter { $0.id != nowID && sameSong($0, probe) }
    }

    /// Keeps `keep` and removes the other copies in `group`, without leaving holes in playlists.
    func keepOne(_ keep: LibTrack, of group: DupGroup) {
        let others = group.tracks.filter { $0.id != keep.id }.map(\.id)
        guard !others.isEmpty else { return }
        runTidy("Keeping one copy of “\(keep.title)”…", keepOneScript(keep: keep.id, others: others)) { out in
            let (n, atEnd) = Self.tidyCountsOf(out)
            return "Kept one copy of “\(keep.title)”" + (n > 0 ? ", \(n) playlist\(n == 1 ? "" : "s") updated" : "")
                + (atEnd > 0 ? " (in \(atEnd) it went to the end: Music wouldn’t keep its place)" : "")
        }
    }

    /// Renames the album on the smaller parts of a split album to the largest part's name.
    func merge(_ split: SplitAlbum) {
        expectAlbum(split.target, for: split.toMove.map(\.id))
        runTidy("Merging “\(split.target)”…", mergeAlbumScript(trackIDs: split.toMove.map(\.id), album: split.target)) { _ in
            "Merged into “\(split.target)”"
        }
    }

    /// Replaces the broken library copies of the playing song with the version that's playing.
    func replaceBroken() {
        guard let title = nowTitle, !busy, tidyBusy == nil else { return }
        let broken = brokenCopies.map(\.id)
        guard !broken.isEmpty else { return }
        runTidy("Replacing “\(title)”…", replaceBrokenScript(expected: title, broken: broken)) { out in
            let (n, atEnd) = Self.tidyCountsOf(out)
            return "Replaced “\(title)”" + (n > 0 ? " in \(n) playlist\(n == 1 ? "" : "s")" : "")
                + (atEnd > 0 ? " (in \(atEnd) it went to the end: Music wouldn’t keep its place)" : "")
        }
    }

    /// Runs a library script off the main thread, then re-reads the playlists and library.
    func runTidy(_ busyText: String, _ script: String, log: Bool = true, done: @escaping (String) -> String) {
        guard tidyBusy == nil else { return }
        guard musicRunning() else { tidyMessage = "Open Music first"; return }
        tidyBusy = busyText
        tidyMessage = nil
        DispatchQueue.global(qos: .userInitiated).async {
            let r = osa(script)
            DispatchQueue.main.async {
                self.tidyBusy = nil
                if r.ok {
                    let text = done(r.out)
                    self.tidyMessage = text
                    if log { self.logChange(text) }
                } else {
                    let msg = Self.tidyErrorText(r.err)
                    self.tidyMessage = msg
                    self.addError = msg
                }
                self.refresh(queueIfBusy: true, force: true)
            }
        }
    }

    /// "<playlists updated><TAB><copies deleted>[<TAB><went to the end>]" → (updated, at end).
    nonisolated static func tidyCountsOf(_ out: String) -> (Int, Int) {
        let f = out.trimmingCharacters(in: .whitespacesAndNewlines).split(separator: "\t").map { Int($0) ?? 0 }
        return (f.count >= 2 ? f[0] : 0, f.count >= 3 ? f[2] : 0)
    }

    static func tidyErrorText(_ err: String) -> String {
        if err.contains("9011"), let a = err.range(of: "Couldn’t update") {
            // "Couldn’t update “name”: Music's reason (-10006)", without osascript's trailing " (9011)".
            var s = err[a.lowerBound...].trimmingCharacters(in: .whitespacesAndNewlines)
            if let e = s.range(of: " (9011)", options: .backwards) { s = String(s[..<e.lowerBound]) }
            return s + ". No songs were deleted from your library."
        }
        if err.contains("9010") { return "That copy is gone. The list was refreshed." }
        if err.contains("9012") { return "Music didn’t add a working copy. Is Sync Library on?" }
        return addErrorText(err)
    }
}
