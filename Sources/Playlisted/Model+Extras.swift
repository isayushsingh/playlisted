//
//  Model+Extras.swift
//  Playlisted
//
//  Pinned playlists and quick play, "Show in Music", playing a past song again, "back to where
//  you were" after the playing playlist changes, and song credits.
//

import AppKit

/// Where a song was playing from.
struct PlayContext: Equatable {
    let playlistID: String
    let playlist: String
    let cls: String
    let count: Int
    let index: Int
    let title: String

    /// Parses `playContextScript` output; nil when Music isn't playing.
    init?(_ out: String) {
        let f = out.components(separatedBy: "\t")
        guard f.count == 6 else { return nil }
        playlistID = f[0]; playlist = f[1]; cls = f[2]
        count = Int(f[3]) ?? 0; index = Int(f[4]) ?? 0; title = f[5]
    }

    init(playlistID: String, playlist: String, cls: String, count: Int, index: Int, title: String) {
        self.playlistID = playlistID; self.playlist = playlist; self.cls = cls
        self.count = count; self.index = index; self.title = title
    }

    /// A playlist you'd want to go back to (yours or one of Apple's), not radio or the library.
    var isPlaylist: Bool { !playlistID.isEmpty && (cls == "user playlist" || cls == "subscription playlist") }
}

/// "Back to <playlist>" after the playing playlist changed.
struct ResumeOffer: Equatable {
    let context: PlayContext
    let until: Date
}

/// Whether going from `old` to `new` deserves a "Back to …" offer: `old` was a playlist with songs
/// still to come, and the music now plays from somewhere else.
func shouldOfferResume(from old: PlayContext?, to new: PlayContext?) -> Bool {
    guard let old, old.isPlaylist, old.index > 0, old.index < old.count else { return false }
    return new?.playlistID != old.playlistID
}

extension Model {
    static let maxPins = 6

    // MARK: Pins and quick play

    func isPinned(_ p: String) -> Bool { pinned.contains(p) }

    func togglePin(_ p: String) {
        if let i = pinned.firstIndex(of: p) { pinned.remove(at: i) }
        else if pinned.count < Self.maxPins { pinned.append(p) }
    }

    func movePin(_ p: String, by d: Int) {
        guard let i = pinned.firstIndex(of: p) else { return }
        let j = max(0, min(pinned.count - 1, i + d))
        guard i != j else { return }
        pinned.swapAt(i, j)
    }

    /// Pinned playlists that still exist, in pin order.
    var livePins: [String] { pinned.filter { allPlaylists.contains($0) } }

    func play(playlist: String) {
        DispatchQueue.global(qos: .userInitiated).async {
            let r = osa(playPlaylistScript(playlist), launch: true)
            DispatchQueue.main.async {
                if !r.ok { self.addError = Self.addErrorText(r.err) }
                self.syncPlayback()
            }
        }
    }

    /// Plays a song from the library again (from the full-screen player's past discs).
    /// Calls back with false if the library doesn't have it.
    func playFromLibrary(title: String, artist: String, done: @escaping (Bool) -> Void) {
        guard musicRunning() else { done(false); return }
        DispatchQueue.global(qos: .userInitiated).async {
            let r = osa(playLibrarySongScript(title: title, artist: artist), launch: true)
            DispatchQueue.main.async { done(r.ok && r.out == "ok") }
        }
    }

    /// Brings Music forward with the playing song selected.
    func revealInMusic() {
        DispatchQueue.global(qos: .userInitiated).async { osa(revealCurrentScript, launch: true) }
    }

    // MARK: Back to where you were

    /// Reads where the new song plays from; offers to go back if the playlist changed.
    func readPlayContext() {
        guard musicRunning(), let title = nowTitle else { return }
        let key = title + "|" + nowArtist
        guard contextReadFor != key else { return }
        contextReadFor = key
        DispatchQueue.global(qos: .utility).async {
            let r = osa(playContextScript)
            DispatchQueue.main.async {
                guard r.ok, self.nowTitle == title else { return }
                let ctx = PlayContext(r.out)
                if shouldOfferResume(from: self.lastContext, to: ctx), let old = self.lastContext {
                    self.resume = ResumeOffer(context: old, until: Date().addingTimeInterval(30))
                    DispatchQueue.main.asyncAfter(deadline: .now() + 30.5) {
                        if let o = self.resume, o.until <= Date() { self.resume = nil }
                    }
                } else {
                    // Another song started: they kept listening (or went back), so the offer is done.
                    self.resume = nil
                }
                // Remember playlists only: after a detour, "back" still means the last real one.
                if let ctx, ctx.isPlaylist { self.lastContext = ctx }
            }
        }
    }

    func dismissResume() { resume = nil }

    func resumePlaylist() {
        guard let o = resume else { return }
        resume = nil
        let c = o.context
        DispatchQueue.global(qos: .userInitiated).async {
            let r = osa(resumeScript(playlistID: c.playlistID, index: c.index, title: c.title), launch: true)
            DispatchQueue.main.async {
                if !r.ok { self.addError = "Couldn’t go back to \(c.playlist)" }
                self.syncPlayback()
            }
        }
    }

    // MARK: Credits

    /// "Written by": MusicBrainz's writers when known, else Music's Composer field.
    var writers: [String] {
        if let w = credits?.writers, !w.isEmpty { return w }
        return composerNames(nowComposer)
    }

    var hasCredits: Bool { !writers.isEmpty || credits?.isEmpty == false }

    /// Loads MusicBrainz credits for the playing song once (cached per song), if turned on.
    func ensureCredits() {
        guard showCredits, let title = nowTitle else { return }
        let artist = nowArtist, key = title + "|" + artist
        guard creditsFor != key else { return }
        creditsFor = key
        if let c = creditsCache[key] { credits = c; return }
        credits = nil
        let dur = duration
        DispatchQueue.global(qos: .utility).async {
            let c = fetchCredits(title: title, artist: artist, duration: dur)
            DispatchQueue.main.async {
                if let c { self.creditsCache[key] = c } else if self.creditsFor == key { self.creditsFor = nil }
                if self.nowTitle.map({ $0 + "|" + self.nowArtist }) == key { self.credits = c }
            }
        }
    }
}
